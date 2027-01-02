import 'package:circuitry/circuitry.dart';
import 'package:circuitry/src/graph.dart';
import 'package:test/test.dart';

enum _ChainTag {
  n0,
  n1,
  n2,
  n3,
  n4,
  n5,
  n6,
  n7,
  n8,
  n9,
  n10,
  n11,
  n12,
  n13,
  n14,
  n15,
  n16,
  n17,
  n18,
  n19,
}

final class ConfigService;
final class DatabaseService;
final class UserService;
final class OrderService;

void main() {
  group('CircuitGraph Isolated Validation and Compilation', () {
    test('uncompiled graph throws StateError on compiled property access', () {
      final graph = CircuitGraph([Wire(ConfigService.new)]);

      expect(graph.isCompiled, isFalse);
      expect(() => graph.wireMap, throwsStateError);
      expect(() => graph.levels, throwsStateError);
      expect(() => graph.maxLevel, throwsStateError);
      expect(() => graph.wiresAtLevel(0), throwsStateError);
      expect(() => graph.asyncWiresAtLevel(0), throwsStateError);
    });

    test('validateDuplicates throws DuplicateWireException in isolation', () {
      final graph = CircuitGraph([
        Wire(ConfigService.new),
        Wire(ConfigService.new),
      ]);

      expect(
        () => graph.validateDuplicates(),
        throwsA(
          isA<DuplicateWireException>().having(
            (e) => e.key,
            'key',
            equals((ConfigService, null)),
          ),
        ),
      );
    });

    test('validateDependencies throws MissingWireException in isolation', () {
      final graph = CircuitGraph([
        Wire.takes<ConfigService>().to((_) => DatabaseService()),
      ]);

      expect(
        () => graph.validateDependencies(),
        throwsA(
          isA<MissingWireException>().having(
            (e) => e.missingKey,
            'missingKey',
            equals((ConfigService, null)),
          ),
        ),
      );
    });

    test('detectCycles throws CircularDependencyException in isolation', () {
      final graph = CircuitGraph([
        Wire.takes<UserService>().to((_) => DatabaseService()),
        Wire.takes<DatabaseService>().to((_) => UserService()),
      ]);

      expect(
        () => graph.detectCycles(),
        throwsA(
          isA<CircularDependencyException>().having(
            (e) => e.cycle,
            'cycle',
            equals([
              (DatabaseService, null),
              (UserService, null),
              (DatabaseService, null),
            ]),
          ),
        ),
      );
    });

    test('computeTopologicalLevels computes levels in isolation', () {
      final graph = CircuitGraph([
        Wire(ConfigService.new),
        Wire.takes<ConfigService>().to((_) => DatabaseService()),
        Wire.takes<DatabaseService>().to((_) => UserService()),
      ]);

      final (levels, maxLevel) = graph.computeTopologicalLevels();

      expect(levels[(ConfigService, null)], equals(0));
      expect(levels[(DatabaseService, null)], equals(1));
      expect(levels[(UserService, null)], equals(2));
      expect(maxLevel, equals(2));
    });

    test('compile runs all validations, computes levels and wave buckets', () {
      final configWire = Wire(ConfigService.new);
      final dbWire = AsyncWire.takes<ConfigService>().to(
        (_) async => DatabaseService(),
      );
      final userWire = Wire.takes<DatabaseService>().to((_) => UserService());

      final graph = CircuitGraph([configWire, dbWire, userWire]);
      expect(graph.compile(), same(graph));

      expect(graph.isCompiled, isTrue);
      expect(graph.wireMap.length, equals(3));
      expect(graph.maxLevel, equals(2));

      expect(graph.wiresAtLevel(0), equals([configWire]));
      expect(graph.wiresAtLevel(1), equals([dbWire]));
      expect(graph.wiresAtLevel(2), equals([userWire]));

      expect(graph.asyncWiresAtLevel(0), isEmpty);
      expect(graph.asyncWiresAtLevel(1), equals([dbWire]));
      expect(graph.asyncWiresAtLevel(2), isEmpty);
    });

    test('compile buckets a deep chain into one wire per wave', () {
      final wires = <CircuitWire>[Wire.tag(() => 0, tag: _ChainTag.n0)];
      for (var i = 1; i < _ChainTag.values.length; i++) {
        wires.add(
          Wire.takesTagged<int, _ChainTag>(_ChainTag.values[i - 1])
              .to((dep) => dep + 1, tag: _ChainTag.values[i]),
        );
      }

      final graph = CircuitGraph(wires).compile();

      expect(graph.maxLevel, equals(_ChainTag.values.length - 1));
      for (var level = 0; level <= graph.maxLevel; level++) {
        final levelWires = graph.wiresAtLevel(level);
        expect(levelWires, hasLength(1));
        expect(levelWires.single.key, equals((int, _ChainTag.values[level])));
        expect(graph.asyncWiresAtLevel(level), isEmpty);
      }
      expect(
        graph.topologicalOrder,
        equals([for (final tag in _ChainTag.values) (int, tag)]),
      );
    });

    test('compile handles empty graph edge case', () {
      final graph = CircuitGraph([]);
      graph.compile();

      expect(graph.isCompiled, isTrue);
      expect(graph.wireMap, isEmpty);
      expect(graph.levels, isEmpty);
      expect(graph.maxLevel, equals(-1));
      expect(() => graph.wiresAtLevel(0), throwsRangeError);
      expect(() => graph.asyncWiresAtLevel(0), throwsRangeError);
      expect(graph.reverseDependencies, isEmpty);
      expect(graph.topologicalOrder, isEmpty);
    });

    test('mutating caller wire list after construction or compile does not affect graph', () {
      final wires = <CircuitWire>[Wire(ConfigService.new)];
      final graph = CircuitGraph(wires);

      wires.add(Wire(ConfigService.new));
      expect(graph.wires, hasLength(1));
      expect(() => graph.validateDuplicates(), returnsNormally);

      graph.compile();
      wires.add(Wire(DatabaseService.new));

      expect(graph.wires, hasLength(1));
      expect(graph.wireMap, hasLength(1));
      expect(graph.wireMap.containsKey((ConfigService, null)), isTrue);
      expect(graph.wireMap.containsKey((DatabaseService, null)), isFalse);
      expect(
        () => graph.wires.add(Wire(OrderService.new)),
        throwsUnsupportedError,
      );
    });

    test('calling compile a second time throws StateError', () {
      final graph = CircuitGraph([Wire(ConfigService.new)])..compile();

      expect(() => graph.compile(), throwsStateError);
    });

    test('wiresAtLevel and asyncWiresAtLevel return unmodifiable lists and validate bounds', () {
      final configWire = Wire(ConfigService.new);
      final dbWire = AsyncWire.takes<ConfigService>().to(
        (_) async => DatabaseService(),
      );
      final graph = CircuitGraph([configWire, dbWire]).compile();

      expect(graph.maxLevel, equals(1));
      expect(
        () => graph.wiresAtLevel(0).add(Wire(OrderService.new)),
        throwsUnsupportedError,
      );
      expect(
        () => graph
            .asyncWiresAtLevel(1)
            .add(AsyncWire(() async => OrderService())),
        throwsUnsupportedError,
      );
      expect(() => graph.wiresAtLevel(-1), throwsRangeError);
      expect(() => graph.wiresAtLevel(graph.maxLevel + 1), throwsRangeError);
      expect(() => graph.asyncWiresAtLevel(-1), throwsRangeError);
      expect(
        () => graph.asyncWiresAtLevel(graph.maxLevel + 1),
        throwsRangeError,
      );
    });

    test('standalone computeTopologicalLevels throws CircularDependencyException on cycle', () {
      final graph = CircuitGraph([
        Wire.takes<UserService>().to((_) => DatabaseService()),
        Wire.takes<DatabaseService>().to((_) => UserService()),
      ]);

      expect(
        () => graph.computeTopologicalLevels(),
        throwsA(
          isA<CircularDependencyException>().having(
            (e) => e.cycle,
            'cycle',
            equals([
              (DatabaseService, null),
              (UserService, null),
              (DatabaseService, null),
            ]),
          ),
        ),
      );
    });

    test('detectCycles handles disconnected components and diamond graphs without false positives', () {
      final acyclicGraph = CircuitGraph([
        // Component 1: diamond (Config -> Database, User -> Order)
        Wire(ConfigService.new),
        Wire.takes<ConfigService>().to((_) => DatabaseService()),
        Wire.takes<ConfigService>().to((_) => UserService()),
        Wire.takes<DatabaseService>().takes<UserService>().to(
          (_) => OrderService(),
        ),
        // Component 2: independent tagged pair
        Wire.tag(ConfigService.new, tag: _ChainTag.n0),
        Wire.takesTagged<ConfigService, _ChainTag>(_ChainTag.n0)
            .to((_) => DatabaseService(), tag: _ChainTag.n0),
      ]);

      expect(() => acyclicGraph.detectCycles(), returnsNormally);

      final cyclicDisconnectedGraph = CircuitGraph([
        Wire(ConfigService.new),
        Wire.takes<UserService>().to((_) => DatabaseService()),
        Wire.takes<DatabaseService>().to((_) => UserService()),
      ]);

      expect(
        () => cyclicDisconnectedGraph.detectCycles(),
        throwsA(
          isA<CircularDependencyException>().having(
            (e) => e.cycle,
            'cycle',
            equals([
              (DatabaseService, null),
              (UserService, null),
              (DatabaseService, null),
            ]),
          ),
        ),
      );
    });

    test('reverseDependencies and dependenciesOf return cached unmodifiable collections', () {
      final graph = CircuitGraph([
        Wire(ConfigService.new),
        Wire.takes<ConfigService>().to((_) => DatabaseService()),
        Wire.takes<DatabaseService>().to((_) => UserService()),
      ]).compile();

      final reverse1 = graph.reverseDependencies;
      final reverse2 = graph.reverseDependencies;
      expect(identical(reverse1, reverse2), isTrue);
      expect(() => reverse1[(OrderService, null)] = {}, throwsUnsupportedError);
      expect(
        () => reverse1[(ConfigService, null)]!.add((OrderService, null)),
        throwsUnsupportedError,
      );
      expect(
        () => reverse1[(UserService, null)]!.add((OrderService, null)),
        throwsUnsupportedError,
      );

      final deps1 = graph.dependenciesOf((DatabaseService, null));
      final deps2 = graph.dependenciesOf((DatabaseService, null));
      expect(identical(deps1, deps2), isTrue);
      expect(() => deps1.add((OrderService, null)), throwsUnsupportedError);
    });

    test('duplicate dependency in one wire produces single entry in dependenciesOf and reverseDependencies', () {
      final graph = CircuitGraph([
        Wire(ConfigService.new),
        Wire.takes<ConfigService>().takes<ConfigService>().to(
          (_) => DatabaseService(),
        ),
      ]).compile();

      expect(
        graph.dependenciesOf((DatabaseService, null)),
        equals({(ConfigService, null)}),
      );
      expect(
        graph.reverseDependencies[(ConfigService, null)],
        equals({(DatabaseService, null)}),
      );
      expect(
        graph.dependentsOf((ConfigService, null)),
        equals({(DatabaseService, null)}),
      );
    });

    test(
      'CircuitGraphView exposes read-only compiled graph via circuit.graph',
      () async {
        final circuit = await Circuit.build([
          Wire(ConfigService.new),
          AsyncWire.takes<ConfigService>().to((_) async => DatabaseService()),
          Wire.takes<DatabaseService>().to((_) => UserService()),
        ]);
        addTearDown(circuit.dispose);

        final CircuitGraphView view = circuit.graph;

        expect(view.isCompiled, isTrue);
        expect(view.wireMap, hasLength(3));
        expect(view.levels[(UserService, null)], equals(2));
        expect(view.maxLevel, equals(2));
        expect(
          view.reverseDependencies[(ConfigService, null)],
          equals({(DatabaseService, null)}),
        );
        expect(
          view.topologicalOrder,
          equals([
            (ConfigService, null),
            (DatabaseService, null),
            (UserService, null),
          ]),
        );
        expect(
          view.dependentsOf((ConfigService, null), transitive: true),
          equals({(DatabaseService, null), (UserService, null)}),
        );
        expect(
          view.dependenciesOf((UserService, null), transitive: true),
          equals({(DatabaseService, null), (ConfigService, null)}),
        );
        expect(view.wiresAtLevel(0), hasLength(1));
        expect(view.asyncWiresAtLevel(1), hasLength(1));
      },
    );

    test('reverseDependencies precomputes direct dependents for all wires', () {
      final configWire = Wire(ConfigService.new);
      final dbWire = Wire.takes<ConfigService>().to((_) => DatabaseService());
      final userWire = Wire.takes<DatabaseService>().to((_) => UserService());
      final orderWire = Wire.takes<DatabaseService>().to((_) => OrderService());

      final graph = CircuitGraph([configWire, dbWire, userWire, orderWire])
          .compile();

      expect(
        graph.reverseDependencies[(ConfigService, null)],
        equals({(DatabaseService, null)}),
      );
      expect(
        graph.reverseDependencies[(DatabaseService, null)],
        equals({(UserService, null), (OrderService, null)}),
      );
      expect(graph.reverseDependencies[(UserService, null)], isEmpty);
      expect(graph.reverseDependencies[(OrderService, null)], isEmpty);
    });

    test('dependentsOf returns direct dependents when transitive is false', () {
      final configWire = Wire(ConfigService.new);
      final dbWire = Wire.takes<ConfigService>().to((_) => DatabaseService());
      final userWire = Wire.takes<DatabaseService>().to((_) => UserService());

      final graph = CircuitGraph([configWire, dbWire, userWire]).compile();

      expect(
        graph.dependentsOf((ConfigService, null)),
        equals({(DatabaseService, null)}),
      );
      expect(
        graph.dependentsOf((DatabaseService, null)),
        equals({(UserService, null)}),
      );
      expect(graph.dependentsOf((UserService, null)), isEmpty);
    });

    test(
      'dependentsOf returns all transitive dependents across diamond graph',
      () {
        // Config -> (Database, Cache) -> AppGateway
        final configWire = Wire(ConfigService.new);
        final dbWire = Wire.takes<ConfigService>().to((_) => DatabaseService());
        final userWire = Wire.takes<ConfigService>().to((_) => UserService());
        final orderWire = Wire.takes<DatabaseService>().takes<UserService>().to(
          (_) => OrderService(),
        );

        final graph = CircuitGraph([configWire, dbWire, userWire, orderWire])
            .compile();

        expect(
          graph.dependentsOf((ConfigService, null), transitive: true),
          equals({
            (DatabaseService, null),
            (UserService, null),
            (OrderService, null),
          }),
        );
        expect(
          graph.dependentsOf((DatabaseService, null), transitive: true),
          equals({(OrderService, null)}),
        );
        expect(
          graph.dependentsOf((OrderService, null), transitive: true),
          isEmpty,
        );
      },
    );

    test('dependenciesOf returns direct and transitive dependencies', () {
      final configWire = Wire(ConfigService.new);
      final dbWire = Wire.takes<ConfigService>().to((_) => DatabaseService());
      final userWire = Wire.takes<DatabaseService>().to((_) => UserService());

      final graph = CircuitGraph([configWire, dbWire, userWire]).compile();

      expect(graph.dependenciesOf((ConfigService, null)), isEmpty);
      expect(
        graph.dependenciesOf((DatabaseService, null)),
        equals({(ConfigService, null)}),
      );
      expect(
        graph.dependenciesOf((UserService, null)),
        equals({(DatabaseService, null)}),
      );
      expect(
        graph.dependenciesOf((UserService, null), transitive: true),
        equals({(DatabaseService, null), (ConfigService, null)}),
      );
    });

    test('topologicalOrder returns deterministic wave-sorted ordering', () {
      final configWire = Wire(ConfigService.new);
      final dbWire = Wire.takes<ConfigService>().to((_) => DatabaseService());
      final userWire = Wire.takes<DatabaseService>().to((_) => UserService());

      final graph = CircuitGraph([userWire, configWire, dbWire]).compile();

      expect(
        graph.topologicalOrder,
        equals([
          (ConfigService, null),
          (DatabaseService, null),
          (UserService, null),
        ]),
      );
    });

    test('dependentsOf and dependenciesOf throw WireNotFoundException for unknown keys', () {
      final graph = CircuitGraph([Wire(ConfigService.new)]).compile();

      expect(
        () => graph.dependentsOf((DatabaseService, null)),
        throwsA(isA<WireNotFoundException>()),
      );
      expect(
        () => graph.dependenciesOf((DatabaseService, null)),
        throwsA(isA<WireNotFoundException>()),
      );
    });

    test('dependentsOf, dependenciesOf, and topologicalOrder throw StateError when uncompiled', () {
      final graph = CircuitGraph([Wire(ConfigService.new)]);

      expect(() => graph.reverseDependencies, throwsStateError);
      expect(() => graph.topologicalOrder, throwsStateError);
      expect(() => graph.dependentsOf((ConfigService, null)), throwsStateError);
      expect(
        () => graph.dependenciesOf((ConfigService, null)),
        throwsStateError,
      );
    });
  });
}
