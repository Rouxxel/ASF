import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _actions = ['filters', 'walk', 'pin', 'scan', 'storage', 'settings'];

final _orbs = [
  for (final state in ['off', 'on'])
    for (final action in _actions) 'assets/images/orb_${state}_$action.png',
];

final _images = [
  ..._orbs,
  'assets/images/bckgrnd_vertical.webp',
  'assets/images/bckgrnd_horizontal.webp',
  'assets/images/asf_init_icon.png',
  'assets/images/asf_badge.png',
];

Future<ui.Image> _decode(String key) async {
  final data = await rootBundle.load(key);
  final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
  final frame = await codec.getNextFrame();
  codec.dispose();
  return frame.image;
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

    final badge = await _decode('assets/images/asf_badge.png');
    expect([badge.width, badge.height], [256, 256]);
    expect(await _cornerAlphas(badge), [0, 0, 0, 0]);
    badge.dispose();
  });
}
