import 'dart:async';
import 'dart:collection';

import 'package:circuitry_devtools_extension/src/models/circuit_graph_data.dart';
import 'package:circuitry_devtools_extension/src/models/circuit_status.dart';
import 'package:circuitry_devtools_extension/src/models/circuit_summary.dart';
import 'package:circuitry_devtools_extension/src/models/wire_node.dart';
import 'package:circuitry_devtools_extension/src/services/circuitry_service_client.dart';
import 'package:flutter/foundation.dart';

/// Central state controller managing circuits, active DAG graph data, selection,
/// filtering, search, and live action dispatches.
class CircuitryDevToolsController(final CircuitryServiceClient _client)
    extends ChangeNotifier {
  static const int _maxDisposedCircuits = 20;

  StreamSubscription<Map<String, Object?>>? _eventSubscription;
  bool _disposed = false;
  int _loadEpoch = 0;
  int _graphEpoch = 0;

  List<CircuitSummary> _circuits = [];
  final Set<String> _failedCircuitIds = {};
  String? _selectedCircuitId;
  CircuitGraphData? _graphData;
  WireNode? _selectedWire;

  String _searchQuery = '';
  String _searchQueryLower = '';
  bool _showUnresolvedOnly = false;
  bool _showAsyncOnly = false;
  bool _showActionsOnly = false;
  bool _highlightCriticalPath = false;
  bool _isWaterfallView = false;

  bool _isLoadingCircuits = false;
  bool _isLoadingGraph = false;
  String? _errorMessage;

  final Set<(String, String)> _forceResolvingWires = {};
  Set<String>? _cachedVisibleWireKeys;

  List<CircuitSummary> get circuits => UnmodifiableListView(_circuits);
  String? get selectedCircuitId => _selectedCircuitId;
  CircuitGraphData? get graphData => _graphData;
  WireNode? get selectedWire => _selectedWire;

  String get searchQuery => _searchQuery;
  bool get showUnresolvedOnly => _showUnresolvedOnly;
  bool get showAsyncOnly => _showAsyncOnly;
  bool get showActionsOnly => _showActionsOnly;
  bool get highlightCriticalPath => _highlightCriticalPath;
  bool get isWaterfallView => _isWaterfallView;

  bool get isLoadingCircuits => _isLoadingCircuits;
  bool get isLoadingGraph => _isLoadingGraph;
  String? get errorMessage => _errorMessage;

  /// Wire keys currently force-resolving for [selectedCircuitId].
  Set<String> get forceResolvingWires {
    final circuitId = _selectedCircuitId;
    if (circuitId == null) return const <String>{};
    return .unmodifiable({
      for (final (id, wireKey) in _forceResolvingWires)
        if (id == circuitId) wireKey,
    });
  }

  /// Whether [wireKey] is currently force-resolving in [selectedCircuitId].
  bool isWireForceResolving(String wireKey) {
    final circuitId = _selectedCircuitId;
    return circuitId != null &&
        _forceResolvingWires.contains((circuitId, wireKey));
  }

  CircuitSummary? get selectedCircuit =>
      _circuits.where((c) => c.id == _selectedCircuitId).firstOrNull;

  /// Critical path node keys, always computed regardless of [highlightCriticalPath].
  Set<String> get computedCriticalPath =>
      _graphData?.computeCriticalPath() ?? const <String>{};

  Set<String> get criticalPath =>
      _highlightCriticalPath ? computedCriticalPath : const <String>{};

  /// Exact `(parentKey, childKey)` edges along the critical path when highlighted.
  Set<(String, String)> get criticalPathEdges => _highlightCriticalPath
      ? (_graphData?.computeCriticalPathEdges() ?? const <(String, String)>{})
      : const <(String, String)>{};

  /// Cached unmodifiable set of wire keys in [graphData] satisfying [isWireVisible].
  Set<String> get visibleWireKeys {
    final cached = _cachedVisibleWireKeys;
    if (cached != null) return cached;
    final graph = _graphData;
    if (graph == null) return _cachedVisibleWireKeys = const <String>{};
    return _cachedVisibleWireKeys = .unmodifiable({
      for (final wire in graph.wires)
        if (isWireVisible(wire)) wire.key,
    });
  }

  Set<String> get highlightedDependencies => _selectedWire == null
      ? const <String>{}
      : (_graphData?.dependenciesOf(_selectedWire!.key, transitive: true) ??
            const <String>{});

  Set<String> get highlightedDependents => _selectedWire == null
      ? const <String>{}
      : (_graphData?.dependentsOf(_selectedWire!.key, transitive: true) ??
            const <String>{});

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  void _invalidateVisibleWireKeys() {
    _cachedVisibleWireKeys = null;
  }

  /// Clears the active [errorMessage] and notifies listeners if it changed.
  void clearError() {
    if (_errorMessage == null) return;
    _errorMessage = null;
    _notify();
  }

  /// Initializes the controller and registers for real-time lifecycle event notifications.
  Future<void> init() async {
    unawaited(_eventSubscription?.cancel());
    _eventSubscription = _client.onCircuitryEvent.listen(
      _handleLifecycleEvent,
      onError: (Object error) {
        if (_disposed) return;
        _errorMessage = 'Extension event stream error: $error';
        _notify();
      },
    );
    await loadCircuits();
  }

  /// Fetches available circuits from the target runtime.
  Future<void> loadCircuits({bool preserveSelection = true}) async {
    final loadEpoch = ++_loadEpoch;
    _isLoadingCircuits = true;
    _errorMessage = null;
    _notify();

    try {
      final list = await _client.getCircuits();
      if (_disposed || loadEpoch != _loadEpoch) return;
      _circuits = List<CircuitSummary>.from(list);

      if (_circuits.isNotEmpty) {
        final selectedId = _selectedCircuitId;
        final keepSelection =
            preserveSelection &&
            selectedId != null &&
            _circuits.any((c) => c.id == selectedId);
        final targetId = keepSelection ? selectedId : _circuits.first.id;
        await _selectCircuit(targetId, preserveSelectedWire: keepSelection);
      } else {
        _graphEpoch++;
        _isLoadingGraph = false;
        _selectedCircuitId = null;
        _graphData = null;
        _selectedWire = null;
        _invalidateVisibleWireKeys();
      }
    } catch (error) {
      if (_disposed || loadEpoch != _loadEpoch) return;
      _errorMessage = 'Failed to load circuits: $error';
    } finally {
      if (!_disposed && loadEpoch == _loadEpoch) {
        _isLoadingCircuits = false;
        _notify();
      }
    }
  }

  /// Selects a circuit by its [id] and downloads its full DAG graph.
  Future<void> selectCircuit(String id) => _selectCircuit(id);

  Future<void> _selectCircuit(
    String id, {
    bool preserveSelectedWire = false,
  }) async {
    final graphEpoch = ++_graphEpoch;
    final previousWireKey = preserveSelectedWire && _selectedCircuitId == id
        ? _selectedWire?.key
        : null;
    _selectedCircuitId = id;
    if (!preserveSelectedWire) {
      _selectedWire = null;
    }
    _isLoadingGraph = true;
    _errorMessage = null;
    _notify();

    try {
      final graph = await _client.getCircuitGraph(id);
      if (_disposed || graphEpoch != _graphEpoch) return;
      _graphData = graph;
      _selectedWire = previousWireKey != null
          ? graph.findNode(previousWireKey)
          : null;
      _invalidateVisibleWireKeys();
    } catch (error) {
      if (_disposed || graphEpoch != _graphEpoch) return;
      _errorMessage = 'Failed to load DAG graph for circuit "$id": $error';
      _graphData = null;
      _selectedWire = null;
      _invalidateVisibleWireKeys();
    } finally {
      if (!_disposed && graphEpoch == _graphEpoch) {
        _isLoadingGraph = false;
        _notify();
      }
    }
  }

  Future<void> _refreshGraphQuietly(String circuitId) async {
    final graphEpoch = ++_graphEpoch;
    final previousWireKey = _selectedCircuitId == circuitId
        ? _selectedWire?.key
        : null;
    try {
      final graph = await _client.getCircuitGraph(circuitId);
      if (_disposed ||
          graphEpoch != _graphEpoch ||
          _selectedCircuitId != circuitId) {
        return;
      }
      _graphData = graph;
      if (previousWireKey != null) {
        _selectedWire = graph.findNode(previousWireKey);
      }
      _invalidateVisibleWireKeys();
      final initializedCount = graph.wires.where((w) => w.isInitialized).length;
      final circuitIndex = _circuits.indexWhere((c) => c.id == circuitId);
      if (circuitIndex != -1) {
        _circuits[circuitIndex] = _circuits[circuitIndex].copyWith(
          wireCount: graph.wireCount,
          initializedWireCount: initializedCount,
          maxLevel: graph.maxWaveLevel,
          isDisposed: graph.isDisposed,
        );
      }
    } catch (_) {
      // Preserve local optimistic state when a quiet post-resolve refresh fails.
    }
  }

  /// Selects or deselects a wire node for inspection and dependency illumination.
  void selectWire(WireNode? wire) {
    if (_selectedWire == wire) {
      _selectedWire = null;
    } else {
      _selectedWire = wire;
    }
    _notify();
  }

  /// Selects a wire node by its formatted [key].
  void selectWireByKey(String key) {
    final node = _graphData?.findNode(key);
    if (node != null) {
      selectWire(node);
    }
  }

  /// Updates the search filter query string.
  void setSearchQuery(String query) {
    _searchQuery = query;
    _searchQueryLower = query.toLowerCase();
    _invalidateVisibleWireKeys();
    _notify();
  }

  /// Whether [wire] matches the current search query.
  bool matchesSearch(WireNode wire) {
    if (_searchQueryLower.isEmpty) return true;
    return wire.key.toLowerCase().contains(_searchQueryLower);
  }

  /// Whether [wire] matches active toolbar filter flags.
  bool matchesFilters(WireNode wire) {
    if (_showUnresolvedOnly && !wire.isUnresolvedLazy) return false;
    if (_showAsyncOnly && !wire.isAsync) return false;
    if (_showActionsOnly && !wire.isAction) return false;
    return true;
  }

  /// Whether [wire] satisfies both search query and filter criteria.
  bool isWireVisible(WireNode wire) =>
      matchesSearch(wire) && matchesFilters(wire);

  /// Toggles visibility filter for uninitialized lazy wires.
  void toggleUnresolvedOnly() {
    _showUnresolvedOnly = !_showUnresolvedOnly;
    _invalidateVisibleWireKeys();
    _notify();
  }

  /// Toggles visibility filter for asynchronous wires.
  void toggleAsyncOnly() {
    _showAsyncOnly = !_showAsyncOnly;
    _invalidateVisibleWireKeys();
    _notify();
  }

  /// Toggles visibility filter for action trigger wires.
  void toggleActionsOnly() {
    _showActionsOnly = !_showActionsOnly;
    _invalidateVisibleWireKeys();
    _notify();
  }

  /// Toggles critical path highlighting across the graph and waterfall.
  void toggleCriticalPath() {
    _highlightCriticalPath = !_highlightCriticalPath;
    _notify();
  }

  /// Toggles between DAG visualizer and startup wave waterfall views.
  void setWaterfallView(bool value) {
    _isWaterfallView = value;
    _notify();
  }

  /// Dispatches an on-demand resolution request for an uninitialized lazy wire.
  Future<bool> forceResolveWire(String wireKey) async {
    final circuitId = _selectedCircuitId;
    if (circuitId == null) return false;

    final token = (circuitId, wireKey);
    _forceResolvingWires.add(token);
    _notify();

    try {
      final success = await _client.forceResolveWire(circuitId, wireKey);
      if (_disposed) return success;
      if (success) {
        _markWireInitializedLocally(circuitId, wireKey);
        if (_selectedCircuitId == circuitId) {
          await _refreshGraphQuietly(circuitId);
        }
      } else {
        _errorMessage = 'Failed to force resolve "$wireKey".';
      }
      return success;
    } catch (error) {
      if (!_disposed) {
        _errorMessage = 'Failed to force resolve "$wireKey": $error';
      }
      return false;
    } finally {
      _forceResolvingWires.remove(token);
      _notify();
    }
  }

  void _markWireInitializedLocally(String circuitId, String wireKey) {
    final graph = _graphData;
    if (graph == null || graph.id != circuitId) return;

    final targetNode = graph.findNode(wireKey);
    if (targetNode == null || targetNode.isInitialized) return;

    WireNode updateWire(WireNode w) => w.key == wireKey
        ? w.copyWith(isInitialized: true, isResolving: false)
        : w;

    final updatedWires = graph.wires.map(updateWire).toList();
    final updatedWaves = graph.waves.map(
      (k, v) => MapEntry(k, v.map(updateWire).toList()),
    );

    _graphData = CircuitGraphData(
      id: graph.id,
      debugTag: graph.debugTag,
      isDisposed: graph.isDisposed,
      wireCount: graph.wireCount,
      wires: updatedWires,
      waves: updatedWaves,
      maxWaveLevel: graph.maxWaveLevel,
      topologicalOrder: graph.topologicalOrder,
    );
    _invalidateVisibleWireKeys();

    if (_selectedWire?.key == wireKey) {
      _selectedWire = _selectedWire?.copyWith(
        isInitialized: true,
        isResolving: false,
      );
    }

    // Update circuit summary counter
    final circuitIndex = _circuits.indexWhere((c) => c.id == circuitId);
    if (circuitIndex != -1) {
      final summary = _circuits[circuitIndex];
      _circuits[circuitIndex] = summary.copyWith(
        initializedWireCount: summary.initializedWireCount + 1,
      );
    }
  }

  void _updateCircuitStatus(
    String circuitId,
    CircuitLifecycleStatus status, {
    bool? isDisposed,
  }) {
    final index = _circuits.indexWhere((c) => c.id == circuitId);
    if (index != -1) {
      _circuits[index] = _circuits[index].copyWith(
        status: status,
        isDisposed: isDisposed,
      );
    }
  }

  void _evictOldDisposedCircuits() {
    var disposedCount = _circuits.where((c) => c.isDisposed).length;
    if (disposedCount <= _maxDisposedCircuits) return;
    for (
      var i = 0;
      i < _circuits.length && disposedCount > _maxDisposedCircuits;
    ) {
      final entry = _circuits[i];
      if (entry.isDisposed && entry.id != _selectedCircuitId) {
        _circuits.removeAt(i);
        _failedCircuitIds.remove(entry.id);
        disposedCount--;
      } else {
        i++;
      }
    }
  }

  void _markGraphDisposedLocally(String circuitId) {
    final graph = _graphData;
    if (graph == null || graph.id != circuitId || graph.isDisposed) return;
    _graphData = CircuitGraphData(
      id: graph.id,
      debugTag: graph.debugTag,
      isDisposed: true,
      wireCount: graph.wireCount,
      wires: graph.wires,
      waves: graph.waves,
      maxWaveLevel: graph.maxWaveLevel,
      topologicalOrder: graph.topologicalOrder,
    );
  }

  void _handleLifecycleEvent(Map<String, Object?> event) {
    if (_disposed) return;
    if (event case {
      'type': final String type,
      'circuitId': final String circuitId,
    }) {
      final debugTag = switch (event['debugTag']) {
        final String s => s,
        _ => null,
      };
      switch (type) {
        case 'circuit_building':
          _failedCircuitIds.remove(circuitId);
          final index = _circuits.indexWhere((c) => c.id == circuitId);
          if (index != -1) {
            _circuits[index] = _circuits[index].copyWith(
              debugTag: debugTag,
              status: CircuitLifecycleStatus.building,
            );
          } else {
            _circuits.add(
              CircuitSummary(
                id: circuitId,
                debugTag: debugTag,
                wireCount: 0,
                initializedWireCount: 0,
                maxLevel: -1,
                isDisposed: false,
                status: CircuitLifecycleStatus.building,
              ),
            );
          }
          _notify();

        case 'circuit_ready':
          _failedCircuitIds.remove(circuitId);
          final index = _circuits.indexWhere((c) => c.id == circuitId);
          if (index == -1 || _circuits[index].wireCount == 0) {
            if (index != -1) {
              _circuits[index] = _circuits[index].copyWith(
                debugTag: debugTag,
                status: CircuitLifecycleStatus.ready,
              );
            }
            unawaited(loadCircuits(preserveSelection: true));
          } else {
            _circuits[index] = _circuits[index].copyWith(
              debugTag: debugTag,
              status: CircuitLifecycleStatus.ready,
            );
            if (_selectedCircuitId == circuitId) {
              unawaited(_selectCircuit(circuitId, preserveSelectedWire: true));
            } else {
              _notify();
            }
          }

        case 'circuit_failed':
          _failedCircuitIds.add(circuitId);
          final index = _circuits.indexWhere((c) => c.id == circuitId);
          if (index != -1) {
            _circuits[index] = _circuits[index].copyWith(
              debugTag: debugTag,
              status: CircuitLifecycleStatus.failed,
            );
          } else {
            _circuits.add(
              CircuitSummary(
                id: circuitId,
                debugTag: debugTag,
                wireCount: 0,
                initializedWireCount: 0,
                maxLevel: -1,
                isDisposed: false,
                status: CircuitLifecycleStatus.failed,
              ),
            );
          }
          _notify();

        case 'wire_resolved':
          if (event['key'] case final String key) {
            _markWireInitializedLocally(circuitId, key);
            _notify();
          }

        case 'circuit_disposed':
          final status = _failedCircuitIds.contains(circuitId)
              ? CircuitLifecycleStatus.failed
              : CircuitLifecycleStatus.disposed;
          _updateCircuitStatus(circuitId, status, isDisposed: true);
          _markGraphDisposedLocally(circuitId);
          _evictOldDisposedCircuits();
          _notify();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_eventSubscription?.cancel());
    _eventSubscription = null;
    super.dispose();
  }
}
