import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:mobile/features/map/domain/db_color_scale.dart';

/// A waypoint to mark in a scan: position in model space plus noise level.
class GlbWaypoint {
  const GlbWaypoint(this.x, this.y, this.z, this.db);

  final double x;
  final double y;
  final double z;
  final double db;
}

/// Thrown when the input bytes are not a usable glTF 2.0 binary.
class GlbFormatException implements Exception {
  const GlbFormatException(this.message);

  final String message;

  @override
  String toString() => 'GlbFormatException: $message';
}

/// Adds one small colored octahedron per waypoint to a `.glb` (FR-4.2).
///
/// The original meshes, nodes and binary data are kept untouched. One shared
/// octahedron geometry is appended, with one mesh and material per dB band;
/// each waypoint becomes a node that translates its band mesh into place.
abstract final class GlbMarkerInjector {
  static const int _magic = 0x46546C67;
  static const int _jsonChunk = 0x4E4F534A;
  static const int _binChunk = 0x004E4942;
  static const int _floatType = 5126;
  static const int _ushortType = 5123;
  static const int _arrayBuffer = 34962;
  static const int _elementArrayBuffer = 34963;

  /// Returns new `.glb` bytes with a marker for each of [waypoints].
  ///
  /// [markerRadius] is the octahedron radius in model units. With no
  /// waypoints a copy of [glb] is returned. Throws [GlbFormatException] when
  /// [glb] is not a valid glTF 2.0 binary.
  static Uint8List inject(
    Uint8List glb,
    List<GlbWaypoint> waypoints, {
    double markerRadius = 0.05,
  }) {
    final parsed = _parse(glb);
    if (waypoints.isEmpty) return Uint8List.fromList(glb);

    final json = parsed.json;
    final bin = BytesBuilder(copy: false)..add(parsed.bin);
    void align() {
      while (bin.length % 4 != 0) {
        bin.addByte(0);
      }
    }

    align();
    final bufferViews = _list(json, 'bufferViews');
    final accessors = _list(json, 'accessors');
    final materials = _list(json, 'materials');
    final meshes = _list(json, 'meshes');
    final nodes = _list(json, 'nodes');
    final originalNodeCount = nodes.length;

    final r = markerRadius;
    final positions = Float32List.fromList([
      r, 0, 0, -r, 0, 0, 0, r, 0, 0, -r, 0, 0, 0, r, 0, 0, -r, //
    ]);
    final indices = Uint16List.fromList([
      0, 2, 4, 2, 1, 4, 1, 3, 4, 3, 0, 4, //
      2, 0, 5, 1, 2, 5, 3, 1, 5, 0, 3, 5,
    ]);
    final posOffset = bin.length;
    bin.add(positions.buffer.asUint8List());
    align();
    final idxOffset = bin.length;
    bin.add(indices.buffer.asUint8List());
    align();

    final posView = bufferViews.length;
    bufferViews.add({
      'buffer': 0,
      'byteOffset': posOffset,
      'byteLength': positions.lengthInBytes,
      'target': _arrayBuffer,
    });
    final idxView = bufferViews.length;
    bufferViews.add({
      'buffer': 0,
      'byteOffset': idxOffset,
      'byteLength': indices.lengthInBytes,
      'target': _elementArrayBuffer,
    });
    final posAccessor = accessors.length;
    accessors.add({
      'bufferView': posView,
      'componentType': _floatType,
      'count': 6,
      'type': 'VEC3',
      'min': [-r, -r, -r],
      'max': [r, r, r],
    });
    final idxAccessor = accessors.length;
    accessors.add({
      'bufferView': idxView,
      'componentType': _ushortType,
      'count': indices.length,
      'type': 'SCALAR',
    });

    // One material and mesh per band that is actually used.
    final bandMesh = <DbBand, int>{};
    for (final w in waypoints) {
      final band = DbColorScale.bandFor(w.db);
      bandMesh.putIfAbsent(band, () {
        final c = DbColorScale.colorForBand(band);
        final materialIndex = materials.length;
        materials.add({
          'name': 'marker_${band.name}',
          'pbrMetallicRoughness': {
            'baseColorFactor': [_linear(c.r), _linear(c.g), _linear(c.b), 1.0],
            'metallicFactor': 0.0,
            'roughnessFactor': 1.0,
          },
          'emissiveFactor': [c.r, c.g, c.b],
        });
        final meshIndex = meshes.length;
        meshes.add({
          'name': 'marker_${band.name}',
          'primitives': [
            {
              'attributes': {'POSITION': posAccessor},
              'indices': idxAccessor,
              'material': materialIndex,
              'mode': 4,
            },
          ],
        });
        return meshIndex;
      });
    }

    final markerNodes = <int>[];
    for (final w in waypoints) {
      markerNodes.add(nodes.length);
      nodes.add({
        'name': 'waypoint',
        'mesh': bandMesh[DbColorScale.bandFor(w.db)],
        'translation': [w.x, w.y, w.z],
      });
    }

    final scenes = _list(json, 'scenes');
    if (scenes.isEmpty) {
      scenes.add({
        'nodes': [for (var i = 0; i < originalNodeCount; i++) i],
      });
    }
    final sceneIndex = (json['scene'] as num?)?.toInt() ?? 0;
    json['scene'] = sceneIndex;
    final scene = scenes[sceneIndex] as Map<String, dynamic>;
    scene['nodes'] = [...(scene['nodes'] as List? ?? const []), ...markerNodes];

    final buffers = _list(json, 'buffers');
    if (buffers.isEmpty) buffers.add(<String, dynamic>{});
    (buffers[0] as Map<String, dynamic>)['byteLength'] = bin.length;

    return _write(json, bin.takeBytes());
  }

  /// sRGB channel (0..1) to linear, as glTF factors are linear.
  static double _linear(double c) =>
      c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

  static List<dynamic> _list(Map<String, dynamic> json, String key) =>
      (json[key] as List<dynamic>?) ?? (json[key] = <dynamic>[]);

  static ({Map<String, dynamic> json, Uint8List bin}) _parse(Uint8List glb) {
    if (glb.lengthInBytes < 20) throw const GlbFormatException('Too short');
    final data = ByteData.sublistView(glb);
    if (data.getUint32(0, Endian.little) != _magic) {
      throw const GlbFormatException('Bad magic');
    }
    if (data.getUint32(4, Endian.little) != 2) {
      throw const GlbFormatException('Unsupported version');
    }
    final total = data.getUint32(8, Endian.little);
    if (total > glb.lengthInBytes) {
      throw const GlbFormatException('Length exceeds data');
    }
    Map<String, dynamic>? json;
    var bin = Uint8List(0);
    var offset = 12;
    while (offset + 8 <= total) {
      final len = data.getUint32(offset, Endian.little);
      final type = data.getUint32(offset + 4, Endian.little);
      final start = offset + 8;
      if (start + len > total) throw const GlbFormatException('Bad chunk');
      if (type == _jsonChunk && json == null) {
        json = jsonDecode(
          utf8.decode(glb.sublist(start, start + len)),
        ) as Map<String, dynamic>;
      } else if (type == _binChunk && bin.isEmpty) {
        bin = Uint8List.fromList(glb.sublist(start, start + len));
      }
      offset = start + len;
    }
    if (json == null) throw const GlbFormatException('Missing JSON chunk');
    return (json: json, bin: bin);
  }

  static Uint8List _write(Map<String, dynamic> json, Uint8List bin) {
    final jsonBytes = utf8.encode(jsonEncode(json));
    final jsonLen = jsonBytes.length + (4 - jsonBytes.length % 4) % 4;
    final binLen = bin.length + (4 - bin.length % 4) % 4;
    final total = 12 + 8 + jsonLen + 8 + binLen;
    final out = Uint8List(total);
    final binHeader = 20 + jsonLen;
    ByteData.sublistView(out)
      ..setUint32(0, _magic, Endian.little)
      ..setUint32(4, 2, Endian.little)
      ..setUint32(8, total, Endian.little)
      ..setUint32(12, jsonLen, Endian.little)
      ..setUint32(16, _jsonChunk, Endian.little)
      ..setUint32(binHeader, binLen, Endian.little)
      ..setUint32(binHeader + 4, _binChunk, Endian.little);
    out.setRange(20, 20 + jsonBytes.length, jsonBytes);
    out.fillRange(20 + jsonBytes.length, binHeader, 0x20);
    out.setRange(binHeader + 8, binHeader + 8 + bin.length, bin);
    return out;
  }
}
