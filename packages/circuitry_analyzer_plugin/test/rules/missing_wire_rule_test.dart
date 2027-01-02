// ignore_for_file: non_constant_identifier_names

import 'package:analyzer_testing/analysis_rule/analysis_rule.dart';
import 'package:circuitry_analyzer_plugin/circuitry_analyzer_plugin.dart';
import 'package:test_reflective_loader/test_reflective_loader.dart';

import '../test_helper.dart';

void main() {
  defineReflectiveSuite(() {
    defineReflectiveTests(MissingWireRuleTest);
  });
}

@reflectiveTest
class MissingWireRuleTest extends AnalysisRuleTest {
  @override
  void setUp() {
    rule = CircuitryMissingWireRule();
    addCircuitryPackageStubs(this);
    super.setUp();
  }

  Future<void> test_missing_dependency() async {
    await assertDiagnostics(
      r'''
import 'package:circuitry/circuitry.dart';

class DatabaseService {}
class UserService {
  UserService(DatabaseService db);
}

void main() async {
  await Circuit.build([
    Wire.takes<DatabaseService>().to((db) => UserService(db)),
  ]);
}
''',
      [
        lint(
          185,
          17,
          messageContainsAll: [
            "key 'DatabaseService'",
            "required by 'UserService'",
          ],
        ),
      ],
    );
  }

  Future<void> test_dependency_provided_no_diagnostic() async {
    await assertNoDiagnostics(r'''
import 'package:circuitry/circuitry.dart';

class DatabaseService {}
class UserService {
  UserService(DatabaseService db);
}

void main() async {
  await Circuit.build([
    Wire(() => DatabaseService()),
    Wire.takes<DatabaseService>().to(UserService.new),
  ]);
}
''');
  }

  Future<void>
  test_missing_tagged_dependency_highlights_tag_when_type_exists() async {
    await assertDiagnostics(
      r'''
import 'package:circuitry/circuitry.dart';

enum Environment { dev, prod }
class Config {}
class DatabaseService {
  DatabaseService(Config config);
}

void main() async {
  await Circuit.build([
    Wire.tag(() => Config(), tag: Environment.dev),
    Wire.takesTagged<Config, Environment>(Environment.prod).to(
      (c) => DatabaseService(c),
    ),
  ]);
}
''',
      [
        lint(
          290,
          16,
          messageContainsAll: [
            "key '(Config, Environment.prod)'",
            "required by 'DatabaseService'",
          ],
        ),
      ],
    );
  }

  Future<void>
  test_missing_tagged_dependency_highlights_type_when_type_absent() async {
    await assertDiagnostics(
      r'''
import 'package:circuitry/circuitry.dart';

enum Environment { dev, prod }
class Config {}
class DatabaseService {
  DatabaseService(Config config);
}

void main() async {
  await Circuit.build([
    Wire.takesTagged<Config, Environment>(Environment.prod).to(
      (c) => DatabaseService(c),
    ),
  ]);
}
''',
      [
        lint(
          216,
          21,
          messageContainsAll: [
            "key '(Config, Environment.prod)'",
            "required by 'DatabaseService'",
          ],
        ),
      ],
    );
  }

  Future<void> test_tagged_dependency_provided_no_diagnostic() async {
    await assertNoDiagnostics(r'''
import 'package:circuitry/circuitry.dart';

enum Environment { dev, prod }
class Config {}
class DatabaseService {
  DatabaseService(Config config);
}

void main() async {
  await Circuit.build([
    Wire.tag(() => Config(), tag: Environment.prod),
    Wire.takesTagged<Config, Environment>(Environment.prod).to(
      (c) => DatabaseService(c),
    ),
  ]);
}
''');
  }

  Future<void> test_semantic_tag_variants_match_dependency() async {
    newFile('$testPackageLibPath/env.dart', r'''
enum Environment { dev, prod }
''');

    await assertNoDiagnostics(r'''
import 'package:circuitry/circuitry.dart';
import 'env.dart' as env;

class Config {}
class ServiceA { ServiceA(Config c); }
class ServiceB { ServiceB(Config c); }
const prodTag = env.Environment.prod;

void main() async {
  await Circuit.build([
    Wire.tag<Config, env.Environment>(() => Config(), tag: .prod),
    Wire.takesTagged<Config, env.Environment>(env.Environment.prod).to(ServiceA.new),
    Wire.takesTagged<Config, env.Environment>(prodTag).to(ServiceB.new),
  ]);
}
''');
  }

  Future<void> test_spread_element_skips_missing_check() async {
    await assertNoDiagnostics(r'''
import 'package:circuitry/circuitry.dart';

class DatabaseService {}
class UserService {
  UserService(DatabaseService db);
}

void main() async {
  final otherWires = <CircuitWire>[];
  await Circuit.build([
    ...otherWires,
    Wire.takes<DatabaseService>().to(UserService.new),
  ]);
}
''');
  }

  Future<void> test_collection_if_for_null_aware_skip_missing_check() async {
    await assertNoDiagnostics(r'''
import 'package:circuitry/circuitry.dart';

class DatabaseService {}
class UserService {
  UserService(DatabaseService db);
}

void main() async {
  final includeDb = true;
  final CircuitWire? maybeDb = Wire(() => DatabaseService());
  await Circuit.build([
    if (includeDb) Wire(() => DatabaseService()),
    Wire.takes<DatabaseService>().to(UserService.new),
  ]);
  await Circuit.build([
    for (var i = 0; i < 1; i++) Wire(() => DatabaseService()),
    Wire.takes<DatabaseService>().to(UserService.new),
  ]);
  await Circuit.build([
    ?maybeDb,
    Wire.takes<DatabaseService>().to(UserService.new),
  ]);
}
''');
  }

  Future<void> test_opaque_output_tag_skips_missing_check() async {
    await assertNoDiagnostics(r'''
import 'package:circuitry/circuitry.dart';

enum Environment { dev, prod }
class Config {}
class DatabaseService {
  DatabaseService(Config c);
}

Environment getTag() => Environment.prod;

void main() async {
  await Circuit.build([
    Wire.tag(() => Config(), tag: getTag()),
    Wire.takesTagged<Config, Environment>(Environment.prod).to(DatabaseService.new),
  ]);
}
''');
  }

  Future<void> test_multiple_dependencies_one_missing() async {
    await assertDiagnostics(
      r'''
import 'package:circuitry/circuitry.dart';

class ServiceA {}
class ServiceB {}
class ServiceC {
  ServiceC(ServiceA a, ServiceB b);
}

void main() async {
  await Circuit.build([
    Wire(() => ServiceA()),
    Wire.takes<ServiceA>().takes<ServiceB>().to((deps) => ServiceC(deps.$1, deps.$2)),
  ]);
}
''',
      [
        lint(
          240,
          10,
          messageContainsAll: ["key 'ServiceB'", "required by 'ServiceC'"],
        ),
      ],
    );
  }

  Future<void> test_repeated_missing_dependency_reported_once() async {
    await assertDiagnostics(
      r'''
import 'package:circuitry/circuitry.dart';

class ServiceA {}
class ServiceB {
  ServiceB(ServiceA a1, ServiceA a2);
}

void main() async {
  await Circuit.build([
    Wire.takes<ServiceA>().takes<ServiceA>().to((deps) => ServiceB(deps.$1, deps.$2)),
  ]);
}
''',
      [
        lint(
          178,
          10,
          messageContainsAll: ["key 'ServiceA'", "required by 'ServiceB'"],
        ),
      ],
    );
  }

  Future<void> test_order_independence_no_diagnostic() async {
    await assertNoDiagnostics(r'''
import 'package:circuitry/circuitry.dart';

class DatabaseService {}
class UserService {
  UserService(DatabaseService db);
}

void main() async {
  // Consumer appears BEFORE provider in the wires list
  await Circuit.build([
    Wire.takes<DatabaseService>().to(UserService.new),
    Wire(() => DatabaseService()),
  ]);
}
''');
  }

  Future<void> test_missing_async_wire_dependency() async {
    await assertDiagnostics(
      r'''
import 'package:circuitry/circuitry.dart';

class Config {}
class DatabaseService {
  DatabaseService(Config c);
}

void main() async {
  await Circuit.build([
    AsyncWire.takes<Config>().to((c) async => DatabaseService(c)),
  ]);
}
''',
      [
        lint(
          179,
          8,
          messageContainsAll: ["key 'Config'", "required by 'DatabaseService'"],
        ),
      ],
    );
  }

  Future<void> test_missing_trigger_wire_dependency() async {
    await assertDiagnostics(
      r'''
import 'package:circuitry/circuitry.dart';

class EmailClient {}
class SendEmailAction implements CircuitAction {
  SendEmailAction(EmailClient client);
}

void main() async {
  await Circuit.build([
    TriggerWire.takes<EmailClient>().to(SendEmailAction.new),
  ]);
}
''',
      [
        lint(
          221,
          13,
          messageContainsAll: [
            "key 'EmailClient'",
            "required by 'SendEmailAction'",
          ],
        ),
      ],
    );
  }

  Future<void> test_missing_untagged_when_tagged_provided() async {
    await assertDiagnostics(
      r'''
import 'package:circuitry/circuitry.dart';

enum Environment { dev, prod }
class Config {}
class DatabaseService {
  DatabaseService(Config config);
}

void main() async {
  await Circuit.build([
    Wire.tag(() => Config(), tag: Environment.dev),
    Wire.takes<Config>().to(DatabaseService.new),
  ]);
}
''',
      [
        lint(
          262,
          8,
          messageContainsAll: ["key 'Config'", "required by 'DatabaseService'"],
        ),
      ],
    );
  }

  Future<void> test_circuit_provider_missing_dependency() async {
    await assertDiagnostics(
      r'''
import 'package:circuitry_flutter/circuitry_flutter.dart';

enum Scope { app }
class DatabaseService {}
class UserService {
  UserService(DatabaseService db);
}

void test() {
  CircuitProvider(
    tag: Scope.app,
    listener: (_, _) {},
    wires: [
      Wire.takes<DatabaseService>().to(UserService.new),
    ],
    builder: (_, _) => Object(),
  );
}
''',
      [
        lint(
          269,
          17,
          messageContainsAll: [
            "key 'DatabaseService'",
            "required by 'UserService'",
          ],
        ),
      ],
    );
  }

  Future<void> test_prefixed_import_missing_dependency() async {
    await assertDiagnostics(
      r'''
import 'package:circuitry/circuitry.dart' as c;

class DatabaseService {}
class UserService {
  UserService(DatabaseService db);
}

void main() async {
  await c.Circuit.build([
    c.Wire.takes<DatabaseService>().to(UserService.new),
  ]);
}
''',
      [
        lint(
          194,
          17,
          messageContainsAll: [
            "key 'DatabaseService'",
            "required by 'UserService'",
          ],
        ),
      ],
    );
  }

  Future<void> test_unrelated_same_name_no_diagnostic() async {
    await assertNoDiagnostics(r'''
class Circuit {
  static Future<void> build(List<Object?> wires) async {}
}

class Wire<T> {
  Wire(T Function() create);
  static _Builder<A> takes<A>() => _Builder();
}

class _Builder<A> {
  Wire<T> to<T>(T Function(A) create) => Wire(() => create(null as A));
}

class DatabaseService {}
class UserService { UserService(DatabaseService db); }

void main() async {
  await Circuit.build([
    Wire.takes<DatabaseService>().to(UserService.new),
  ]);
}
''');
  }

  Future<void> test_untyped_takes_inferred_dynamic_no_false_missing() async {
    await assertNoDiagnostics(r'''
import 'package:circuitry/circuitry.dart';

class UserService {}

void main() async {
  await Circuit.build([
    Wire.takes().to((_) => UserService()),
  ]);
}
''');
  }
}
