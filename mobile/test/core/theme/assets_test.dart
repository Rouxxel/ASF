import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/splash/splash_intro.dart';

const _actions = ['filters', 'walk', 'pin', 'scan', 'storage', 'settings'];

final _orbs = [
  for (final state in ['off', 'on'])
    for (final action in _actions) 'assets/images/orb_${state}_$action.png',
];

const _mark = 'assets/images/asf_mark.png';
const _badge = 'assets/images/asf_badge.png';

final _images = [
  ..._orbs,
  'assets/images/bckgrnd_vertical.webp',
  'assets/images/bckgrnd_horizontal.webp',
  'assets/images/asf_init_icon.png',
  _mark,
  _badge,
];

Future<ui.Image> _decode(String key) async {
  final data = await rootBundle.load(key);
  final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
  final frame = await codec.getNextFrame();
  codec.dispose();
  return frame.image;
}

/// Decoded straight (non-premultiplied) RGBA pixels with an alpha lookup.
class _Pixels {
  _Pixels(this.width, this.height, this.bytes);

  final int width;
  final int height;
  final ByteData bytes;

  int alpha(int x, int y) => bytes.getUint8((y * width + x) * 4 + 3);

  /// Alpha of every pixel on the outer one-pixel border.
  List<int> borderAlphas() => [
    for (var x = 0; x < width; x++) ...[alpha(x, 0), alpha(x, height - 1)],
    for (var y = 1; y < height - 1; y++) ...[alpha(0, y), alpha(width - 1, y)],
  ];

  /// Fraction of pixels inside the inscribed circle (radius scaled by
  /// [radiusFactor]) whose alpha is below [threshold].
  double transparentFractionInsideCircle(double radiusFactor, int threshold) {
    final cx = (width - 1) / 2;
    final cy = (height - 1) / 2;
    final r = width / 2 * radiusFactor;
    var inside = 0;
    var clear = 0;
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final dx = x - cx;
        final dy = y - cy;
        if (dx * dx + dy * dy > r * r) continue;
        inside++;
        if (alpha(x, y) < threshold) clear++;
      }
    }
    return clear / inside;
  }
}

Future<_Pixels> _pixels(String key) async {
  final image = await _decode(key);
  final bytes = (await image.toByteData(
    format: ui.ImageByteFormat.rawStraightRgba,
  ))!;
  final pixels = _Pixels(image.width, image.height, bytes);
  image.dispose();
  return pixels;
}

Future<List<int>> _cornerAlphas(ui.Image image) async {
  final bytes = (await image.toByteData())!;
  int alpha(int x, int y) => bytes.getUint8((y * image.width + x) * 4 + 3);
  final w = image.width - 1;
  final h = image.height - 1;
  return [alpha(0, 0), alpha(w, 0), alpha(0, h), alpha(w, h)];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every generated image is declared in the asset manifest', () async {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    final declared = manifest
        .listAssets()
        .where((a) => a.startsWith('assets/images/'))
        .toSet();
    expect(declared, _images.toSet());
  });

  test('every image loads and decodes through rootBundle', () async {
    for (final key in _images) {
      final image = await _decode(key);
      expect(image.width, greaterThan(0), reason: key);
      image.dispose();
    }
  });

  test('orbs are square with transparent corners', () async {
    for (final key in _orbs) {
      final image = await _decode(key);
      expect(image.width, image.height, reason: key);
      expect(await _cornerAlphas(image), [0, 0, 0, 0], reason: key);
      image.dispose();
    }
  });

  test('brand images have the documented sizes', () async {
    final icon = await _decode('assets/images/asf_init_icon.png');
    expect([icon.width, icon.height], [1024, 1024]);
    icon.dispose();

    final mark = await _decode(_mark);
    expect([mark.width, mark.height], [1024, 1024]);
    mark.dispose();

    final badge = await _decode(_badge);
    expect([badge.width, badge.height], [256, 256]);
    badge.dispose();
  });

  test('the brand mark and badge are transparent along the border', () async {
    for (final key in [_mark, _badge]) {
      final pixels = await _pixels(key);
      final border = pixels.borderAlphas();
      expect(border.where((a) => a != 0), isEmpty, reason: key);
    }
  });

  test('the background is keyed out inside the mark, not cropped', () async {
    for (final key in [_mark, _badge]) {
      final pixels = await _pixels(key);
      // The old badge was an opaque disc: no clear pixels inside its circle.
      // With the background keyed out, the dark area around the sphere and
      // rings is transparent even inside the inscribed circle.
      expect(
        pixels.transparentFractionInsideCircle(0.95, 8),
        greaterThan(0.05),
        reason: key,
      );
      // The sphere itself stays fully opaque.
      final c = pixels.width ~/ 2;
      expect(pixels.alpha(c, c), 255, reason: key);
    }
  });

  test('the in-app intro uses the cut-out mark', () {
    expect(SplashIntro.brandMarkAsset, _mark);
  });
}
