import 'dart:async';

import 'package:circuitry_devtools_extension/src/services/vm_circuitry_service_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vm_service/vm_service.dart';

final class _FakeVmService implements VmService {
  final StreamController<Event> extensionEventController = .broadcast();

  final List<({String method, String? isolateId, Map<String, dynamic>? args})>
  calls = [];

  Map<String, Object?> nextResponse = const {};
  Object? streamListenError;

  @override
  Stream<Event> get onExtensionEvent => extensionEventController.stream;

  @override
  Future<Success> streamListen(String streamId) async {
    final error = streamListenError;
    if (error != null) throw error;
    return Success();
  }

  @override
  Future<VM> getVM({bool? isolates}) async => VM(
    isolates: [IsolateRef(id: 'isolates/vm_fallback', name: 'main')],
  );

  @override
  Future<Response> callServiceExtension(
    String method, {
    String? isolateId,
    Map<String, dynamic>? args,
  }) async {
    calls.add((method: method, isolateId: isolateId, args: args));
    return Response()..json = nextResponse;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('VmCircuitryServiceClient', () {
    late _FakeVmService fakeVm;

    setUp(() {
      fakeVm = _FakeVmService();
    });

    tearDown(() async {
      await fakeVm.extensionEventController.close();
    });

    test('passes resolved isolateId to ext.circuitry.getCircuits', () async {
      fakeVm.nextResponse = {
        'circuits': [
          {
            'id': 'circuit_0',
            'debugTag': 'app',
            'wireCount': 2,
            'initializedWireCount': 1,
            'maxLevel': 1,
            'isDisposed': false,
          },
        ],
      };

      final client = VmCircuitryServiceClient(
        fakeVm,
        resolveIsolateId: () async => 'isolates/main_1',
      );
      addTearDown(client.dispose);

      final circuits = await client.getCircuits();

      expect(circuits, hasLength(1));
      expect(circuits.single.id, 'circuit_0');
      expect(circuits.single.debugTag, 'app');
      expect(fakeVm.calls.single.method, 'ext.circuitry.getCircuits');
      expect(fakeVm.calls.single.isolateId, 'isolates/main_1');
    });

    test(
      'falls back to getVM main isolate when resolveIsolateId is null',
      () async {
        fakeVm.nextResponse = {'circuits': const <Object?>[]};

        final client = VmCircuitryServiceClient(fakeVm);
        addTearDown(client.dispose);

        await client.getCircuits();

        expect(fakeVm.calls.single.isolateId, 'isolates/vm_fallback');
      },
    );

    test(
      'passes isolateId and args to getCircuitGraph and forceResolveWire',
      () async {
        final client = VmCircuitryServiceClient(
          fakeVm,
          resolveIsolateId: () async => 'isolates/main_2',
        );
        addTearDown(client.dispose);

        fakeVm.nextResponse = {
          'id': 'circuit_0',
          'isDisposed': false,
          'wireCount': 1,
          'maxWaveLevel': 0,
          'topologicalOrder': ['Logger'],
          'wires': [
            {
              'key': 'Logger',
              'type': 'Logger',
              'isAsync': false,
              'isAction': false,
              'isInitialized': true,
              'topologicalLevel': 0,
              'dependencies': const <String>[],
              'dependents': const <String>[],
            },
          ],
          'waves': <String, Object?>{},
        };

        final graph = await client.getCircuitGraph('circuit_0');
        expect(graph.id, 'circuit_0');
        expect(graph.wires.single.key, 'Logger');
        expect(fakeVm.calls.last.method, 'ext.circuitry.getCircuitGraph');
        expect(fakeVm.calls.last.isolateId, 'isolates/main_2');
        expect(fakeVm.calls.last.args, {'id': 'circuit_0'});

        fakeVm.nextResponse = {'success': true};
        final resolved = await client.forceResolveWire('circuit_0', 'Logger');
        expect(resolved, isTrue);
        expect(fakeVm.calls.last.method, 'ext.circuitry.forceResolveWire');
        expect(fakeVm.calls.last.isolateId, 'isolates/main_2');
        expect(fakeVm.calls.last.args, {'id': 'circuit_0', 'key': 'Logger'});
      },
    );

    test(
      'forwards Circuitry extension events and ignores other kinds',
      () async {
        final client = VmCircuitryServiceClient(fakeVm);
        addTearDown(client.dispose);

        final received = <Map<String, Object?>>[];
        final sub = client.onCircuitryEvent.listen(received.add);
        addTearDown(sub.cancel);

        fakeVm.extensionEventController.add(
          Event(
            extensionKind: 'Other',
            extensionData: ExtensionData.parse({'type': 'ignored'}),
          ),
        );
        fakeVm.extensionEventController.add(
          Event(
            extensionKind: 'Circuitry',
            extensionData: ExtensionData.parse({
              'type': 'circuit_ready',
              'circuitId': 'circuit_0',
            }),
          ),
        );

        await pumpEventQueue();

        expect(received, hasLength(1));
        expect(received.single['type'], 'circuit_ready');
        expect(received.single['circuitId'], 'circuit_0');
      },
    );

    test(
      'ignores RPCError 103 from streamListen and handles stream errors',
      () async {
        fakeVm.streamListenError = RPCError(
          'streamListen',
          103,
          'Stream already subscribed',
        );

        final client = VmCircuitryServiceClient(fakeVm);
        addTearDown(client.dispose);

        final received = <Map<String, Object?>>[];
        final sub = client.onCircuitryEvent.listen(received.add);
        addTearDown(sub.cancel);

        fakeVm.extensionEventController.addError(StateError('stream hiccup'));
        fakeVm.extensionEventController.add(
          Event(
            extensionKind: 'Circuitry',
            extensionData: ExtensionData.parse({'type': 'wire_resolved'}),
          ),
        );
        await pumpEventQueue();

        expect(received, hasLength(1));
        expect(received.single['type'], 'wire_resolved');
      },
    );

    test('forwards non-103 streamListen RPCError to listeners', () async {
      fakeVm.streamListenError = RPCError('streamListen', 100, 'Boom');

      final client = VmCircuitryServiceClient(fakeVm);
      addTearDown(client.dispose);

      final errors = <Object>[];
      final sub = client.onCircuitryEvent.listen((_) {}, onError: errors.add);
      addTearDown(sub.cancel);

      await pumpEventQueue();

      expect(errors, hasLength(1));
      expect(errors.single, isA<RPCError>());
      expect((errors.single as RPCError).code, 100);
    });

    test(
      'forceResolveWire returns false when response is not success',
      () async {
        final client = VmCircuitryServiceClient(
          fakeVm,
          resolveIsolateId: () async => 'isolates/main_2',
        );
        addTearDown(client.dispose);

        fakeVm.nextResponse = {'success': false};
        expect(await client.forceResolveWire('circuit_0', 'Logger'), isFalse);
      },
    );

    test(
      'getCircuits throws FormatException on invalid schema or non-string keys',
      () async {
        final client = VmCircuitryServiceClient(
          fakeVm,
          resolveIsolateId: () async => 'isolates/main_2',
        );
        addTearDown(client.dispose);

        fakeVm.nextResponse = const {};
        await expectLater(client.getCircuits(), throwsFormatException);

        fakeVm.nextResponse = {
          'circuits': [
            {123: 'bad'},
          ],
        };
        await expectLater(client.getCircuits(), throwsFormatException);

        fakeVm.nextResponse = {
          'circuits': ['not-a-map'],
        };
        await expectLater(client.getCircuits(), throwsFormatException);
      },
    );
  });
}
