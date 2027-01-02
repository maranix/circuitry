import 'package:circuitry_flutter/circuitry_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_offline_sync/actions/sync_actions.dart';
import 'package:flutter_offline_sync/services/connectivity.dart';
import 'package:flutter_offline_sync/services/local_store.dart';
import 'package:flutter_offline_sync/services/remote_api.dart';
import 'package:flutter_offline_sync/services/sync_engine.dart';
import 'package:flutter_offline_sync/ui/sync_screen.dart';

/// Feature scope tag for the offline sync container.
enum SyncScope { fieldNotes }

/// Builds the multi-wave dependency graph for the offline sync feature.
List<CircuitWire> buildOfflineSyncWires({
  Duration? localOpenLatency,
  Duration? remoteConnectLatency,
}) => [
  // Wave 0: broadcast connectivity stream controller
  Wire(ConnectivityMonitor.new, onDispose: (monitor) => monitor.close()),
  // Wave 1: local store and remote API open concurrently
  AsyncWire.takes<ConnectivityMonitor>().to(
    localOpenLatency == null
        ? LocalNoteStore.open
        : (connectivity) =>
              LocalNoteStore.open(connectivity, latency: localOpenLatency),
    onDispose: (store) => store.close(),
  ),
  AsyncWire.takes<ConnectivityMonitor>().to(
    remoteConnectLatency == null
        ? RemoteSyncApi.connect
        : (connectivity) => RemoteSyncApi.connect(
            connectivity,
            latency: remoteConnectLatency,
          ),
    onDispose: (api) => api.close(),
  ),
  // Wave 2: coordinator subscribing to connectivity and exposing reactive state
  Wire.takes<ConnectivityMonitor>()
      .takes<LocalNoteStore>()
      .takes<RemoteSyncApi>()
      .to(
        (deps) => SyncEngine(deps.$1.$1, deps.$1.$2, deps.$2),
        onDispose: (engine) => engine.dispose(),
      ),
  // Wave 3: lazy action singletons
  TriggerWire.takes<SyncEngine>().to(SaveNoteOfflineAction.new),
  TriggerWire.takes<SyncEngine>().to(SyncNowAction.new),
  TriggerWire.takes<SyncEngine>().to(ToggleOnlineAction.new),
];

void main() {
  if (kDebugMode) {
    CircuitRegistry.instance.registerVmServiceExtensions();
  }
  runApp(const OfflineSyncApp());
}

/// Root widget composing the offline sync feature inside a scoped [CircuitProvider].
final class const OfflineSyncApp({super.key}) extends StatefulWidget {
  @override
  State<OfflineSyncApp> createState() => _OfflineSyncAppState();
}

class _OfflineSyncAppState extends State<OfflineSyncApp> {
  // Keep wire recipes cached on State instead of allocating inline in build().
  late final List<CircuitWire> _wires = buildOfflineSyncWires();

  @override
  Widget build(BuildContext context) => WidgetsApp(
    color: const Color(0xFF111827),
    pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
      settings: settings,
      pageBuilder: (ctx, _, _) => builder(ctx),
    ),
    home: CircuitProvider(
      tag: SyncScope.fieldNotes,
      wires: _wires,
      listener: (_, state) => switch (state) {
        CircuitBuilding() => debugPrint(
          '[OfflineSync] Compiling dependency waves...',
        ),
        CircuitReady(:final circuit) => debugPrint(
          '[OfflineSync] Ready (maxLevel: ${circuit.graph.maxLevel}, '
          'wires: ${circuit.graph.wireMap.length}).',
        ),
        CircuitFailure(:final error) => debugPrint(
          '[OfflineSync] Initialization failed: $error',
        ),
      },
      builder: (_, state) => switch (state) {
        CircuitBuilding() => const ColoredBox(
          color: Color(0xFF111827),
          child: Center(
            child: Directionality(
              textDirection: .ltr,
              child: Text(
                'Initializing offline sync engine...',
                style: TextStyle(
                  color: Color(0xFFD1D5DB),
                  fontSize: 16,
                  decoration: .none,
                ),
              ),
            ),
          ),
        ),
        CircuitReady() => const SyncScreen(),
        final CircuitFailure failure => CircuitErrorView(failure),
      },
    ),
  );
}
