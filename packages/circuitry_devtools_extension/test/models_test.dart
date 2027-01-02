import 'package:circuitry_devtools_extension/src/models/circuit_graph_data.dart';
import 'package:circuitry_devtools_extension/src/models/circuit_status.dart';
import 'package:circuitry_devtools_extension/src/models/circuit_summary.dart';
import 'package:circuitry_devtools_extension/src/models/wire_node.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CircuitSummary Model', () {
    test('parses from JSON and supports value equality', () {
      final json = <String, Object?>{
        'id': 'circuit_0',
        'debugTag': 'AppScope.global',
        'wireCount': 6,
        'initializedWireCount': 2,
        'maxLevel': 2,
        'isDisposed': false,
        'status': 'ready',
      };

      final CircuitSummary summary = .fromJson(json);
      expect(summary.id, 'circuit_0');
      expect(summary.debugTag, 'AppScope.global');
      expect(summary.wireCount, 6);
      expect(summary.initializedWireCount, 2);
      expect(summary.uninitializedWireCount, 4);
      expect(summary.maxLevel, 2);
      expect(summary.isDisposed, isFalse);
      expect(summary.status, CircuitLifecycleStatus.ready);

      final copy = summary.copyWith(initializedWireCount: 3);
      expect(copy.initializedWireCount, 3);
      expect(copy.uninitializedWireCount, 3);
      expect(copy == summary, isFalse);
    });

    test('parses explicit status values including empty ready circuit', () {
      const cases = <(String, CircuitLifecycleStatus, int, int, bool)>[
        ('building', .building, 0, -1, false),
        ('ready', .ready, 0, -1, false),
        ('failed', .failed, 2, 1, false),
        ('disposed', .disposed, 2, 1, true),
      ];

      for (final (rawStatus, expectedStatus, wireCount, maxLevel, isDisposed)
          in cases) {
        final CircuitSummary summary = .fromJson({
          'id': 'circuit_$rawStatus',
          'wireCount': wireCount,
          'initializedWireCount': 0,
          'maxLevel': maxLevel,
          'isDisposed': isDisposed,
          'status': rawStatus,
        });
        expect(summary.status, expectedStatus);
        expect(summary.wireCount, wireCount);
        expect(summary.maxLevel, maxLevel);
        expect(summary.isDisposed, isDisposed);
      }
    });
  });

  group('WireNode Model', () {
    test('extracts typeName and tag from formatted key', () {
      const nodeUntagged = WireNode(
        key: 'UserService',
        dependencies: ['Database'],
        isAsync: false,
        topologicalLevel: 1,
        isInitialized: true,
      );
      expect(nodeUntagged.typeName, 'UserService');
      expect(nodeUntagged.tag, isNull);
      expect(nodeUntagged.isUnresolvedLazy, isFalse);

      const nodeTagged = WireNode(
        key: 'Database#primary',
        dependencies: [],
        isAsync: true,
        topologicalLevel: 0,
        isInitialized: false,
      );
      expect(nodeTagged.typeName, 'Database');
      expect(nodeTagged.tag, 'primary');
      expect(nodeTagged.isUnresolvedLazy, isFalse);

      const nodeLazy = WireNode(
        key: 'OrderNotifier',
        dependencies: [],
        isAsync: false,
        topologicalLevel: 0,
        isInitialized: false,
      );
      expect(nodeLazy.isUnresolvedLazy, isTrue);

      const nodeAction = WireNode(
        key: 'SendEmailAction',
        dependencies: ['UserFacade'],
        isAsync: false,
        isAction: true,
        topologicalLevel: 4,
        isInitialized: false,
      );
      expect(nodeAction.isAction, isTrue);
      expect(nodeAction.isUnresolvedLazy, isTrue);
    });

    test('parses from and converts to JSON', () {
      final json = <String, Object?>{
        'key': 'Database#secondary',
        'dependencies': ['Logger'],
        'isAsync': false,
        'isAction': true,
        'topologicalLevel': 1,
        'isInitialized': true,
        'isResolving': false,
        'hasFailed': false,
        'durationMs': 12,
      };

      final WireNode node = .fromJson(json);
      expect(node.key, 'Database#secondary');
      expect(node.dependencies, ['Logger']);
      expect(node.isAsync, isFalse);
      expect(node.isAction, isTrue);
      expect(node.topologicalLevel, 1);
      expect(node.isInitialized, isTrue);
      expect(node.durationMs, 12);

      final outJson = node.toJson();
      expect(outJson['key'], 'Database#secondary');
      expect(outJson['isAction'], isTrue);
      expect(outJson['durationMs'], 12);
    });
  });

  group('CircuitGraphData DAG Analysis', () {
    late CircuitGraphData graph;

    setUp(() {
      final wires = <WireNode>[
        const WireNode(
          key: 'A',
          dependencies: [],
          isAsync: false,
          topologicalLevel: 0,
          isInitialized: true,
          durationMs: 10,
        ),
        const WireNode(
          key: 'B',
          dependencies: ['A'],
          isAsync: true,
          topologicalLevel: 1,
          isInitialized: true,
          durationMs: 100,
        ),
        const WireNode(
          key: 'C',
          dependencies: ['A'],
          isAsync: false,
          topologicalLevel: 1,
          isInitialized: false,
          durationMs: 20,
        ),
        const WireNode(
          key: 'D',
          dependencies: ['B', 'C'],
          isAsync: false,
          topologicalLevel: 2,
          isInitialized: false,
          durationMs: 15,
        ),
      ];

      graph = CircuitGraphData(
        id: 'circuit_0',
        debugTag: 'AppScope.global',
        isDisposed: false,
        wireCount: 4,
        wires: wires,
        waves: {
          0: [wires[0]],
          1: [wires[1], wires[2]],
          2: [wires[3]],
        },
        maxWaveLevel: 2,
        topologicalOrder: ['A', 'B', 'C', 'D'],
      );
    });

    test('computes direct and transitive dependencies', () {
      expect(graph.dependenciesOf('A'), isEmpty);
      expect(graph.dependenciesOf('B'), {'A'});
      expect(graph.dependenciesOf('D', transitive: false), {'B', 'C'});
      expect(graph.dependenciesOf('D', transitive: true), {'A', 'B', 'C'});
    });

    test('computes direct and transitive dependents', () {
      expect(graph.dependentsOf('A', transitive: false), {'B', 'C'});
      expect(graph.dependentsOf('A', transitive: true), {'B', 'C', 'D'});
      expect(graph.dependentsOf('B', transitive: false), {'D'});
      expect(graph.dependentsOf('D'), isEmpty);
    });

    test('computes critical path via cumulative latency', () {
      final criticalPath = graph.computeCriticalPath();
      // Path A (10) -> B (100) -> D (15) is longer than A (10) -> C (20) -> D (15)
      expect(criticalPath, containsAll(['A', 'B', 'D']));
    });

    test('exports valid Mermaid flowchart with wave subgraphs', () {
      final mermaid = graph.toMermaid();
      expect(mermaid, startsWith('flowchart TD'));
      expect(mermaid, contains('subgraph wave_0 ["Wave 0"]'));
      expect(mermaid, contains('subgraph wave_1 ["Wave 1"]'));
      expect(mermaid, contains('subgraph wave_2 ["Wave 2"]'));
      expect(mermaid, contains('wire_A --> wire_B'));
      expect(mermaid, contains('wire_B --> wire_D'));
      expect(mermaid, contains('wire_C --> wire_D'));
      expect(mermaid, contains('classDef initialized'));
      expect(mermaid, isNot(contains('classDef actionInitialized')));
    });

    test(
      'toMermaid styles action nodes with stadium shape and teal classes',
      () {
        const actionWire = WireNode(
          key: 'SendEmailAction',
          dependencies: ['A'],
          isAsync: false,
          isAction: true,
          topologicalLevel: 1,
          isInitialized: false,
        );
        const initActionWire = WireNode(
          key: 'LogAction',
          dependencies: [],
          isAsync: false,
          isAction: true,
          topologicalLevel: 0,
          isInitialized: true,
        );
        final actionGraph = CircuitGraphData(
          id: 'circuit_actions',
          isDisposed: false,
          wireCount: 3,
          wires: [graph.wires.first, initActionWire, actionWire],
          waves: {
            0: [graph.wires.first, initActionWire],
            1: [actionWire],
          },
          maxWaveLevel: 1,
          topologicalOrder: ['A', 'LogAction', 'SendEmailAction'],
        );

        final mermaid = actionGraph.toMermaid();
        expect(mermaid, contains('wire_A["A"]'));
        expect(mermaid, contains('wire_LogAction(["LogAction"])'));
        expect(mermaid, contains('wire_SendEmailAction(["SendEmailAction"])'));
        expect(mermaid, contains('classDef actionInitialized '));
        expect(mermaid, contains('classDef actionUninitialized '));
        expect(mermaid, contains('class wire_LogAction actionInitialized;'));
        expect(
          mermaid,
          contains('class wire_SendEmailAction actionUninitialized;'),
        );
      },
    );

    test('exports valid SVG markup with nodes and spline paths', () {
      final svg = graph.toSvg();
      expect(svg, startsWith('<svg xmlns="http://www.w3.org/2000/svg"'));
      expect(svg, contains('viewBox='));
      expect(svg, contains('<path d='));
      expect(svg, contains('<rect'));
      expect(svg, contains('A'));
      expect(svg, contains('B'));
      expect(svg, endsWith('</svg>\n'));
    });

    test('serializes to JSON and roundtrips via fromJson', () {
      final json = graph.toJson();
      expect(json['id'], 'circuit_0');
      expect(json['wireCount'], 4);
      expect(json['maxWaveLevel'], 2);

      final reconstructed = CircuitGraphData.fromJson(json);
      expect(reconstructed.id, graph.id);
      expect(reconstructed.debugTag, graph.debugTag);
      expect(reconstructed.wireCount, graph.wireCount);
      expect(reconstructed.wires.length, graph.wires.length);
      expect(reconstructed.waves.length, graph.waves.length);
      expect(reconstructed.topologicalOrder, graph.topologicalOrder);
    });

    test(
      'handles empty graph with maxWaveLevel -1 in exports and JSON roundtrip',
      () {
        final emptyGraph = CircuitGraphData(
          id: 'circuit_empty',
          isDisposed: false,
          wireCount: 0,
          wires: const [],
          waves: const {},
          maxWaveLevel: -1,
          topologicalOrder: const [],
        );

        expect(emptyGraph.maxWaveLevel, -1);
        expect(emptyGraph.computeCriticalPath(), isEmpty);
        expect(emptyGraph.toMermaid(), 'flowchart TD');

        final svg = emptyGraph.toSvg();
        expect(svg, startsWith('<svg xmlns="http://www.w3.org/2000/svg"'));
        expect(svg, contains('viewBox="0 0 80.0 120.0"'));
        expect(svg, contains('width="80.0" height="120.0"'));
        expect(svg, isNot(contains('<rect')));
        expect(svg, isNot(contains('<path')));
        expect(svg, endsWith('</svg>\n'));

        final CircuitGraphData roundtripped = .fromJson(emptyGraph.toJson());
        expect(roundtripped.wireCount, 0);
        expect(roundtripped.wires, isEmpty);
        expect(roundtripped.waves, isEmpty);
        expect(roundtripped.maxWaveLevel, -1);
        expect(roundtripped.topologicalOrder, isEmpty);
      },
    );
  });
}
