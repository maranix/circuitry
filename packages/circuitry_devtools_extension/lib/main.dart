import 'package:circuitry_devtools_extension/src/screens/circuitry_devtools_screen.dart';
import 'package:circuitry_devtools_extension/src/services/circuitry_service_client.dart';
import 'package:circuitry_devtools_extension/src/services/vm_circuitry_service_client.dart';
import 'package:devtools_app_shared/utils.dart';
import 'package:devtools_extensions/devtools_extensions.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vm_service/vm_service.dart';

void main() {
  runApp(const CircuitryDevToolsApp());
}

/// Root application widget for the Circuitry DevTools Extension.
class const CircuitryDevToolsApp({
  super.key,

  /// Optional override client for testing or standalone execution.
  final CircuitryServiceClient? serviceClient,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return DevToolsExtension(
      child: MaterialApp(
        title: 'Circuitry DevTools',
        theme: ThemeData(
          colorSchemeSeed: const Color(0xFF1976D2),
          useMaterial3: true,
          brightness: .light,
          splashFactory: InkRipple.splashFactory,
        ),
        darkTheme: ThemeData(
          colorSchemeSeed: const Color(0xFF1976D2),
          useMaterial3: true,
          brightness: .dark,
          splashFactory: InkRipple.splashFactory,
        ),
        themeMode: .system,
        debugShowCheckedModeBanner: false,
        home: serviceClient != null
            ? CircuitryDevToolsScreen(serviceClient: serviceClient!)
            : const _ConnectedExtensionBody(),
      ),
    );
  }
}

class _ConnectedExtensionBody extends StatefulWidget {
  const _ConnectedExtensionBody();

  @override
  State<_ConnectedExtensionBody> createState() =>
      _ConnectedExtensionBodyState();
}

class _ConnectedExtensionBodyState extends State<_ConnectedExtensionBody> {
  VmService? _vmService;
  VmCircuitryServiceClient? _client;

  @override
  void initState() {
    super.initState();
    serviceManager.connectedState.addListener(_onConnectionChanged);
    _syncClient();
  }

  void _onConnectionChanged() {
    if (!mounted) return;
    setState(_syncClient);
  }

  void _syncClient() {
    final connected = serviceManager.connectedState.value.connected;
    final vmService = serviceManager.service;
    if (connected && vmService != null) {
      if (_vmService == vmService && _client != null) return;
      _client?.dispose();
      _vmService = vmService;
      _client = VmCircuitryServiceClient(
        vmService,
        resolveIsolateId: _resolveMainIsolateId,
      );
    } else {
      _client?.dispose();
      _client = null;
      _vmService = null;
    }
  }

  Future<String?> _resolveMainIsolateId() async {
    final current = serviceManager.isolateManager.mainIsolate.value?.id;
    if (current != null) return current;
    final isolate = await whenValueNonNull(
      serviceManager.isolateManager.mainIsolate,
    );
    return isolate?.id;
  }

  @override
  void dispose() {
    serviceManager.connectedState.removeListener(_onConnectionChanged);
    _client?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final client = _client;
    if (client == null) {
      return const Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: .min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('Connecting to Dart VM Service...'),
            ],
          ),
        ),
      );
    }
    return CircuitryDevToolsScreen(serviceClient: client);
  }
}
