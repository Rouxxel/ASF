import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/walk/data/walk_notification_channel.dart';

const _method = MethodChannel('asf/walk_notification');
const _events = EventChannel('asf/walk_notification/actions');

const _snapshot = WalkNotificationSnapshot(
  status: WalkNotificationStatus.running,
  elapsed: Duration(minutes: 2, seconds: 5, milliseconds: 250),
  leqDb: 55.5,
  nowDb: 61.25,
  saved: 12,
  rejected: 3,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    messenger.setMockMethodCallHandler(_method, null);
    messenger.setMockStreamHandler(_events, null);
  });

  group('WalkNotificationSnapshot', () {
    test('toMap matches the channel contract', () {
      expect(_snapshot.toMap(), {
        'status': 'running',
        'elapsedMs': 125250,
        'leqDb': 55.5,
        'nowDb': 61.25,
        'saved': 12,
        'rejected': 3,
      });
    });

    test('status names match the contract', () {
      String statusOf(WalkNotificationStatus s) =>
          WalkNotificationSnapshot(
                status: s,
                elapsed: Duration.zero,
              ).toMap()['status']!
              as String;
      expect(statusOf(WalkNotificationStatus.running), 'running');
      expect(statusOf(WalkNotificationStatus.paused), 'paused');
      expect(statusOf(WalkNotificationStatus.pausedVehicle), 'pausedVehicle');
      expect(
        statusOf(WalkNotificationStatus.pausedLowBattery),
        'pausedLowBattery',
      );
    });

    test('null, NaN and infinite dB are sent as null', () {
      for (final db in [null, double.nan, double.infinity, -double.infinity]) {
        final map = WalkNotificationSnapshot(
          status: WalkNotificationStatus.paused,
          elapsed: Duration.zero,
          leqDb: db,
          nowDb: db,
        ).toMap();
        expect(map.keys, [
          'status',
          'elapsedMs',
          'leqDb',
          'nowDb',
          'saved',
          'rejected',
        ]);
        expect(map['leqDb'], isNull, reason: '$db');
        expect(map['nowDb'], isNull, reason: '$db');
        expect(map['saved'], 0);
        expect(map['rejected'], 0);
      }
    });

    test('has value equality', () {
      const same = WalkNotificationSnapshot(
        status: WalkNotificationStatus.running,
        elapsed: Duration(minutes: 2, seconds: 5, milliseconds: 250),
        leqDb: 55.5,
        nowDb: 61.25,
        saved: 12,
        rejected: 3,
      );
      expect(same, _snapshot);
      expect(same.hashCode, _snapshot.hashCode);
      expect(
        const WalkNotificationSnapshot(
          status: WalkNotificationStatus.paused,
          elapsed: Duration.zero,
        ),
        isNot(
          const WalkNotificationSnapshot(
            status: WalkNotificationStatus.running,
            elapsed: Duration.zero,
          ),
        ),
      );
      const nan = WalkNotificationSnapshot(
        status: WalkNotificationStatus.running,
        elapsed: Duration.zero,
        nowDb: double.nan,
      );
      expect(nan, nan);
    });
  });

  group('MethodWalkNotificationChannel', () {
    late List<MethodCall> calls;

    void handle(Future<Object?>? Function(MethodCall call) handler) {
      calls = [];
      messenger.setMockMethodCallHandler(_method, (call) {
        calls.add(call);
        return handler(call);
      });
    }

    test('start, update and stop send the contract calls', () async {
      handle((call) async => call.method == 'start' ? true : null);
      final channel = MethodWalkNotificationChannel();

      expect(await channel.start(_snapshot), isTrue);
      await channel.update(_snapshot);
      await channel.stop();

      expect(calls.map((c) => c.method), ['start', 'update', 'stop']);
      expect(calls[0].arguments, _snapshot.toMap());
      expect(calls[1].arguments, _snapshot.toMap());
      expect(calls[2].arguments, isNull);
    });

    test('start returns false when the platform says so', () async {
      handle((call) async => false);
      expect(await MethodWalkNotificationChannel().start(_snapshot), isFalse);
    });

    test('start returns false on PlatformException', () async {
      handle((call) async => throw PlatformException(code: 'denied'));
      expect(await MethodWalkNotificationChannel().start(_snapshot), isFalse);
    });

    test('start returns false on MissingPluginException', () async {
      // No handler registered: the channel reports a missing plugin.
      expect(await MethodWalkNotificationChannel().start(_snapshot), isFalse);
    });

    test('start returns false on explicit MissingPluginException', () async {
      handle((call) async => throw MissingPluginException());
      expect(await MethodWalkNotificationChannel().start(_snapshot), isFalse);
    });

    test('update and stop never throw', () async {
      final channel = MethodWalkNotificationChannel();
      // Missing plugin.
      await expectLater(channel.update(_snapshot), completes);
      await expectLater(channel.stop(), completes);

      handle((call) async => throw PlatformException(code: 'boom'));
      await expectLater(channel.update(_snapshot), completes);
      await expectLater(channel.stop(), completes);
      await expectLater(channel.stop(), completes);
      expect(calls.map((c) => c.method), ['update', 'stop', 'stop']);

      handle((call) async => throw MissingPluginException());
      await expectLater(channel.update(_snapshot), completes);
      await expectLater(channel.stop(), completes);
    });

    test('events map known actions and ignore unknown values', () async {
      messenger.setMockStreamHandler(
        _events,
        MockStreamHandler.inline(
          onListen: (arguments, sink) {
            for (final value in <Object?>[
              'pause',
              'bogus',
              'resume',
              42,
              null,
              'stop',
              'PAUSE',
              'open',
            ]) {
              sink.success(value);
            }
            sink.endOfStream();
          },
        ),
      );

      final events = await MethodWalkNotificationChannel().events.toList();

      expect(events, [
        WalkNotificationEvent.pause,
        WalkNotificationEvent.resume,
        WalkNotificationEvent.stop,
        WalkNotificationEvent.open,
      ]);
    });
  });

  group('FakeWalkNotificationChannel', () {
    test('records calls and emits events', () async {
      final fake = FakeWalkNotificationChannel(startResult: false);
      addTearDown(fake.close);

      expect(await fake.start(_snapshot), isFalse);
      expect(fake.showing, isFalse);
      fake.startResult = true;
      expect(await fake.start(_snapshot), isTrue);
      expect(fake.showing, isTrue);
      await fake.update(_snapshot);
      await fake.stop();

      expect(fake.started, [_snapshot, _snapshot]);
      expect(fake.updates, [_snapshot]);
      expect(fake.stopCalls, 1);
      expect(fake.showing, isFalse);

      final received = <WalkNotificationEvent>[];
      final sub = fake.events.listen(received.add);
      fake.emit(WalkNotificationEvent.stop);
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();
      expect(received, [WalkNotificationEvent.stop]);
    });
  });

  test('provider defaults to the method channel and can be overridden', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(
      container.read(walkNotificationChannelProvider),
      isA<MethodWalkNotificationChannel>(),
    );

    final fake = FakeWalkNotificationChannel();
    final overridden = ProviderContainer(
      overrides: [walkNotificationChannelProvider.overrideWithValue(fake)],
    );
    addTearDown(overridden.dispose);
    expect(overridden.read(walkNotificationChannelProvider), same(fake));
  });
}
