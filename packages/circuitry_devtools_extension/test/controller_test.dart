import 'dart:async';

import 'package:circuitry_devtools_extension/src/controllers/circuitry_devtools_controller.dart';
import 'package:circuitry_devtools_extension/src/models/circuit_graph_data.dart';
import 'package:circuitry_devtools_extension/src/models/circuit_status.dart';
import 'package:circuitry_devtools_extension/src/models/circuit_summary.dart';
import 'package:circuitry_devtools_extension/src/models/wire_node.dart';
import 'package:circuitry_devtools_extension/src/services/circuitry_service_client.dart';
import 'package:circuitry_devtools_extension/src/services/mock_circuitry_service_client.dart';
import 'package:flutter_test/flutter_test.dart';

final class _FakeControllableClient implements CircuitryServiceClient {
  final StreamController<Map<String, Object?>> events = .broadcast();

  Future<List<CircuitSummary>> Function()? onGetCircuits;
  Future<CircuitGraphData> Function(String id)? onGetGraph;
  Future<bool> Function(String circuitId, String wireKey)? onForceResolve;
  final List<String> getGraphCalls = [];

  @override
  Stream<Map<String, Object?>> get onCircuitryEvent => events.stream;

  @override
  Future<List<CircuitSummary>> getCircuits() =>
      onGetCircuits?.call() ?? Future.value(const []);

  @override
  Future<CircuitGraphData> getCircuitGraph(String circuitId) {
    getGraphCalls.add(circuitId);
    final handler = onGetGraph;
    if (handler != null) return handler(circuitId);
    return Future.error(StateError('Unexpected graph request for $circuitId'));
  }

  @override
  Future<bool> forceResolveWire(String circuitId, String wireKey) =>
      onForceResolve?.call(circuitId, wireKey) ?? Future.value(false);

  @override
  void dispose() {
    unawaited(events.close());
  }
}

CircuitSummary _summary(
  String id, {
  int wireCount = 1,
  int initializedWireCount = 0,
  CircuitLifecycleStatus status = .ready,
  bool isDisposed = false,
}) => CircuitSummary(
  id: id,
  wireCount: wireCount,
  initializedWireCount: initializedWireCount,
  maxLevel: wireCount > 0 ? 0 : -1,
  isDisposed: isDisposed,
  status: status,
);

CircuitGraphData _graph(
  String id,
  List<WireNode> wires, {
  bool isDisposed = false,
}) => CircuitGraphData(
  id: id,
  isDisposed: isDisposed,
  wireCount: wires.length,
  wires: wires,
  waves: {0: wires},
  maxWaveLevel: wires.isEmpty ? -1 : 0,
  topologicalOrder: [for (final w in wires) w.key],
);

void main() {
  group('CircuitryDevToolsController State Operations', () {
    late MockCircuitryServiceClient client;
    late CircuitryDevToolsController controller;

    setUp(() {
      client = MockCircuitryServiceClient();
      controller = CircuitryDevToolsController(client);
    });

    tearDown(() {
      controller.dispose();
      client.dispose();
    });

    test('initializes and auto-selects first circuit', () async {
      await controller.init();

      expect(controller.circuits.length, 2);
      expect(() => controller.circuits.clear(), throwsUnsupportedError);
      expect(controller.selectedCircuitId, 'circuit_0');
      expect(controller.graphData, isNotNull);
      expect(controller.graphData!.id, 'circuit_0');
      expect(controller.graphData!.wires.length, 7);
      expect(controller.selectedWire, isNull);
    });

    test('selects another circuit and updates DAG graph data', () async {
      await controller.init();

      await controller.selectCircuit('circuit_1');
      expect(controller.selectedCircuitId, 'circuit_1');
      expect(controller.selectedCircuit?.debugTag, 'FeatureScope.orders');
      expect(controller.graphData?.wires.length, 3);
    });

    test('manages wire selection and dependency illumination sets', () async {
      await controller.init();

      controller.selectWireByKey('UserFacade');
      expect(controller.selectedWire, isNotNull);
      expect(controller.selectedWire!.key, 'UserFacade');

      final deps = controller.highlightedDependencies;
      expect(
        deps,
        containsAll([
          'AuthRepository',
          'AnalyticsService',
          'DatabaseConnection',
          'AppConfig',
          'LoggerService',
        ]),
      );

      expect(controller.highlightedDependents, equals({'SendEmailAction'}));

      controller.selectWire(controller.selectedWire);
      expect(controller.selectedWire, isNull);
      expect(controller.highlightedDependencies, isEmpty);
      expect(controller.highlightedDependents, isEmpty);

      controller.selectWireByKey('SendEmailAction');
      expect(controller.selectedWire?.isAction, isTrue);
      expect(controller.highlightedDependents, isEmpty);
      expect(controller.highlightedDependencies, contains('UserFacade'));
    });

    test('manages search query, filters, critical path, and cached visibleWireKeys', () async {
      await controller.init();

      expect(controller.computedCriticalPath, isNotEmpty);
      expect(controller.criticalPath, isEmpty);
      expect(controller.criticalPathEdges, isEmpty);

      final allKeys = controller.visibleWireKeys;
      expect(allKeys.length, 7);
      expect(identical(allKeys, controller.visibleWireKeys), isTrue);

      controller.setSearchQuery('analytics');
      expect(controller.searchQuery, 'analytics');
      expect(controller.visibleWireKeys, equals({'AnalyticsService'}));

      controller.setSearchQuery('');
      expect(controller.showUnresolvedOnly, isFalse);
      controller.toggleUnresolvedOnly();
      expect(controller.showUnresolvedOnly, isTrue);
      expect(
        controller.visibleWireKeys,
        equals({'AnalyticsService', 'UserFacade', 'SendEmailAction'}),
      );

      controller.toggleUnresolvedOnly();
      controller.toggleAsyncOnly();
      expect(controller.showAsyncOnly, isTrue);
      expect(
        controller.visibleWireKeys,
        equals({'DatabaseConnection', 'AuthRepository'}),
      );

      controller.toggleAsyncOnly();
      controller.toggleActionsOnly();
      expect(controller.showActionsOnly, isTrue);
      expect(controller.visibleWireKeys, equals({'SendEmailAction'}));

      controller.toggleCriticalPath();
      expect(controller.highlightCriticalPath, isTrue);
      expect(controller.criticalPath, equals(controller.computedCriticalPath));
      expect(controller.criticalPathEdges, isNotEmpty);

      expect(controller.isWaterfallView, isFalse);
      controller.setWaterfallView(true);
      expect(controller.isWaterfallView, isTrue);
    });

    test('forceResolveWire updates node status and circuit initialized counter in-place', () async {
      await controller.init();

      final initialNode = controller.graphData!.findNode('AnalyticsService')!;
      expect(initialNode.isInitialized, isFalse);
      final initialResolvedCount =
          controller.selectedCircuit!.initializedWireCount;

      controller.selectWire(initialNode);

      final success = await controller.forceResolveWire('AnalyticsService');
      expect(success, isTrue);

      final updatedNode = controller.graphData!.findNode('AnalyticsService')!;
      expect(updatedNode.isInitialized, isTrue);
      expect(controller.selectedWire?.isInitialized, isTrue);
      expect(
        controller.selectedCircuit!.initializedWireCount,
        initialResolvedCount + 1,
      );
    });

    test('MockCircuitryServiceClient rejects async wires and avoids double-counting', () async {
      final asyncResult = await client.forceResolveWire(
        'circuit_0',
        'DatabaseConnection',
      );
      expect(asyncResult, isFalse);

      final first = await client.forceResolveWire(
        'circuit_0',
        'AnalyticsService',
      );
      expect(first, isTrue);
      final countAfterFirst = (await client.getCircuits())
          .firstWhere((c) => c.id == 'circuit_0')
          .initializedWireCount;

      final second = await client.forceResolveWire(
        'circuit_0',
        'AnalyticsService',
      );
      expect(second, isTrue);
      final countAfterSecond = (await client.getCircuits())
          .firstWhere((c) => c.id == 'circuit_0')
          .initializedWireCount;
      expect(countAfterSecond, countAfterFirst);
    });

    test('reacts to real-time extension stream events', () async {
      await controller.init();

      client.emitEvent({
        'type': 'circuit_building',
        'circuitId': 'circuit_new',
        'debugTag': 'FeatureScope.payment',
      });
      await pumpEventQueue();

      final newSummary = controller.circuits.firstWhere(
        (c) => c.id == 'circuit_new',
      );
      expect(newSummary.debugTag, 'FeatureScope.payment');
      expect(newSummary.status, CircuitLifecycleStatus.building);

      client.emitEvent({
        'type': 'circuit_failed',
        'circuitId': 'circuit_new',
        'error': 'Connection refused',
      });
      await pumpEventQueue();
      expect(
        controller.circuits.firstWhere((c) => c.id == 'circuit_new').status,
        CircuitLifecycleStatus.failed,
      );

      client.emitEvent({'type': 'circuit_disposed', 'circuitId': 'circuit_0'});
      await pumpEventQueue();
      expect(
        controller.circuits.firstWhere((c) => c.id == 'circuit_0').isDisposed,
        isTrue,
      );
      expect(
        controller.circuits.firstWhere((c) => c.id == 'circuit_0').status,
        CircuitLifecycleStatus.disposed,
      );
      expect(controller.graphData?.isDisposed, isTrue);
      expect(controller.errorMessage, isNull);
    });
  });

  group('CircuitryDevToolsController Concurrency & Edge Cases', () {
    late _FakeControllableClient client;
    late CircuitryDevToolsController controller;

    setUp(() {
      client = _FakeControllableClient();
      controller = CircuitryDevToolsController(client);
    });

    tearDown(() {
      controller.dispose();
      client.dispose();
    });

    test('ignores out-of-order selectCircuit responses', () async {
      final slowA = Completer<CircuitGraphData>();
      final fastB = Completer<CircuitGraphData>();
      client.onGetGraph = (id) => id == 'a' ? slowA.future : fastB.future;

      final futureA = controller.selectCircuit('a');
      final futureB = controller.selectCircuit('b');

      fastB.complete(_graph('b', const []));
      await futureB;
      expect(controller.selectedCircuitId, 'b');
      expect(controller.graphData?.id, 'b');
      expect(controller.isLoadingGraph, isFalse);

      slowA.complete(_graph('a', const []));
      await futureA;
      expect(controller.selectedCircuitId, 'b');
      expect(controller.graphData?.id, 'b');
      expect(controller.isLoadingGraph, isFalse);
    });

    test('ignores out-of-order loadCircuits responses', () async {
      final slowList = Completer<List<CircuitSummary>>();
      final fastList = Completer<List<CircuitSummary>>();
      var call = 0;
      client.onGetCircuits = () =>
          ++call == 1 ? slowList.future : fastList.future;
      client.onGetGraph = (id) async => _graph(id, const []);

      final f1 = controller.loadCircuits();
      final f2 = controller.loadCircuits();

      fastList.complete([_summary('newer')]);
      await f2;
      expect(controller.circuits.single.id, 'newer');
      expect(controller.isLoadingCircuits, isFalse);

      slowList.complete([_summary('older')]);
      await f1;
      expect(controller.circuits.single.id, 'newer');
      expect(controller.isLoadingCircuits, isFalse);
    });

    test(
      'does not notify or throw when async calls finish after dispose',
      () async {
        final pendingList = Completer<List<CircuitSummary>>();
        final pendingGraph = Completer<CircuitGraphData>();
        client.onGetCircuits = () => pendingList.future;
        client.onGetGraph = (_) => pendingGraph.future;

        final loadFuture = controller.loadCircuits();
        final selectFuture = controller.selectCircuit('c1');
        controller.dispose();

        pendingList.complete([_summary('c1')]);
        pendingGraph.complete(_graph('c1', const []));
        await Future.wait([loadFuture, selectFuture]);
        // Recreate harmless instance so tearDown dispose is idempotent
        controller = CircuitryDevToolsController(client);
      },
    );

    test('forceResolveWire is scoped per circuit, refreshes transitive deps, and reports false', () async {
      const dep = WireNode(
        key: 'Dep',
        dependencies: [],
        isAsync: false,
        topologicalLevel: 0,
        isInitialized: false,
      );
      const root = WireNode(
        key: 'Root',
        dependencies: ['Dep'],
        isAsync: false,
        topologicalLevel: 1,
        isInitialized: false,
      );
      var resolved = false;
      client.onGetCircuits = () async => [
        _summary('c1', wireCount: 2),
        _summary('c2'),
      ];
      client.onGetGraph = (id) async {
        if (id == 'c1') {
          return _graph('c1', [
            dep.copyWith(isInitialized: resolved),
            root.copyWith(isInitialized: resolved),
          ]);
        }
        return _graph('c2', [root]);
      };
      final resolveGate = Completer<bool>();
      client.onForceResolve = (circuitId, wireKey) {
        resolved = true;
        return resolveGate.future;
      };

      await controller.init();
      // Verify transitive dependency refresh happens automatically while c1 stays selected.
      resolved = false;
      client.onForceResolve = (_, _) async {
        resolved = true;
        return true;
      };
      expect(await controller.forceResolveWire('Root'), isTrue);
      expect(controller.graphData?.findNode('Dep')?.isInitialized, isTrue);
      expect(controller.graphData?.findNode('Root')?.isInitialized, isTrue);

      // Verify in-flight forceResolveWire indicator is scoped per circuit.
      resolved = false;
      await controller.selectCircuit('c1');
      client.onForceResolve = (_, _) {
        resolved = true;
        return resolveGate.future;
      };
      final resolveFuture = controller.forceResolveWire('Root');
      expect(controller.isWireForceResolving('Root'), isTrue);
      expect(controller.forceResolvingWires, equals({'Root'}));

      await controller.selectCircuit('c2');
      expect(controller.isWireForceResolving('Root'), isFalse);
      expect(controller.forceResolvingWires, isEmpty);

      resolveGate.complete(true);
      await resolveFuture;

      // Now force resolve failing wire in c2.
      client.onForceResolve = (_, _) async => false;
      final failed = await controller.forceResolveWire('Root');
      expect(failed, isFalse);
      expect(controller.errorMessage, 'Failed to force resolve "Root".');
      controller.clearError();
      expect(controller.errorMessage, isNull);
    });

    test('circuit_failed followed by rollback circuit_disposed stays failed without refetching', () async {
      client.onGetCircuits = () async => [_summary('c0')];
      client.onGetGraph = (id) async => _graph(id, const []);

      await controller.init();
      client.getGraphCalls.clear();

      client.events.add({
        'type': 'circuit_failed',
        'circuitId': 'c_unseen',
        'debugTag': 'bad_scope',
      });
      client.events.add({'type': 'circuit_disposed', 'circuitId': 'c_unseen'});
      await pumpEventQueue();

      final failedEntry = controller.circuits.firstWhere(
        (c) => c.id == 'c_unseen',
      );
      expect(failedEntry.status, CircuitLifecycleStatus.failed);
      expect(failedEntry.isDisposed, isTrue);
      expect(client.getGraphCalls, isEmpty);
      expect(controller.errorMessage, isNull);
    });

    test('evicts oldest disposed circuits beyond cap of 20', () async {
      client.onGetCircuits = () async => [
        for (var i = 0; i < 25; i++) _summary('c$i'),
      ];
      client.onGetGraph = (id) async => _graph(id, const []);

      await controller.init();
      for (var i = 0; i < 25; i++) {
        client.events.add({'type': 'circuit_disposed', 'circuitId': 'c$i'});
      }
      await pumpEventQueue();

      final disposed = controller.circuits.where((c) => c.isDisposed).toList();
      expect(disposed.length, lessThanOrEqualTo(20));
      // Currently selected c0 is preserved while older non-selected entries are evicted.
      expect(controller.circuits.any((c) => c.id == 'c0'), isTrue);
    });

    test('circuit_ready refreshes known selected circuit and preserves selectedWire', () async {
      const node = WireNode(
        key: 'Svc',
        dependencies: [],
        isAsync: false,
        topologicalLevel: 0,
        isInitialized: false,
      );
      var initialized = false;
      client.onGetCircuits = () async => [_summary('c0', wireCount: 1)];
      client.onGetGraph = (id) async =>
          _graph(id, [node.copyWith(isInitialized: initialized)]);

      await controller.init();
      controller.selectWireByKey('Svc');
      expect(controller.selectedWire?.isInitialized, isFalse);

      initialized = true;
      client.events.add({'type': 'circuit_ready', 'circuitId': 'c0'});
      await pumpEventQueue();

      expect(controller.selectedWire?.key, 'Svc');
      expect(controller.selectedWire?.isInitialized, isTrue);
    });

    test('circuit_ready refreshes placeholder non-selected circuit and preserves selectedWire', () async {
      const node = WireNode(
        key: 'Svc',
        dependencies: [],
        isAsync: false,
        topologicalLevel: 0,
        isInitialized: false,
      );
      var circuits = [_summary('c0', wireCount: 1)];
      client.onGetCircuits = () async => circuits;
      client.onGetGraph = (id) async => _graph(id, [node]);

      await controller.init();
      controller.selectWireByKey('Svc');
      expect(controller.selectedWire?.key, 'Svc');

      client.events.add({'type': 'circuit_building', 'circuitId': 'c1'});
      await pumpEventQueue();
      expect(controller.circuits.firstWhere((c) => c.id == 'c1').wireCount, 0);

      circuits = [_summary('c0', wireCount: 1), _summary('c1', wireCount: 3)];
      client.events.add({'type': 'circuit_ready', 'circuitId': 'c1'});
      await pumpEventQueue();

      expect(controller.circuits.firstWhere((c) => c.id == 'c1').wireCount, 3);
      expect(controller.selectedCircuitId, 'c0');
      expect(controller.selectedWire?.key, 'Svc');
    });
  });
}
