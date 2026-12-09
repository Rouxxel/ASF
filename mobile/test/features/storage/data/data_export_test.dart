import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/core/db/app_database.dart' as db;
import 'package:mobile/core/services/app_paths.dart';
import 'package:mobile/core/theme/asf_theme.dart';
import 'package:mobile/core/theme/motion.dart';
import 'package:mobile/core/theme/widgets/aero_toggle.dart';
import 'package:mobile/features/map/domain/map_filter.dart';
import 'package:mobile/features/map/presentation/filter_providers.dart';
import 'package:mobile/features/settings/data/settings_repository.dart';
import 'package:mobile/features/spots/data/spot_providers.dart';
import 'package:mobile/features/spots/data/spot_repository.dart';
import 'package:mobile/features/storage/data/data_export.dart';
import 'package:mobile/features/storage/data/storage_usage.dart';
import 'package:mobile/features/storage/presentation/storage_screen.dart';
import 'package:path/path.dart' as p;

/// Minimal RFC 4180 parser for checking the exported files.
List<List<String>> parseCsv(String text) {
  final rows = <List<String>>[];
  var row = <String>[];
  final field = StringBuffer();
  var quoted = false;
  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (quoted) {
      if (c == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          field.write('"');
          i++;
        } else {
          quoted = false;
        }
      } else {
        field.write(c);
      }
    } else if (c == '"') {
      quoted = true;
    } else if (c == ',') {
      row.add(field.toString());
      field.clear();
    } else if (c == '\r' && i + 1 < text.length && text[i + 1] == '\n') {
      row.add(field.toString());
      field.clear();
      rows.add(row);
      row = <String>[];
      i++;
    } else {
      field.write(c);
    }
  }
  if (field.isNotEmpty || row.isNotEmpty) rows.add([...row, '$field']);
  return rows;
}

Archive readZip(File zip) => ZipDecoder().decodeBytes(zip.readAsBytesSync());

String entryText(Archive archive, String name) {
  final file = archive.findFile(name);
  expect(file, isNotNull, reason: name);
  return utf8.decode(file!.content);
}

class _FixedThreshold extends StorageThresholdNotifier {
  @override
  Future<int> build() async => 1024 * 1024 * 1024;
}

/// Records shared files and their zip entries at share time, and whether the
/// export progress dialog was still in the tree when the share sheet opened.
class _FakeSharer implements ExportSharer {
  _FakeSharer({this.progressDialogShown});

  /// Called at share time; true when the progress dialog is still shown.
  final bool Function()? progressDialogShown;

  final List<String> paths = [];
  final List<List<String>> entries = [];
  final List<bool> dialogShownAtShare = [];

  /// Text of the CSV files and README of each shared zip, by entry name.
  final List<Map<String, String>> texts = [];

  @override
  Future<void> shareFile(File file) async {
    if (progressDialogShown case final shown?) dialogShownAtShare.add(shown());
    paths.add(file.path);
    final archive = readZip(file);
    entries.add([for (final f in archive.files) f.name]);
    texts.add({
      for (final f in archive.files)
        if (f.name.endsWith('.csv') || f.name.endsWith('.txt'))
          f.name: utf8.decode(f.content),
    });
  }
}

/// Export that waits for [gate] (to keep the progress dialog open) or fails
/// with [error] (any object, so errors that are not exceptions are covered).
class _ControlledExporter implements DataExporter {
  _ControlledExporter({this.gate, this.error});

  final Completer<void>? gate;
  final Object? error;

  @override
  String get exportDir => '';

  @override
  Future<DataExportResult> export({
    bool includeMedia = false,
    MapFilter? filter,
    void Function(ExportProgress progress)? onProgress,
  }) async {
    onProgress?.call(const ExportProgress(ExportStage.reading, 0.5));
    await gate?.future;
    if (error case final e?) throw e;
    throw StateError('not used');
  }
}

void main() {
  late db.AppDatabase database;
  late Directory tmp;
  late String exportDir;
  final exportTime = DateTime(2025, 3, 4, 5, 6, 7);

  DataExporter exporter() => DataExporter(
    database,
    AppPaths(tmp.path),
    exportDir: exportDir,
    clock: () => exportTime,
  );

  Future<void> write(String relative, List<int> bytes) async {
    final file = File(p.join(tmp.path, relative));
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes);
  }

  Future<void> seed() async {
    final walk = await database
        .into(database.walkSessions)
        .insert(
          db.WalkSessionsCompanion.insert(
            startedAt: DateTime(2025, 1, 1, 10),
            endedAt: Value(DateTime(2025, 1, 1, 10, 30)),
            distanceMeters: const Value(1234.5),
            avgDb: const Value(55.68),
          ),
        );
    for (final (session, now) in [(walk, 52.25), (walk, null), (null, 61.0)]) {
      await database
          .into(database.soundReadings)
          .insert(
            db.SoundReadingsCompanion.insert(
              sessionId: Value(session),
              latitude: 52.52,
              longitude: 13.405,
              accuracyM: 4.5,
              dbAvg: 50.5,
              dbMin: 40,
              dbMax: 60,
              recordedAt: DateTime(2025, 1, 1, 10, 5),
              nowDb: Value(now),
            ),
          );
    }
    final library = await database
        .into(database.spots)
        .insert(
          db.SpotsCompanion.insert(
            title: 'Library',
            notes: const Value('Quiet, shady "reading" room\nsecond line'),
            latitude: 52.5,
            longitude: 13.4,
            photoPath: const Value('photos/a.jpg'),
            glbPath: const Value('scans/a.glb'),
            glbSizeBytes: const Value(3),
            createdAt: DateTime(2025, 1, 2, 8),
          ),
        );
    await database
        .into(database.spots)
        .insert(
          db.SpotsCompanion.insert(
            title: 'Park',
            latitude: 52.6,
            longitude: 13.3,
            photoPath: const Value('photos/b.jpg'),
            createdAt: DateTime(2025, 1, 3, 8),
          ),
        );
    for (var i = 0; i < 2; i++) {
      await database
          .into(database.spot3dWaypoints)
          .insert(
            db.Spot3dWaypointsCompanion.insert(
              spotId: library,
              posX: 0.5 * i,
              posY: 1.25,
              posZ: -2,
              dbValue: 48.5,
              offsetMs: 1000 * i,
            ),
          );
    }
  }

  setUp(() async {
    database = db.AppDatabase.memory();
    tmp = await Directory.systemTemp.createTemp('data_export_test');
    exportDir = p.join(tmp.path, 'cache', 'exports');
  });

  tearDown(() async {
    await database.close();
    await tmp.delete(recursive: true);
  });

  group('csvField', () {
    test('quotes commas, quotes and line breaks per RFC 4180', () {
      expect(csvField(null), '');
      expect(csvField(12), '12');
      expect(csvField(50.5), '50.5');
      expect(csvField('plain'), 'plain');
      expect(csvField('a,b'), '"a,b"');
      expect(csvField('say "hi"'), '"say ""hi"""');
      expect(csvField('two\nlines'), '"two\nlines"');
    });
  });

  test('export file name uses the local timestamp', () {
    expect(exportFileName(exportTime), 'asf_export_20250304_050607.zip');
  });

  test('README app version matches pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final version = RegExp(
      r'^version:\s*(\S+)',
      multiLine: true,
    ).firstMatch(pubspec)!.group(1);
    expect(exportAppVersion, version);
  });

  test('exports the four tables as CSV plus README', () async {
    await seed();
    final progress = <ExportProgress>[];
    final result = await exporter().export(onProgress: progress.add);

    expect(p.basename(result.zip.path), 'asf_export_20250304_050607.zip');
    expect(p.dirname(result.zip.path), exportDir);
    expect(progress.first.stage, ExportStage.reading);
    expect(progress.last.stage, ExportStage.compressing);

    final archive = readZip(result.zip);
    expect(archive.files.map((f) => f.name).toList()..sort(), [
      'README.txt',
      'sound_readings.csv',
      'spot_3d_waypoints.csv',
      'spots.csv',
      'walk_sessions.csv',
    ]);
    expect(result.rowCounts, {
      'walk_sessions.csv': 1,
      'sound_readings.csv': 3,
      'spots.csv': 2,
      'spot_3d_waypoints.csv': 2,
    });
    expect(result.missingFiles, isEmpty);

    final walks = parseCsv(entryText(archive, 'walk_sessions.csv'));
    expect(walks.first, [
      'id',
      'started_at',
      'ended_at',
      'distance_meters',
      'avg_db',
    ]);
    expect(walks, hasLength(2));
    expect(walks[1], [
      '1',
      DateTime(2025, 1, 1, 10).toUtc().toIso8601String(),
      DateTime(2025, 1, 1, 10, 30).toUtc().toIso8601String(),
      '1234.5',
      '55.68',
    ]);
    expect(walks[1][1], endsWith('Z'));

    final readings = parseCsv(entryText(archive, 'sound_readings.csv'));
    expect(readings.first, [
      'id',
      'session_id',
      'latitude',
      'longitude',
      'accuracy_m',
      'db_avg',
      'db_min',
      'db_max',
      'recorded_at',
      'now_db',
    ]);
    expect(readings, hasLength(4));
    expect(readings[1][1], '1');
    expect(readings[1][2], '52.52');
    expect(readings[1].last, '52.25');
    expect(readings[2].last, '');
    expect(readings[3][1], '');

    final spotsText = entryText(archive, 'spots.csv');
    expect(spotsText, contains('"Quiet, shady ""reading"" room\nsecond line"'));
    final spots = parseCsv(spotsText);
    expect(spots.first, [for (final c in database.spots.$columns) c.name]);
    expect(spots, hasLength(3));
    expect(
      spots[1][spots.first.indexOf('notes')],
      'Quiet, shady "reading" '
      'room\nsecond line',
    );
    expect(
      spots[1][spots.first.indexOf('created_at')],
      DateTime(2025, 1, 2, 8).toUtc().toIso8601String(),
    );

    final waypoints = parseCsv(entryText(archive, 'spot_3d_waypoints.csv'));
    expect(waypoints.first, [
      'id',
      'spot_id',
      'pos_x',
      'pos_y',
      'pos_z',
      'db_value',
      'offset_ms',
    ]);
    expect(waypoints, hasLength(3));
    expect(waypoints[2], ['2', '1', '0.5', '1.25', '-2.0', '48.5', '1000']);

    final readme = entryText(archive, 'README.txt');
    expect(readme, contains('App version: $exportAppVersion'));
    expect(readme, contains('sound_readings.csv (3 rows)'));
    expect(readme, contains('dB'));
    expect(readme, contains('metres'));
    expect(readme, contains('degrees'));
    expect(readme, contains('UTC'));
    expect(readme, isNot(contains('Missing files')));
  });

  test('CSV columns follow the drift table metadata', () async {
    await seed();
    final result = await exporter().export();
    final archive = readZip(result.zip);
    for (final table in database.allTables) {
      final name = table.actualTableName;
      final rows = parseCsv(
        entryText(archive, '${exportFileBaseNames[name] ?? name}.csv'),
      );
      expect(rows.first, [
        for (final c in table.$columns) c.name,
      ], reason: table.actualTableName);
    }
  });

  test('an empty database gives "nothing to export" and no zip', () async {
    await expectLater(
      exporter().export(includeMedia: true),
      throwsA(
        isA<NothingToExportException>().having(
          (e) => e.toString(),
          'message',
          'Nothing to export',
        ),
      ),
    );
    expect(Directory(exportDir).listSync(), isEmpty);
  });

  test('one-off readings alone are exported', () async {
    await database
        .into(database.soundReadings)
        .insert(
          db.SoundReadingsCompanion.insert(
            latitude: 1,
            longitude: 2,
            accuracyM: 3,
            dbAvg: 50,
            dbMin: 40,
            dbMax: 60,
            recordedAt: DateTime(2025, 1, 1),
          ),
        );
    final result = await exporter().export();
    expect(result.rowCounts['sound_readings.csv'], 1);
    expect(result.zip.existsSync(), isTrue);
  });

  test('includes referenced photos and scans; lists missing ones', () async {
    await seed();
    await write('photos/a.jpg', [1, 2, 3, 4]);
    await write('scans/a.glb', [9, 8, 7]);

    final result = await exporter().export(includeMedia: true);
    final archive = readZip(result.zip);
    expect(archive.findFile('photos/a.jpg')!.content, [1, 2, 3, 4]);
    expect(archive.findFile('scans/a.glb')!.content, [9, 8, 7]);
    expect(archive.findFile('photos/b.jpg'), isNull);
    expect(result.missingFiles, ['photos/b.jpg']);

    final readme = entryText(archive, 'README.txt');
    expect(readme, contains('Missing files'));
    expect(readme, contains('  - photos/b.jpg'));
  });

  test('without media no photos or scans are added', () async {
    await seed();
    await write('photos/a.jpg', [1]);
    final archive = readZip((await exporter().export()).zip);
    expect(
      archive.files.where(
        (f) => f.name.startsWith('photos/') || f.name.startsWith('scans/'),
      ),
      isEmpty,
    );
  });

  test('removes zips left by earlier exports', () async {
    final stale = File(p.join(exportDir, 'asf_export_20240101_000000.zip'));
    await stale.create(recursive: true);
    final other = File(p.join(exportDir, 'keep.txt'));
    await other.create();
    await seed();
    await exporter().export();
    expect(stale.existsSync(), isFalse);
    expect(other.existsSync(), isTrue);
  });

  group('filtered export', () {
    /// Two walks (the first has a 50 dB and a 70 dB reading, the second only
    /// a 70 dB reading), a 40 dB one-off reading, a 45 dB "Cafe" spot with
    /// two waypoints, an 80 dB spot with one waypoint and a spot without a
    /// level.
    Future<void> seedLevels() async {
      Future<int> walk(int hour) => database
          .into(database.walkSessions)
          .insert(
            db.WalkSessionsCompanion.insert(
              startedAt: DateTime(2025, 1, 1, hour),
            ),
          );
      Future<void> reading(int? session, double level) => database
          .into(database.soundReadings)
          .insert(
            db.SoundReadingsCompanion.insert(
              sessionId: Value(session),
              latitude: 1,
              longitude: 2,
              accuracyM: 3,
              dbAvg: level,
              dbMin: level - 5,
              dbMax: level + 5,
              recordedAt: DateTime(2025, 1, 1, 10),
            ),
          );
      Future<int> spot(String title, double? level, {String? tag}) => database
          .into(database.spots)
          .insert(
            db.SpotsCompanion.insert(
              title: title,
              tag: Value(tag),
              latitude: 1,
              longitude: 2,
              dbAvg: Value(level),
              photoPath: Value('photos/$title.jpg'),
              createdAt: DateTime(2025, 1, 2, 8),
            ),
          );
      Future<void> waypoint(int spotId) => database
          .into(database.spot3dWaypoints)
          .insert(
            db.Spot3dWaypointsCompanion.insert(
              spotId: spotId,
              posX: 0,
              posY: 0,
              posZ: 0,
              dbValue: 50,
              offsetMs: 0,
            ),
          );

      final first = await walk(10);
      final second = await walk(11);
      await reading(first, 50);
      await reading(first, 70);
      await reading(second, 70);
      await reading(null, 40);
      final quiet = await spot('quiet', 45, tag: 'Cafe');
      final loud = await spot('loud', 80);
      await spot('unmeasured', null);
      await waypoint(quiet);
      await waypoint(quiet);
      await waypoint(loud);
    }

    List<String> column(Archive archive, String file, String name) {
      final rows = parseCsv(entryText(archive, file));
      final index = rows.first.indexOf(name);
      return [for (final row in rows.skip(1)) row[index]];
    }

    test('keeps only matching rows and describes the filter', () async {
      await seedLevels();
      await write('photos/quiet.jpg', [1]);
      await write('photos/loud.jpg', [2]);
      final result = await exporter().export(
        includeMedia: true,
        filter: MapFilter(maxDb: 60),
      );
      expect(result.rowCounts, {
        'walk_sessions.csv': 1,
        'sound_readings.csv': 2,
        'spots.csv': 2,
        'spot_3d_waypoints.csv': 2,
      });
      final archive = readZip(result.zip);
      expect(column(archive, 'sound_readings.csv', 'db_avg'), ['50.0', '40.0']);
      expect(column(archive, 'sound_readings.csv', 'session_id'), ['1', '']);
      expect(column(archive, 'walk_sessions.csv', 'id'), ['1']);
      // The spot without a level counts as 0 dB, like on the map.
      expect(column(archive, 'spots.csv', 'title'), ['quiet', 'unmeasured']);
      expect(column(archive, 'spot_3d_waypoints.csv', 'spot_id'), ['1', '1']);
      expect(archive.findFile('photos/quiet.jpg'), isNotNull);
      expect(archive.findFile('photos/loud.jpg'), isNull);
      expect(result.missingFiles, ['photos/unmeasured.jpg']);

      final readme = entryText(archive, 'README.txt');
      expect(readme, contains('Only data matching the map filters'));
      expect(readme, contains('  - Level at most 60 dB'));
      expect(readme, contains('sound_readings.csv (2 rows)'));
    });

    test('spot tags filter spots but not readings', () async {
      await seedLevels();
      final result = await exporter().export(filter: MapFilter(tags: {'Cafe'}));
      final archive = readZip(result.zip);
      expect(result.rowCounts['sound_readings.csv'], 4);
      expect(result.rowCounts['walk_sessions.csv'], 2);
      expect(column(archive, 'spots.csv', 'title'), ['quiet']);
      expect(result.rowCounts['spot_3d_waypoints.csv'], 2);
      expect(entryText(archive, 'README.txt'), contains('Spot tags: Cafe'));
    });

    test('readings and walks follow the date range', () async {
      await seedLevels();
      await database
          .into(database.soundReadings)
          .insert(
            db.SoundReadingsCompanion.insert(
              sessionId: const Value(2),
              latitude: 1,
              longitude: 2,
              accuracyM: 3,
              dbAvg: 30,
              dbMin: 30,
              dbMax: 30,
              recordedAt: DateTime(2025, 2, 1, 9),
            ),
          );
      final result = await exporter().export(
        filter: MapFilter(fromDate: DateTime(2025, 2, 1)),
      );
      final archive = readZip(result.zip);
      expect(column(archive, 'sound_readings.csv', 'db_avg'), ['30.0']);
      expect(column(archive, 'walk_sessions.csv', 'id'), ['2']);
      expect(result.rowCounts['spots.csv'], 0);
      expect(result.rowCounts['spot_3d_waypoints.csv'], 0);
      expect(
        entryText(archive, 'README.txt'),
        contains('Dates: from 2025-02-01'),
      );
    });

    test('a null or empty filter exports everything unchanged', () async {
      await seedLevels();
      final full = await exporter().export();
      final fullTexts = {
        for (final f in readZip(full.zip).files) f.name: utf8.decode(f.content),
      };
      for (final filter in [null, MapFilter()]) {
        final result = await exporter().export(filter: filter);
        expect(result.rowCounts, full.rowCounts);
        final archive = readZip(result.zip);
        for (final MapEntry(:key, :value) in fullTexts.entries) {
          expect(entryText(archive, key), value, reason: key);
        }
        expect(entryText(archive, 'README.txt'), isNot(contains('Filter')));
      }
    });

    test('nothing matching gives a "no data matches" error', () async {
      await seedLevels();
      await expectLater(
        exporter().export(filter: MapFilter(months: {12})),
        throwsA(
          isA<NothingToExportException>()
              .having((e) => e.filtered, 'filtered', isTrue)
              .having(
                (e) => e.toString(),
                'message',
                'No data matches the map filters',
              ),
        ),
      );
      expect(Directory(exportDir).listSync(), isEmpty);
    });

    test('describeMapFilter lists every restriction in plain words', () {
      expect(describeMapFilter(MapFilter()), isEmpty);
      expect(
        describeMapFilter(
          MapFilter(
            maxDb: 62.5,
            windows: {TimeWindow.night, TimeWindow.morning},
            fromDate: DateTime(2025, 1, 1),
            toDate: DateTime(2025, 1, 31),
            months: {3, 1},
            dayKind: DayKind.weekends,
            tags: {'Study', 'Cafe'},
          ),
        ),
        [
          'Level at most 62.5 dB',
          'Time of day: morning (05:00 to 11:59), night (21:00 to 04:59)',
          'Dates: 2025-01-01 to 2025-01-31, both days included',
          'Months: January, March',
          'Days: weekends (Saturday and Sunday)',
          'Spot tags: Cafe, Study',
        ],
      );
      expect(
        describeMapFilter(
          MapFilter(
            timeRange: TimeOfDayRange(startMinutes: 22 * 60, endMinutes: 185),
            toDate: DateTime(2025, 5, 6),
            dayKind: DayKind.weekdays,
          ),
        ),
        [
          'Time of day: from 22:00 up to 03:05',
          'Dates: up to and including 2025-05-06',
          'Days: weekdays (Monday to Friday)',
        ],
      );
      expect(
        describeMapFilter(
          MapFilter(timeRange: TimeOfDayRange(startMinutes: 0, endMinutes: 0)),
        ),
        ['Time of day: all day'],
      );
    });
  });

  group('Storage screen export', () {
    late SpotRepository repo;

    setUp(() {
      repo = SpotRepository(database, AppPaths(tmp.path));
    });

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> pump(
      WidgetTester tester, {
      required ExportSharer sharer,
      DataExporter? fakeExporter,
      StorageUsage usage = const StorageUsage([], walkCount: 1),
      void Function(MapFilterNotifier filter)? setFilter,
    }) async {
      final container = ProviderContainer(
        overrides: [
          spotRepositoryProvider.overrideWith((ref) async => repo),
          appPathsProvider.overrideWith((ref) async => AppPaths(tmp.path)),
          storageUsageProvider.overrideWith((ref) async => usage),
          storageThresholdBytesProvider.overrideWith(_FixedThreshold.new),
          dataExporterProvider.overrideWith(
            (ref) async => fakeExporter ?? exporter(),
          ),
          exportSharerProvider.overrideWithValue(sharer),
          aeroMotionEnabledProvider.overrideWithValue(false),
        ],
      );
      addTearDown(container.dispose);
      setFilter?.call(container.read(mapFilterProvider.notifier));
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(theme: asfTheme(), home: const StorageScreen()),
        ),
      );
      await settle(tester);
    }

    Future<void> openExport(WidgetTester tester) async {
      await tester.scrollUntilVisible(
        find.byKey(const Key('storage_export')),
        100,
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('storage_export')));
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('DATA section has an EXPORT DATA key', (tester) async {
      await pump(tester, sharer: _FakeSharer());
      await tester.scrollUntilVisible(
        find.byKey(const Key('storage_export')),
        100,
      );
      expect(find.text('EXPORT DATA'), findsOneWidget);
    });

    testWidgets('cancel does not export or share', (tester) async {
      final sharer = _FakeSharer();
      await pump(tester, sharer: sharer);
      await openExport(tester);
      expect(find.text('Export data?'), findsOneWidget);
      expect(find.text('Include photos and 3D scans'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pump(const Duration(milliseconds: 300));
      await settle(tester);
      expect(sharer.paths, isEmpty);
      expect(Directory(exportDir).existsSync(), isFalse);
    });

    testWidgets('export shares the zip and deletes it afterwards', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await seed();
        await write('photos/a.jpg', [1, 2]);
      });
      final sharer = _FakeSharer();
      await pump(tester, sharer: sharer);
      await openExport(tester);
      await tester.tap(find.byKey(const Key('export_include_media')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('export_confirm')));
      await tester.pump(const Duration(milliseconds: 300));
      await settle(tester);

      expect(sharer.paths, hasLength(1));
      expect(p.basename(sharer.paths.single), startsWith('asf_export_'));
      expect(sharer.entries.single, contains('spots.csv'));
      expect(sharer.entries.single, contains('photos/a.jpg'));
      expect(File(sharer.paths.single).existsSync(), isFalse);
      expect(find.text('Exporting data'), findsNothing);
    });

    testWidgets('export failure shows an error', (tester) async {
      final sharer = _FakeSharer();
      await pump(
        tester,
        sharer: sharer,
        fakeExporter: _ControlledExporter(error: Exception('disk full')),
      );
      await openExport(tester);
      await tester.tap(find.byKey(const Key('export_confirm')));
      await tester.pump(const Duration(milliseconds: 300));
      await settle(tester);
      expect(find.textContaining('Could not export'), findsOneWidget);
      expect(find.textContaining('disk full'), findsOneWidget);
      expect(find.text('Exporting data'), findsNothing);
      expect(sharer.paths, isEmpty);
    });

    Future<void> confirmExport(WidgetTester tester) async {
      await openExport(tester);
      await tester.tap(find.byKey(const Key('export_confirm')));
      await tester.pump(const Duration(milliseconds: 300));
      await settle(tester);
    }

    // Regression for the device hang: the dialog used to be closed with an
    // animated pop() in the same frame that started the share sheet, so the
    // activity paused with "Writing zip..." still on screen.
    testWidgets('progress dialog is gone before the share sheet opens', (
      tester,
    ) async {
      await tester.runAsync(seed);
      final sharer = _FakeSharer(
        progressDialogShown: () =>
            find.text('Exporting data').evaluate().isNotEmpty,
      );
      await pump(tester, sharer: sharer);
      await confirmExport(tester);
      expect(sharer.dialogShownAtShare, [false]);
      expect(find.text('Exporting data'), findsNothing);
    });

    testWidgets('a failure in the zip step closes the dialog with an error', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await seed();
        // A folder where the zip should go makes the zip isolate throw.
        await Directory(p.join(exportDir, exportFileName(exportTime)))
            .create(recursive: true);
      });
      final sharer = _FakeSharer();
      await pump(tester, sharer: sharer);
      await confirmExport(tester);
      expect(find.text('Exporting data'), findsNothing);
      expect(find.textContaining('Could not export'), findsOneWidget);
      expect(sharer.paths, isEmpty);
    });

    testWidgets('an error that is not an Exception also shows a message', (
      tester,
    ) async {
      await pump(
        tester,
        sharer: _FakeSharer(),
        fakeExporter: _ControlledExporter(error: StateError('broken')),
      );
      await confirmExport(tester);
      expect(find.text('Exporting data'), findsNothing);
      expect(find.textContaining('broken'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('an export that never finishes times out after 60 s', (
      tester,
    ) async {
      final sharer = _FakeSharer();
      await pump(
        tester,
        sharer: sharer,
        fakeExporter: _ControlledExporter(gate: Completer<void>()),
      );
      await confirmExport(tester);
      expect(find.text('Exporting data'), findsOneWidget);
      await tester.pump(exportTimeout - const Duration(seconds: 5));
      expect(find.text('Exporting data'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Exporting data'), findsNothing);
      expect(find.text('Could not export: timed out'), findsOneWidget);
      expect(sharer.paths, isEmpty);
    });

    testWidgets('an empty database reached by a stale screen says so', (
      tester,
    ) async {
      final sharer = _FakeSharer();
      await pump(tester, sharer: sharer);
      await confirmExport(tester);
      expect(find.text('Exporting data'), findsNothing);
      expect(find.text('Nothing to export'), findsOneWidget);
      expect(sharer.paths, isEmpty);
    });

    testWidgets('EXPORT DATA is disabled when there is nothing to export', (
      tester,
    ) async {
      await pump(tester, sharer: _FakeSharer(), usage: const StorageUsage([]));
      await openExport(tester);
      expect(find.text('Export data?'), findsNothing);
      expect(find.byKey(const Key('storage_export_hint')), findsOneWidget);
      expect(find.text('Nothing to export'), findsOneWidget);
    });

    AeroToggle filteredToggle(WidgetTester tester) => tester.widget<AeroToggle>(
      find.byKey(const Key('export_only_filtered')),
    );

    testWidgets('filtered-only toggle is disabled without a map filter', (
      tester,
    ) async {
      await tester.runAsync(seed);
      final sharer = _FakeSharer();
      await pump(tester, sharer: sharer);
      await openExport(tester);
      expect(find.text('Only data matching the map filters'), findsOneWidget);
      expect(filteredToggle(tester).value, isFalse);
      expect(filteredToggle(tester).onChanged, isNull);
      expect(find.byKey(const Key('export_no_filter_hint')), findsOneWidget);
      await tester.tap(find.byKey(const Key('export_only_filtered')));
      await tester.pump();
      expect(filteredToggle(tester).value, isFalse);

      await tester.tap(find.byKey(const Key('export_confirm')));
      await tester.pump(const Duration(milliseconds: 300));
      await settle(tester);
      final readme = sharer.texts.single['README.txt']!;
      expect(readme, contains('sound_readings.csv (3 rows)'));
      expect(readme, isNot(contains('map filters')));
    });

    testWidgets('with a map filter, the option is off by default', (
      tester,
    ) async {
      await tester.runAsync(seed);
      final sharer = _FakeSharer();
      await pump(tester, sharer: sharer, setFilter: (f) => f.setMaxDb(45));
      await openExport(tester);
      expect(filteredToggle(tester).value, isFalse);
      expect(filteredToggle(tester).onChanged, isNotNull);
      expect(find.byKey(const Key('export_no_filter_hint')), findsNothing);

      await tester.tap(find.byKey(const Key('export_confirm')));
      await tester.pump(const Duration(milliseconds: 300));
      await settle(tester);
      expect(
        sharer.texts.single['README.txt'],
        contains('sound_readings.csv (3 rows)'),
      );
    });

    testWidgets('turning the option on exports only the matching data', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await seed();
        // A loud one-off reading and a loud spot that the filter drops.
        await database
            .into(database.soundReadings)
            .insert(
              db.SoundReadingsCompanion.insert(
                latitude: 1,
                longitude: 2,
                accuracyM: 3,
                dbAvg: 75,
                dbMin: 70,
                dbMax: 80,
                recordedAt: DateTime(2025, 1, 1, 12),
              ),
            );
        await database
            .into(database.spots)
            .insert(
              db.SpotsCompanion.insert(
                title: 'Station',
                latitude: 1,
                longitude: 2,
                dbAvg: const Value(80),
                createdAt: DateTime(2025, 1, 4),
              ),
            );
      });
      final sharer = _FakeSharer();
      await pump(tester, sharer: sharer, setFilter: (f) => f.setMaxDb(60));
      await openExport(tester);
      await tester.tap(find.byKey(const Key('export_only_filtered')));
      await tester.pump();
      expect(filteredToggle(tester).value, isTrue);
      await tester.tap(find.byKey(const Key('export_confirm')));
      await tester.pump(const Duration(milliseconds: 300));
      await settle(tester);

      final texts = sharer.texts.single;
      final readings = parseCsv(texts['sound_readings.csv']!);
      expect(readings, hasLength(4));
      expect(readings.skip(1).map((r) => r[5]), everyElement('50.5'));
      final spots = parseCsv(texts['spots.csv']!);
      expect(spots.skip(1).map((r) => r[1]), ['Library', 'Park']);
      expect(parseCsv(texts['spot_3d_waypoints.csv']!), hasLength(3));
      expect(parseCsv(texts['walk_sessions.csv']!), hasLength(2));
      expect(texts['README.txt'], contains('Level at most 60 dB'));
      expect(File(sharer.paths.single).existsSync(), isFalse);
      expect(find.text('Exporting data'), findsNothing);
    });

    testWidgets('a filter matching nothing says so', (tester) async {
      await tester.runAsync(seed);
      final sharer = _FakeSharer();
      await pump(tester, sharer: sharer, setFilter: (f) => f.toggleMonth(12));
      await openExport(tester);
      await tester.tap(find.byKey(const Key('export_only_filtered')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('export_confirm')));
      await tester.pump(const Duration(milliseconds: 300));
      await settle(tester);
      expect(find.text('No data matches the map filters'), findsOneWidget);
      expect(find.text('Exporting data'), findsNothing);
      expect(sharer.paths, isEmpty);
    });

    for (final size in const [Size(320, 640), Size(640, 320)]) {
      testWidgets('export dialogs fit ${size.width.toInt()}x'
          '${size.height.toInt()} with 1.3x text', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        final gate = Completer<void>();
        await pump(
          tester,
          sharer: _FakeSharer(),
          fakeExporter: _ControlledExporter(
            gate: gate,
            error: Exception('stop'),
          ),
        );
        expect(tester.takeException(), isNull);
        await openExport(tester);
        expect(find.text('Export data?'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.byKey(const Key('export_confirm')));
        await tester.pump(const Duration(milliseconds: 300));
        await settle(tester);
        expect(find.text('Exporting data'), findsOneWidget);
        expect(find.text('Reading database...'), findsOneWidget);
        expect(tester.takeException(), isNull);

        gate.complete();
        await settle(tester);
        expect(find.text('Exporting data'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
