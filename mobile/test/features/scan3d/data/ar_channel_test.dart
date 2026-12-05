import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/scan3d/data/ar_channel.dart';
import 'package:mobile/features/scan3d/domain/scan_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const method = MethodChannel('asf/ar');
  const events = MethodChannel('asf/ar/events');
  const codec = StandardMethodCodec();

  late PlatformArChannel channel;

  setUp(() => channel = PlatformArChannel());
  tearDown(() {
    messenger.setMockMethodCallHandler(method, null);
    messenger.setMockMethodCallHandler(events, null);
  });

  group('isSupported', () {
    test('parses support values', () async {
      messenger.setMockMethodCallHandler(
        method,
        (call) async => {'arcore': true, 'depth': false},
      );
      expect(
        await channel.isSupported(),
        const ArSupport(arcore: true, depth: false),
      );
    });

    test('MissingPluginException means unsupported', () async {
      messenger.setMockMethodCallHandler(method, null);
      expect(await channel.isSupported(), ArSupport.none);
    });

    test('PlatformException maps to ArFailure', () {
      messenger.setMockMethodCallHandler(
        method,
        (call) async => throw PlatformException(code: 'boom', message: 'bad'),
      );
      expect(
        channel.isSupported(),
        throwsA(isA<ArFailure>().having((e) => e.code, 'code', 'boom')),
      );
    });
  });

  group('scan', () {
    test('startScan and stopScan', () async {
      final calls = <String>[];
      messenger.setMockMethodCallHandler(method, (call) async {
        calls.add(call.method);
        if (call.method == 'stopScan') {
          return {'glbPath': '/a/b.glb', 'sizeBytes': 1234};
        }
        return null;
      });
      await channel.startScan();
      final result = await channel.stopScan();
      expect(calls, ['startScan', 'stopScan']);
      expect(result, const ScanResult(glbPath: '/a/b.glb', sizeBytes: 1234));
    });

    test('missing plugin throws unsupported failure', () {
      expect(
        channel.startScan(),
        throwsA(isA<ArFailure>().having((e) => e.code, 'code', 'unsupported')),
      );
    });

    test('PlatformException on stopScan maps to ArFailure', () {
      messenger.setMockMethodCallHandler(
        method,
        (call) async => throw PlatformException(code: 'export_failed'),
      );
      expect(
        channel.stopScan(),
        throwsA(
          isA<ArFailure>().having((e) => e.code, 'code', 'export_failed'),
        ),
      );
    });

    test('malformed stopScan result maps to ArFailure', () {
      messenger.setMockMethodCallHandler(
        method,
        (call) async => {'glbPath': 5},
      );
      expect(
        channel.stopScan(),
        throwsA(isA<ArFailure>().having((e) => e.code, 'code', 'malformed')),
      );
    });
  });

  group('poseEvents', () {
    void mockStream(void Function(Future<void> Function(Object?) send) body) {
      messenger.setMockMethodCallHandler(events, (call) async {
        if (call.method == 'listen') {
          body((data) async {
            await messenger.handlePlatformMessage(
              'asf/ar/events',
              data == null ? null : codec.encodeSuccessEnvelope(data),
              (_) {},
            );
          });
        }
        return null;
      });
    }

    test('parses events', () async {
      mockStream((send) {
        scheduleMicrotask(() async {
          await send({
            'offsetMs': 500,
            'x': 1,
            'y': 2.5,
            'z': -3.0,
            'trackingState': 'TRACKING',
            'pointCount': 42,
          });
        });
      });
      final first = await channel.poseEvents().first;
      expect(
        first,
        const ScanPoseEvent(
          offsetMs: 500,
          x: 1,
          y: 2.5,
          z: -3,
          trackingState: 'TRACKING',
          pointCount: 42,
        ),
      );
    });

    test('malformed event becomes ArFailure error', () async {
      mockStream((send) {
        scheduleMicrotask(() => send({'offsetMs': 'x'}));
      });
      expect(channel.poseEvents(), emitsError(isA<ArFailure>()));
    });

    test('missing plugin yields no events and no error', () async {
      messenger.setMockMethodCallHandler(events, null);
      final received = <Object>[];
      final sub = channel.poseEvents().listen(
        received.add,
        onError: received.add,
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await sub.cancel();
      expect(received, isEmpty);
    });
  });

  group('FakeArChannel', () {
    test('records calls and emits events', () async {
      final fake = FakeArChannel(
        support: const ArSupport(arcore: true, depth: true),
      );
      expect((await fake.isSupported()).depth, isTrue);
      await fake.startScan();
      expect(fake.scanning, isTrue);
      const event = ScanPoseEvent(
        offsetMs: 0,
        x: 0,
        y: 0,
        z: 0,
        trackingState: 'TRACKING',
        pointCount: 1,
      );
      final next = fake.poseEvents().first;
      fake.emit(event);
      expect(await next, event);
      await fake.stopScan();
      expect(fake.stopCalls, 1);
      await fake.close();
    });
  });
}
