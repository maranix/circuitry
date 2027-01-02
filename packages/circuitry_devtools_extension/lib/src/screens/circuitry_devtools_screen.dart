import 'package:circuitry_devtools_extension/src/controllers/circuitry_devtools_controller.dart';
import 'package:circuitry_devtools_extension/src/models/circuit_graph_data.dart';
import 'package:circuitry_devtools_extension/src/models/circuit_summary.dart';
import 'package:circuitry_devtools_extension/src/models/wire_node.dart';
import 'package:circuitry_devtools_extension/src/services/circuitry_service_client.dart';
import 'package:circuitry_devtools_extension/src/widgets/circuit_navigator.dart';
import 'package:circuitry_devtools_extension/src/widgets/dag_canvas.dart';
import 'package:circuitry_devtools_extension/src/widgets/toolbar.dart';
import 'package:circuitry_devtools_extension/src/widgets/wave_waterfall_profiler.dart';
import 'package:circuitry_devtools_extension/src/widgets/wire_detail_drawer.dart';
import 'package:devtools_app_shared/ui.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

typedef _ToolbarSlice = ({
  bool isWaterfallView,
  String searchQuery,
  bool showUnresolvedOnly,
  bool showAsyncOnly,
  bool showActionsOnly,
  bool highlightCriticalPath,
  CircuitGraphData? graphData,
});

typedef _NavigatorSlice = ({
  List<CircuitSummary> circuits,
  String? selectedCircuitId,
  bool isLoadingCircuits,
});

typedef _CenterSlice = ({
  bool isWaterfallView,
  bool isLoadingGraph,
  String? selectedCircuitId,
  CircuitGraphData? graphData,
  WireNode? selectedWire,
  bool highlightCriticalPath,
  Set<String> visibleWireKeys,
  Set<String> highlightedDependencies,
  Set<String> highlightedDependents,
  Set<(String, String)> criticalPathEdges,
});

/// Root DevTools extension screen hosting the Circuit Navigator, Interactive DAG Canvas,
/// Startup Wave Waterfall, and Wire Detail Drawer.
class const CircuitryDevToolsScreen({
  super.key,
  required final CircuitryServiceClient serviceClient,
}) extends StatefulWidget {
  @override
  State<CircuitryDevToolsScreen> createState() =>
      _CircuitryDevToolsScreenState();
}

class _CircuitryDevToolsScreenState extends State<CircuitryDevToolsScreen> {
  static const double _splitPaneBreakpoint = 740.0;
  static const double _compactRowBreakpoint = 480.0;

  late CircuitryDevToolsController _controller;

  @override
  void initState() {
    super.initState();
    _controller = .new(widget.serviceClient);
    _controller.init();
  }

  @override
  void didUpdateWidget(covariant CircuitryDevToolsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.serviceClient, widget.serviceClient)) {
      _controller.dispose();
      _controller = .new(widget.serviceClient);
      _controller.init();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final navigatorPane = RepaintBoundary(
      child: _SelectorBuilder<_NavigatorSlice>(
        listenable: _controller,
        selector: () => (
          // Snapshot so in-place controller list mutations still register as changes.
          circuits: List<CircuitSummary>.of(_controller.circuits),
          selectedCircuitId: _controller.selectedCircuitId,
          isLoadingCircuits: _controller.isLoadingCircuits,
        ),
        equals: (a, b) =>
            a.selectedCircuitId == b.selectedCircuitId &&
            a.isLoadingCircuits == b.isLoadingCircuits &&
            listEquals(a.circuits, b.circuits),
        builder: (context, _) => CircuitNavigator(controller: _controller),
      ),
    );

    final centerPane = RepaintBoundary(
      child: _SelectorBuilder<_CenterSlice>(
        listenable: _controller,
        selector: () => (
          isWaterfallView: _controller.isWaterfallView,
          isLoadingGraph: _controller.isLoadingGraph,
          selectedCircuitId: _controller.selectedCircuitId,
          graphData: _controller.graphData,
          selectedWire: _controller.selectedWire,
          highlightCriticalPath: _controller.highlightCriticalPath,
          visibleWireKeys: _controller.visibleWireKeys,
          highlightedDependencies: _controller.highlightedDependencies,
          highlightedDependents: _controller.highlightedDependents,
          criticalPathEdges: _controller.criticalPathEdges,
        ),
        equals: _centerSlicesEqual,
        builder: (context, slice) => DevToolsAreaPane(
          header: AreaPaneHeader(
            title: Text(
              slice.isWaterfallView
                  ? 'Startup Wave Waterfall'
                  : (slice.graphData != null
                        ? 'DAG Canvas (${slice.selectedCircuitId ?? ""})'
                        : 'Interactive DAG Canvas'),
            ),
          ),
          child: slice.isLoadingGraph
              ? const Center(child: CircularProgressIndicator())
              : (slice.isWaterfallView
                    ? WaveWaterfallProfiler(controller: _controller)
                    : DagCanvas(controller: _controller)),
        ),
      ),
    );

    // WireDetailDrawer manages its own slice subscription internally to avoid
    // double-subscribing here while staying standalone in widget tests.
    final drawerPane = RepaintBoundary(
      child: WireDetailDrawer(controller: _controller),
    );

    return Scaffold(
      body: Column(
        children: [
          // Top Action & Search Toolbar
          RepaintBoundary(
            child: _SelectorBuilder<_ToolbarSlice>(
              listenable: _controller,
              selector: () => (
                isWaterfallView: _controller.isWaterfallView,
                searchQuery: _controller.searchQuery,
                showUnresolvedOnly: _controller.showUnresolvedOnly,
                showAsyncOnly: _controller.showAsyncOnly,
                showActionsOnly: _controller.showActionsOnly,
                highlightCriticalPath: _controller.highlightCriticalPath,
                graphData: _controller.graphData,
              ),
              builder: (context, _) => DevToolsToolbar(controller: _controller),
            ),
          ),

          // Error Banner (if any)
          _SelectorBuilder<String?>(
            listenable: _controller,
            selector: () => _controller.errorMessage,
            builder: (context, errorMessage) {
              if (errorMessage == null) return const SizedBox.shrink();
              final colorScheme = Theme.of(context).colorScheme;
              return MaterialBanner(
                content: Text(
                  errorMessage,
                  style: TextStyle(color: colorScheme.onErrorContainer),
                ),
                leading: Icon(Icons.error_outline, color: colorScheme.error),
                backgroundColor: colorScheme.errorContainer,
                actions: [
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: colorScheme.onErrorContainer,
                    ),
                    onPressed: _controller.loadCircuits,
                    child: const Text('Retry'),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: colorScheme.onErrorContainer,
                    ),
                    onPressed: _controller.clearError,
                    child: const Text('Dismiss'),
                  ),
                ],
              );
            },
          ),

          // Workspace Tri-Pane Resizable Layout with compact fallback for narrow panels.
          Expanded(
            child: Padding(
              padding: const .all(densePadding),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth >= _splitPaneBreakpoint) {
                    return SplitPane(
                      axis: .horizontal,
                      initialFractions: const [0.20, 0.55, 0.25],
                      minSizes: const [180.0, 320.0, 220.0],
                      children: [navigatorPane, centerPane, drawerPane],
                    );
                  }

                  return Column(
                    children: [
                      Expanded(flex: 3, child: centerPane),
                      const SizedBox(height: denseSpacing),
                      Expanded(
                        flex: 2,
                        child: constraints.maxWidth >= _compactRowBreakpoint
                            ? Row(
                                children: [
                                  Expanded(child: navigatorPane),
                                  const SizedBox(width: denseSpacing),
                                  Expanded(child: drawerPane),
                                ],
                              )
                            : Column(
                                children: [
                                  Expanded(child: navigatorPane),
                                  const SizedBox(height: denseSpacing),
                                  Expanded(child: drawerPane),
                                ],
                              ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  static bool _centerSlicesEqual(_CenterSlice a, _CenterSlice b) =>
      a.isWaterfallView == b.isWaterfallView &&
      a.isLoadingGraph == b.isLoadingGraph &&
      a.selectedCircuitId == b.selectedCircuitId &&
      a.graphData == b.graphData &&
      a.selectedWire == b.selectedWire &&
      a.highlightCriticalPath == b.highlightCriticalPath &&
      setEquals(a.visibleWireKeys, b.visibleWireKeys) &&
      setEquals(a.highlightedDependencies, b.highlightedDependencies) &&
      setEquals(a.highlightedDependents, b.highlightedDependents) &&
      setEquals(a.criticalPathEdges, b.criticalPathEdges);
}

/// Value-equality gated listener that rebuilds only when [selector]'s slice changes.
class const _SelectorBuilder<T>({
  required final Listenable listenable,
  required final T Function() selector,
  final bool Function(T previous, T next)? equals,
  required final Widget Function(BuildContext context, T value) builder,
}) extends StatefulWidget {
  @override
  State<_SelectorBuilder<T>> createState() => _SelectorBuilderState<T>();
}

class _SelectorBuilderState<T> extends State<_SelectorBuilder<T>> {
  late T _value;

  @override
  void initState() {
    super.initState();
    _value = widget.selector();
    widget.listenable.addListener(_onChanged);
  }

  @override
  void didUpdateWidget(covariant _SelectorBuilder<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.listenable, widget.listenable)) {
      oldWidget.listenable.removeListener(_onChanged);
      widget.listenable.addListener(_onChanged);
      _value = widget.selector();
      return;
    }
    final next = widget.selector();
    if (!_areEqual(_value, next)) {
      _value = next;
    }
  }

  @override
  void dispose() {
    widget.listenable.removeListener(_onChanged);
    super.dispose();
  }

  bool _areEqual(T previous, T next) =>
      widget.equals?.call(previous, next) ?? (previous == next);

  void _onChanged() {
    final next = widget.selector();
    if (!_areEqual(_value, next)) {
      setState(() => _value = next);
    }
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _value);
}
