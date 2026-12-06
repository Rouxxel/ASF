import 'dart:math' as math;
import 'dart:typed_data';

/// Whether [n] is a power of two greater than zero.
bool isPowerOfTwo(int n) => n > 0 && (n & (n - 1)) == 0;

/// Symmetric Hann window of [length] coefficients:
/// `w[i] = 0.5 * (1 - cos(2 * pi * i / (length - 1)))`.
///
/// The first and last coefficients are 0. A window of length 1 is `[1]`.
Float64List hannWindow(int length) {
  if (length < 1) {
    throw ArgumentError.value(length, 'length', 'must be at least 1');
  }
  final window = Float64List(length);
  if (length == 1) {
    window[0] = 1;
    return window;
  }
  final step = 2 * math.pi / (length - 1);
  for (var i = 0; i < length; i++) {
    window[i] = 0.5 * (1 - math.cos(step * i));
  }
  return window;
}

/// In-place iterative radix-2 Cooley-Tukey FFT.
///
/// [real] and [imag] hold the input signal and are overwritten with its
/// discrete Fourier transform `X[k] = sum(x[n] * e^(-2 * pi * i * k * n / N))`.
/// Both must have the same power-of-two length.
void fftInPlace(Float64List real, Float64List imag) {
  final n = real.length;
  if (imag.length != n) {
    throw ArgumentError('real and imag must have the same length');
  }
  if (!isPowerOfTwo(n)) {
    throw ArgumentError.value(n, 'length', 'must be a power of two');
  }

  // Bit-reversal permutation.
  for (var i = 1, j = 0; i < n; i++) {
    var bit = n >> 1;
    for (; (j & bit) != 0; bit >>= 1) {
      j ^= bit;
    }
    j ^= bit;
    if (i < j) {
      final tr = real[i];
      real[i] = real[j];
      real[j] = tr;
      final ti = imag[i];
      imag[i] = imag[j];
      imag[j] = ti;
    }
  }

  // Butterflies.
  for (var size = 2; size <= n; size <<= 1) {
    final half = size >> 1;
    final angle = -2 * math.pi / size;
    final stepRe = math.cos(angle);
    final stepIm = math.sin(angle);
    for (var start = 0; start < n; start += size) {
      var wRe = 1.0;
      var wIm = 0.0;
      for (var k = 0; k < half; k++) {
        final a = start + k;
        final b = a + half;
        final tRe = wRe * real[b] - wIm * imag[b];
        final tIm = wRe * imag[b] + wIm * real[b];
        real[b] = real[a] - tRe;
        imag[b] = imag[a] - tIm;
        real[a] += tRe;
        imag[a] += tIm;
        final nextRe = wRe * stepRe - wIm * stepIm;
        wIm = wRe * stepIm + wIm * stepRe;
        wRe = nextRe;
      }
    }
  }
}
