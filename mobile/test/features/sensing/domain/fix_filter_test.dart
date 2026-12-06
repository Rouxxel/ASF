import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/sensing/data/location_service.dart';
import 'package:mobile/features/sensing/data/motion_service.dart';
import 'package:mobile/features/sensing/domain/fix_filter.dart';
import 'package:mobile/features/sensing/domain/position_smoother.dart';
import 'package:mobile/features/walk/domain/path_distance.dart';
import 'package:sensors_plus/sensors_plus.dart';

const double _lat0 = 52.52;
const double _lng0 = 13.405;
final DateTime _t0 = DateTime.utc(2026, 1, 1, 12);
const double _mPerDegLat = earthRadiusM * math.pi / 180;

/// A fix [east] and [north] meters from the origin, [seconds] after [_t0].
LocationFix _fix(
  double east,
  double north, {
  double seconds = 0,
  double accuracy = 5,
  double? speed,
  double? speedAccuracy,
}) => LocationFix(
  latitude: _lat0 + north / _mPerDegLat,
  longitude: _lng0 + east / (_mPerDegLat * math.cos(_lat0 * math.pi / 180)),
  accuracyMeters: accuracy,
  timestamp: _t0.add(Duration(microseconds: (seconds * 1e6).round())),
  speedMps: speed,
  speedAccuracyMps: speedAccuracy,
);

double _dist(LocationFix a, LocationFix b) => haversineDistanceM(
  (lat: a.latitude, lng: a.longitude),
  (lat: b.latitude, lng: b.longitude),
);

/// East and north meters of [fix] from the origin.
(double, double) _local(LocationFix fix) => (
  (fix.longitude - _lng0) * _mPerDegLat * math.cos(_lat0 * math.pi / 180),
  (fix.latitude - _lat0) * _mPerDegLat,
);

void main() {
  group('LocationFix', () {
    test('speed fields default to null so existing callers compile', () {
      final fix = LocationFix(
        latitude: 1,
        longitude: 2,
        accuracyMeters: 3,
        timestamp: _t0,
      );
      expect(fix.speedMps, isNull);
      expect(fix.speedAccuracyMps, isNull);
      expect(fix.dopplerSpeedMps, isNull);
    });

    test('dopplerSpeedMps needs a speed accuracy', () {
      expect(_fix(0, 0, speed: 3).dopplerSpeedMps, isNull);
      expect(_fix(0, 0, speed: 3, speedAccuracy: 0.5).dopplerSpeedMps, 3);
    });
  });

  group('SpeedGate', () {
    test('rejects a one-fix 50 m spike and accepts the true position', () {
      final gate = SpeedGate();
      expect(gate.check(_fix(0, 0)).accepted, isTrue);
      expect(gate.check(_fix(1, 0, seconds: 1)).accepted, isTrue);
      final spike = gate.check(_fix(51, 0, seconds: 2));
      expect(spike.accepted, isFalse);
      expect(gate.reference!.timestamp, _t0.add(const Duration(seconds: 1)));
      final back = gate.check(_fix(3, 0, seconds: 3));
      expect(back.accepted, isTrue);
      expect(gate.reference!.timestamp, _t0.add(const Duration(seconds: 3)));
    });

    test('steady walking at 1.4 m/s passes', () {
      final gate = SpeedGate();
      for (var i = 0; i < 60; i++) {
        final result = gate.check(_fix(1.4 * i, 0, seconds: i.toDouble()));
        expect(result.accepted, isTrue, reason: 'fix $i');
        if (i > 0) expect(result.impliedSpeedMps, closeTo(1.4, 0.01));
      }
    });

    test('cycling at 7 m/s passes, even with tight accuracy', () {
      final gate = SpeedGate();
      for (var i = 0; i < 60; i++) {
        final result = gate.check(
          _fix(7.0 * i, 0, seconds: i.toDouble(), accuracy: 1),
        );
        expect(result.accepted, isTrue, reason: 'fix $i');
      }
    });

    test('accuracy radii are allowed for: d - acc1 - acc2 > v * dt', () {
      final gate = SpeedGate(maxSpeedMps: 10);
      gate.check(_fix(0, 0, accuracy: 10));
      // 39 m in 1 s with 10 + 10 m radii: 19 m left, above 10 m/s * 1 s.
      expect(gate.check(_fix(39, 0, seconds: 1, accuracy: 10)).accepted, false);
      // 29 m: 9 m left, within the limit.
      expect(gate.check(_fix(29, 0, seconds: 1, accuracy: 10)).accepted, true);
    });

    test('Doppler speed is reported but never rejects a fix', () {
      final gate = SpeedGate();
      gate.check(_fix(0, 0));
      final result = gate.check(
        _fix(1, 0, seconds: 1, speed: 30, speedAccuracy: 1),
      );
      expect(result.accepted, isTrue);
      expect(result.dopplerSpeedMps, 30);
      expect(result.speedMps, 30);
      expect(result.impliedSpeedMps, closeTo(1, 0.01));
    });

    test('a higher limit lets train speeds through', () {
      final walking = SpeedGate();
      final vehicle = SpeedGate(maxSpeedMps: kVehicleMaxSpeedMps);
      walking.check(_fix(0, 0));
      vehicle.check(_fix(0, 0));
      final train = _fix(40, 0, seconds: 1);
      expect(walking.check(train).accepted, isFalse);
      expect(vehicle.check(train).accepted, isTrue);
    });

    test('reset accepts the next fix unconditionally', () {
      final gate = SpeedGate();
      gate.check(_fix(0, 0));
      expect(gate.check(_fix(500, 0, seconds: 1)).accepted, isFalse);
      gate.reset();
      expect(gate.reference, isNull);
      final first = gate.check(_fix(500, 0, seconds: 1));
      expect(first.accepted, isTrue);
      expect(first.impliedSpeedMps, isNull);
    });

    test('a jump with no elapsed time is judged by accuracy only', () {
      final gate = SpeedGate();
      gate.check(_fix(0, 0));
      expect(gate.check(_fix(8, 0)).accepted, isTrue);
      expect(gate.check(_fix(40, 0)).accepted, isFalse);
    });

    test('recovers from a bad first fix after 3 agreeing rejections', () {
      final gate = SpeedGate();
      expect(gate.check(_fix(500, 0)).accepted, isTrue);
      final results = [
        for (var i = 1; i <= 6; i++)
          gate.check(_fix(1.4 * i, 0, seconds: i.toDouble())),
      ];
      expect(results.map((r) => r.accepted), [
        false,
        false,
        true,
        true,
        true,
        true,
      ]);
      // Measured across the agreeing fixes, not from the bad reference.
      expect(results[2].impliedSpeedMps, closeTo(1.4, 0.01));
      expect(gate.reference!.timestamp, _t0.add(const Duration(seconds: 6)));
    });

    test('rejected fixes that disagree with each other stay rejected', () {
      final gate = SpeedGate();
      gate.check(_fix(0, 0));
      expect(gate.check(_fix(100, 0, seconds: 1)).accepted, isFalse);
      expect(gate.check(_fix(-100, 0, seconds: 2)).accepted, isFalse);
      expect(gate.check(_fix(0, 100, seconds: 3)).accepted, isFalse);
      expect(gate.check(_fix(100, 100, seconds: 4)).accepted, isFalse);
      expect(gate.reference!.timestamp, _t0);
      expect(gate.check(_fix(2, 0, seconds: 5)).accepted, isTrue);
    });

    test('recovery uses the latest 3 rejections, skipping an older spike', () {
      final gate = SpeedGate();
      gate.check(_fix(0, 0));
      expect(gate.check(_fix(-200, 0, seconds: 1)).accepted, isFalse);
      expect(gate.check(_fix(300, 0, seconds: 2)).accepted, isFalse);
      expect(gate.check(_fix(301, 0, seconds: 3)).accepted, isFalse);
      final recovered = gate.check(_fix(302, 0, seconds: 4));
      expect(recovered.accepted, isTrue);
      expect(recovered.impliedSpeedMps, closeTo(1, 0.01));
    });

    test('a fix more than 30 s after the last accepted one is accepted', () {
      final gate = SpeedGate();
      gate.check(_fix(0, 0));
      expect(gate.check(_fix(500, 0, seconds: 29)).accepted, isFalse);
      final late = gate.check(_fix(1000, 0, seconds: 31));
      expect(late.accepted, isTrue);
      expect(late.impliedSpeedMps, closeTo(1000 / 31, 0.1));
      expect(gate.reference!.timestamp, _t0.add(const Duration(seconds: 31)));
      expect(gate.check(_fix(1001, 0, seconds: 32)).accepted, isTrue);
    });

    test('reset also forgets pending rejections', () {
      final gate = SpeedGate();
      gate.check(_fix(0, 0));
      gate.check(_fix(300, 0, seconds: 1));
      gate.check(_fix(301, 0, seconds: 2));
      gate.reset();
      gate.check(_fix(0, 0, seconds: 3));
      expect(gate.check(_fix(302, 0, seconds: 4)).accepted, isFalse);
    });
  });

  group('StationaryFilter', () {
    test('while still, small jitter is pinned to the anchor', () {
      final filter = StationaryFilter();
      final anchor = filter.apply(_fix(0, 0, accuracy: 8), still: true);
      final rng = math.Random(7);
      for (var i = 1; i <= 30; i++) {
        final jitter = _fix(
          rng.nextDouble() * 20 - 10,
          rng.nextDouble() * 20 - 10,
          seconds: i.toDouble(),
          accuracy: 8,
        );
        final out = filter.apply(jitter, still: true);
        expect(out.latitude, anchor.latitude, reason: 'fix $i');
        expect(out.longitude, anchor.longitude, reason: 'fix $i');
        expect(out.timestamp, jitter.timestamp);
      }
    });

    test('a real 40 m move with motion breaks the anchor', () {
      final filter = StationaryFilter();
      filter.apply(_fix(0, 0), still: true);
      filter.apply(_fix(3, 2, seconds: 1), still: true);
      final moved = _fix(40, 0, seconds: 20);
      final out = filter.apply(moved, still: false);
      expect(out.latitude, moved.latitude);
      expect(out.longitude, moved.longitude);
      expect(filter.anchor, isNull);
      // Still again at the new place: a new anchor forms there.
      filter.apply(moved, still: true);
      final jitter = filter.apply(_fix(44, 3, seconds: 21), still: true);
      expect(_dist(jitter, moved), lessThan(0.01));
    });

    test('while still, a move beyond the radius re-anchors', () {
      final filter = StationaryFilter();
      filter.apply(_fix(0, 0, accuracy: 5), still: true);
      final far = _fix(30, 0, seconds: 1, accuracy: 5);
      final out = filter.apply(far, still: true);
      expect(_dist(out, far), lessThan(0.01));
      expect(filter.anchor, same(far));
    });

    test('the radius grows with a poor accuracy', () {
      final filter = StationaryFilter();
      filter.apply(_fix(0, 0), still: true);
      final out = filter.apply(
        _fix(25, 0, seconds: 1, accuracy: 30),
        still: true,
      );
      expect(_dist(out, _fix(0, 0)), lessThan(0.01));
    });

    test('reset drops the anchor', () {
      final filter = StationaryFilter();
      filter.apply(_fix(0, 0), still: true);
      filter.reset();
      expect(filter.anchor, isNull);
      final next = _fix(5, 0, seconds: 1);
      expect(_dist(filter.apply(next, still: true), next), lessThan(0.01));
    });
  });

  group('FixFilter', () {
    test('gate rejections yield no fix; accepted fixes are pinned', () {
      final filter = FixFilter();
      expect(filter.process(_fix(0, 0), still: true).fix, isNotNull);
      final spike = filter.process(_fix(60, 0, seconds: 1), still: true);
      expect(spike.accepted, isFalse);
      expect(spike.fix, isNull);
      final jitter = filter.process(_fix(4, 0, seconds: 2), still: true);
      expect(jitter.accepted, isTrue);
      expect(_dist(jitter.fix!, _fix(0, 0)), lessThan(0.01));
      expect(jitter.gate.impliedSpeedMps, closeTo(2, 0.01));
      filter.reset();
      expect(filter.gate.reference, isNull);
      expect(filter.stationary.anchor, isNull);
    });
  });

  group('PositionSmoother', () {
    test('stays within 5 m of a straight walk under 10 m noise', () {
      // 1.4 m/s heading east-north-east; each fix is displaced up to 10 m
      // in a random direction and reports 10 m accuracy.
      final rng = math.Random(42);
      final smoother = PositionSmoother();
      const ve = 1.4, vn = 0.7;
      final speed = math.sqrt(ve * ve + vn * vn);
      var worstFromLine = 0.0;
      var smoothedSquares = 0.0;
      var rawSquares = 0.0;
      // The first fixes start the filter (the first is passed through raw).
      const warmUp = 10;
      for (var i = 0; i < 120; i++) {
        final t = i.toDouble();
        final angle = rng.nextDouble() * 2 * math.pi;
        final radius = 10 * rng.nextDouble();
        final truth = _fix(ve * t, vn * t, seconds: t);
        final noisy = _fix(
          ve * t + radius * math.cos(angle),
          vn * t + radius * math.sin(angle),
          seconds: t,
          accuracy: 10,
        );
        final out = smoother.smooth(noisy);
        if (i < warmUp) continue;
        final (east, north) = _local(out);
        final fromLine = (east * vn - north * ve).abs() / speed;
        worstFromLine = math.max(worstFromLine, fromLine);
        smoothedSquares += math.pow(_dist(out, truth), 2);
        rawSquares += radius * radius;
      }
      expect(worstFromLine, lessThan(5));
      expect(smoothedSquares, lessThan(rawSquares / 4));
    });

    test('follows a right-angle turn within 5 m', () {
      final smoother = PositionSmoother();
      var worst = 0.0;
      for (var i = 0; i < 120; i++) {
        final t = i.toDouble();
        final onFirstLeg = t <= 60;
        final out = smoother.smooth(
          _fix(
            onFirstLeg ? 1.4 * t : 84,
            onFirstLeg ? 0 : 1.4 * (t - 60),
            seconds: t,
            accuracy: 10,
          ),
        );
        final (east, north) = _local(out);
        final toFirstLeg = east <= 84
            ? north.abs()
            : math.sqrt(math.pow(east - 84, 2) + north * north);
        final toSecondLeg = north >= 0
            ? (east - 84).abs()
            : math.sqrt(math.pow(east - 84, 2) + north * north);
        worst = math.max(worst, math.min(toFirstLeg, toSecondLeg));
      }
      expect(worst, lessThan(5));
    });

    test('keeps accuracy, timestamp and speed of the raw fix', () {
      final smoother = PositionSmoother();
      smoother.smooth(_fix(0, 0));
      final raw = _fix(
        3,
        0,
        seconds: 1,
        accuracy: 7,
        speed: 2,
        speedAccuracy: 1,
      );
      final out = smoother.smooth(raw);
      expect(out.accuracyMeters, 7);
      expect(out.timestamp, raw.timestamp);
      expect(out.speedMps, 2);
      expect(out.speedAccuracyMps, 1);
    });

    test('restarts at the new fix after a gap over 10 s', () {
      final smoother = PositionSmoother();
      for (var i = 0; i < 5; i++) {
        smoother.smooth(_fix(0, 0, seconds: i.toDouble()));
      }
      final after = _fix(200, 0, seconds: 15);
      expect(_dist(smoother.smooth(after), after), lessThan(0.01));
    });

    test('reset returns the next fix unchanged', () {
      final smoother = PositionSmoother();
      smoother.smooth(_fix(0, 0));
      smoother.reset();
      final next = _fix(50, 0, seconds: 1);
      expect(_dist(smoother.smooth(next), next), lessThan(0.01));
    });
  });

  group('StillnessDetector', () {
    test('still only after a full quiet window', () {
      final detector = StillnessDetector();
      final results = <bool>[
        for (var i = 0; i <= 10; i++)
          detector.add(
            0.05,
            0.02,
            0.01,
            _t0.add(Duration(milliseconds: 200 * i)),
          ),
      ];
      expect(results.take(10), everyElement(isFalse));
      expect(results.last, isTrue);
    });

    test('movement in the window breaks stillness until it leaves', () {
      final detector = StillnessDetector();
      var ms = 0;
      bool add(double a) {
        ms += 200;
        return detector.add(a, 0, 0, _t0.add(Duration(milliseconds: ms)));
      }

      for (var i = 0; i < 12; i++) {
        add(0.02);
      }
      expect(add(0.02), isTrue);
      expect(add(2.0), isFalse);
      final after = [for (var i = 0; i < 12; i++) add(0.02)];
      expect(after.first, isFalse);
      expect(after.last, isTrue);
    });
  });

  group('MotionService', () {
    test('SensorsMotionService emits distinct stillness values', () async {
      final controller = StreamController<UserAccelerometerEvent>();
      final service = SensorsMotionService(
        accelerometer: () => controller.stream,
      );
      final values = <bool>[];
      final done = service.still.forEach(values.add);
      for (var i = 0; i <= 15; i++) {
        controller.add(
          UserAccelerometerEvent(
            0.01,
            0,
            0,
            _t0.add(Duration(milliseconds: 200 * i)),
          ),
        );
      }
      controller.add(
        UserAccelerometerEvent(3, 0, 0, _t0.add(const Duration(seconds: 4))),
      );
      unawaited(controller.close());
      await done;
      expect(values, [false, true, false]);
    });

    test('a sensor error reports moving', () async {
      final service = SensorsMotionService(
        accelerometer: () => Stream.error(UnsupportedError('no sensor')),
      );
      expect(await service.still.toList(), [false]);
    });

    test(
      'FakeMotionService replays the current value to new listeners',
      () async {
        final fake = FakeMotionService(true);
        final first = await fake.still.first;
        expect(first, isTrue);
        final values = <bool>[];
        final sub = fake.still.listen(values.add);
        await Future<void>.delayed(Duration.zero);
        fake.setStill(false);
        await Future<void>.delayed(Duration.zero);
        expect(values, [true, false]);
        await sub.cancel();
        await fake.close();
      },
    );
  });
}
