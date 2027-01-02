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

    test('fromState maps empty circuit to ready', () {
      expect(
        CircuitLifecycleStatus.fromState(
          isDisposed: false,
          wireCount: 0,
          initializedWireCount: 0,
        ),
        CircuitLifecycleStatus.ready,
      );
      expect(
        CircuitLifecycleStatus.fromState(
          isDisposed: false,
          wireCount: 0,
          initializedWireCount: 0,
          hasFailed: true,
        ),
        CircuitLifecycleStatus.failed,
      );
      expect(
        CircuitLifecycleStatus.fromState(
          isDisposed: true,
          wireCount: 0,
          initializedWireCount: 0,
          hasFailed: true,
        ),
        CircuitLifecycleStatus.disposed,
      );
    });

    test('clamps uninitializedWireCount at 0', () {
      const summary = CircuitSummary(
        id: 'circuit_over',
        wireCount: 2,
        initializedWireCount: 5,
        maxLevel: 1,
        isDisposed: false,
      );
      expect(summary.uninitializedWireCount, 0);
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
      expect(outJson.containsKey('errorMessage'), isFalse);

      // dependencies from fromJson are unmodifiable
      expect(() => node.dependencies.add('Other'), throwsUnsupportedError);
    });

    test('equality and hashCode include dependencies', () {
      const a = WireNode(
        key: 'Svc',
        dependencies: ['DepA'],
        isAsync: false,
        topologicalLevel: 1,
        isInitialized: true,
      );
      const b = WireNode(
        key: 'Svc',
        dependencies: ['DepA'],
        isAsync: false,
        topologicalLevel: 1,
        isInitialized: true,
      );
      const c = WireNode(
        key: 'Svc',
        dependencies: ['DepB'],
        isAsync: false,
        topologicalLevel: 1,
        isInitialized: true,
      );

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
    });

    test('copyWith supports clearing nullable fields and freezes new deps', () {
      const node = WireNode(
        key: 'Svc',
        dependencies: ['A'],
        isAsync: false,
        topologicalLevel: 1,
        isInitialized: false,
        durationMs: 25,
        errorMessage: 'boom',
      );

      final cleared = node.copyWith(
        dependencies: ['B'],
        clearDurationMs: true,
        clearErrorMessage: true,
      );
      expect(cleared.durationMs, isNull);
      expect(cleared.errorMessage, isNull);
      expect(cleared.toJson().containsKey('durationMs'), isFalse);
      expect(cleared.toJson().containsKey('errorMessage'), isFalse);
      expect(() => cleared.dependencies.add('C'), throwsUnsupportedError);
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
      expect(criticalPath, equals({'A', 'B', 'D'}));
      expect(
        graph.computeCriticalPathEdges(),
        equals({('A', 'B'), ('B', 'D')}),
      );
      expect(graph.hasMeasuredDurations, isTrue);
    });

    test('critical path weights leaf node own duration and excludes shortcut edges', () {
      final wires = <WireNode>[
        const WireNode(
          key: 'A',
          dependencies: [],
          isAsync: false,
          topologicalLevel: 0,
          isInitialized: true,
          durationMs: 5,
        ),
        const WireNode(
          key: 'B',
          dependencies: ['A'],
          isAsync: false,
          topologicalLevel: 1,
          isInitialized: true,
          durationMs: 5,
        ),
        const WireNode(
          key: 'C',
          dependencies: ['A', 'B'],
          isAsync: false,
          topologicalLevel: 2,
          isInitialized: true,
          durationMs: 1000,
        ),
        const WireNode(
          key: 'D',
          dependencies: ['A'],
          isAsync: false,
          topologicalLevel: 1,
          isInitialized: true,
          durationMs: 50,
        ),
        const WireNode(
          key: 'E',
          dependencies: ['D'],
          isAsync: false,
          topologicalLevel: 2,
          isInitialized: true,
          durationMs: 5,
        ),
      ];
      final leafWeighted = CircuitGraphData(
        id: 'leaf_weighted',
        isDisposed: false,
        wireCount: 5,
        wires: wires,
        waves: {
          0: [wires[0]],
          1: [wires[1], wires[3]],
          2: [wires[2], wires[4]],
        },
        maxWaveLevel: 2,
        topologicalOrder: ['A', 'B', 'D', 'C', 'E'],
      );

      // A(5)->B(5)->C(1000) = 1010 beats A(5)->D(50)->E(5) = 60 and shortcut A->C = 1005
      expect(leafWeighted.computeCriticalPath(), equals({'A', 'B', 'C'}));
      expect(
        leafWeighted.computeCriticalPathEdges(),
        equals({('A', 'B'), ('B', 'C')}),
      );
    });

    test('computeCriticalPath handles empty topologicalOrder safely', () {
      final fallbackGraph = CircuitGraphData(
        id: 'empty_topo',
        isDisposed: false,
        wireCount: graph.wireCount,
        wires: graph.wires,
        waves: graph.waves,
        maxWaveLevel: graph.maxWaveLevel,
        topologicalOrder: const [],
      );

      expect(fallbackGraph.computeCriticalPath(), equals({'A', 'B', 'D'}));
      expect(
        fallbackGraph.computeCriticalPathEdges(),
        equals({('A', 'B'), ('B', 'D')}),
      );
    });

    test('hasMeasuredDurations is false when no node records durationMs', () {
      const node = WireNode(
        key: 'OnlyHeuristic',
        dependencies: [],
        isAsync: true,
        topologicalLevel: 0,
        isInitialized: false,
      );
      final heuristicGraph = CircuitGraphData(
        id: 'heuristic',
        isDisposed: false,
        wireCount: 1,
        wires: [node],
        waves: {
          0: [node],
        },
        maxWaveLevel: 0,
        topologicalOrder: ['OnlyHeuristic'],
      );
      expect(heuristicGraph.hasMeasuredDurations, isFalse);
    });

    test('caches direct dependenciesOf set', () {
      expect(
        identical(graph.dependenciesOf('D'), graph.dependenciesOf('D')),
        isTrue,
      );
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

    test('toMermaid resolves ID collisions, escapes labels, and deduplicates edges', () {
      const a = WireNode(
        key: 'A-B',
        dependencies: [],
        isAsync: false,
        topologicalLevel: 0,
        isInitialized: true,
      );
      const b = WireNode(
        key: 'A#B',
        dependencies: ['A-B', 'A-B'],
        isAsync: false,
        topologicalLevel: 1,
        isInitialized: false,
      );
      const c = WireNode(
        key: 'Map"[\n]',
        dependencies: ['A#B'],
        isAsync: false,
        topologicalLevel: 2,
        isInitialized: false,
      );
      final tricky = CircuitGraphData(
        id: 'tricky',
        isDisposed: false,
        wireCount: 3,
        wires: [a, b, c],
        waves: {
          0: [a],
          1: [b],
          2: [c],
        },
        maxWaveLevel: 2,
        topologicalOrder: ['A-B', 'A#B', 'Map"[\n]'],
      );

      final mermaid = tricky.toMermaid();
      expect(mermaid, contains('wire_A_B["A-B"]'));
      expect(mermaid, contains('wire_A_B_2["A#B"]'));
      expect(mermaid, contains('Map#quot;&#91; &#93;'));
      expect('wire_A_B --> wire_A_B_2'.allMatches(mermaid).length, 1);
    });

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

    test('toSvg XML-escapes generic types and styles distinct node states', () {
      const generic = WireNode(
        key: 'Map<String, int>#a&b',
        dependencies: [],
        isAsync: false,
        topologicalLevel: 0,
        isInitialized: true,
      );
      const failed = WireNode(
        key: 'BrokenSvc',
        dependencies: [],
        isAsync: true,
        topologicalLevel: 0,
        isInitialized: false,
        hasFailed: true,
      );
      const resolving = WireNode(
        key: 'LoadingSvc',
        dependencies: [],
        isAsync: true,
        topologicalLevel: 0,
        isInitialized: false,
        isResolving: true,
      );
      const action = WireNode(
        key: 'SubmitAction',
        dependencies: [],
        isAsync: false,
        isAction: true,
        topologicalLevel: 0,
        isInitialized: false,
      );
      const idle = WireNode(
        key: 'IdleLazy',
        dependencies: [],
        isAsync: false,
        topologicalLevel: 0,
        isInitialized: false,
      );
      final styled = CircuitGraphData(
        id: 'styled',
        isDisposed: false,
        wireCount: 5,
        wires: [generic, failed, resolving, action, idle],
        waves: {
          0: [generic, failed, resolving, action, idle],
        },
        maxWaveLevel: 0,
        topologicalOrder: [
          'Map<String, int>#a&b',
          'BrokenSvc',
          'LoadingSvc',
          'SubmitAction',
          'IdleLazy',
        ],
      );

      final svg = styled.toSvg();
      expect(svg, contains('Map&lt;String, int&gt;'));
      expect(svg, contains('#a&amp;b'));
      expect(svg, contains('stroke="#dc3545"'));
      expect(svg, contains('stroke="#ffc107"'));
      expect(svg, contains('stroke="#0d9488"'));
      expect(svg, contains('stroke="#28a745"'));
      expect(svg, contains('stroke="#6366f1"'));
    });

    test('fromJson throws FormatException on malformed wire entries', () {
      expect(
        () => CircuitGraphData.fromJson({
          'id': 'bad',
          'isDisposed': false,
          'wireCount': 1,
          'maxWaveLevel': 0,
          'topologicalOrder': const <String>[],
          'wires': [
            {123: 'non-string-key'},
          ],
          'waves': <String, Object?>{},
        }),
        throwsFormatException,
      );
      expect(
        () => CircuitGraphData.fromJson({
          'id': 'bad',
          'isDisposed': false,
          'wireCount': 1,
          'maxWaveLevel': 0,
          'topologicalOrder': const <String>[],
          'wires': ['not-a-map'],
          'waves': <String, Object?>{},
        }),
        throwsFormatException,
      );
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
