// ignore_for_file: non_constant_identifier_names

import 'package:analyzer_testing/analysis_rule/analysis_rule.dart';
import 'package:circuitry_analyzer_plugin/circuitry_analyzer_plugin.dart';
import 'package:test_reflective_loader/test_reflective_loader.dart';

import '../test_helper.dart';

void main() {
  defineReflectiveSuite(() {
    defineReflectiveTests(AvoidAsyncInWireRuleTest);
  });
}

@reflectiveTest
class AvoidAsyncInWireRuleTest extends AnalysisRuleTest {
  @override
  void setUp() {
    rule = CircuitryAvoidAsyncInWireRule();
    addCircuitryPackageStubs(this);
    super.setUp();
  }

  Future<void> test_async_lambda_in_wire() async {
    await assertDiagnostics(
      r'''
import 'package:circuitry/circuitry.dart';

class DatabaseService {}

void main() {
  final wire = Wire(() async => DatabaseService());
}
''',
      [
        lint(
          99,
          35,
          messageContainsAll: [
            "returns a 'Future<DatabaseService>'",
            "Use 'AsyncWire' instead",
          ],
        ),
      ],
    );
  }

  Future<void> test_future_return_type_in_wire() async {
    await assertDiagnostics(
      r'''
import 'package:circuitry/circuitry.dart';

class DatabaseService {}
Future<DatabaseService> initDb() async => DatabaseService();

void main() {
  final wire = Wire(() => initDb());
}
''',
      [
        lint(
          160,
          20,
          messageContainsAll: [
            "returns a 'Future<DatabaseService>'",
            "Use 'AsyncWire' instead",
          ],
        ),
      ],
    );
  }

  Future<void> test_future_or_return_type_in_wire() async {
    await assertDiagnostics(
      r'''
import 'dart:async';
import 'package:circuitry/circuitry.dart';

class DatabaseService {}
FutureOr<DatabaseService> initDb() => DatabaseService();

void main() {
  final wire = Wire(() => initDb());
}
''',
      [
        lint(
          177,
          20,
          messageContainsAll: [
            "returns a 'FutureOr<DatabaseService>'",
            "Use 'AsyncWire' instead",
          ],
        ),
      ],
    );
  }

  Future<void> test_widened_object_wire_with_async_lambda() async {
    await assertDiagnostics(
      r'''
import 'package:circuitry/circuitry.dart';

void main() {
  final wire = Wire<Object>(() async => 1);
}
''',
      [
        lint(
          73,
          27,
          messageContainsAll: [
            "returns a 'Future<int>'",
            "Use 'AsyncWire' instead",
          ],
        ),
      ],
    );
  }

  Future<void> test_async_generator_in_wire_no_diagnostic() async {
    await assertNoDiagnostics(r'''
import 'package:circuitry/circuitry.dart';

void main() {
  final wire = Wire(() async* {
    yield 1;
  });
}
''');
  }

  Future<void> test_unrelated_wire_with_async_lambda_no_diagnostic() async {
    await assertNoDiagnostics(r'''
class Wire<T> {
  Wire(T Function() create);
}

void main() {
  final wire = Wire(() async => 1);
}
''');
  }

  Future<void> test_async_wire_no_diagnostic() async {
    await assertNoDiagnostics(r'''
import 'package:circuitry/circuitry.dart';

class DatabaseService {}

void main() {
  final wire = AsyncWire(() async => DatabaseService());
}
''');
  }

  Future<void> test_sync_wire_no_diagnostic() async {
    await assertNoDiagnostics(r'''
import 'package:circuitry/circuitry.dart';

class DatabaseService {}

void main() {
  final wire = Wire(() => DatabaseService());
}
''');
  }

  Future<void> test_async_lambda_in_tagged_wire() async {
    await assertDiagnostics(
      r'''
import 'package:circuitry/circuitry.dart';

enum Environment { dev, prod }
class DatabaseService {}

void main() {
  final wire = Wire.tag(() async => DatabaseService(), tag: Environment.dev);
}
''',
      [
        lint(
          130,
          61,
          messageContainsAll: [
            "returns a 'Future<DatabaseService>'",
            "Use 'AsyncWire' instead",
          ],
        ),
      ],
    );
  }

  Future<void> test_prefixed_import_async_wire_lambda() async {
    await assertDiagnostics(
      r'''
import 'package:circuitry/circuitry.dart' as c;

class DatabaseService {}

void main() {
  final wire = c.Wire(() async => DatabaseService());
}
''',
      [
        lint(
          104,
          37,
          messageContainsAll: [
            "returns a 'Future<DatabaseService>'",
            "Use 'AsyncWire' instead",
          ],
        ),
      ],
    );
  }

  Future<void> test_async_lambda_in_wire_builder() async {
    await assertDiagnostics(
      r'''
import 'package:circuitry/circuitry.dart';

class Config {}
class DatabaseService {
  DatabaseService(Config c);
}

void main() {
  final wire = Wire.takes<Config>().to((cfg) async => DatabaseService(cfg));
}
''',
      [
        lint(
          145,
          60,
          messageContainsAll: [
            "returns a 'Future<DatabaseService>'",
            "Use 'AsyncWire' instead",
          ],
        ),
      ],
    );
  }

  Future<void> test_async_wire_builder_no_diagnostic() async {
    await assertNoDiagnostics(r'''
import 'package:circuitry/circuitry.dart';

class Config {}
class DatabaseService {
  DatabaseService(Config c);
}

void main() {
  final wire = AsyncWire.takes<Config>().to((cfg) async => DatabaseService(cfg));
}
''');
  }

  Future<void> test_trigger_wire_with_async_action_no_diagnostic() async {
    await assertNoDiagnostics(r'''
import 'package:circuitry/circuitry.dart';

class SendEmailAction implements CircuitAction {
  Future<void> call() async {}
}

void main() {
  final wire = TriggerWire(() => SendEmailAction());
}
''');
  }
}
