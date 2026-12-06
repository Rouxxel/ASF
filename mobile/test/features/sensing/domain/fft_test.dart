import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/services/permission_service.dart';
import 'package:mobile/features/sensing/data/audio_level_service.dart';
import 'package:mobile/features/sensing/data/audio_providers.dart';
import 'package:mobile/features/sensing/data/pcm_source.dart';
import 'package:mobile/features/sensing/data/visualizer_providers.dart';
import 'package:mobile/features/sensing/domain/band_levels.dart';
import 'package:mobile/features/sensing/domain/fft.dart';

class GrantedPermissions implements PermissionService {
  @override
  Future<bool> isGranted(AppPermission permission) async => true;

  @override
  Future<bool> request(AppPermission permission) async => true;

  @override
  Future<bool> openSettings() async => true;
}

class ListSource implements AudioLevelSource {
  final StreamController<DbSample> controller = StreamController<DbSample>();

  @override
  Stream<DbSample> samples() => controller.stream;
}

List<double> sineWave(
  int length, {
  required double hz,
  int sampleRate = 44100,
  double amplitude = 0.05,
}) => List.generate(
  length,
  (i) => amplitude * math.sin(2 * math.pi * hz * i / sampleRate),
);

int argMax(List<double> values) {
  var best = 0;
  for (var i = 1; i < values.length; i++) {
    if (values[i] > values[best]) best = i;
  }
  return best;
}

/// Reference O(n^2) DFT.
(List<double>, List<double>) naiveDft(List<double> re, List<double> im) {
  final n = re.length;
  final outRe = List<double>.filled(n, 0);
  final outIm = List<double>.filled(n, 0);
  for (var k = 0; k < n; k++) {
    for (var t = 0; t < n; t++) {
      final angle = -2 * math.pi * k * t / n;
      outRe[k] += re[t] * math.cos(angle) - im[t] * math.sin(angle);
      outIm[k] += re[t] * math.sin(angle) + im[t] * math.cos(angle);
    }
  }
  return (outRe, outIm);
}

void main() {
  group('fftInPlace', () {
    test('matches a naive DFT on random input', () {
      final random = math.Random(7);
      for (final n in [1, 2, 8, 64, 256]) {
        final re = List.generate(n, (_) => random.nextDouble() * 2 - 1);
        final im = List.generate(n, (_) => random.nextDouble() * 2 - 1);
        final (expectedRe, expectedIm) = naiveDft(re, im);

        final real = Float64List.fromList(re);
        final imag = Float64List.fromList(im);
        fftInPlace(real, imag);

        for (var k = 0; k < n; k++) {
          expect(real[k], closeTo(expectedRe[k], 1e-9), reason: 'n=$n k=$k');
          expect(imag[k], closeTo(expectedIm[k], 1e-9), reason: 'n=$n k=$k');
        }
      }
    });

    test('a unit impulse transforms to a flat spectrum', () {
      final real = Float64List(1024)..[0] = 1;
      final imag = Float64List(1024);

      fftInPlace(real, imag);

      for (var k = 0; k < 1024; k++) {
        expect(real[k], closeTo(1, 1e-12));
        expect(imag[k], closeTo(0, 1e-12));
      }
    });

    test('rejects lengths that are not a power of two or do not match', () {
      expect(
        () => fftInPlace(Float64List(6), Float64List(6)),
        throwsArgumentError,
      );
      expect(
        () => fftInPlace(Float64List(8), Float64List(4)),
        throwsArgumentError,
      );
    });
  });

  group('hannWindow', () {
    test('is zero at both ends, one in the middle and symmetric', () {
      final window = hannWindow(1025);

      expect(window.first, closeTo(0, 1e-12));
      expect(window.last, closeTo(0, 1e-12));
      expect(window[512], closeTo(1, 1e-12));
      for (var i = 0; i < 1025; i++) {
        expect(window[i], closeTo(window[1024 - i], 1e-12));
      }
    });
  });

  group('BandAnalyzer', () {
    test('has 24 log-spaced bands from 60 Hz to 16 kHz', () {
      final edges = BandAnalyzer.bandEdges;

      expect(edges, hasLength(25));
      expect(edges.first, closeTo(60, 1e-9));
      expect(edges.last, closeTo(16000, 1e-6));
      final ratio = edges[1] / edges[0];
      for (var i = 1; i < edges.length; i++) {
        expect(edges[i] / edges[i - 1], closeTo(ratio, 1e-9));
      }
      expect(BandAnalyzer.bandIndexOf(60), 0);
      expect(BandAnalyzer.bandIndexOf(16000), 23);
      expect(BandAnalyzer.bandIndexOf(59), isNull);
      expect(BandAnalyzer.bandIndexOf(16001), isNull);
    });

    test('a 1 kHz sine puts the maximum in the band containing 1 kHz', () {
      final band = BandAnalyzer.bandIndexOf(1000)!;
      expect(BandAnalyzer.bandEdges[band], lessThanOrEqualTo(1000));
      expect(BandAnalyzer.bandEdges[band + 1], greaterThan(1000));

      for (final rate in [44100, 48000, 16000]) {
        final levels = BandAnalyzer().analyze(
          sineWave(1024, hz: 1000, sampleRate: rate),
          rate,
        );

        expect(levels, hasLength(24));
        expect(argMax(levels), band, reason: 'sample rate $rate');
        expect(levels[band], greaterThan(0.5));
        expect(levels[band], lessThan(1));
      }
    });

    test('other tones peak in their own band', () {
      final analyzer = BandAnalyzer();
      for (final hz in [250.0, 3000.0, 8000.0]) {
        final levels = analyzer.analyze(sineWave(1024, hz: hz), 44100);

        expect(argMax(levels), BandAnalyzer.bandIndexOf(hz), reason: '$hz Hz');
      }
    });

    test('silence gives all bands near 0', () {
      final levels = BandAnalyzer().analyze(List.filled(1024, 0.0), 44100);

      expect(levels, hasLength(24));
      for (final level in levels) {
        expect(level, closeTo(0, 1e-9));
      }
    });

    test('very quiet noise stays near 0', () {
      final random = math.Random(3);
      final noise = List.generate(
        1024,
        (_) => (random.nextDouble() - 0.5) * 1e-5,
      );

      final levels = BandAnalyzer().analyze(noise, 44100);

      for (final level in levels) {
        expect(level, lessThan(0.05));
      }
    });

    test('levels stay within 0..1 for a full-scale square wave', () {
      final square = List.generate(1024, (i) => (i ~/ 8).isEven ? 1.0 : -1.0);

      final levels = BandAnalyzer().analyze(square, 44100);

      for (final level in levels) {
        expect(level, inInclusiveRange(0, 1));
      }
    });

    test('bands above the Nyquist frequency are 0', () {
      final levels = BandAnalyzer().analyze(
        sineWave(1024, hz: 1000, sampleRate: 8000),
        8000,
      );

      for (var band = 0; band < 24; band++) {
        if (BandAnalyzer.bandEdges[band] >= 4000) {
          expect(levels[band], 0, reason: 'band $band');
        }
      }
      expect(argMax(levels), BandAnalyzer.bandIndexOf(1000));
    });

    test('does not modify the input and rejects other block sizes', () {
      final input = sineWave(1024, hz: 440);
      final copy = [...input];

      BandAnalyzer().analyze(input, 44100);

      expect(input, copy);
      expect(
        () => BandAnalyzer().analyze(List.filled(512, 0.0), 44100),
        throwsArgumentError,
      );
    });
  });

  group('LevelHistory', () {
    test('keeps exactly 24 values, newest last', () {
      final history = LevelHistory();
      expect(history.values, List.filled(24, 0.0));

      for (var i = 1; i <= 30; i++) {
        history.add(i / 100);
        expect(history.values, hasLength(24));
        expect(history.values.last, i / 100);
      }
      expect(history.values.first, 7 / 100);
    });

    test('normalizes 30..100 dB to 0..1', () {
      expect(normalizeLevelHistoryDb(30), 0);
      expect(normalizeLevelHistoryDb(65), closeTo(0.5, 1e-12));
      expect(normalizeLevelHistoryDb(100), 1);
      expect(normalizeLevelHistoryDb(10), 0);
      expect(normalizeLevelHistoryDb(130), 1);
      expect(normalizeLevelHistoryDb(double.nan), 0);
      expect(normalizeLevelHistoryDb(double.negativeInfinity), 0);
    });
  });

  group('spectrumBandsProvider', () {
    late StreamController<List<double>> platform;
    late PcmFrameSource source;
    late ProviderContainer container;
    late List<List<double>> updates;
    StreamSubscription<PcmFrame>? capture;

    void setUpContainer(Duration interval) {
      platform = StreamController<List<double>>();
      source = PcmFrameSource(open: () => platform.stream);
      container = ProviderContainer(
        overrides: [
          pcmFrameSourceProvider.overrideWithValue(source),
          visualizerUpdateIntervalProvider.overrideWithValue(interval),
        ],
      );
      updates = [];
      container.listen<List<double>>(
        spectrumBandsProvider,
        (_, next) => updates.add(next),
      );
      capture = source.capture().listen((_) {});
    }

    tearDown(() async {
      await capture?.cancel();
      container.dispose();
      await source.dispose();
    });

    test('starts with 24 zero bands', () {
      setUpContainer(Duration.zero);

      expect(container.read(spectrumBandsProvider), List.filled(24, 0.0));
    });

    test('splits a 6400-sample frame into blocks and peaks at 1 kHz', () async {
      setUpContainer(Duration.zero);

      platform.add(sineWave(6400, hz: 1000));
      await pumpEventQueue();

      expect(updates, hasLength(1));
      final bands = container.read(spectrumBandsProvider);
      expect(bands, hasLength(24));
      expect(argMax(bands), BandAnalyzer.bandIndexOf(1000));
    });

    test('carries leftover samples over to the next frame', () async {
      setUpContainer(Duration.zero);
      final wave = sineWave(1024, hz: 1000);

      platform.add(wave.sublist(0, 600));
      await pumpEventQueue();
      expect(updates, isEmpty);

      platform.add(wave.sublist(600));
      await pumpEventQueue();
      expect(updates, hasLength(1));
      expect(argMax(updates.single), BandAnalyzer.bandIndexOf(1000));
    });

    test('silent frames give all bands near 0', () async {
      setUpContainer(Duration.zero);

      platform.add(List.filled(2048, 0.0));
      await pumpEventQueue();

      expect(updates, hasLength(1));
      for (final level in container.read(spectrumBandsProvider)) {
        expect(level, closeTo(0, 1e-9));
      }
    });

    test('updates at most once per interval', () async {
      setUpContainer(const Duration(hours: 1));

      platform.add(sineWave(1024, hz: 1000));
      await pumpEventQueue();
      platform.add(sineWave(1024, hz: 3000));
      await pumpEventQueue();

      expect(updates, hasLength(1));
      expect(argMax(updates.single), BandAnalyzer.bandIndexOf(1000));
    });
  });

  group('levelHistoryProvider', () {
    test('keeps the last 24 normalized Leq values, newest last', () async {
      final levelSource = ListSource();
      final service = AudioLevelService(
        source: levelSource,
        permissions: GrantedPermissions(),
      );
      final container = ProviderContainer(
        overrides: [
          audioLevelServiceProvider.overrideWithValue(service),
          visualizerUpdateIntervalProvider.overrideWithValue(Duration.zero),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await service.dispose();
      });
      container.listen<List<double>>(levelHistoryProvider, (_, _) {});
      expect(container.read(levelHistoryProvider), List.filled(24, 0.0));

      await service.start();
      // Samples 5 s apart, so each window holds one sample and Leq equals it.
      final t0 = DateTime(2025, 1, 1, 12);
      for (var i = 0; i < 30; i++) {
        levelSource.controller.add(
          DbSample(
            timestamp: t0.add(Duration(seconds: 5 * i)),
            db: 40.0 + i,
          ),
        );
      }
      await pumpEventQueue();

      final history = container.read(levelHistoryProvider);
      expect(history, hasLength(24));
      expect(history.last, closeTo(normalizeLevelHistoryDb(69), 1e-9));
      expect(history.first, closeTo(normalizeLevelHistoryDb(46), 1e-9));
      for (var i = 1; i < history.length; i++) {
        expect(history[i], greaterThan(history[i - 1]));
      }
    });
  });
}
