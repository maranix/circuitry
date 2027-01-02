// ignore_for_file: non_constant_identifier_names

// Required by analyzer_testing to assert the exact compile-time error code
// emitted for unresolved identifiers in analyzer 14.6+.
// ignore: implementation_imports
import 'package:analyzer/src/diagnostic/diagnostic.dart' as diag;
import 'package:analyzer_testing/analysis_rule/analysis_rule.dart';
import 'package:circuitry_analyzer_plugin/circuitry_analyzer_plugin.dart';
import 'package:test_reflective_loader/test_reflective_loader.dart';

import '../test_helper.dart';

void main() {
  defineReflectiveSuite(() {
    defineReflectiveTests(DuplicateWireRuleTest);
  });
}

@reflectiveTest
class DuplicateWireRuleTest extends AnalysisRuleTest {
  @override
  void setUp() {
    rule = CircuitryDuplicateWireRule();
    addCircuitryPackageStubs(this);
    super.setUp();
  }

  Future<void> test_duplicate_untagged_wire() async {
    await assertDiagnostics(
      r'''
import 'package:circuitry/circuitry.dart';

class ServiceA {}

void main() async {
  await Circuit.build([
    Wire(() => ServiceA()),
    Wire(() => ServiceA()),
  ]);
}
''',
      [
        lint(139, 22, messageContainsAll: ["key 'ServiceA'"]),
      ],
    );
  }

  Future<void> test_no_duplicate_distinct_wires() async {
    await assertNoDiagnostics(r'''
import 'package:circuitry/circuitry.dart';

class ServiceA {}
class ServiceB {}

void main() async {
  await Circuit.build([
    Wire(() => ServiceA()),
    Wire(() => ServiceB()),
  ]);
}
''');
  }

  Future<void> test_duplicate_tagged_wire() async {
    await assertDiagnostics(
      r'''
import 'package:circuitry/circuitry.dart';

enum Environment { dev, prod }
class Config {}

void main() async {
  await Circuit.build([
    Wire.tag(() => Config(), tag: Environment.dev),
    Wire.tag(() => Config(), tag: Environment.dev),
  ]);
}
''',
      [
        lint(192, 46, messageContainsAll: ["(Config, Environment.dev)"]),
      ],
    );
  }

  Future<void> test_different_tags_no_duplicate() async {
    await assertNoDiagnostics(r'''
import 'package:circuitry/circuitry.dart';

enum Environment { dev, prod }
class Config {}

void main() async {
  await Circuit.build([
    Wire.tag(() => Config(), tag: Environment.dev),
    Wire.tag(() => Config(), tag: Environment.prod),
  ]);
}
''');
  }

  Future<void> test_circuit_provider_duplicate_wires() async {
    await assertDiagnostics(
      r'''
import 'package:circuitry_flutter/circuitry_flutter.dart';

enum Scope { app }
class ServiceA {}

void test() {
  CircuitProvider(
    tag: Scope.app,
    listener: (_, _) {},
    wires: [
      Wire(() => ServiceA()),
      Wire(() => ServiceA()),
    ],
    builder: (_, _) => Object(),
  );
}
''',
      [
        lint(225, 22, messageContainsAll: ["key 'ServiceA'"]),
      ],
    );
  }

  Future<void> test_duplicate_between_sync_and_async_wire() async {
    await assertDiagnostics(
      r'''
import 'package:circuitry/circuitry.dart';

class ServiceA {}

void main() async {
  await Circuit.build([
    Wire(() => ServiceA()),
    AsyncWire(() async => ServiceA()),
  ]);
}
''',
      [
        lint(139, 33, messageContainsAll: ["key 'ServiceA'"]),
      ],
    );
  }

  Future<void> test_duplicate_between_builder_and_direct_wire() async {
    await assertDiagnostics(
      r'''
import 'package:circuitry/circuitry.dart';

class ServiceA {}
class ServiceB {
  ServiceB(ServiceA a);
}

void main() async {
  await Circuit.build([
    Wire(() => ServiceA()),
    Wire(() => ServiceB(ServiceA())),
    Wire.takes<ServiceA>().to((a) => ServiceB(a)),
  ]);
}
''',
      [
        lint(220, 45, messageContainsAll: ["key 'ServiceB'"]),
      ],
    );
  }

  Future<void> test_duplicate_multiple_registrations() async {
    await assertDiagnostics(
      r'''
import 'package:circuitry/circuitry.dart';

class ServiceA {}

void main() async {
  await Circuit.build([
    Wire(() => ServiceA()),
    Wire(() => ServiceA()),
    Wire(() => ServiceA()),
  ]);
}
''',
      [
        lint(139, 22, messageContainsAll: ["key 'ServiceA'"]),
        lint(167, 22, messageContainsAll: ["key 'ServiceA'"]),
      ],
    );
  }

  Future<void> test_same_tag_different_types_no_duplicate() async {
    await assertNoDiagnostics(r'''
import 'package:circuitry/circuitry.dart';

enum Environment { dev, prod }
class ServiceA {}
class ServiceB {}

void main() async {
  await Circuit.build([
    Wire.tag(() => ServiceA(), tag: Environment.dev),
    Wire.tag(() => ServiceB(), tag: Environment.dev),
  ]);
}
''');
  }

  Future<void> test_unrelated_same_name_types_no_diagnostic() async {
    await assertNoDiagnostics(r'''
class Circuit {
  static Future<void> build(List<Object?> wires) async {}
}

class CircuitProvider {
  CircuitProvider({required List<Object?> wires});
}

class Wire<T> {
  Wire(T Function() create);
  static Wire<T> tag<T>(T Function() create, {required Object tag}) => Wire(create);
}

class _Helper {
  _Helper takes<T>() => this;
  Wire<T> to<T>(T Function(Object?) create) => Wire(() => create(null));
}

final myWireHelper = _Helper();
class ServiceA {}

void main() async {
  await Circuit.build([
    Wire(() => ServiceA()),
    Wire(() => ServiceA()),
    Wire.tag(() => ServiceA(), tag: 'a'),
    Wire.tag(() => ServiceA(), tag: 'a'),
    myWireHelper.takes<ServiceA>().to((_) => ServiceA()),
    myWireHelper.takes<ServiceA>().to((_) => ServiceA()),
  ]);
  CircuitProvider(wires: [Wire(() => ServiceA()), Wire(() => ServiceA())]);
}
''');
  }

  Future<void> test_prefixed_import_duplicate_wire() async {
    await assertDiagnostics(
      r'''
import 'package:circuitry/circuitry.dart' as c;
import 'package:circuitry_flutter/circuitry_flutter.dart' as cf;

enum Environment { dev }
class Config {}

void main() async {
  await c.Circuit.build([
    c.Wire.tag(() => Config(), tag: Environment.dev),
    c.Wire.tag(() => Config(), tag: Environment.dev),
  ]);
  cf.CircuitProvider(
    wires: [
      c.Wire(() => Config()),
      c.Wire(() => Config()),
    ],
    builder: (_, _) => Object(),
  );
}
''',
      [
        lint(260, 48, messageContainsAll: ["(Config, Environment.dev)"]),
        lint(387, 22, messageContainsAll: ["key 'Config'"]),
      ],
    );
  }

  Future<void> test_unresolved_types_no_false_duplicate() async {
    await assertDiagnostics(
      r'''
import 'package:circuitry/circuitry.dart';

void main() async {
  await Circuit.build([
    Wire(() => missingA()),
    Wire(() => missingB()),
  ]);
}
''',
      [
        error(diag.undefinedUnqualifiedNameReadNotFound, 103, 8),
        error(diag.undefinedUnqualifiedNameReadNotFound, 131, 8),
      ],
    );
  }

  Future<void> test_semantic_tag_alias_dot_shorthand_and_const_collide() async {
    newFile('$testPackageLibPath/env.dart', r'''
enum Environment { dev, prod }
''');

    await assertDiagnostics(
      r'''
import 'package:circuitry/circuitry.dart';
import 'env.dart' as env;

class Config {}
const envTag = env.Environment.dev;

void main() async {
  await Circuit.build([
    Wire.tag(() => Config(), tag: env.Environment.dev),
    Wire.tag<Config, env.Environment>(() => Config(), tag: .dev),
    Wire.tag(() => Config(), tag: envTag),
  ]);
}
''',
      [
        lint(227, 60, messageContainsAll: ["(Config, Environment.dev)"]),
        lint(293, 37, messageContainsAll: ["(Config, Environment.dev)"]),
      ],
    );
  }

  Future<void> test_distinct_enums_with_same_name_no_collision() async {
    newFile('$testPackageLibPath/env_a.dart', r'''
enum Environment { dev }
''');
    newFile('$testPackageLibPath/env_b.dart', r'''
enum Environment { dev }
''');

    await assertNoDiagnostics(r'''
import 'package:circuitry/circuitry.dart';
import 'env_a.dart' as a;
import 'env_b.dart' as b;

class Config {}

void main() async {
  await Circuit.build([
    Wire.tag(() => Config(), tag: a.Environment.dev),
    Wire.tag(() => Config(), tag: b.Environment.dev),
  ]);
}
''');
  }

  Future<void> test_dynamic_tag_calls_do_not_collide() async {
    await assertNoDiagnostics(r'''
import 'package:circuitry/circuitry.dart';

enum Environment { dev, prod }
class Config {}

Environment getTag() => Environment.dev;

void main() async {
  await Circuit.build([
    Wire.tag(() => Config(), tag: getTag()),
    Wire.tag(() => Config(), tag: getTag()),
  ]);
}
''');
  }
}
