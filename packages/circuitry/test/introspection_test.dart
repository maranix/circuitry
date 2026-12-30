import 'package:circuitry/circuitry.dart';
import 'package:test/test.dart';

const devDbToken = WireToken<DatabaseService>('dev');

final class ConfigService;
final class DatabaseService;
final class UserService;
final class OrderService;

final class _SampleAction implements CircuitAction {}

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
        key: (DatabaseService, devDbToken),
        dependencies: [(ConfigService, null)],
        isAsync: true,
        isAction: false,
        topologicalLevel: 1,
        isInitialized: false,
      );

      final json = descriptor.toJson();
      expect(json['key'], equals('DatabaseService#dev'));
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

    test('handles empty circuit edge case', () async {
      final circuit = await Circuit.build([]);
      final introspection = circuit.inspect();

      expect(introspection.wires, isEmpty);
      expect(introspection.waves, isEmpty);
      expect(introspection.maxWaveLevel, equals(0));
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

    test('toJson handles empty circuit', () async {
      final circuit = await Circuit.build([]);
      final json = circuit.inspect().toJson();

      expect(json['wires'], isEmpty);
      expect(json['waves'], isEmpty);
      expect(json['maxWaveLevel'], equals(0));
      expect(json['topologicalOrder'], isEmpty);
    });

    test(
      'inspect() identifies TriggerWire actions with isAction: true',
      () async {
        final circuit = await Circuit.build([
          Wire(ConfigService.new),
          TriggerWire.takes<ConfigService>().to((_) => _SampleAction()),
        ]);

        final descriptors = circuit.inspect().wires;
        final actionDesc = descriptors.firstWhere(
          (w) => w.key == (_SampleAction, null),
        );
        final configDesc = descriptors.firstWhere(
          (w) => w.key == (ConfigService, null),
        );

        expect(actionDesc.isAction, isTrue);
        expect(actionDesc.isAsync, isFalse);
        expect(configDesc.isAction, isFalse);
      },
    );
  });
}
