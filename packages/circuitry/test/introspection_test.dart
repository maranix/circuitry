import 'package:circuitry/circuitry.dart';
import 'package:test/test.dart';

enum Environment { dev, prod }

final class ConfigService;
final class DatabaseService;
final class UserService;

final class _SampleAction implements CircuitAction {}

enum _CollideA {
  v;

  @override
  String toString() => 'Tag.x';
}

enum _CollideB {
  v;

  @override
  String toString() => 'Tag:x';
}

enum _SpecialLabelTag {
  tricky;

  @override
  String toString() => 'a"b[c]d\ne\r\nf';
}

final class _Node0;
final class _Node1;
final class _Node2;
final class _Node3;
final class _Node4;
final class _Node5;
final class _Node6;
final class _Node7;
final class _Node8;
final class _Node9;

enum _ChainTag {
  t0,
  t1,
  t2,
  t3,
  t4,
  t5,
  t6,
  t7,
  t8,
  t9,
  t10,
  t11,
  t12,
  t13,
  t14,
  t15,
  t16,
  t17,
  t18,
  t19,
  t20,
  t21,
  t22,
  t23,
  t24,
  t25,
  t26,
  t27,
  t28,
  t29,
  t30,
  t31,
  t32,
  t33,
  t34,
  t35,
  t36,
  t37,
  t38,
  t39,
  t40,
  t41,
  t42,
  t43,
  t44,
  t45,
  t46,
  t47,
  t48,
  t49,
  t50,
  t51,
  t52,
  t53,
  t54,
  t55,
  t56,
  t57,
  t58,
  t59,
  t60,
  t61,
  t62,
  t63,
  t64,
  t65,
  t66,
  t67,
  t68,
  t69,
  t70,
  t71,
  t72,
  t73,
  t74,
  t75,
  t76,
  t77,
  t78,
  t79,
  t80,
  t81,
  t82,
  t83,
  t84,
  t85,
  t86,
  t87,
  t88,
  t89,
  t90,
  t91,
  t92,
  t93,
  t94,
  t95,
  t96,
  t97,
  t98,
  t99,
}

List<CircuitWire> _buildDeepChain(int size) {
  const nodeTypes = 10;
  return [
    for (var i = 0; i < size; i++)
      if (i == 0)
        Wire.tag<_Node0, _ChainTag>(_Node0.new, tag: _ChainTag.values[0])
      else
        switch (i % nodeTypes) {
          0 => Wire.takesTagged<_Node9, _ChainTag>(
            _ChainTag.values[(i - 1) ~/ nodeTypes],
          ).to((_) => _Node0(), tag: _ChainTag.values[i ~/ nodeTypes]),
          1 => Wire.takesTagged<_Node0, _ChainTag>(
            _ChainTag.values[(i - 1) ~/ nodeTypes],
          ).to((_) => _Node1(), tag: _ChainTag.values[i ~/ nodeTypes]),
          2 => Wire.takesTagged<_Node1, _ChainTag>(
            _ChainTag.values[(i - 1) ~/ nodeTypes],
          ).to((_) => _Node2(), tag: _ChainTag.values[i ~/ nodeTypes]),
          3 => Wire.takesTagged<_Node2, _ChainTag>(
            _ChainTag.values[(i - 1) ~/ nodeTypes],
          ).to((_) => _Node3(), tag: _ChainTag.values[i ~/ nodeTypes]),
          4 => Wire.takesTagged<_Node3, _ChainTag>(
            _ChainTag.values[(i - 1) ~/ nodeTypes],
          ).to((_) => _Node4(), tag: _ChainTag.values[i ~/ nodeTypes]),
          5 => Wire.takesTagged<_Node4, _ChainTag>(
            _ChainTag.values[(i - 1) ~/ nodeTypes],
          ).to((_) => _Node5(), tag: _ChainTag.values[i ~/ nodeTypes]),
          6 => Wire.takesTagged<_Node5, _ChainTag>(
            _ChainTag.values[(i - 1) ~/ nodeTypes],
          ).to((_) => _Node6(), tag: _ChainTag.values[i ~/ nodeTypes]),
          7 => Wire.takesTagged<_Node6, _ChainTag>(
            _ChainTag.values[(i - 1) ~/ nodeTypes],
          ).to((_) => _Node7(), tag: _ChainTag.values[i ~/ nodeTypes]),
          8 => Wire.takesTagged<_Node7, _ChainTag>(
            _ChainTag.values[(i - 1) ~/ nodeTypes],
          ).to((_) => _Node8(), tag: _ChainTag.values[i ~/ nodeTypes]),
          _ => Wire.takesTagged<_Node8, _ChainTag>(
            _ChainTag.values[(i - 1) ~/ nodeTypes],
          ).to((_) => _Node9(), tag: _ChainTag.values[i ~/ nodeTypes]),
        },
  ];
}

void main() {
  group('WireDescriptor Specs', () {
    test('primary constructor initializes fields correctly', () {
      const descriptor = WireDescriptor(
        key: (ConfigService, null),
        dependencies: [],
        isAsync: false,
        topologicalLevel: 0,
        isInitialized: true,
      );

      expect(descriptor.key, equals((ConfigService, null)));
      expect(descriptor.dependencies, isEmpty);
      expect(descriptor.isAsync, isFalse);
      expect(descriptor.isAction, isFalse);
      expect(descriptor.topologicalLevel, equals(0));
      expect(descriptor.isInitialized, isTrue);
    });

    test('toJson serializes descriptor fields into map', () {
      const descriptor = WireDescriptor(
        key: (DatabaseService, Environment.dev),
        dependencies: [(ConfigService, null)],
        isAsync: true,
        isAction: false,
        topologicalLevel: 1,
        isInitialized: false,
      );

      final json = descriptor.toJson();
      expect(json['key'], equals('DatabaseService#Environment.dev'));
      expect(json['dependencies'], equals(['ConfigService']));
      expect(json['isAsync'], isTrue);
      expect(json['isAction'], isFalse);
      expect(json['topologicalLevel'], equals(1));
      expect(json['isInitialized'], isFalse);
    });

    test('copyWith creates modified clone', () {
      const original = WireDescriptor(
        key: (ConfigService, null),
        dependencies: [],
        isAsync: false,
        topologicalLevel: 0,
        isInitialized: false,
      );

      final modified = original.copyWith(isInitialized: true);
      expect(modified.isInitialized, isTrue);
      expect(modified.key, equals(original.key));
      expect(original.isInitialized, isFalse);
    });

    test('equality and hashCode adhere to value semantics', () {
      const desc1 = WireDescriptor(
        key: (ConfigService, null),
        dependencies: [],
        isAsync: false,
        topologicalLevel: 0,
        isInitialized: false,
      );
      const desc2 = WireDescriptor(
        key: (ConfigService, null),
        dependencies: [],
        isAsync: false,
        topologicalLevel: 0,
        isInitialized: false,
      );
      const desc3 = WireDescriptor(
        key: (ConfigService, null),
        dependencies: [],
        isAsync: false,
        topologicalLevel: 0,
        isInitialized: true,
      );

      expect(desc1, equals(desc2));
      expect(desc1.hashCode, equals(desc2.hashCode));
      expect(desc1, isNot(equals(desc3)));
      expect(desc1.toString(), contains('ConfigService'));
    });

    test(
      'equality, hashCode, and toString include dependencies and isAction',
      () {
        const sameA = WireDescriptor(
          key: (UserService, null),
          dependencies: [(ConfigService, null)],
          isAsync: false,
          isAction: true,
          topologicalLevel: 1,
          isInitialized: false,
        );
        const sameB = WireDescriptor(
          key: (UserService, null),
          dependencies: [(ConfigService, null)],
          isAsync: false,
          isAction: true,
          topologicalLevel: 1,
          isInitialized: false,
        );
        const differentDeps = WireDescriptor(
          key: (UserService, null),
          dependencies: [(DatabaseService, null)],
          isAsync: false,
          isAction: true,
          topologicalLevel: 1,
          isInitialized: false,
        );

        expect(sameA, equals(sameB));
        expect(sameA.hashCode, equals(sameB.hashCode));
        expect(sameA, isNot(equals(differentDeps)));
        expect(sameA.hashCode, isNot(equals(differentDeps.hashCode)));
        expect(sameA.toString(), contains('dependencies: [ConfigService]'));
        expect(sameA.toString(), contains('isAction: true'));
      },
    );
  });

  group('CircuitIntrospection On-Demand Queries', () {
    test(
      'inspect() exposes descriptors and tracks live isInitialized state',
      () async {
        final circuit = await Circuit.build([
          Wire(ConfigService.new),
          AsyncWire.takes<ConfigService>().to((_) async => DatabaseService()),
          Wire.takes<DatabaseService>().to((_) => UserService()),
        ]);

        final introspectionBefore = circuit.inspect();
        final configDescBefore = introspectionBefore.wires.firstWhere(
          (w) => w.key == (ConfigService, null),
        );
        final dbDescBefore = introspectionBefore.wires.firstWhere(
          (w) => w.key == (DatabaseService, null),
        );
        final userDescBefore = introspectionBefore.wires.firstWhere(
          (w) => w.key == (UserService, null),
        );

        // Config was lazily instantiated because DatabaseService depended on it during build
        expect(configDescBefore.isInitialized, isTrue);
        expect(configDescBefore.isAsync, isFalse);
        expect(configDescBefore.topologicalLevel, equals(0));

        // DatabaseService was resolved asynchronously during build
        expect(dbDescBefore.isInitialized, isTrue);
        expect(dbDescBefore.isAsync, isTrue);
        expect(dbDescBefore.topologicalLevel, equals(1));

        // UserService has not been requested yet
        expect(userDescBefore.isInitialized, isFalse);
        expect(userDescBefore.isAsync, isFalse);
        expect(userDescBefore.topologicalLevel, equals(2));

        // Now access UserService
        circuit.get<UserService>();

        final introspectionAfter = circuit.inspect();
        final userDescAfter = introspectionAfter.wires.firstWhere(
          (w) => w.key == (UserService, null),
        );
        expect(userDescAfter.isInitialized, isTrue);
      },
    );

    test('waves groups descriptors by topological level', () async {
      final circuit = await Circuit.build([
        Wire(ConfigService.new),
        Wire.takes<ConfigService>().to((_) => DatabaseService()),
        Wire.takes<DatabaseService>().to((_) => UserService()),
      ]);

      final introspection = circuit.inspect();
      final waves = introspection.waves;

      expect(waves.length, equals(3));
      expect(waves[0]!.map((w) => w.key), equals([(ConfigService, null)]));
      expect(waves[1]!.map((w) => w.key), equals([(DatabaseService, null)]));
      expect(waves[2]!.map((w) => w.key), equals([(UserService, null)]));
      expect(introspection.maxWaveLevel, equals(2));
    });

    test(
      'topologicalOrder, dependenciesOf, and dependentsOf delegate to graph',
      () async {
        final circuit = await Circuit.build([
          Wire(ConfigService.new),
          Wire.takes<ConfigService>().to((_) => DatabaseService()),
          Wire.takes<DatabaseService>().to((_) => UserService()),
        ]);

        final introspection = circuit.inspect();

        expect(
          introspection.topologicalOrder,
          equals([
            (ConfigService, null),
            (DatabaseService, null),
            (UserService, null),
          ]),
        );

        expect(
          introspection.dependenciesOf((UserService, null), transitive: true),
          equals({(DatabaseService, null), (ConfigService, null)}),
        );

        expect(
          introspection.dependentsOf((ConfigService, null), transitive: true),
          equals({(DatabaseService, null), (UserService, null)}),
        );
      },
    );

    test('inspect() returns an immutable snapshot unaffected by get() or dispose()', () async {
      final circuit = await Circuit.build([
        Wire(ConfigService.new),
        Wire.takes<ConfigService>().to((_) => DatabaseService()),
        Wire.takes<DatabaseService>().to((_) => UserService()),
      ]);

      circuit.get<ConfigService>();
      final snapshot = circuit.inspect();

      bool initializedIn(CircuitIntrospection info, Type type) =>
          info.wires.firstWhere((w) => w.key == (type, null)).isInitialized;

      expect(initializedIn(snapshot, ConfigService), isTrue);
      expect(initializedIn(snapshot, DatabaseService), isFalse);
      expect(initializedIn(snapshot, UserService), isFalse);

      // Resolving wires after inspect() must not mutate the snapshot.
      circuit.get<UserService>();
      expect(initializedIn(snapshot, ConfigService), isTrue);
      expect(initializedIn(snapshot, DatabaseService), isFalse);
      expect(initializedIn(snapshot, UserService), isFalse);
      expect(snapshot.waves[2]!.single.isInitialized, isFalse);

      final fresh = circuit.inspect();
      expect(initializedIn(fresh, DatabaseService), isTrue);
      expect(initializedIn(fresh, UserService), isTrue);

      // Disposing the circuit must not alter snapshot flags or break graph queries.
      await circuit.dispose();
      expect(initializedIn(snapshot, ConfigService), isTrue);
      expect(initializedIn(snapshot, DatabaseService), isFalse);
      expect(initializedIn(snapshot, UserService), isFalse);
      expect(
        snapshot.dependenciesOf((UserService, null), transitive: true),
        equals({(DatabaseService, null), (ConfigService, null)}),
      );
      expect(
        snapshot.dependentsOf((ConfigService, null), transitive: true),
        equals({(DatabaseService, null), (UserService, null)}),
      );
    });

    test('dependenciesOf and dependentsOf throw WireNotFoundException for unknown key', () async {
      final circuit = await Circuit.build([Wire(ConfigService.new)]);
      final introspection = circuit.inspect();

      expect(
        () => introspection.dependenciesOf((DatabaseService, null)),
        throwsA(isA<WireNotFoundException>()),
      );
      expect(
        () => introspection.dependenciesOf((
          DatabaseService,
          null,
        ), transitive: true),
        throwsA(isA<WireNotFoundException>()),
      );
      expect(
        () => introspection.dependentsOf((DatabaseService, null)),
        throwsA(isA<WireNotFoundException>()),
      );
      expect(
        () => introspection.dependentsOf((
          DatabaseService,
          null,
        ), transitive: true),
        throwsA(isA<WireNotFoundException>()),
      );
    });

    test('handles empty circuit edge case', () async {
      final circuit = await Circuit.build([]);
      final introspection = circuit.inspect();

      expect(introspection.wires, isEmpty);
      expect(introspection.waves, isEmpty);
      expect(introspection.maxWaveLevel, equals(-1));
      expect(introspection.topologicalOrder, isEmpty);
    });
  });

  group('CircuitIntrospection Exporters', () {
    test('toMermaid generates valid flowchart with wave subgraphs and status classes', () async {
      final circuit = await Circuit.build([
        Wire(ConfigService.new),
        AsyncWire.takes<ConfigService>().to((_) async => DatabaseService()),
        Wire.takes<DatabaseService>().to((_) => UserService()),
      ]);

      final mermaid = circuit.inspect().toMermaid();

      expect(mermaid, startsWith('flowchart TD'));
      expect(mermaid, contains('subgraph wave_0 ["Wave 0"]'));
      expect(mermaid, contains('subgraph wave_1 ["Wave 1"]'));
      expect(mermaid, contains('subgraph wave_2 ["Wave 2"]'));
      expect(mermaid, contains('wire_ConfigService --> wire_DatabaseService'));
      expect(mermaid, contains('wire_DatabaseService --> wire_UserService'));
      expect(mermaid, contains('classDef initialized fill:#d4edda'));
      expect(mermaid, contains('classDef uninitialized fill:#fff3cd'));
      expect(mermaid, contains('class wire_ConfigService initialized;'));
      expect(mermaid, contains('class wire_DatabaseService initialized;'));
      expect(mermaid, contains('class wire_UserService uninitialized;'));
    });

    test('toMermaid respects groupByWave and showStatus flags', () async {
      final circuit = await Circuit.build([
        Wire(ConfigService.new),
        Wire.takes<ConfigService>().to((_) => DatabaseService()),
      ]);

      final mermaidFlat = circuit.inspect().toMermaid(
        groupByWave: false,
        showStatus: false,
      );

      expect(mermaidFlat, isNot(contains('subgraph')));
      expect(mermaidFlat, isNot(contains('classDef')));
      expect(mermaidFlat, contains('wire_ConfigService["ConfigService"]'));
      expect(
        mermaidFlat,
        contains('wire_ConfigService --> wire_DatabaseService'),
      );
    });

    test('toMermaid returns flowchart TD on empty circuit', () async {
      final circuit = await Circuit.build([]);
      expect(circuit.inspect().toMermaid(), equals('flowchart TD'));
    });

    test('toJson serializes structured circuit schema', () async {
      final circuit = await Circuit.build([
        Wire(ConfigService.new),
        AsyncWire.takes<ConfigService>().to((_) async => DatabaseService()),
      ]);

      final json = circuit.inspect().toJson();

      expect(json['maxWaveLevel'], equals(1));
      expect(
        json['topologicalOrder'],
        equals(['ConfigService', 'DatabaseService']),
      );

      final wires = json['wires'] as List<dynamic>;
      expect(wires.length, equals(2));

      final waves = json['waves'] as Map<String, dynamic>;
      expect(waves.keys, containsAll(['0', '1']));
      expect((waves['0'] as List).length, equals(1));
      expect((waves['1'] as List).length, equals(1));
    });

    test(
      'toMermaid escapes quotes, brackets, and newlines in labels',
      () async {
        final circuit = await Circuit.build([
          Wire.tag(ConfigService.new, tag: _SpecialLabelTag.tricky),
        ]);

        final mermaid = circuit.inspect().toMermaid(
          groupByWave: false,
          showStatus: false,
        );

        expect(mermaid, contains('["ConfigService#a#quot;b&#91;c&#93;d e f"]'));
        expect(mermaid.split('\n').length, equals(2));
      },
    );

    test(
      'toMermaid disambiguates colliding sanitized node IDs deterministically',
      () async {
        // Verify both formatted keys collapse to the same sanitized base ID.
        final sanitizer = RegExp(r'[^a-zA-Z0-9_]');
        const key1 = (ConfigService, _CollideA.v);
        const key2 = (ConfigService, _CollideB.v);
        expect(
          key1.format().replaceAll(sanitizer, '_'),
          equals(key2.format().replaceAll(sanitizer, '_')),
        );

        final circuit = await Circuit.build([
          Wire.tag(ConfigService.new, tag: _CollideA.v),
          Wire.tag(ConfigService.new, tag: _CollideB.v),
          Wire.takesTagged<ConfigService, _CollideA>(_CollideA.v)
              .takesTagged<ConfigService, _CollideB>(_CollideB.v)
              .to((_) => UserService()),
        ]);

        final mermaid = circuit.inspect().toMermaid(
          groupByWave: false,
          showStatus: false,
        );

        expect(
          mermaid,
          contains('wire_ConfigService_Tag_x["ConfigService#Tag.x"]'),
        );
        expect(
          mermaid,
          contains('wire_ConfigService_Tag_x_2["ConfigService#Tag:x"]'),
        );
        expect(
          mermaid,
          contains('wire_ConfigService_Tag_x --> wire_UserService'),
        );
        expect(
          mermaid,
          contains('wire_ConfigService_Tag_x_2 --> wire_UserService'),
        );
      },
    );

    test(
      'toMermaid emits only one arrow for duplicate Wire.takes dependencies',
      () async {
        final circuit = await Circuit.build([
          Wire(ConfigService.new),
          Wire.takes<ConfigService>().takes<ConfigService>().to(
            (_) => DatabaseService(),
          ),
        ]);

        final mermaid = circuit.inspect().toMermaid(
          groupByWave: false,
          showStatus: false,
        );

        final arrowMatches = 'wire_ConfigService --> wire_DatabaseService'
            .allMatches(mermaid)
            .length;
        expect(arrowMatches, equals(1));
      },
    );

    test('toMermaid(groupByWave: true) handles a 1,000-node deep chain quickly', () async {
      final circuit = await Circuit.build(_buildDeepChain(1000));
      final introspection = circuit.inspect();
      expect(introspection.maxWaveLevel, equals(999));

      final stopwatch = Stopwatch()..start();
      final mermaid = introspection.toMermaid(groupByWave: true);
      stopwatch.stop();

      expect(mermaid, contains('subgraph wave_0 ["Wave 0"]'));
      expect(mermaid, contains('subgraph wave_999 ["Wave 999"]'));
      expect(
        stopwatch.elapsedMilliseconds,
        lessThan(1000),
        reason:
            'Expected 1,000-node toMermaid(groupByWave: true) under 1000 ms, took ${stopwatch.elapsedMilliseconds} ms',
      );
    });

    test('toJson handles empty circuit', () async {
      final circuit = await Circuit.build([]);
      final json = circuit.inspect().toJson();

      expect(json['wires'], isEmpty);
      expect(json['waves'], isEmpty);
      expect(json['maxWaveLevel'], equals(-1));
      expect(json['topologicalOrder'], isEmpty);
    });

    test(
      'inspect() identifies TriggerWire actions with isAction: true',
      () async {
        final circuit = await Circuit.build([
          Wire(ConfigService.new),
          TriggerWire.takes<ConfigService>().to((_) => _SampleAction()),
        ]);

        final introspection = circuit.inspect();
        final descriptors = introspection.wires;
        final actionDesc = descriptors.firstWhere(
          (w) => w.key == (_SampleAction, null),
        );
        final configDesc = descriptors.firstWhere(
          (w) => w.key == (ConfigService, null),
        );

        expect(actionDesc.isAction, isTrue);
        expect(actionDesc.isAsync, isFalse);
        expect(configDesc.isAction, isFalse);

        final jsonWires = introspection.toJson()['wires'] as List<dynamic>;
        final actionJson = jsonWires.cast<Map<String, dynamic>>().firstWhere(
          (w) => w['key'] == '_SampleAction',
        );
        expect(actionJson['isAction'], isTrue);
      },
    );

    test('toMermaid styles TriggerWire nodes with stadium shape and action classes', () async {
      final circuit = await Circuit.build([
        Wire(ConfigService.new),
        TriggerWire.takes<ConfigService>().to((_) => _SampleAction()),
      ]);

      final beforeMermaid = circuit.inspect().toMermaid();
      expect(beforeMermaid, contains('wire_ConfigService["ConfigService"]'));
      expect(beforeMermaid, contains('wire__SampleAction(["_SampleAction"])'));
      expect(beforeMermaid, contains('classDef actionInitialized '));
      expect(beforeMermaid, contains('classDef actionUninitialized '));
      expect(
        beforeMermaid,
        contains('class wire__SampleAction actionUninitialized;'),
      );
      expect(
        beforeMermaid,
        contains('class wire_ConfigService uninitialized;'),
      );

      circuit.get<_SampleAction>();
      final afterMermaid = circuit.inspect().toMermaid();
      expect(
        afterMermaid,
        contains('class wire__SampleAction actionInitialized;'),
      );
      expect(afterMermaid, contains('class wire_ConfigService initialized;'));
    });
  });
}
