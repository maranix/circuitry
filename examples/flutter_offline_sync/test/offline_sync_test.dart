import 'package:circuitry_flutter/circuitry_flutter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_offline_sync/actions/sync_actions.dart';
import 'package:flutter_offline_sync/main.dart';
import 'package:flutter_offline_sync/services/connectivity.dart';
import 'package:flutter_offline_sync/services/local_store.dart';
import 'package:flutter_offline_sync/services/remote_api.dart';
import 'package:flutter_offline_sync/services/sync_engine.dart';
import 'package:flutter_offline_sync/ui/sync_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'saves note offline, syncs on reconnect and manual trigger, and tracks listener transitions',
    (tester) async {
      final transitions = <CircuitState>[];
      Circuit? readyCircuit;
      final wires = buildOfflineSyncWires(
        localOpenLatency: .zero,
        remoteConnectLatency: .zero,
      );

      await tester.pumpWidget(
        WidgetsApp(
          color: const Color(0xFF111827),
          pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
            settings: settings,
            pageBuilder: (ctx, _, _) => builder(ctx),
          ),
          home: CircuitProvider(
            tag: SyncScope.fieldNotes,
            wires: wires,
            listener: (_, state) {
              transitions.add(state);
              if (state case CircuitReady(:final circuit)) {
                readyCircuit = circuit;
              }
            },
            builder: (_, state) => switch (state) {
              CircuitBuilding() => const Text('Loading'),
              CircuitReady() => const SyncScreen(),
              final CircuitFailure failure => CircuitErrorView(failure),
            },
          ),
        ),
      );
      await tester.pump();

      expect(readyCircuit, isNotNull);
      expect(transitions.any((s) => s is CircuitReady), isTrue);
      expect(readyCircuit!.graph.maxLevel, equals(3));

      final remoteApi = readyCircuit!.get<RemoteSyncApi>();
      expect(find.text('OFFLINE'), findsOneWidget);

      await tester.tap(find.byKey(const Key('save_note_button')));
      await tester.pump();

      expect(find.text('Field note #1'), findsOneWidget);
      expect(find.text('PENDING'), findsOneWidget);
      expect(remoteApi.uploadedNotes, isEmpty);

      // Reconnecting flips stream to online and auto-syncs the pending note.
      await tester.tap(find.byKey(const Key('toggle_online_button')));
      await tester.pumpAndSettle();

      expect(find.text('ONLINE'), findsOneWidget);
      expect(find.text('SYNCED'), findsOneWidget);
      expect(remoteApi.uploadedNotes.length, equals(1));

      // Saving a second note while online queues it until manual Sync Now.
      await tester.tap(find.byKey(const Key('save_note_button')));
      await tester.pump();
      expect(find.text('Field note #2'), findsOneWidget);
      expect(find.text('PENDING'), findsOneWidget);

      await tester.tap(find.byKey(const Key('sync_now_button')));
      await tester.pumpAndSettle();
      expect(find.text('SYNCED'), findsNWidgets(2));
      expect(remoteApi.uploadedNotes.length, equals(2));
    },
  );

  testWidgets(
    'unmount disposes SyncEngine before Wave 1 and Wave 0 with zero open subscriptions',
    (tester) async {
      final disposalOrder = <String>[];
      Circuit? circuit;
      ConnectivityMonitor? monitor;
      LocalNoteStore? store;
      RemoteSyncApi? api;
      SyncEngine? engine;

      final wires = <CircuitWire>[
        Wire(
          ConnectivityMonitor.new,
          onDispose: (instance) {
            disposalOrder.add('connectivity');
            return instance.close();
          },
        ),
        AsyncWire.takes<ConnectivityMonitor>().to(
          (connectivity) => LocalNoteStore.open(connectivity, latency: .zero),
          onDispose: (instance) {
            disposalOrder.add('local_store');
            return instance.close();
          },
        ),
        AsyncWire.takes<ConnectivityMonitor>().to(
          (connectivity) => RemoteSyncApi.connect(connectivity, latency: .zero),
          onDispose: (instance) {
            disposalOrder.add('remote_api');
            return instance.close();
          },
        ),
        Wire.takes<ConnectivityMonitor>()
            .takes<LocalNoteStore>()
            .takes<RemoteSyncApi>()
            .to(
              (deps) => SyncEngine(deps.$1.$1, deps.$1.$2, deps.$2),
              onDispose: (instance) {
                disposalOrder.add('sync_engine');
                return instance.dispose();
              },
            ),
        TriggerWire.takes<SyncEngine>().to(SaveNoteOfflineAction.new),
        TriggerWire.takes<SyncEngine>().to(SyncNowAction.new),
        TriggerWire.takes<SyncEngine>().to(ToggleOnlineAction.new),
      ];

      await tester.pumpWidget(
        WidgetsApp(
          color: const Color(0xFF111827),
          pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
            settings: settings,
            pageBuilder: (ctx, _, _) => builder(ctx),
          ),
          home: CircuitProvider(
            tag: SyncScope.fieldNotes,
            wires: wires,
            listener: (_, state) {
              if (state case CircuitReady(circuit: final ready)) {
                circuit = ready;
                monitor = ready.get<ConnectivityMonitor>();
                store = ready.get<LocalNoteStore>();
                api = ready.get<RemoteSyncApi>();
                engine = ready.get<SyncEngine>();
              }
            },
            builder: (_, state) => switch (state) {
              CircuitBuilding() => const Text('Loading'),
              CircuitReady() => const SyncScreen(),
              final CircuitFailure failure => CircuitErrorView(failure),
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(monitor?.hasListeners, isTrue);
      expect(engine?.hasActiveSubscription, isTrue);

      await tester.pumpWidget(const SizedBox.shrink());
      expect(circuit?.isDisposed, isTrue);
      // Let reverse-wave async disposal (subscription.cancel + wave awaits) finish outside FakeAsync.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pumpAndSettle();

      expect(engine?.isDisposed, isTrue);
      expect(engine?.hasActiveSubscription, isFalse);
      expect(monitor?.hasListeners, isFalse);
      expect(monitor?.isClosed, isTrue);
      expect(store?.isOpen, isFalse);
      expect(api?.isConnected, isFalse);

      expect(disposalOrder.first, equals('sync_engine'));
      expect(
        disposalOrder.indexOf('sync_engine'),
        lessThan(disposalOrder.indexOf('local_store')),
      );
      expect(
        disposalOrder.indexOf('sync_engine'),
        lessThan(disposalOrder.indexOf('remote_api')),
      );
      expect(disposalOrder.last, equals('connectivity'));
    },
  );

  testWidgets('renders CircuitErrorView when Wave 1 initialization fails', (
    tester,
  ) async {
    final wires = <CircuitWire>[
      Wire(ConnectivityMonitor.new, onDispose: (m) => m.close()),
      AsyncWire.takes<ConnectivityMonitor>().to<LocalNoteStore>(
        (_) => Future.error(StateError('disk unavailable')),
      ),
    ];

    await tester.pumpWidget(
      Directionality(
        textDirection: .ltr,
        child: CircuitProvider(
          tag: SyncScope.fieldNotes,
          wires: wires,
          builder: (_, state) => switch (state) {
            CircuitBuilding() => const Text('Loading'),
            CircuitReady() => const SizedBox.shrink(),
            final CircuitFailure failure => CircuitErrorView(failure),
          },
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(CircuitErrorView), findsOneWidget);
    expect(find.textContaining('disk unavailable'), findsOneWidget);
  });
}
