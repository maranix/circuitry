import 'dart:async';
import 'dart:convert';

import 'package:circuitry_devtools_extension/src/controllers/circuitry_devtools_controller.dart';
import 'package:devtools_app_shared/ui.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Top action and search toolbar for filtering, highlighting, and exporting graph data.
class const DevToolsToolbar({
  super.key,
  required final CircuitryDevToolsController controller,
}) extends StatefulWidget {
  @override
  State<DevToolsToolbar> createState() => _DevToolsToolbarState();
}

class _DevToolsToolbarState extends State<DevToolsToolbar> {
  late final TextEditingController _searchController;
  late final FocusNode _searchFocusNode;
  bool _hasSearchText = false;
  Timer? _debounceTimer;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(
      text: widget.controller.searchQuery,
    );
    _hasSearchText = _searchController.text.isNotEmpty;
    _searchController.addListener(_onSearchControllerChanged);
    _searchFocusNode = FocusNode();
  }

  void _onSearchControllerChanged() {
    final hasText = _searchController.text.isNotEmpty;
    if (hasText != _hasSearchText) {
      setState(() => _hasSearchText = hasText);
    }
  }

  void _onSearchChanged(String query) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 150), () {
      _debounceTimer = null;
      widget.controller.setSearchQuery(query);
    });
  }

  void _clearSearch() {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _searchController.clear();
    widget.controller.setSearchQuery('');
  }

  @override
  void didUpdateWidget(covariant DevToolsToolbar oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Avoid overwriting user input or racing with a pending debounce while focused.
    if (!_searchFocusNode.hasFocus &&
        _debounceTimer == null &&
        widget.controller.searchQuery != _searchController.text) {
      final query = widget.controller.searchQuery;
      _searchController.value = TextEditingValue(
        text: query,
        selection: .collapsed(offset: query.length),
      );
    }
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _searchController.removeListener(_onSearchControllerChanged);
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final controller = widget.controller;

    return Container(
      padding: const .symmetric(
        horizontal: defaultSpacing,
        vertical: densePadding,
      ),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        border: Border(
          bottom: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: .horizontal,
        child: Row(
          mainAxisSize: .min,
          children: [
            // View Switcher (DAG Canvas vs Waterfall)
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment<bool>(
                  value: false,
                  icon: Icon(Icons.account_tree_outlined, size: 16),
                  label: Text('DAG Canvas'),
                ),
                ButtonSegment<bool>(
                  value: true,
                  icon: Icon(Icons.waterfall_chart, size: 16),
                  label: Text('Startup Waterfall'),
                ),
              ],
              selected: {controller.isWaterfallView},
              onSelectionChanged: (set) =>
                  controller.setWaterfallView(set.first),
              style: const ButtonStyle(
                visualDensity: .compact,
                tapTargetSize: .shrinkWrap,
              ),
            ),
            const SizedBox(width: defaultSpacing),

            // Search Field
            ConstrainedBox(
              constraints: const BoxConstraints(
                minWidth: 260,
                maxWidth: 260,
                minHeight: 28,
              ),
              child: TextField(
                controller: _searchController,
                focusNode: _searchFocusNode,
                onChanged: _onSearchChanged,
                style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
                textAlignVertical: .center,
                decoration: InputDecoration(
                  isDense: true,
                  contentPadding: const .symmetric(
                    horizontal: denseSpacing,
                    vertical: 4,
                  ),
                  hintText: 'Filter by type or tag (e.g. Database, Auth)...',
                  hintStyle: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
                    fontSize: 11,
                  ),
                  prefixIcon: const Icon(Icons.search, size: 16),
                  suffixIcon: _hasSearchText
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 14),
                          tooltip: 'Clear search',
                          padding: .zero,
                          constraints: const BoxConstraints(
                            minWidth: 28,
                            minHeight: 28,
                          ),
                          onPressed: _clearSearch,
                        )
                      : null,
                  border: OutlineInputBorder(
                    borderRadius: .circular(4.0),
                    borderSide: BorderSide(color: colorScheme.outlineVariant),
                  ),
                ),
              ),
            ),
            const SizedBox(width: defaultSpacing),

            // Filter Toggles using official DevToolsToggleButton
            DevToolsToggleButton(
              isSelected: controller.showUnresolvedOnly,
              onPressed: controller.toggleUnresolvedOnly,
              message: 'Filter to show unresolved lazy wires only',
              icon: Icons.hourglass_empty,
              label: 'Unresolved Only',
            ),
            const SizedBox(width: denseSpacing),
            DevToolsToggleButton(
              isSelected: controller.showAsyncOnly,
              onPressed: controller.toggleAsyncOnly,
              message: 'Filter to show asynchronous wires only',
              icon: Icons.bolt,
              label: 'Async Only',
            ),
            const SizedBox(width: denseSpacing),
            DevToolsToggleButton(
              isSelected: controller.showActionsOnly,
              onPressed: controller.toggleActionsOnly,
              message: 'Filter to show action triggers only',
              icon: Icons.play_circle_outline,
              label: 'Actions Only',
            ),
            const SizedBox(width: denseSpacing),
            DevToolsToggleButton(
              isSelected: controller.highlightCriticalPath,
              onPressed: controller.toggleCriticalPath,
              message: 'Highlight longest initialization sequence',
              icon: Icons.route,
              label: 'Critical Path',
            ),
            const SizedBox(width: defaultSpacing),

            // Export Actions Menu
            PopupMenuButton<String>(
              tooltip: 'Export Graph',
              icon: const Icon(Icons.file_download_outlined, size: 20),
              onSelected: (action) => _handleExportAction(context, action),
              itemBuilder: (context) => const [
                PopupMenuItem(
                  value: 'mermaid',
                  child: Row(
                    children: [
                      Icon(Icons.code, size: 18),
                      SizedBox(width: 8),
                      Text('Copy Mermaid Diagram'),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'json',
                  child: Row(
                    children: [
                      Icon(Icons.data_object, size: 18),
                      SizedBox(width: 8),
                      Text('Copy JSON Schema'),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'svg',
                  child: Row(
                    children: [
                      Icon(Icons.image_outlined, size: 18),
                      SizedBox(width: 8),
                      Text('Copy SVG Markup'),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleExportAction(BuildContext context, String action) async {
    final graph = widget.controller.graphData;
    if (graph == null) return;

    final (content, message) = switch (action) {
      'mermaid' => (graph.toMermaid(), 'Mermaid diagram copied to clipboard.'),
      'json' => (
        const JsonEncoder.withIndent('  ').convert(graph.toJson()),
        'JSON schema copied to clipboard.',
      ),
      'svg' => (graph.toSvg(), 'SVG markup copied to clipboard.'),
      _ => (null, null),
    };

    if (content == null || !context.mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    try {
      await Clipboard.setData(ClipboardData(text: content));
      if (!context.mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text(message!), duration: const Duration(seconds: 2)),
      );
    } catch (error) {
      // Clipboard writes can fail in sandboxed DevTools iframes without permission.
      if (!context.mounted) return;
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: colorScheme.errorContainer,
          content: Text(
            'Failed to copy to clipboard: $error',
            style: TextStyle(color: colorScheme.onErrorContainer),
          ),
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }
}
