import 'package:circuitry_flutter/circuitry_flutter.dart';
import 'package:circuitry_flutter_example/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('CircuitryExampleApp renders and resolves dependency graph', (
    tester,
  ) async {
    await tester.pumpWidget(const CircuitryExampleApp());

    // Initially displays building message
    expect(find.text('Compiling dependency graph...'), findsOneWidget);

    // Advance fake timer by 350ms to complete async connection
    await tester.pump(const Duration(milliseconds: 350));

    // Verifies HomeScreen elements
    expect(find.text('Circuitry Flutter Example'), findsOneWidget);
    expect(find.text('Environment: production'), findsOneWidget);
    expect(find.byType(CircuitBuilder<AppDatabase>), findsOneWidget);
    expect(
      find.text('Active Database: db://production.cluster'),
      findsOneWidget,
    );
    expect(find.text('Ping OK: db://production.cluster'), findsOneWidget);
  });
}
