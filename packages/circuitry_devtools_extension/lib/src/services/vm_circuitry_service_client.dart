import 'dart:async';

import 'package:circuitry_devtools_extension/src/models/circuit_graph_data.dart';
import 'package:circuitry_devtools_extension/src/models/circuit_summary.dart';
import 'package:circuitry_devtools_extension/src/services/circuitry_service_client.dart';
import 'package:vm_service/vm_service.dart';

Map<String, Object?> _asStringKeyMap(Object? raw, String context) {
  if (raw is Map<String, Object?>) return raw;
  if (raw is Map<Object?, Object?>) {
    final result = <String, Object?>{};
    for (final MapEntry(:key, :value) in raw.entries) {
      if (key is! String) {
        throw FormatException(
          'Expected String key in $context, got ${key.runtimeType}: $key',
        );
      }
      result[key] = value;
    }
    return result;
  }
  throw FormatException(
    'Expected Map for $context, got ${raw.runtimeType}: $raw',
  );
}

CircuitSummary _parseCircuitSummary(Object? item) =>
    CircuitSummary.fromJson(_asStringKeyMap(item, 'circuit summary'));

/// Real VM Service-backed implementation of [CircuitryServiceClient].
final class VmCircuitryServiceClient(
  final VmService _vmService, {
  final Future<String?> Function()? resolveIsolateId,
}) implements CircuitryServiceClient {
  this : _eventController = .broadcast() {
    _initSubscription();
  }

  static const int _streamAlreadySubscribedCode = 103;

  final StreamController<Map<String, Object?>> _eventController;
  StreamSubscription<Event>? _eventSubscription;

  Future<String?> _getIsolateId() async {
    final resolve = resolveIsolateId;
    if (resolve != null) {
      final id = await resolve();
      if (id != null) return id;
    }
    final vm = await _vmService.getVM();
    return vm.isolates?.firstOrNull?.id;
  }

  void _initSubscription() {
    try {
      unawaited(
        _vmService
            .streamListen(EventStreams.kExtension)
            .then(
              (_) {},
              onError: (Object error, StackTrace stackTrace) {
                if (error is RPCError &&
                    error.code == _streamAlreadySubscribedCode) {
                  return;
                }
                if (!_eventController.isClosed &&
                    _eventController.hasListener) {
                  _eventController.addError(error, stackTrace);
                }
              },
            ),
      );
    } on RPCError catch (error) {
      if (error.code != _streamAlreadySubscribedCode &&
          !_eventController.isClosed &&
          _eventController.hasListener) {
        _eventController.addError(error);
      }
    }

    _eventSubscription = _vmService.onExtensionEvent.listen((event) {
      if (event.extensionKind == 'Circuitry') {
        final data = event.extensionData?.data;
        if (data != null && !_eventController.isClosed) {
          _eventController.add(Map<String, Object?>.from(data));
        }
      }
    }, onError: (Object _) {});
  }

  @override
  Stream<Map<String, Object?>> get onCircuitryEvent => _eventController.stream;

  @override
  Future<List<CircuitSummary>> getCircuits() async {
    final isolateId = await _getIsolateId();
    final response = await _vmService.callServiceExtension(
      'ext.circuitry.getCircuits',
      isolateId: isolateId,
    );
    if (response.json case {'circuits': final List<Object?> list}) {
      return [for (final item in list) _parseCircuitSummary(item)];
    }
    throw FormatException(
      'Invalid response schema for ext.circuitry.getCircuits: ${response.json}',
    );
  }

  @override
  Future<CircuitGraphData> getCircuitGraph(String circuitId) async {
    final isolateId = await _getIsolateId();
    final response = await _vmService.callServiceExtension(
      'ext.circuitry.getCircuitGraph',
      isolateId: isolateId,
      args: {'id': circuitId},
    );
    if (response.json case final Map<String, Object?> json) {
      return CircuitGraphData.fromJson(json);
    }
    throw StateError('Empty response for circuit "$circuitId".');
  }

  @override
  Future<bool> forceResolveWire(String circuitId, String wireKey) async {
    final isolateId = await _getIsolateId();
    final response = await _vmService.callServiceExtension(
      'ext.circuitry.forceResolveWire',
      isolateId: isolateId,
      args: {'id': circuitId, 'key': wireKey},
    );
    return switch (response.json) {
      {'success': true} => true,
      _ => false,
    };
  }

  @override
  void dispose() {
    unawaited(_eventSubscription?.cancel());
    _eventSubscription = null;
    if (!_eventController.isClosed) {
      unawaited(_eventController.close());
    }
  }
}
