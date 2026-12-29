import 'package:circuitry/circuitry.dart';
import 'package:circuitry_devtools_extension/circuitry_devtools_extension.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() {
    CircuitRegistry.instance.clear();
  });

  tearDown(() {
    CircuitRegistry.instance.clear();
  });

  group('DevTools Extension Public Registration APIs', () {
    test('registerCircuitryDevToolsExtension enables extensions and unregister disables them', () {
      expect(CircuitRegistry.instance.areExtensionsRegistered, isFalse);

      // ignore: deprecated_member_use_from_same_package
      registerCircuitryDevToolsExtension();
      expect(CircuitRegistry.instance.areExtensionsRegistered, isTrue);

      // ignore: deprecated_member_use_from_same_package
      unregisterCircuitryDevToolsExtension();
      expect(CircuitRegistry.instance.areExtensionsRegistered, isFalse);
    });

    test(
      'CircuitryDevTools static methods register and unregister extensions',
      () {
        expect(CircuitRegistry.instance.areExtensionsRegistered, isFalse);

        // ignore: deprecated_member_use_from_same_package
        CircuitryDevTools.register();
        expect(CircuitRegistry.instance.areExtensionsRegistered, isTrue);

        // ignore: deprecated_member_use_from_same_package
        CircuitryDevTools.unregister();
        expect(CircuitRegistry.instance.areExtensionsRegistered, isFalse);
      },
    );
  });
}
