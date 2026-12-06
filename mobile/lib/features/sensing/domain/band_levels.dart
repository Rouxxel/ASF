import 'dart:math' as math;
import 'dart:typed_data';

import 'fft.dart';

/// Turns 1024-sample PCM blocks into [bandCount] log-spaced frequency bands
/// between [minHz] and [maxHz], each normalized to 0..1 for display.
///
/// Each block is multiplied by a Hann window and transformed with
/// [fftInPlace]. A band's level is the loudest FFT bin inside it, converted to
/// dB relative to a full-scale sine (dBFS) and mapped linearly from [floorDb]
/// (0) to [ceilingDb] (1). Silence gives 0 in every band.
///
/// The analyzer reuses its scratch buffers, so one instance must not be used
/// from two places at once. Values are for display only.
class BandAnalyzer {
  BandAnalyzer();

  /// Samples per analysed block.
  static const int blockSize = 1024;

  /// Number of output bands.
  static const int bandCount = 24;

  /// Lower edge of the first band, in Hz.
  static const double minHz = 60;

  /// Upper edge of the last band, in Hz.
  static const double maxHz = 16000;

  /// dBFS shown as an empty band.
  static const double floorDb = -80;

  /// dBFS shown as a full band.
  static const double ceilingDb = -10;

  /// Band edges in Hz: `bandCount + 1` log-spaced values from [minHz] to
  /// [maxHz]. Band `i` covers `edges[i]` (inclusive) to `edges[i + 1]`.
  static final List<double> bandEdges = List.unmodifiable([
    for (var i = 0; i <= bandCount; i++)
      minHz * math.pow(maxHz / minHz, i / bandCount),
  ]);

  /// Index of the band containing [hz], or null outside [minHz]..[maxHz].
  static int? bandIndexOf(double hz) {
    if (hz < minHz || hz > maxHz) return null;
    for (var i = 0; i < bandCount; i++) {
      if (hz < bandEdges[i + 1]) return i;
    }
    return bandCount - 1;
  }

  final Float64List _window = hannWindow(blockSize);
  final Float64List _real = Float64List(blockSize);
  final Float64List _imag = Float64List(blockSize);
  int? _rangesRate;
  List<(int, int)> _ranges = const [];

  /// Band levels (0..1, [bandCount] values) of one block of exactly
  /// [blockSize] samples in -1..1 recorded at [sampleRate] Hz.
  ///
  /// Bands above the Nyquist frequency are 0. [samples] is not modified.
  Float64List analyze(List<double> samples, int sampleRate) {
    if (samples.length != blockSize) {
      throw ArgumentError.value(
        samples.length,
        'samples.length',
        'must be $blockSize',
      );
    }
    if (sampleRate <= 0) {
      throw ArgumentError.value(sampleRate, 'sampleRate', 'must be positive');
    }

    for (var i = 0; i < blockSize; i++) {
      _real[i] = samples[i] * _window[i];
      _imag[i] = 0;
    }
    fftInPlace(_real, _imag);

    // A full-scale sine centered on a bin has magnitude N / 4 with a Hann
    // window (N / 2 times the window's coherent gain of 0.5).
    const fullScale = blockSize / 4;
    final levels = Float64List(bandCount);
    final ranges = _binRanges(sampleRate);
    for (var band = 0; band < bandCount; band++) {
      final (start, end) = ranges[band];
      var peak = 0.0;
      for (var bin = start; bin < end; bin++) {
        final power = _real[bin] * _real[bin] + _imag[bin] * _imag[bin];
        if (power > peak) peak = power;
      }
      if (peak <= 0) continue;
      final db = 10 * math.log(peak / (fullScale * fullScale)) * math.log10e;
      levels[band] = ((db - floorDb) / (ceilingDb - floorDb)).clamp(0.0, 1.0);
    }
    return levels;
  }

  /// FFT bin range `[start, end)` of every band at [sampleRate]. Bins are
  /// assigned by rounding the band edges. A band narrower than one bin (the
  /// lowest bands) still reads one bin, which it may share with a neighbour.
  List<(int, int)> _binRanges(int sampleRate) {
    if (_rangesRate == sampleRate) return _ranges;
    const nyquistBin = blockSize ~/ 2;
    final binHz = sampleRate / blockSize;
    _ranges = [
      for (var band = 0; band < bandCount; band++)
        _range(
          (bandEdges[band] / binHz).round(),
          (bandEdges[band + 1] / binHz).round(),
          nyquistBin,
        ),
    ];
    _rangesRate = sampleRate;
    return _ranges;
  }

  static (int, int) _range(int start, int end, int nyquistBin) {
    final first = math.max(1, start);
    if (first >= nyquistBin) return (nyquistBin, nyquistBin);
    return (first, math.min(nyquistBin, math.max(first + 1, end)));
  }
}
