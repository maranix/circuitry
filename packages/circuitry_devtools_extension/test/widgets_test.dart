import 'dart:ui' as ui;

import 'package:circuitry_devtools_extension/src/controllers/circuitry_devtools_controller.dart';
import 'package:circuitry_devtools_extension/src/models/circuit_graph_data.dart';
import 'package:circuitry_devtools_extension/src/models/circuit_summary.dart';
import 'package:circuitry_devtools_extension/src/models/wire_node.dart';
import 'package:circuitry_devtools_extension/src/screens/circuitry_devtools_screen.dart';
import 'package:circuitry_devtools_extension/src/services/circuitry_service_client.dart';
import 'package:circuitry_devtools_extension/src/services/mock_circuitry_service_client.dart';
import 'package:circuitry_devtools_extension/src/widgets/circuit_navigator.dart';
import 'package:circuitry_devtools_extension/src/widgets/dag_canvas.dart';
import 'package:circuitry_devtools_extension/src/widgets/toolbar.dart';
import 'package:circuitry_devtools_extension/src/widgets/wave_waterfall_profiler.dart';
import 'package:circuitry_devtools_extension/src/widgets/wire_detail_drawer.dart';
import 'package:devtools_app_shared/ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final testTheme = ThemeData(
    useMaterial3: true,
    splashFactory: InkRipple.splashFactory,
  );

  void setViewport(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  group('Circuitry DevTools UI Widgets', () {
    late MockCircuitryServiceClient client;
    late CircuitryDevToolsController controller;

    setUp(() async {
      client = .new();
      controller = .new(client);
      await controller.init();
    });

    tearDown(() {
      controller.dispose();
      client.dispose();
    });

    testWidgets('CircuitNavigator renders circuit list and handles selection', (
      tester,
    ) async {
      setViewport(tester, const Size(1280, 800));

      await tester.pumpWidget(
        MaterialApp(
          theme: testTheme,
          home: Scaffold(
            body: SizedBox(
              width: 300,
              child: CircuitNavigator(controller: controller),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Circuits'), findsOneWidget);
      expect(find.text('AppScope.global'), findsOneWidget);
      expect(find.text('FeatureScope.orders'), findsOneWidget);

      await tester.tap(find.text('FeatureScope.orders'));
      await tester.pumpAndSettle();

      expect(controller.selectedCircuitId, 'circuit_1');
    });

    testWidgets(
      'CircuitNavigator empty state mentions registerVmServiceExtensions',
      (tester) async {
        setViewport(tester, const Size(1280, 800));
        final emptyClient = MockCircuitryServiceClient(initialCircuits: []);
        final emptyController = CircuitryDevToolsController(emptyClient);
        addTearDown(() {
          emptyController.dispose();
          emptyClient.dispose();
        });
        await emptyController.init();

        await tester.pumpWidget(
          MaterialApp(
            theme: testTheme,
            home: Scaffold(
              body: SizedBox(
                width: 300,
                child: CircuitNavigator(controller: emptyController),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.textContaining(
            'CircuitRegistry.instance.registerVmServiceExtensions()',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets('DevToolsToolbar interacts with filters and view switchers', (
      tester,
    ) async {
      setViewport(tester, const Size(1280, 800));

      await tester.pumpWidget(
        MaterialApp(
          theme: testTheme,
          home: Scaffold(body: DevToolsToolbar(controller: controller)),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'analytics');
      await tester.pumpAndSettle();
      expect(controller.searchQuery, 'analytics');

      await tester.tap(find.text('Unresolved Only'));
      await tester.pumpAndSettle();
      expect(controller.showUnresolvedOnly, isTrue);

      await tester.tap(find.text('Async Only'));
      await tester.pumpAndSettle();
      expect(controller.showAsyncOnly, isTrue);

      await tester.ensureVisible(find.text('Actions Only'));
      await tester.tap(find.text('Actions Only'));
      await tester.pumpAndSettle();
      expect(controller.showActionsOnly, isTrue);

      await tester.ensureVisible(find.text('Critical Path'));
      await tester.tap(find.text('Critical Path'));
      await tester.pumpAndSettle();
      expect(controller.highlightCriticalPath, isTrue);

      await tester.ensureVisible(find.text('Startup Waterfall'));
      await tester.tap(find.text('Startup Waterfall'));
      await tester.pumpAndSettle();
      expect(controller.isWaterfallView, isTrue);
    });

    testWidgets(
      'DevToolsToolbar clear button appears before debounce and clears query',
      (tester) async {
        setViewport(tester, const Size(1280, 800));

        await tester.pumpWidget(
          MaterialApp(
            theme: testTheme,
            home: Scaffold(body: DevToolsToolbar(controller: controller)),
          ),
        );
        await tester.pump();

        expect(find.byTooltip('Clear search'), findsNothing);

        await tester.enterText(find.byType(TextField), 'database');
        await tester.pump();

        // Clear button shows immediately before the 150ms debounce fires.
        expect(find.byTooltip('Clear search'), findsOneWidget);
        expect(controller.searchQuery, '');

        await tester.tap(find.byTooltip('Clear search'));
        await tester.pump();

        expect(find.byTooltip('Clear search'), findsNothing);
        expect(controller.searchQuery, '');

        // Ensure the cancelled debounce timer does not restore the cleared text.
        await tester.pump(const Duration(milliseconds: 200));
        expect(controller.searchQuery, '');
      },
    );

    testWidgets('DagCanvas displays wave columns and selects nodes on tap', (
      tester,
    ) async {
      setViewport(tester, const Size(1280, 800));

      await tester.pumpWidget(
        MaterialApp(
          theme: testTheme,
          home: Scaffold(body: DagCanvas(controller: controller)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('AppConfig'), findsOneWidget);
      expect(find.text('DatabaseConnection'), findsOneWidget);

      await tester.tap(find.text('AppConfig'));
      await tester.pumpAndSettle();

      expect(controller.selectedWire?.key, 'AppConfig');
    });

    testWidgets('DagCanvas handles long enum tags without overflowing', (
      tester,
    ) async {
      setViewport(tester, const Size(1280, 800));
      const longTagWire = WireNode(
        key: 'DatabaseService#Environment.productionStaging',
        dependencies: [],
        isAsync: false,
        topologicalLevel: 0,
        isInitialized: false,
      );
      final graph = CircuitGraphData(
        id: 'long_tag',
        isDisposed: false,
        wireCount: 1,
        wires: const [longTagWire],
        waves: const {
          0: [longTagWire],
        },
        maxWaveLevel: 0,
        topologicalOrder: const [
          'DatabaseService#Environment.productionStaging',
        ],
      );
      final tagClient = MockCircuitryServiceClient(
        initialCircuits: const [
          CircuitSummary(
            id: 'long_tag',
            debugTag: 'LongTagScope',
            wireCount: 1,
            initializedWireCount: 0,
            maxLevel: 0,
            isDisposed: false,
            status: .ready,
          ),
        ],
        initialGraphs: {'long_tag': graph},
      );
      final tagController = CircuitryDevToolsController(tagClient);
      addTearDown(() {
        tagController.dispose();
        tagClient.dispose();
      });
      await tagController.init();

      await tester.pumpWidget(
        MaterialApp(
          theme: testTheme,
          home: Scaffold(body: DagCanvas(controller: tagController)),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('#Environment.productionStaging'), findsOneWidget);
    });

    testWidgets(
      'DagCanvas shows empty state and disposes TransformationController cleanly',
      (tester) async {
        setViewport(tester, const Size(1280, 800));
        final emptyGraph = CircuitGraphData(
          id: 'empty',
          isDisposed: false,
          wireCount: 0,
          wires: const [],
          waves: const {},
          maxWaveLevel: -1,
          topologicalOrder: const [],
        );
        final emptyClient = MockCircuitryServiceClient(
          initialCircuits: const [
            CircuitSummary(
              id: 'empty',
              debugTag: 'EmptyScope',
              wireCount: 0,
              initializedWireCount: 0,
              maxLevel: -1,
              isDisposed: false,
              status: .ready,
            ),
          ],
          initialGraphs: {'empty': emptyGraph},
        );
        final emptyController = CircuitryDevToolsController(emptyClient);
        addTearDown(() {
          emptyController.dispose();
          emptyClient.dispose();
        });
        await emptyController.init();

        await tester.pumpWidget(
          MaterialApp(
            theme: testTheme,
            home: Scaffold(body: DagCanvas(controller: emptyController)),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('This circuit has no registered wires.'),
          findsOneWidget,
        );

        // Unmount and remount to ensure disposed controller leaves no errors.
        await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
        await tester.pumpAndSettle();
        await tester.pumpWidget(
          MaterialApp(
            theme: testTheme,
            home: Scaffold(body: DagCanvas(controller: emptyController)),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'DagCanvas highlights critical path without selection and repaints transitive edges',
      (tester) async {
        setViewport(tester, const Size(1280, 800));
        final semanticsHandle = tester.ensureSemantics();
        try {
          await tester.pumpWidget(
            MaterialApp(
              theme: testTheme,
              home: Scaffold(
                body: ListenableBuilder(
                  listenable: controller,
                  builder: (_, _) => DagCanvas(controller: controller),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          CustomPainter findEdgePainter() {
            final paintWidget = tester.widget<CustomPaint>(
              find
                  .descendant(
                    of: find.byType(InteractiveViewer),
                    matching: find.byWidgetPredicate(
                      (w) => w is CustomPaint && w.painter != null,
                    ),
                  )
                  .first,
            );
            return paintWidget.painter!;
          }

          final painterDefault = findEdgePainter();
          expect(find.bySemanticsLabel(RegExp('critical path')), findsNothing);

          // Enable critical path with no node selected.
          controller.toggleCriticalPath();
          await tester.pumpAndSettle();

          final painterCritical = findEdgePainter();
          expect(painterCritical.shouldRepaint(painterDefault), isTrue);
          expect(
            find.bySemanticsLabel(RegExp('DatabaseConnection.*critical path')),
            findsOneWidget,
          );

          // Exercise actual Canvas painting for critical-edge-only path.
          final criticalRecorder = ui.PictureRecorder();
          painterCritical.paint(
            ui.Canvas(criticalRecorder),
            const Size(1200, 600),
          );
          criticalRecorder.endRecording().dispose();

          // Select a leaf node to exercise transitive upstream/downstream painting.
          controller.selectWireByKey('UserFacade');
          await tester.pumpAndSettle();

          final painterSelected = findEdgePainter();
          expect(painterSelected.shouldRepaint(painterCritical), isTrue);
          final selectedRecorder = ui.PictureRecorder();
          painterSelected.paint(
            ui.Canvas(selectedRecorder),
            const Size(1200, 600),
          );
          selectedRecorder.endRecording().dispose();
          expect(tester.takeException(), isNull);
        } finally {
          semanticsHandle.dispose();
        }
      },
    );

    testWidgets(
      'WireDetailDrawer inspects wire and triggers Force Initialize',
      (tester) async {
        setViewport(tester, const Size(1280, 800));

        await tester.pumpWidget(
          MaterialApp(
            theme: testTheme,
            home: Scaffold(body: WireDetailDrawer(controller: controller)),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('Select a wire node'), findsOneWidget);

        controller.selectWireByKey('AnalyticsService');
        await tester.pumpAndSettle();

        expect(
          find.widgetWithText(AreaPaneHeader, 'AnalyticsService'),
          findsOneWidget,
        );
        expect(find.text('Wire Metadata'), findsOneWidget);
        expect(find.text('Force Initialize Singleton'), findsOneWidget);

        await tester.tap(find.text('Force Initialize Singleton'));
        await tester.pumpAndSettle();

        expect(controller.selectedWire?.isInitialized, isTrue);
        expect(
          find.text('Active instance resides in heap memory.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'WireDetailDrawer inspects action trigger with icon status and no emojis',
      (tester) async {
        setViewport(tester, const Size(1280, 800));
        controller.selectWireByKey('SendEmailAction');

        await tester.pumpWidget(
          MaterialApp(
            theme: testTheme,
            home: Scaffold(body: WireDetailDrawer(controller: controller)),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.widgetWithText(AreaPaneHeader, 'SendEmailAction'),
          findsOneWidget,
        );
        expect(find.text('TriggerWire<T> (Action Singleton)'), findsOneWidget);
        expect(find.text('Unresolved (Sleeping Action)'), findsOneWidget);
        expect(find.byIcon(Icons.play_circle_outline), findsWidgets);
        expect(find.textContaining('🟣'), findsNothing);
        expect(find.text('Force Initialize Action'), findsOneWidget);

        await tester.tap(find.text('Force Initialize Action'));
        await tester.pumpAndSettle();

        expect(controller.selectedWire?.isInitialized, isTrue);
        expect(
          find.text('Initialized (Active Action Singleton)'),
          findsOneWidget,
        );
        expect(find.textContaining('🟢'), findsNothing);
      },
    );

    testWidgets(
      'WireDetailDrawer shows errorMessage and disables Force Initialize when disposed',
      (tester) async {
        setViewport(tester, const Size(1280, 800));
        const failedWire = WireNode(
          key: 'BrokenService',
          dependencies: [],
          isAsync: true,
          topologicalLevel: 0,
          isInitialized: false,
          hasFailed: true,
          errorMessage: 'Database handshake timed out',
        );
        const lazyWire = WireNode(
          key: 'SleepingLazy',
          dependencies: [],
          isAsync: false,
          topologicalLevel: 0,
          isInitialized: false,
        );
        final disposedGraph = CircuitGraphData(
          id: 'disposed_circuit',
          isDisposed: true,
          wireCount: 2,
          wires: const [failedWire, lazyWire],
          waves: const {
            0: [failedWire, lazyWire],
          },
          maxWaveLevel: 0,
          topologicalOrder: const ['BrokenService', 'SleepingLazy'],
        );
        final disposedClient = MockCircuitryServiceClient(
          initialCircuits: const [
            CircuitSummary(
              id: 'disposed_circuit',
              debugTag: 'DisposedScope',
              wireCount: 2,
              initializedWireCount: 0,
              maxLevel: 0,
              isDisposed: true,
              status: .disposed,
            ),
          ],
          initialGraphs: {'disposed_circuit': disposedGraph},
        );
        final disposedController = CircuitryDevToolsController(disposedClient);
        addTearDown(() {
          disposedController.dispose();
          disposedClient.dispose();
        });
        await disposedController.init();

        disposedController.selectWireByKey('BrokenService');
        await tester.pumpWidget(
          MaterialApp(
            theme: testTheme,
            home: Scaffold(
              body: WireDetailDrawer(controller: disposedController),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Database handshake timed out'), findsOneWidget);
        expect(find.text('Failed during compilation'), findsOneWidget);
        expect(find.byIcon(Icons.error_outline), findsWidgets);
        expect(
          find.text(
            'Cannot force initialize wire because initialization failed.',
          ),
          findsOneWidget,
        );

        disposedController.selectWireByKey('SleepingLazy');
        await tester.pumpAndSettle();

        final button = tester.widget<DevToolsButton>(
          find.widgetWithText(DevToolsButton, 'Force Initialize Singleton'),
        );
        expect(button.onPressed, isNull);
        expect(
          find.text(
            'Cannot force initialize wire because this circuit has been disposed.',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets('WaveWaterfallProfiler renders timeline metrics and bars', (
      tester,
    ) async {
      setViewport(tester, const Size(1280, 800));

      await tester.pumpWidget(
        MaterialApp(
          theme: testTheme,
          home: Scaffold(body: WaveWaterfallProfiler(controller: controller)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Total Startup Latency'), findsOneWidget);
      expect(find.text('Topological Waves'), findsOneWidget);
      expect(find.text('Async Singletons'), findsOneWidget);
      expect(find.text('Action Triggers'), findsOneWidget);
      expect(find.textContaining('Wave 0'), findsOneWidget);
      // Critical path node count is shown even with highlight toggle disabled.
      expect(controller.highlightCriticalPath, isFalse);
      expect(find.text('5'), findsOneWidget);
      // Excludes uninitialized lazy/action wires from startup latency (4 + 142 + 85 = 231 ms).
      expect(find.text('231 ms'), findsOneWidget);
    });

    testWidgets(
      'WaveWaterfallProfiler handles empty graph and unmeasured estimates',
      (tester) async {
        setViewport(tester, const Size(1280, 800));
        final emptyGraph = CircuitGraphData(
          id: 'empty',
          isDisposed: false,
          wireCount: 0,
          wires: const [],
          waves: const {},
          maxWaveLevel: -1,
          topologicalOrder: const [],
        );
        const unmeasuredRoot = WireNode(
          key: 'Config',
          dependencies: [],
          isAsync: false,
          topologicalLevel: 0,
          isInitialized: true,
        );
        const unmeasuredLazy = WireNode(
          key: 'LazyService',
          dependencies: ['Config'],
          isAsync: false,
          topologicalLevel: 1,
          isInitialized: false,
        );
        const unmeasuredAction = WireNode(
          key: 'DoWorkAction',
          dependencies: ['LazyService'],
          isAsync: false,
          isAction: true,
          topologicalLevel: 2,
          isInitialized: false,
        );
        final unmeasuredGraph = CircuitGraphData(
          id: 'estimated',
          isDisposed: false,
          wireCount: 3,
          wires: [unmeasuredRoot, unmeasuredLazy, unmeasuredAction],
          waves: {
            0: [unmeasuredRoot],
            1: [unmeasuredLazy],
            2: [unmeasuredAction],
          },
          maxWaveLevel: 2,
          topologicalOrder: const ['Config', 'LazyService', 'DoWorkAction'],
        );
        final customClient = MockCircuitryServiceClient(
          initialCircuits: const [
            CircuitSummary(
              id: 'empty',
              wireCount: 0,
              initializedWireCount: 0,
              maxLevel: -1,
              isDisposed: false,
              status: .ready,
            ),
            CircuitSummary(
              id: 'estimated',
              wireCount: 3,
              initializedWireCount: 1,
              maxLevel: 2,
              isDisposed: false,
              status: .ready,
            ),
          ],
          initialGraphs: {'empty': emptyGraph, 'estimated': unmeasuredGraph},
        );
        final customController = CircuitryDevToolsController(customClient);
        addTearDown(() {
          customController.dispose();
          customClient.dispose();
        });
        await customController.init();

        await tester.pumpWidget(
          MaterialApp(
            theme: testTheme,
            home: Scaffold(
              body: ListenableBuilder(
                listenable: customController,
                builder: (_, _) =>
                    WaveWaterfallProfiler(controller: customController),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Estimated Startup Latency'), findsOneWidget);
        expect(find.text('0 ms'), findsOneWidget);
        expect(find.text('1 ms'), findsNothing);
        expect(find.text('0 Waves'), findsOneWidget);
        expect(
          find.text('This circuit has no registered wires.'),
          findsOneWidget,
        );

        await customController.selectCircuit('estimated');
        await tester.pumpAndSettle();

        expect(find.text('Estimated Startup Latency'), findsOneWidget);
        // Only initialized non-action Config (5ms heuristic) contributes to startup latency.
        expect(find.text('5 ms'), findsOneWidget);
        expect(find.text('3 Waves'), findsOneWidget);
        // Critical path count is 3 even though highlightCriticalPath is false.
        expect(find.text('3'), findsOneWidget);
      },
    );

    testWidgets('CircuitryDevToolsScreen renders full dashboard integration', (
      tester,
    ) async {
      setViewport(tester, const Size(1280, 800));

      await tester.pumpWidget(
        MaterialApp(
          theme: testTheme,
          home: CircuitryDevToolsScreen(serviceClient: client),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Circuits'), findsOneWidget);
      expect(find.text('AppScope.global'), findsOneWidget);
      expect(find.text('DAG Canvas'), findsOneWidget);
      expect(find.text('AppConfig'), findsOneWidget);
    });

    testWidgets(
      'CircuitryDevToolsScreen error banner Dismiss clears and Retry reloads',
      (tester) async {
        setViewport(tester, const Size(1280, 800));
        final flakyClient = _FlakyServiceClient(client);
        addTearDown(flakyClient.dispose);

        await tester.pumpWidget(
          MaterialApp(
            theme: testTheme,
            home: CircuitryDevToolsScreen(serviceClient: flakyClient),
          ),
        );
        await tester.pumpAndSettle();

        expect(flakyClient.getCircuitsCalls, 1);
        expect(find.textContaining('Temporary RPC failure'), findsOneWidget);
        expect(find.text('Dismiss'), findsOneWidget);
        expect(find.text('Retry'), findsOneWidget);

        // Dismiss clears error without calling getCircuits again.
        await tester.tap(find.text('Dismiss'));
        await tester.pumpAndSettle();
        expect(flakyClient.getCircuitsCalls, 1);
        expect(find.textContaining('Temporary RPC failure'), findsNothing);

        // Trigger another failure via Refresh button, then Retry to recover.
        flakyClient.failNext = true;
        await tester.tap(find.byTooltip('Refresh circuit registry'));
        await tester.pumpAndSettle();
        expect(flakyClient.getCircuitsCalls, 2);
        expect(find.textContaining('Temporary RPC failure'), findsOneWidget);

        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(flakyClient.getCircuitsCalls, 3);
        expect(find.textContaining('Temporary RPC failure'), findsNothing);
        expect(find.text('AppScope.global'), findsOneWidget);
      },
    );

    testWidgets(
      'CircuitryDevToolsScreen renders narrow viewport without overflowing',
      (tester) async {
        setViewport(tester, const Size(600, 800));

        await tester.pumpWidget(
          MaterialApp(
            theme: testTheme,
            home: CircuitryDevToolsScreen(serviceClient: client),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Circuits'), findsOneWidget);
        expect(find.text('AppConfig'), findsOneWidget);
      },
    );
  });
}

final class _FlakyServiceClient(final MockCircuitryServiceClient _delegate)
    implements CircuitryServiceClient {
  bool failNext = true;
  int getCircuitsCalls = 0;

  @override
  Stream<Map<String, Object?>> get onCircuitryEvent =>
      _delegate.onCircuitryEvent;

  @override
  Future<List<CircuitSummary>> getCircuits() async {
    getCircuitsCalls++;
    if (failNext) {
      failNext = false;
      throw StateError('Temporary RPC failure');
    }
    return _delegate.getCircuits();
  }

  @override
  Future<CircuitGraphData> getCircuitGraph(String circuitId) =>
      _delegate.getCircuitGraph(circuitId);

  @override
  Future<bool> forceResolveWire(String circuitId, String wireKey) =>
      _delegate.forceResolveWire(circuitId, wireKey);

  @override
  void dispose() {
    // Delegate lifecycle is owned by the test group tearDown.
  }
}
