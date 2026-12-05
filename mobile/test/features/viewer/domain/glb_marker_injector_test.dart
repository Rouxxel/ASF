import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/viewer/domain/glb_marker_injector.dart';

/// Builds a small GLB like the scan writer: one POINTS mesh, node and scene.
Uint8List buildFixture() {
  final bin = BytesBuilder();
  final pos = Float32List.fromList([0, 0, 0, 1, 0, 0, 0, 1, 0]);
  bin.add(pos.buffer.asUint8List());
  bin.add(Uint8List.fromList([255, 0, 0, 255, 0, 255, 0, 255, 0, 0, 255, 255]));
  final binBytes = bin.toBytes();
  final json = {
    'asset': {'version': '2.0'},
    'scene': 0,
    'scenes': [
      {
        'nodes': [0],
      },
    ],
    'nodes': [
      {'mesh': 0},
    ],
    'meshes': [
      {
        'primitives': [
          {
            'attributes': {'POSITION': 0, 'COLOR_0': 1},
            'mode': 0,
          },
        ],
      },
    ],
    'accessors': [
      {'bufferView': 0, 'componentType': 5126, 'count': 3, 'type': 'VEC3'},
      {
        'bufferView': 1,
        'componentType': 5121,
        'normalized': true,
        'count': 3,
        'type': 'VEC4',
      },
    ],
    'bufferViews': [
      {'buffer': 0, 'byteOffset': 0, 'byteLength': 36},
      {'buffer': 0, 'byteOffset': 36, 'byteLength': 12},
    ],
    'buffers': [
      {'byteLength': binBytes.length},
    ],
  };
  List<int> jsonBytes = utf8.encode(jsonEncode(json));
  while (jsonBytes.length % 4 != 0) {
    jsonBytes = [...jsonBytes, 0x20];
  }
  final total = 12 + 8 + jsonBytes.length + 8 + binBytes.length;
  final out = BytesBuilder();
  final header = ByteData(20)
    ..setUint32(0, 0x46546C67, Endian.little)
    ..setUint32(4, 2, Endian.little)
    ..setUint32(8, total, Endian.little)
    ..setUint32(12, jsonBytes.length, Endian.little)
    ..setUint32(16, 0x4E4F534A, Endian.little);
  out
    ..add(header.buffer.asUint8List())
    ..add(jsonBytes);
  final binHeader = ByteData(8)
    ..setUint32(0, binBytes.length, Endian.little)
    ..setUint32(4, 0x004E4942, Endian.little);
  out
    ..add(binHeader.buffer.asUint8List())
    ..add(binBytes);
  return out.toBytes();
}

({Map<String, dynamic> json, Uint8List bin}) parse(Uint8List glb) {
  final d = ByteData.sublistView(glb);
  expect(d.getUint32(0, Endian.little), 0x46546C67);
  expect(d.getUint32(4, Endian.little), 2);
  expect(d.getUint32(8, Endian.little), glb.length);
  final jsonLen = d.getUint32(12, Endian.little);
  expect(jsonLen % 4, 0);
  final json = jsonDecode(
    utf8.decode(glb.sublist(20, 20 + jsonLen)),
  ) as Map<String, dynamic>;
  final binStart = 20 + jsonLen;
  final binLen = d.getUint32(binStart, Endian.little);
  expect(binLen % 4, 0);
  expect(d.getUint32(binStart + 4, Endian.little), 0x004E4942);
  expect(binStart + 8 + binLen, glb.length);
  return (json: json, bin: glb.sublist(binStart + 8, binStart + 8 + binLen));
}

void main() {
  test('output is a valid GLB with original mesh and N marker nodes', () {
    final input = buildFixture();
    final out = GlbMarkerInjector.inject(input, const [
      GlbWaypoint(1, 2, 3, 30),
      GlbWaypoint(4, 5, 6, 50),
      GlbWaypoint(7, 8, 9, 70),
      GlbWaypoint(0, 0, 0, 90),
      GlbWaypoint(1, 1, 1, 31),
    ]);
    final (:json, :bin) = parse(out);

    final nodes = json['nodes'] as List;
    expect(nodes.length, 1 + 5);
    expect(nodes.first, {'mesh': 0});
    expect((json['scenes'] as List).first['nodes'], [0, 1, 2, 3, 4, 5]);
    expect((nodes[1] as Map)['translation'], [1, 2, 3]);

    final meshes = json['meshes'] as List;
    expect(meshes.first['primitives'].first['mode'], 0);
    // Four bands used, one mesh and material each.
    expect(meshes.length, 1 + 4);
    expect((json['materials'] as List).length, 4);
    // Waypoints 0 and 4 share the green band mesh.
    expect(nodes[1]['mesh'], nodes[5]['mesh']);
    expect(nodes[1]['mesh'], isNot(nodes[2]['mesh']));

    final buffer = (json['buffers'] as List).first as Map;
    expect(buffer['byteLength'], bin.length);
    for (final v in json['bufferViews'] as List) {
      final view = v as Map;
      expect(
        view['byteOffset'] + view['byteLength'],
        lessThanOrEqualTo(bin.length),
      );
    }
    // Original binary data is untouched.
    expect(bin.sublist(0, 48), parse(input).bin.sublist(0, 48));
  });

  test('marker material color follows the dB band', () {
    final out = GlbMarkerInjector.inject(buildFixture(), const [
      GlbWaypoint(0, 0, 0, 90),
    ]);
    final material = (parse(out).json['materials'] as List).single as Map;
    final color = material['pbrMetallicRoughness']['baseColorFactor'] as List;
    expect(color[0], greaterThan(color[1]));
    expect(color[0], greaterThan(color[2]));
  });

  test('empty waypoint list keeps the input geometry', () {
    final input = buildFixture();
    final out = GlbMarkerInjector.inject(input, const []);
    expect(out, input);
    expect(identical(out, input), isFalse);
  });

  test('rejects non-GLB bytes', () {
    expect(
      () => GlbMarkerInjector.inject(Uint8List(32), const []),
      throwsA(isA<GlbFormatException>()),
    );
  });
}
