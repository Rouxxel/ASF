import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/db/app_database.dart' show AppDatabase;
import '../../../core/db/database_provider.dart';
import '../../../core/services/app_paths.dart';

/// App version written into the export README. Keep in sync with `version`
/// in `pubspec.yaml` (a test checks this).
const String exportAppVersion = '1.0.0+1';

/// Folder inside the zip holding the photos referenced by `spots.photo_path`.
const String exportPhotosFolder = 'photos';

/// Folder inside the zip holding the scans referenced by `spots.glb_path`.
const String exportScansFolder = 'scans';

/// CSV base names that differ from the SQL table name. drift names the
/// `Spot3dWaypoints` table `spot3d_waypoints`; the export uses the clearer
/// `spot_3d_waypoints.csv`. Other tables use their SQL name.
const Map<String, String> exportFileBaseNames = {
  'spot3d_waypoints': 'spot_3d_waypoints',
};

/// Export file names start with this prefix (`asf_export_<stamp>.zip`).
const String exportFilePrefix = 'asf_export_';

/// Name of the export zip created at [time] (local time), e.g.
/// `asf_export_20250102_030405.zip`.
String exportFileName(DateTime time) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '$exportFilePrefix${time.year.toString().padLeft(4, '0')}'
      '${two(time.month)}${two(time.day)}_'
      '${two(time.hour)}${two(time.minute)}${two(time.second)}.zip';
}

/// Formats one CSV field following RFC 4180: null is an empty field, numbers
/// use `.` as decimal point, blobs are base64, and text containing a comma,
/// quote or line break is quoted with inner quotes doubled.
String csvField(Object? value) {
  final text = switch (value) {
    null => '',
    Uint8List() => base64.encode(value),
    _ => value.toString(),
  };
  if (text.contains(RegExp('[",\r\n]'))) {
    return '"${text.replaceAll('"', '""')}"';
  }
  return text;
}

/// Encodes [header] and [rows] as RFC 4180 CSV with CRLF line endings.
String encodeCsv(List<String> header, List<List<Object?>> rows) {
  final out = StringBuffer()
    ..write(header.map(csvField).join(','))
    ..write('\r\n');
  for (final row in rows) {
    out
      ..write(row.map(csvField).join(','))
      ..write('\r\n');
  }
  return out.toString();
}

/// Longest time the Storage screen waits for an export before it gives up
/// and shows an error.
const Duration exportTimeout = Duration(seconds: 60);

/// Thrown by [DataExporter.export] when every table is empty, so there is
/// nothing to put in the zip.
class NothingToExportException implements Exception {
  const NothingToExportException();

  @override
  String toString() => 'Nothing to export';
}

/// Steps of an export, in order.
enum ExportStage { reading, compressing }

/// Progress of a running export. [fraction] is 0..1, or null when unknown.
class ExportProgress {
  const ExportProgress(this.stage, [this.fraction]);

  final ExportStage stage;
  final double? fraction;

  String get label => switch (stage) {
    ExportStage.reading => 'Reading database...',
    ExportStage.compressing => 'Writing zip...',
  };
}

/// Result of [DataExporter.export].
class DataExportResult {
  const DataExportResult({
    required this.zip,
    required this.rowCounts,
    required this.missingFiles,
  });

  /// The zip in the export cache folder. The caller deletes it after use.
  final File zip;

  /// Number of exported rows per CSV file name.
  final Map<String, int> rowCounts;

  /// Stored paths of photos and scans that were referenced but not found.
  final List<String> missingFiles;
}

/// Exports every table of the database as CSV (plus optional photos and
/// scans) into one zip.
///
/// Columns come from the drift table metadata, so columns and tables added
/// to the schema later are exported without changes here. The database is
/// read on the calling isolate (drift runs the queries in its own
/// background isolate); CSV encoding and zipping run in a separate isolate.
class DataExporter {
  DataExporter(
    this._db,
    this._paths, {
    required this.exportDir,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final AppPaths _paths;
  final DateTime Function() _clock;

  /// Folder (in the app cache) where export zips are written.
  final String exportDir;

  /// Builds the export zip. With [includeMedia], the photo and scan files
  /// referenced by `spots` are added under `photos/` and `scans/`; missing
  /// files are skipped and listed in `README.txt`.
  ///
  /// Throws [NothingToExportException] (and writes no zip) when every table
  /// is empty. Photos and scans are only referenced by spots, so an empty
  /// database also means no media.
  Future<DataExportResult> export({
    bool includeMedia = false,
    void Function(ExportProgress progress)? onProgress,
  }) async {
    final now = _clock();
    final dir = Directory(exportDir);
    await dir.create(recursive: true);
    await _deleteStaleExports(dir);

    onProgress?.call(const ExportProgress(ExportStage.reading, 0));
    final tables = _db.allTables.toList();
    final dumps = <_TableDump>[];
    for (final (index, table) in tables.indexed) {
      dumps.add(await _dumpTable(table));
      onProgress?.call(
        ExportProgress(ExportStage.reading, (index + 1) / tables.length),
      );
    }
    if (dumps.every((t) => t.rows.isEmpty)) {
      throw const NothingToExportException();
    }
    final media = includeMedia ? await _mediaRefs() : const <_MediaRef>[];

    onProgress?.call(const ExportProgress(ExportStage.compressing));
    final zipPath = p.join(exportDir, exportFileName(now));
    final job = _ZipJob(
      zipPath: zipPath,
      tables: dumps,
      media: media,
      includeMedia: includeMedia,
      exportedAtUtc: now.toUtc().toIso8601String(),
      appVersion: exportAppVersion,
      schemaVersion: _db.schemaVersion,
    );
    try {
      final missing = await _runZipJob(job);
      return DataExportResult(
        zip: File(zipPath),
        rowCounts: {for (final t in dumps) t.fileName: t.rows.length},
        missingFiles: missing,
      );
    } catch (_) {
      final partial = File(zipPath);
      if (await partial.exists()) await partial.delete();
      rethrow;
    }
  }

  /// Removes zips left behind by an interrupted earlier export.
  Future<void> _deleteStaleExports(Directory dir) async {
    await for (final entity in dir.list(followLinks: false)) {
      final name = p.basename(entity.path);
      if (entity is File &&
          name.startsWith(exportFilePrefix) &&
          name.endsWith('.zip')) {
        await entity.delete();
      }
    }
  }

  Future<_TableDump> _dumpTable(TableInfo<Table, dynamic> table) async {
    final columns = table.$columns;
    String quote(String name) => '"${name.replaceAll('"', '""')}"';
    final order = table.$primaryKey.isEmpty
        ? ''
        : ' ORDER BY ${table.$primaryKey.map((c) => quote(c.name)).join(', ')}';
    final rows = await _db
        .customSelect(
          'SELECT ${columns.map((c) => quote(c.name)).join(', ')} '
          'FROM ${quote(table.actualTableName)}$order',
          readsFrom: {table},
        )
        .get();
    return _TableDump(
      tableName: table.actualTableName,
      columns: [for (final c in columns) c.name],
      rows: [
        for (final row in rows)
          [for (final c in columns) _exportValue(c, row.data[c.name])],
      ],
    );
  }

  /// Converts a raw SQL value for CSV: timestamps become ISO-8601 UTC.
  Object? _exportValue(GeneratedColumn column, Object? raw) {
    if (raw == null || column.type != DriftSqlType.dateTime) return raw;
    final time = _db.typeMapping.read(DriftSqlType.dateTime, raw);
    return time?.toUtc().toIso8601String();
  }

  Future<List<_MediaRef>> _mediaRefs() async {
    final spots = await (_db.select(
      _db.spots,
    )..orderBy([(s) => OrderingTerm.asc(s.id)])).get();
    final refs = <_MediaRef>[];
    final entryFor = <String, String>{};
    final usedEntries = <String>{};
    void add(int spotId, String folder, String? stored) {
      if (stored == null || stored.isEmpty) return;
      final key = '$folder/$stored';
      if (entryFor.containsKey(key)) return;
      var entry = '$folder/${p.posix.basename(stored)}';
      if (!usedEntries.add(entry)) {
        entry = '$folder/${spotId}_${p.posix.basename(stored)}';
        usedEntries.add(entry);
      }
      entryFor[key] = entry;
      refs.add(
        _MediaRef(
          storedPath: stored,
          absolutePath: _paths.toAbsolute(stored),
          entryName: entry,
        ),
      );
    }

    for (final spot in spots) {
      add(spot.id, exportPhotosFolder, spot.photoPath);
      add(spot.id, exportScansFolder, spot.glbPath);
    }
    return refs;
  }
}

/// All rows of one table, ready to send to the zip isolate.
class _TableDump {
  const _TableDump({
    required this.tableName,
    required this.columns,
    required this.rows,
  });

  final String tableName;
  final List<String> columns;
  final List<List<Object?>> rows;

  String get fileName => '${exportFileBaseNames[tableName] ?? tableName}.csv';
}

class _MediaRef {
  const _MediaRef({
    required this.storedPath,
    required this.absolutePath,
    required this.entryName,
  });

  final String storedPath;
  final String absolutePath;
  final String entryName;
}

class _ZipJob {
  const _ZipJob({
    required this.zipPath,
    required this.tables,
    required this.media,
    required this.includeMedia,
    required this.exportedAtUtc,
    required this.appVersion,
    required this.schemaVersion,
  });

  final String zipPath;
  final List<_TableDump> tables;
  final List<_MediaRef> media;
  final bool includeMedia;
  final String exportedAtUtc;
  final String appVersion;
  final int schemaVersion;
}

/// Runs [_writeZip] in a new isolate. Top level so the closure captures only
/// [job].
Future<List<String>> _runZipJob(_ZipJob job) =>
    Isolate.run(() => _writeZip(job));

/// Writes the zip described by [job]; returns the missing media paths.
Future<List<String>> _writeZip(_ZipJob job) async {
  final encoder = ZipFileEncoder()..create(job.zipPath);
  try {
    for (final table in job.tables) {
      encoder.addArchiveFile(
        ArchiveFile.bytes(
          table.fileName,
          utf8.encode(encodeCsv(table.columns, table.rows)),
        ),
      );
    }
    final missing = <String>[];
    for (final ref in job.media) {
      final file = File(ref.absolutePath);
      if (file.existsSync()) {
        await encoder.addFile(file, ref.entryName);
      } else {
        missing.add(ref.storedPath);
      }
    }
    encoder.addArchiveFile(
      ArchiveFile.bytes('README.txt', utf8.encode(_readme(job, missing))),
    );
    return missing;
  } finally {
    await encoder.close();
  }
}

/// Short descriptions of the known tables for the README. Tables added to
/// the schema later are listed with a generic description.
const Map<String, String> _tableDescriptions = {
  'walk_sessions':
      'One row per recorded walk. started_at / ended_at: timestamps; '
      'distance_meters: metres walked; avg_db: energy-averaged level of the '
      'walk in dB.',
  'sound_readings':
      'One row per paired sound level and GPS reading. session_id: '
      'walk_sessions.id (empty for one-off readings); latitude / longitude: '
      'WGS84 degrees; accuracy_m: GPS accuracy in metres; db_avg / db_min / '
      'db_max: average, minimum and maximum level over the reading window in '
      'dB; recorded_at: timestamp; now_db: instant level in dB at the moment '
      'of the reading (empty for older readings).',
  'spots':
      'One row per saved spot. latitude / longitude: WGS84 degrees; '
      'heading_deg: compass heading in degrees; db_avg: level in dB; '
      'photo_path / glb_path: stored file paths; glb_size_bytes: scan size in '
      'bytes; created_at: timestamp.',
  'spot3d_waypoints':
      'One row per 3D scan waypoint (table spot3d_waypoints). spot_id: spots.id; pos_x / pos_y / '
      'pos_z: position in metres in the scan coordinate frame; db_value: '
      'level in dB; offset_ms: milliseconds since the scan started.',
};

String _readme(_ZipJob job, List<String> missing) {
  final out = StringBuffer()
    ..writeln('Acoustic Spot Finder data export')
    ..writeln()
    ..writeln('App version: ${job.appVersion}')
    ..writeln('Database schema version: ${job.schemaVersion}')
    ..writeln('Exported at: ${job.exportedAtUtc}')
    ..writeln()
    ..writeln('Files')
    ..writeln();
  for (final table in job.tables) {
    final description =
        _tableDescriptions[table.tableName] ??
        'All rows of the ${table.tableName} table.';
    out
      ..writeln('${table.fileName} (${table.rows.length} rows)')
      ..writeln('  $description')
      ..writeln();
  }
  out
    ..writeln('Format')
    ..writeln()
    ..writeln(
      '- CSV per RFC 4180, UTF-8, comma separated, header row with the '
      'database column names, columns in schema order.',
    )
    ..writeln(
      '- ids and foreign keys are kept, so files can be joined '
      '(sound_readings.session_id = walk_sessions.id, '
      'spot_3d_waypoints.spot_id = spots.id).',
    )
    ..writeln('- Timestamps are ISO-8601 in UTC.')
    ..writeln('- Decimal point is "."; an empty field means no value.')
    ..writeln(
      '- Units: sound levels in dB, distances and positions in metres, '
      'coordinates and headings in degrees.',
    );
  if (job.includeMedia) {
    out
      ..writeln()
      ..writeln('Photos and 3D scans')
      ..writeln()
      ..writeln(
        '$exportPhotosFolder/ holds the photos and $exportScansFolder/ the '
        '.glb scans referenced by spots.csv; each file keeps the file name '
        'of its photo_path or glb_path.',
      );
    if (missing.isEmpty) {
      out.writeln('All referenced files were included.');
    } else {
      out.writeln('Missing files (referenced but not found, skipped):');
      for (final path in missing) {
        out.writeln('  - $path');
      }
    }
  }
  return out.toString();
}

/// Export bound to the app database, the documents folder and an `exports`
/// folder in the app cache. Override in tests.
final dataExporterProvider = FutureProvider<DataExporter>((ref) async {
  final paths = await ref.watch(appPathsProvider.future);
  final cache = await getTemporaryDirectory();
  return DataExporter(
    ref.watch(databaseProvider),
    paths,
    exportDir: p.join(cache.path, 'exports'),
  );
});

/// Hands an exported file to the platform share sheet.
abstract interface class ExportSharer {
  /// Completes when the share sheet is closed.
  Future<void> shareFile(File file);
}

/// [ExportSharer] backed by `share_plus`. On Android, share_plus copies the
/// file into its own cache before opening the sheet, so the caller may
/// delete [File] once this completes.
class SharePlusExportSharer implements ExportSharer {
  const SharePlusExportSharer();

  @override
  Future<void> shareFile(File file) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/zip')],
        subject: 'Acoustic Spot Finder export',
      ),
    );
  }
}

/// Share sheet used by the export. Override with a fake in tests.
final exportSharerProvider = Provider<ExportSharer>(
  (ref) => const SharePlusExportSharer(),
);
