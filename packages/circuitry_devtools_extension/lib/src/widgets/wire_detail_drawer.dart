import 'package:circuitry_devtools_extension/src/controllers/circuitry_devtools_controller.dart';
import 'package:circuitry_devtools_extension/src/models/circuit_graph_data.dart';
import 'package:circuitry_devtools_extension/src/models/wire_node.dart';
import 'package:devtools_app_shared/ui.dart';
import 'package:material_ui/material_ui.dart';

typedef _DrawerSlice = ({
  WireNode? selectedWire,
  CircuitGraphData? graphData,
  bool isDisposed,
  bool isForceResolving,
});

/// Right drawer panel inspecting a selected [WireNode], its dependency links,
/// and live on-demand initialization actions.
class const WireDetailDrawer({
  super.key,
  required final CircuitryDevToolsController controller,
}) extends StatefulWidget {
  @override
  State<WireDetailDrawer> createState() => _WireDetailDrawerState();
}

class _WireDetailDrawerState extends State<WireDetailDrawer> {
  late _DrawerSlice _slice;

  @override
  void initState() {
    super.initState();
    _slice = _readSlice();
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(covariant WireDetailDrawer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller)) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
      _slice = _readSlice();
      return;
    }
    final next = _readSlice();
    if (next != _slice) {
      _slice = next;
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  _DrawerSlice _readSlice() {
    final controller = widget.controller;
    final wire = controller.selectedWire;
    final isDisposed =
        (controller.selectedCircuit?.isDisposed ?? false) ||
        (controller.graphData?.isDisposed ?? false);
    final isForceResolving =
        wire != null && controller.isWireForceResolving(wire.key);
    return (
      selectedWire: wire,
      graphData: controller.graphData,
      isDisposed: isDisposed,
      isForceResolving: isForceResolving,
    );
  }

  void _onControllerChanged() {
    final next = _readSlice();
    if (next != _slice) {
      setState(() => _slice = next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final wire = _slice.selectedWire;
    final isDisposed = _slice.isDisposed;
    final isResolving = _slice.isForceResolving;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == .dark;

    if (wire == null) {
      return DevToolsAreaPane(
        header: const AreaPaneHeader(title: Text('Wire Inspector')),
        child: Center(
          child: Padding(
            padding: const .all(defaultSpacing),
            child: Text(
              'Select a wire node in the canvas to inspect its metadata, dependencies, and live controls.',
              textAlign: .center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      );
    }

    final (statusIcon, statusColor, statusLabel) = switch ((
      wire.isInitialized,
      wire.hasFailed,
      wire.isResolving,
      wire.isAction,
    )) {
      (true, _, _, true) => (
        Icons.check_circle_outline,
        isDark ? Colors.green.shade300 : Colors.green.shade700,
        'Initialized (Active Action Singleton)',
      ),
      (true, _, _, false) => (
        Icons.check_circle_outline,
        isDark ? Colors.green.shade300 : Colors.green.shade700,
        'Initialized (Active Singleton)',
      ),
      (false, true, _, _) => (
        Icons.error_outline,
        colorScheme.error,
        'Failed during compilation',
      ),
      (false, false, true, _) => (
        Icons.hourglass_top,
        isDark ? Colors.amber.shade300 : Colors.amber.shade800,
        'Resolving async factory...',
      ),
      (false, false, false, true) => (
        Icons.play_circle_outline,
        isDark ? Colors.teal.shade300 : Colors.teal.shade700,
        'Unresolved (Sleeping Action)',
      ),
      (false, false, false, false) => (
        Icons.nightlight_outlined,
        isDark ? Colors.indigo.shade200 : Colors.indigo.shade600,
        'Unresolved (Sleeping Lazy)',
      ),
    };

    return DevToolsAreaPane(
      header: AreaPaneHeader(
        title: Text(
          wire.typeName,
          style: theme.textTheme.titleSmall?.copyWith(fontWeight: .bold),
          overflow: .ellipsis,
        ),
        actions: [
          DevToolsButton(
            icon: Icons.close,
            tooltip: 'Close Drawer',
            onPressed: () => controller.selectWire(null),
          ),
        ],
      ),
      child: ListView(
        padding: const .all(densePadding),
        children: [
          // Wire Tag & Type
          _buildSectionHeader('Wire Metadata', theme),
          _buildInfoRow('Identifier', wire.key, theme),
          _buildInfoRow('Type', wire.typeName, theme),
          _buildInfoRow('Tag', wire.tag ?? 'None (untagged)', theme),
          _buildInfoRow(
            'Wire Mode',
            wire.isAction
                ? 'TriggerWire<T> (Action Singleton)'
                : (wire.isAsync
                      ? 'AsyncWire<T> (Topological)'
                      : 'Wire<T> (Lazy Synchronous)'),
            theme,
          ),
          _buildInfoRow('Wave Level', 'Wave ${wire.topologicalLevel}', theme),
          _buildStatusRow(statusIcon, statusColor, statusLabel, theme),
          if (wire.durationMs != null)
            _buildInfoRow('Startup Duration', '${wire.durationMs} ms', theme),

          if (wire.errorMessage case final String errorMsg
              when errorMsg.isNotEmpty) ...[
            const SizedBox(height: denseSpacing),
            Container(
              padding: const .all(densePadding),
              decoration: BoxDecoration(
                color: colorScheme.errorContainer,
                borderRadius: const .all(.circular(6)),
                border: Border.all(
                  color: colorScheme.error.withValues(alpha: 0.4),
                ),
              ),
              child: Row(
                crossAxisAlignment: .start,
                children: [
                  Icon(Icons.error_outline, size: 16, color: colorScheme.error),
                  const SizedBox(width: denseSpacing),
                  Expanded(
                    child: SelectionArea(
                      child: Text(
                        errorMsg,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onErrorContainer,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const PaddedDivider(padding: .symmetric(vertical: denseSpacing)),

          // Live Actions Section
          _buildSectionHeader('Live Actions', theme),
          const SizedBox(height: denseSpacing),
          if (wire.isUnresolvedLazy) ...[
            DevToolsButton(
              icon: isResolving
                  ? null
                  : (wire.isAction ? Icons.play_circle_outline : Icons.bolt),
              label: isResolving
                  ? 'Resolving...'
                  : (wire.isAction
                        ? 'Force Initialize Action'
                        : 'Force Initialize Singleton'),
              elevated: true,
              onPressed: isResolving || isDisposed
                  ? null
                  : () => controller.forceResolveWire(wire.key),
            ),
            const SizedBox(height: densePadding),
            Text(
              isDisposed
                  ? 'Cannot force initialize wire because this circuit has been disposed.'
                  : 'Triggers on-demand factory execution via VM Service extension (ext.circuitry.forceResolveWire).',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ] else if (wire.isInitialized) ...[
            Row(
              children: [
                Icon(
                  Icons.check_circle_outline,
                  color: isDark ? Colors.green.shade300 : Colors.green.shade700,
                  size: 16,
                ),
                const SizedBox(width: denseSpacing),
                Expanded(
                  child: Text(
                    'Active instance resides in heap memory.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ] else if (wire.hasFailed) ...[
            Row(
              children: [
                Icon(Icons.error_outline, color: colorScheme.error, size: 16),
                const SizedBox(width: denseSpacing),
                Expanded(
                  child: Text(
                    'Cannot force initialize wire because initialization failed.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ] else if (wire.isResolving) ...[
            Row(
              children: [
                Icon(
                  Icons.hourglass_top,
                  color: isDark ? Colors.amber.shade300 : Colors.amber.shade800,
                  size: 16,
                ),
                const SizedBox(width: denseSpacing),
                Expanded(
                  child: Text(
                    'Wire is currently resolving asynchronously.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ] else if (isDisposed) ...[
            Text(
              'Cannot force initialize wire because this circuit has been disposed.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ] else ...[
            Text(
              'Cannot force initialize async wire outside of circuit startup.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],

          const PaddedDivider(padding: .symmetric(vertical: denseSpacing)),

          // Dependencies List
          _buildSectionHeader('Upstream Dependencies', theme),
          const SizedBox(height: 6),
          if (wire.dependencies.isEmpty)
            Text(
              'None (Root Dependency)',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            )
          else
            _buildWireChips(wire.dependencies, Icons.arrow_upward, theme),

          const PaddedDivider(padding: .symmetric(vertical: denseSpacing)),

          // Dependents List
          _buildSectionHeader('Downstream Dependents', theme),
          const SizedBox(height: 6),
          _buildDependentsList(wire, theme),
        ],
      ),
    );
  }

  Widget _buildDependentsList(WireNode wire, ThemeData theme) {
    final dependents =
        _slice.graphData?.dependentsOf(wire.key) ?? const <String>{};
    if (dependents.isEmpty) {
      return Text(
        'None (Leaf Consumer)',
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      );
    }

    return _buildWireChips(dependents, Icons.arrow_downward, theme);
  }

  Widget _buildWireChips(
    Iterable<String> wireKeys,
    IconData icon,
    ThemeData theme,
  ) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final dep in wireKeys)
          ActionChip(
            avatar: Icon(icon, size: 12),
            label: Text(dep),
            labelStyle: theme.textTheme.labelSmall?.copyWith(fontSize: 11),
            visualDensity: .compact,
            onPressed: () => widget.controller.selectWireByKey(dep),
          ),
      ],
    );
  }

  Widget _buildSectionHeader(String title, ThemeData theme) => Text(
    title,
    style: theme.textTheme.labelLarge?.copyWith(fontWeight: .bold),
  );

  Widget _buildStatusRow(
    IconData icon,
    Color color,
    String label,
    ThemeData theme,
  ) => Padding(
    padding: const .symmetric(vertical: 3.0),
    child: Row(
      crossAxisAlignment: .start,
      children: [
        SizedBox(
          width: 110,
          child: Text(
            'Status',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(
          child: Row(
            crossAxisAlignment: .start,
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: color,
                    fontWeight: .w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _buildInfoRow(String label, String value, ThemeData theme) => Padding(
    padding: const .symmetric(vertical: 3.0),
    child: Row(
      crossAxisAlignment: .start,
      children: [
        SizedBox(
          width: 110,
          child: Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: theme.textTheme.labelSmall?.copyWith(fontWeight: .w600),
          ),
        ),
      ],
    ),
  );
}
