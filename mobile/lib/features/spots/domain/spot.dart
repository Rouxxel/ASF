import 'spot_tag.dart';

/// A saved spot. `photoPath` and `glbPath` are relative to the app documents
/// directory. [id] is null until the spot is stored.
class Spot {
  const Spot({
    this.id,
    required this.title,
    this.tag,
    this.notes,
    required this.latitude,
    required this.longitude,
    this.headingDeg,
    this.dbAvg,
    this.photoPath,
    this.glbPath,
    this.glbSizeBytes,
    required this.createdAt,
  });

  final int? id;
  final String title;
  final SpotTag? tag;
  final String? notes;
  final double latitude;
  final double longitude;
  final double? headingDeg;
  final double? dbAvg;
  final String? photoPath;
  final String? glbPath;
  final int? glbSizeBytes;
  final DateTime createdAt;

  @override
  bool operator ==(Object other) =>
      other is Spot &&
      other.id == id &&
      other.title == title &&
      other.tag == tag &&
      other.notes == notes &&
      other.latitude == latitude &&
      other.longitude == longitude &&
      other.headingDeg == headingDeg &&
      other.dbAvg == dbAvg &&
      other.photoPath == photoPath &&
      other.glbPath == glbPath &&
      other.glbSizeBytes == glbSizeBytes &&
      other.createdAt == createdAt;

  @override
  int get hashCode => Object.hash(
    id,
    title,
    tag,
    notes,
    latitude,
    longitude,
    headingDeg,
    dbAvg,
    photoPath,
    glbPath,
    glbSizeBytes,
    createdAt,
  );
}
