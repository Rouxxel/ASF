// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $WalkSessionsTable extends WalkSessions
    with TableInfo<$WalkSessionsTable, WalkSession> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $WalkSessionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _startedAtMeta = const VerificationMeta(
    'startedAt',
  );
  @override
  late final GeneratedColumn<DateTime> startedAt = GeneratedColumn<DateTime>(
    'started_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _endedAtMeta = const VerificationMeta(
    'endedAt',
  );
  @override
  late final GeneratedColumn<DateTime> endedAt = GeneratedColumn<DateTime>(
    'ended_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _distanceMetersMeta = const VerificationMeta(
    'distanceMeters',
  );
  @override
  late final GeneratedColumn<double> distanceMeters = GeneratedColumn<double>(
    'distance_meters',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _avgDbMeta = const VerificationMeta('avgDb');
  @override
  late final GeneratedColumn<double> avgDb = GeneratedColumn<double>(
    'avg_db',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    startedAt,
    endedAt,
    distanceMeters,
    avgDb,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'walk_sessions';
  @override
  VerificationContext validateIntegrity(
    Insertable<WalkSession> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('started_at')) {
      context.handle(
        _startedAtMeta,
        startedAt.isAcceptableOrUnknown(data['started_at']!, _startedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_startedAtMeta);
    }
    if (data.containsKey('ended_at')) {
      context.handle(
        _endedAtMeta,
        endedAt.isAcceptableOrUnknown(data['ended_at']!, _endedAtMeta),
      );
    }
    if (data.containsKey('distance_meters')) {
      context.handle(
        _distanceMetersMeta,
        distanceMeters.isAcceptableOrUnknown(
          data['distance_meters']!,
          _distanceMetersMeta,
        ),
      );
    }
    if (data.containsKey('avg_db')) {
      context.handle(
        _avgDbMeta,
        avgDb.isAcceptableOrUnknown(data['avg_db']!, _avgDbMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  WalkSession map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return WalkSession(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      startedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}started_at'],
      )!,
      endedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}ended_at'],
      ),
      distanceMeters: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}distance_meters'],
      )!,
      avgDb: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}avg_db'],
      ),
    );
  }

  @override
  $WalkSessionsTable createAlias(String alias) {
    return $WalkSessionsTable(attachedDatabase, alias);
  }
}

class WalkSession extends DataClass implements Insertable<WalkSession> {
  final int id;
  final DateTime startedAt;
  final DateTime? endedAt;
  final double distanceMeters;
  final double? avgDb;
  const WalkSession({
    required this.id,
    required this.startedAt,
    this.endedAt,
    required this.distanceMeters,
    this.avgDb,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['started_at'] = Variable<DateTime>(startedAt);
    if (!nullToAbsent || endedAt != null) {
      map['ended_at'] = Variable<DateTime>(endedAt);
    }
    map['distance_meters'] = Variable<double>(distanceMeters);
    if (!nullToAbsent || avgDb != null) {
      map['avg_db'] = Variable<double>(avgDb);
    }
    return map;
  }

  WalkSessionsCompanion toCompanion(bool nullToAbsent) {
    return WalkSessionsCompanion(
      id: Value(id),
      startedAt: Value(startedAt),
      endedAt: endedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(endedAt),
      distanceMeters: Value(distanceMeters),
      avgDb: avgDb == null && nullToAbsent
          ? const Value.absent()
          : Value(avgDb),
    );
  }

  factory WalkSession.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return WalkSession(
      id: serializer.fromJson<int>(json['id']),
      startedAt: serializer.fromJson<DateTime>(json['startedAt']),
      endedAt: serializer.fromJson<DateTime?>(json['endedAt']),
      distanceMeters: serializer.fromJson<double>(json['distanceMeters']),
      avgDb: serializer.fromJson<double?>(json['avgDb']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'startedAt': serializer.toJson<DateTime>(startedAt),
      'endedAt': serializer.toJson<DateTime?>(endedAt),
      'distanceMeters': serializer.toJson<double>(distanceMeters),
      'avgDb': serializer.toJson<double?>(avgDb),
    };
  }

  WalkSession copyWith({
    int? id,
    DateTime? startedAt,
    Value<DateTime?> endedAt = const Value.absent(),
    double? distanceMeters,
    Value<double?> avgDb = const Value.absent(),
  }) => WalkSession(
    id: id ?? this.id,
    startedAt: startedAt ?? this.startedAt,
    endedAt: endedAt.present ? endedAt.value : this.endedAt,
    distanceMeters: distanceMeters ?? this.distanceMeters,
    avgDb: avgDb.present ? avgDb.value : this.avgDb,
  );
  WalkSession copyWithCompanion(WalkSessionsCompanion data) {
    return WalkSession(
      id: data.id.present ? data.id.value : this.id,
      startedAt: data.startedAt.present ? data.startedAt.value : this.startedAt,
      endedAt: data.endedAt.present ? data.endedAt.value : this.endedAt,
      distanceMeters: data.distanceMeters.present
          ? data.distanceMeters.value
          : this.distanceMeters,
      avgDb: data.avgDb.present ? data.avgDb.value : this.avgDb,
    );
  }

  @override
  String toString() {
    return (StringBuffer('WalkSession(')
          ..write('id: $id, ')
          ..write('startedAt: $startedAt, ')
          ..write('endedAt: $endedAt, ')
          ..write('distanceMeters: $distanceMeters, ')
          ..write('avgDb: $avgDb')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, startedAt, endedAt, distanceMeters, avgDb);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is WalkSession &&
          other.id == this.id &&
          other.startedAt == this.startedAt &&
          other.endedAt == this.endedAt &&
          other.distanceMeters == this.distanceMeters &&
          other.avgDb == this.avgDb);
}

class WalkSessionsCompanion extends UpdateCompanion<WalkSession> {
  final Value<int> id;
  final Value<DateTime> startedAt;
  final Value<DateTime?> endedAt;
  final Value<double> distanceMeters;
  final Value<double?> avgDb;
  const WalkSessionsCompanion({
    this.id = const Value.absent(),
    this.startedAt = const Value.absent(),
    this.endedAt = const Value.absent(),
    this.distanceMeters = const Value.absent(),
    this.avgDb = const Value.absent(),
  });
  WalkSessionsCompanion.insert({
    this.id = const Value.absent(),
    required DateTime startedAt,
    this.endedAt = const Value.absent(),
    this.distanceMeters = const Value.absent(),
    this.avgDb = const Value.absent(),
  }) : startedAt = Value(startedAt);
  static Insertable<WalkSession> custom({
    Expression<int>? id,
    Expression<DateTime>? startedAt,
    Expression<DateTime>? endedAt,
    Expression<double>? distanceMeters,
    Expression<double>? avgDb,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (startedAt != null) 'started_at': startedAt,
      if (endedAt != null) 'ended_at': endedAt,
      if (distanceMeters != null) 'distance_meters': distanceMeters,
      if (avgDb != null) 'avg_db': avgDb,
    });
  }

  WalkSessionsCompanion copyWith({
    Value<int>? id,
    Value<DateTime>? startedAt,
    Value<DateTime?>? endedAt,
    Value<double>? distanceMeters,
    Value<double?>? avgDb,
  }) {
    return WalkSessionsCompanion(
      id: id ?? this.id,
      startedAt: startedAt ?? this.startedAt,
      endedAt: endedAt ?? this.endedAt,
      distanceMeters: distanceMeters ?? this.distanceMeters,
      avgDb: avgDb ?? this.avgDb,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (startedAt.present) {
      map['started_at'] = Variable<DateTime>(startedAt.value);
    }
    if (endedAt.present) {
      map['ended_at'] = Variable<DateTime>(endedAt.value);
    }
    if (distanceMeters.present) {
      map['distance_meters'] = Variable<double>(distanceMeters.value);
    }
    if (avgDb.present) {
      map['avg_db'] = Variable<double>(avgDb.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('WalkSessionsCompanion(')
          ..write('id: $id, ')
          ..write('startedAt: $startedAt, ')
          ..write('endedAt: $endedAt, ')
          ..write('distanceMeters: $distanceMeters, ')
          ..write('avgDb: $avgDb')
          ..write(')'))
        .toString();
  }
}

class $SoundReadingsTable extends SoundReadings
    with TableInfo<$SoundReadingsTable, SoundReading> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SoundReadingsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _sessionIdMeta = const VerificationMeta(
    'sessionId',
  );
  @override
  late final GeneratedColumn<int> sessionId = GeneratedColumn<int>(
    'session_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES walk_sessions (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _latitudeMeta = const VerificationMeta(
    'latitude',
  );
  @override
  late final GeneratedColumn<double> latitude = GeneratedColumn<double>(
    'latitude',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _longitudeMeta = const VerificationMeta(
    'longitude',
  );
  @override
  late final GeneratedColumn<double> longitude = GeneratedColumn<double>(
    'longitude',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _accuracyMMeta = const VerificationMeta(
    'accuracyM',
  );
  @override
  late final GeneratedColumn<double> accuracyM = GeneratedColumn<double>(
    'accuracy_m',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _dbAvgMeta = const VerificationMeta('dbAvg');
  @override
  late final GeneratedColumn<double> dbAvg = GeneratedColumn<double>(
    'db_avg',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _dbMinMeta = const VerificationMeta('dbMin');
  @override
  late final GeneratedColumn<double> dbMin = GeneratedColumn<double>(
    'db_min',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _dbMaxMeta = const VerificationMeta('dbMax');
  @override
  late final GeneratedColumn<double> dbMax = GeneratedColumn<double>(
    'db_max',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _recordedAtMeta = const VerificationMeta(
    'recordedAt',
  );
  @override
  late final GeneratedColumn<DateTime> recordedAt = GeneratedColumn<DateTime>(
    'recorded_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nowDbMeta = const VerificationMeta('nowDb');
  @override
  late final GeneratedColumn<double> nowDb = GeneratedColumn<double>(
    'now_db',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    sessionId,
    latitude,
    longitude,
    accuracyM,
    dbAvg,
    dbMin,
    dbMax,
    recordedAt,
    nowDb,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'sound_readings';
  @override
  VerificationContext validateIntegrity(
    Insertable<SoundReading> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('session_id')) {
      context.handle(
        _sessionIdMeta,
        sessionId.isAcceptableOrUnknown(data['session_id']!, _sessionIdMeta),
      );
    }
    if (data.containsKey('latitude')) {
      context.handle(
        _latitudeMeta,
        latitude.isAcceptableOrUnknown(data['latitude']!, _latitudeMeta),
      );
    } else if (isInserting) {
      context.missing(_latitudeMeta);
    }
    if (data.containsKey('longitude')) {
      context.handle(
        _longitudeMeta,
        longitude.isAcceptableOrUnknown(data['longitude']!, _longitudeMeta),
      );
    } else if (isInserting) {
      context.missing(_longitudeMeta);
    }
    if (data.containsKey('accuracy_m')) {
      context.handle(
        _accuracyMMeta,
        accuracyM.isAcceptableOrUnknown(data['accuracy_m']!, _accuracyMMeta),
      );
    } else if (isInserting) {
      context.missing(_accuracyMMeta);
    }
    if (data.containsKey('db_avg')) {
      context.handle(
        _dbAvgMeta,
        dbAvg.isAcceptableOrUnknown(data['db_avg']!, _dbAvgMeta),
      );
    } else if (isInserting) {
      context.missing(_dbAvgMeta);
    }
    if (data.containsKey('db_min')) {
      context.handle(
        _dbMinMeta,
        dbMin.isAcceptableOrUnknown(data['db_min']!, _dbMinMeta),
      );
    } else if (isInserting) {
      context.missing(_dbMinMeta);
    }
    if (data.containsKey('db_max')) {
      context.handle(
        _dbMaxMeta,
        dbMax.isAcceptableOrUnknown(data['db_max']!, _dbMaxMeta),
      );
    } else if (isInserting) {
      context.missing(_dbMaxMeta);
    }
    if (data.containsKey('recorded_at')) {
      context.handle(
        _recordedAtMeta,
        recordedAt.isAcceptableOrUnknown(data['recorded_at']!, _recordedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_recordedAtMeta);
    }
    if (data.containsKey('now_db')) {
      context.handle(
        _nowDbMeta,
        nowDb.isAcceptableOrUnknown(data['now_db']!, _nowDbMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  SoundReading map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SoundReading(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      sessionId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}session_id'],
      ),
      latitude: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}latitude'],
      )!,
      longitude: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}longitude'],
      )!,
      accuracyM: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}accuracy_m'],
      )!,
      dbAvg: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}db_avg'],
      )!,
      dbMin: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}db_min'],
      )!,
      dbMax: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}db_max'],
      )!,
      recordedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}recorded_at'],
      )!,
      nowDb: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}now_db'],
      ),
    );
  }

  @override
  $SoundReadingsTable createAlias(String alias) {
    return $SoundReadingsTable(attachedDatabase, alias);
  }
}

class SoundReading extends DataClass implements Insertable<SoundReading> {
  final int id;
  final int? sessionId;
  final double latitude;
  final double longitude;
  final double accuracyM;
  final double dbAvg;
  final double dbMin;
  final double dbMax;
  final DateTime recordedAt;

  /// Instant (fast-weighted) calibrated level at the moment of the reading.
  /// Null for readings stored before schema version 2 and when no finite
  /// level was available. Declared last so new and migrated databases have
  /// the same column order.
  final double? nowDb;
  const SoundReading({
    required this.id,
    this.sessionId,
    required this.latitude,
    required this.longitude,
    required this.accuracyM,
    required this.dbAvg,
    required this.dbMin,
    required this.dbMax,
    required this.recordedAt,
    this.nowDb,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    if (!nullToAbsent || sessionId != null) {
      map['session_id'] = Variable<int>(sessionId);
    }
    map['latitude'] = Variable<double>(latitude);
    map['longitude'] = Variable<double>(longitude);
    map['accuracy_m'] = Variable<double>(accuracyM);
    map['db_avg'] = Variable<double>(dbAvg);
    map['db_min'] = Variable<double>(dbMin);
    map['db_max'] = Variable<double>(dbMax);
    map['recorded_at'] = Variable<DateTime>(recordedAt);
    if (!nullToAbsent || nowDb != null) {
      map['now_db'] = Variable<double>(nowDb);
    }
    return map;
  }

  SoundReadingsCompanion toCompanion(bool nullToAbsent) {
    return SoundReadingsCompanion(
      id: Value(id),
      sessionId: sessionId == null && nullToAbsent
          ? const Value.absent()
          : Value(sessionId),
      latitude: Value(latitude),
      longitude: Value(longitude),
      accuracyM: Value(accuracyM),
      dbAvg: Value(dbAvg),
      dbMin: Value(dbMin),
      dbMax: Value(dbMax),
      recordedAt: Value(recordedAt),
      nowDb: nowDb == null && nullToAbsent
          ? const Value.absent()
          : Value(nowDb),
    );
  }

  factory SoundReading.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SoundReading(
      id: serializer.fromJson<int>(json['id']),
      sessionId: serializer.fromJson<int?>(json['sessionId']),
      latitude: serializer.fromJson<double>(json['latitude']),
      longitude: serializer.fromJson<double>(json['longitude']),
      accuracyM: serializer.fromJson<double>(json['accuracyM']),
      dbAvg: serializer.fromJson<double>(json['dbAvg']),
      dbMin: serializer.fromJson<double>(json['dbMin']),
      dbMax: serializer.fromJson<double>(json['dbMax']),
      recordedAt: serializer.fromJson<DateTime>(json['recordedAt']),
      nowDb: serializer.fromJson<double?>(json['nowDb']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'sessionId': serializer.toJson<int?>(sessionId),
      'latitude': serializer.toJson<double>(latitude),
      'longitude': serializer.toJson<double>(longitude),
      'accuracyM': serializer.toJson<double>(accuracyM),
      'dbAvg': serializer.toJson<double>(dbAvg),
      'dbMin': serializer.toJson<double>(dbMin),
      'dbMax': serializer.toJson<double>(dbMax),
      'recordedAt': serializer.toJson<DateTime>(recordedAt),
      'nowDb': serializer.toJson<double?>(nowDb),
    };
  }

  SoundReading copyWith({
    int? id,
    Value<int?> sessionId = const Value.absent(),
    double? latitude,
    double? longitude,
    double? accuracyM,
    double? dbAvg,
    double? dbMin,
    double? dbMax,
    DateTime? recordedAt,
    Value<double?> nowDb = const Value.absent(),
  }) => SoundReading(
    id: id ?? this.id,
    sessionId: sessionId.present ? sessionId.value : this.sessionId,
    latitude: latitude ?? this.latitude,
    longitude: longitude ?? this.longitude,
    accuracyM: accuracyM ?? this.accuracyM,
    dbAvg: dbAvg ?? this.dbAvg,
    dbMin: dbMin ?? this.dbMin,
    dbMax: dbMax ?? this.dbMax,
    recordedAt: recordedAt ?? this.recordedAt,
    nowDb: nowDb.present ? nowDb.value : this.nowDb,
  );
  SoundReading copyWithCompanion(SoundReadingsCompanion data) {
    return SoundReading(
      id: data.id.present ? data.id.value : this.id,
      sessionId: data.sessionId.present ? data.sessionId.value : this.sessionId,
      latitude: data.latitude.present ? data.latitude.value : this.latitude,
      longitude: data.longitude.present ? data.longitude.value : this.longitude,
      accuracyM: data.accuracyM.present ? data.accuracyM.value : this.accuracyM,
      dbAvg: data.dbAvg.present ? data.dbAvg.value : this.dbAvg,
      dbMin: data.dbMin.present ? data.dbMin.value : this.dbMin,
      dbMax: data.dbMax.present ? data.dbMax.value : this.dbMax,
      recordedAt: data.recordedAt.present
          ? data.recordedAt.value
          : this.recordedAt,
      nowDb: data.nowDb.present ? data.nowDb.value : this.nowDb,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SoundReading(')
          ..write('id: $id, ')
          ..write('sessionId: $sessionId, ')
          ..write('latitude: $latitude, ')
          ..write('longitude: $longitude, ')
          ..write('accuracyM: $accuracyM, ')
          ..write('dbAvg: $dbAvg, ')
          ..write('dbMin: $dbMin, ')
          ..write('dbMax: $dbMax, ')
          ..write('recordedAt: $recordedAt, ')
          ..write('nowDb: $nowDb')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    sessionId,
    latitude,
    longitude,
    accuracyM,
    dbAvg,
    dbMin,
    dbMax,
    recordedAt,
    nowDb,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SoundReading &&
          other.id == this.id &&
          other.sessionId == this.sessionId &&
          other.latitude == this.latitude &&
          other.longitude == this.longitude &&
          other.accuracyM == this.accuracyM &&
          other.dbAvg == this.dbAvg &&
          other.dbMin == this.dbMin &&
          other.dbMax == this.dbMax &&
          other.recordedAt == this.recordedAt &&
          other.nowDb == this.nowDb);
}

class SoundReadingsCompanion extends UpdateCompanion<SoundReading> {
  final Value<int> id;
  final Value<int?> sessionId;
  final Value<double> latitude;
  final Value<double> longitude;
  final Value<double> accuracyM;
  final Value<double> dbAvg;
  final Value<double> dbMin;
  final Value<double> dbMax;
  final Value<DateTime> recordedAt;
  final Value<double?> nowDb;
  const SoundReadingsCompanion({
    this.id = const Value.absent(),
    this.sessionId = const Value.absent(),
    this.latitude = const Value.absent(),
    this.longitude = const Value.absent(),
    this.accuracyM = const Value.absent(),
    this.dbAvg = const Value.absent(),
    this.dbMin = const Value.absent(),
    this.dbMax = const Value.absent(),
    this.recordedAt = const Value.absent(),
    this.nowDb = const Value.absent(),
  });
  SoundReadingsCompanion.insert({
    this.id = const Value.absent(),
    this.sessionId = const Value.absent(),
    required double latitude,
    required double longitude,
    required double accuracyM,
    required double dbAvg,
    required double dbMin,
    required double dbMax,
    required DateTime recordedAt,
    this.nowDb = const Value.absent(),
  }) : latitude = Value(latitude),
       longitude = Value(longitude),
       accuracyM = Value(accuracyM),
       dbAvg = Value(dbAvg),
       dbMin = Value(dbMin),
       dbMax = Value(dbMax),
       recordedAt = Value(recordedAt);
  static Insertable<SoundReading> custom({
    Expression<int>? id,
    Expression<int>? sessionId,
    Expression<double>? latitude,
    Expression<double>? longitude,
    Expression<double>? accuracyM,
    Expression<double>? dbAvg,
    Expression<double>? dbMin,
    Expression<double>? dbMax,
    Expression<DateTime>? recordedAt,
    Expression<double>? nowDb,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (sessionId != null) 'session_id': sessionId,
      if (latitude != null) 'latitude': latitude,
      if (longitude != null) 'longitude': longitude,
      if (accuracyM != null) 'accuracy_m': accuracyM,
      if (dbAvg != null) 'db_avg': dbAvg,
      if (dbMin != null) 'db_min': dbMin,
      if (dbMax != null) 'db_max': dbMax,
      if (recordedAt != null) 'recorded_at': recordedAt,
      if (nowDb != null) 'now_db': nowDb,
    });
  }

  SoundReadingsCompanion copyWith({
    Value<int>? id,
    Value<int?>? sessionId,
    Value<double>? latitude,
    Value<double>? longitude,
    Value<double>? accuracyM,
    Value<double>? dbAvg,
    Value<double>? dbMin,
    Value<double>? dbMax,
    Value<DateTime>? recordedAt,
    Value<double?>? nowDb,
  }) {
    return SoundReadingsCompanion(
      id: id ?? this.id,
      sessionId: sessionId ?? this.sessionId,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      accuracyM: accuracyM ?? this.accuracyM,
      dbAvg: dbAvg ?? this.dbAvg,
      dbMin: dbMin ?? this.dbMin,
      dbMax: dbMax ?? this.dbMax,
      recordedAt: recordedAt ?? this.recordedAt,
      nowDb: nowDb ?? this.nowDb,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (sessionId.present) {
      map['session_id'] = Variable<int>(sessionId.value);
    }
    if (latitude.present) {
      map['latitude'] = Variable<double>(latitude.value);
    }
    if (longitude.present) {
      map['longitude'] = Variable<double>(longitude.value);
    }
    if (accuracyM.present) {
      map['accuracy_m'] = Variable<double>(accuracyM.value);
    }
    if (dbAvg.present) {
      map['db_avg'] = Variable<double>(dbAvg.value);
    }
    if (dbMin.present) {
      map['db_min'] = Variable<double>(dbMin.value);
    }
    if (dbMax.present) {
      map['db_max'] = Variable<double>(dbMax.value);
    }
    if (recordedAt.present) {
      map['recorded_at'] = Variable<DateTime>(recordedAt.value);
    }
    if (nowDb.present) {
      map['now_db'] = Variable<double>(nowDb.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SoundReadingsCompanion(')
          ..write('id: $id, ')
          ..write('sessionId: $sessionId, ')
          ..write('latitude: $latitude, ')
          ..write('longitude: $longitude, ')
          ..write('accuracyM: $accuracyM, ')
          ..write('dbAvg: $dbAvg, ')
          ..write('dbMin: $dbMin, ')
          ..write('dbMax: $dbMax, ')
          ..write('recordedAt: $recordedAt, ')
          ..write('nowDb: $nowDb')
          ..write(')'))
        .toString();
  }
}

class $SpotsTable extends Spots with TableInfo<$SpotsTable, Spot> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SpotsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _tagMeta = const VerificationMeta('tag');
  @override
  late final GeneratedColumn<String> tag = GeneratedColumn<String>(
    'tag',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _notesMeta = const VerificationMeta('notes');
  @override
  late final GeneratedColumn<String> notes = GeneratedColumn<String>(
    'notes',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _latitudeMeta = const VerificationMeta(
    'latitude',
  );
  @override
  late final GeneratedColumn<double> latitude = GeneratedColumn<double>(
    'latitude',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _longitudeMeta = const VerificationMeta(
    'longitude',
  );
  @override
  late final GeneratedColumn<double> longitude = GeneratedColumn<double>(
    'longitude',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _headingDegMeta = const VerificationMeta(
    'headingDeg',
  );
  @override
  late final GeneratedColumn<double> headingDeg = GeneratedColumn<double>(
    'heading_deg',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _dbAvgMeta = const VerificationMeta('dbAvg');
  @override
  late final GeneratedColumn<double> dbAvg = GeneratedColumn<double>(
    'db_avg',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _photoPathMeta = const VerificationMeta(
    'photoPath',
  );
  @override
  late final GeneratedColumn<String> photoPath = GeneratedColumn<String>(
    'photo_path',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _glbPathMeta = const VerificationMeta(
    'glbPath',
  );
  @override
  late final GeneratedColumn<String> glbPath = GeneratedColumn<String>(
    'glb_path',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _glbSizeBytesMeta = const VerificationMeta(
    'glbSizeBytes',
  );
  @override
  late final GeneratedColumn<int> glbSizeBytes = GeneratedColumn<int>(
    'glb_size_bytes',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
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
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'spots';
  @override
  VerificationContext validateIntegrity(
    Insertable<Spot> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('tag')) {
      context.handle(
        _tagMeta,
        tag.isAcceptableOrUnknown(data['tag']!, _tagMeta),
      );
    }
    if (data.containsKey('notes')) {
      context.handle(
        _notesMeta,
        notes.isAcceptableOrUnknown(data['notes']!, _notesMeta),
      );
    }
    if (data.containsKey('latitude')) {
      context.handle(
        _latitudeMeta,
        latitude.isAcceptableOrUnknown(data['latitude']!, _latitudeMeta),
      );
    } else if (isInserting) {
      context.missing(_latitudeMeta);
    }
    if (data.containsKey('longitude')) {
      context.handle(
        _longitudeMeta,
        longitude.isAcceptableOrUnknown(data['longitude']!, _longitudeMeta),
      );
    } else if (isInserting) {
      context.missing(_longitudeMeta);
    }
    if (data.containsKey('heading_deg')) {
      context.handle(
        _headingDegMeta,
        headingDeg.isAcceptableOrUnknown(data['heading_deg']!, _headingDegMeta),
      );
    }
    if (data.containsKey('db_avg')) {
      context.handle(
        _dbAvgMeta,
        dbAvg.isAcceptableOrUnknown(data['db_avg']!, _dbAvgMeta),
      );
    }
    if (data.containsKey('photo_path')) {
      context.handle(
        _photoPathMeta,
        photoPath.isAcceptableOrUnknown(data['photo_path']!, _photoPathMeta),
      );
    }
    if (data.containsKey('glb_path')) {
      context.handle(
        _glbPathMeta,
        glbPath.isAcceptableOrUnknown(data['glb_path']!, _glbPathMeta),
      );
    }
    if (data.containsKey('glb_size_bytes')) {
      context.handle(
        _glbSizeBytesMeta,
        glbSizeBytes.isAcceptableOrUnknown(
          data['glb_size_bytes']!,
          _glbSizeBytesMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Spot map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Spot(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      tag: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tag'],
      ),
      notes: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}notes'],
      ),
      latitude: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}latitude'],
      )!,
      longitude: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}longitude'],
      )!,
      headingDeg: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}heading_deg'],
      ),
      dbAvg: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}db_avg'],
      ),
      photoPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}photo_path'],
      ),
      glbPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}glb_path'],
      ),
      glbSizeBytes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}glb_size_bytes'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $SpotsTable createAlias(String alias) {
    return $SpotsTable(attachedDatabase, alias);
  }
}

class Spot extends DataClass implements Insertable<Spot> {
  final int id;
  final String title;
  final String? tag;
  final String? notes;
  final double latitude;
  final double longitude;
  final double? headingDeg;
  final double? dbAvg;
  final String? photoPath;
  final String? glbPath;
  final int? glbSizeBytes;
  final DateTime createdAt;
  const Spot({
    required this.id,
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
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['title'] = Variable<String>(title);
    if (!nullToAbsent || tag != null) {
      map['tag'] = Variable<String>(tag);
    }
    if (!nullToAbsent || notes != null) {
      map['notes'] = Variable<String>(notes);
    }
    map['latitude'] = Variable<double>(latitude);
    map['longitude'] = Variable<double>(longitude);
    if (!nullToAbsent || headingDeg != null) {
      map['heading_deg'] = Variable<double>(headingDeg);
    }
    if (!nullToAbsent || dbAvg != null) {
      map['db_avg'] = Variable<double>(dbAvg);
    }
    if (!nullToAbsent || photoPath != null) {
      map['photo_path'] = Variable<String>(photoPath);
    }
    if (!nullToAbsent || glbPath != null) {
      map['glb_path'] = Variable<String>(glbPath);
    }
    if (!nullToAbsent || glbSizeBytes != null) {
      map['glb_size_bytes'] = Variable<int>(glbSizeBytes);
    }
    map['created_at'] = Variable<DateTime>(createdAt);
    return map;
  }

  SpotsCompanion toCompanion(bool nullToAbsent) {
    return SpotsCompanion(
      id: Value(id),
      title: Value(title),
      tag: tag == null && nullToAbsent ? const Value.absent() : Value(tag),
      notes: notes == null && nullToAbsent
          ? const Value.absent()
          : Value(notes),
      latitude: Value(latitude),
      longitude: Value(longitude),
      headingDeg: headingDeg == null && nullToAbsent
          ? const Value.absent()
          : Value(headingDeg),
      dbAvg: dbAvg == null && nullToAbsent
          ? const Value.absent()
          : Value(dbAvg),
      photoPath: photoPath == null && nullToAbsent
          ? const Value.absent()
          : Value(photoPath),
      glbPath: glbPath == null && nullToAbsent
          ? const Value.absent()
          : Value(glbPath),
      glbSizeBytes: glbSizeBytes == null && nullToAbsent
          ? const Value.absent()
          : Value(glbSizeBytes),
      createdAt: Value(createdAt),
    );
  }

  factory Spot.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Spot(
      id: serializer.fromJson<int>(json['id']),
      title: serializer.fromJson<String>(json['title']),
      tag: serializer.fromJson<String?>(json['tag']),
      notes: serializer.fromJson<String?>(json['notes']),
      latitude: serializer.fromJson<double>(json['latitude']),
      longitude: serializer.fromJson<double>(json['longitude']),
      headingDeg: serializer.fromJson<double?>(json['headingDeg']),
      dbAvg: serializer.fromJson<double?>(json['dbAvg']),
      photoPath: serializer.fromJson<String?>(json['photoPath']),
      glbPath: serializer.fromJson<String?>(json['glbPath']),
      glbSizeBytes: serializer.fromJson<int?>(json['glbSizeBytes']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'title': serializer.toJson<String>(title),
      'tag': serializer.toJson<String?>(tag),
      'notes': serializer.toJson<String?>(notes),
      'latitude': serializer.toJson<double>(latitude),
      'longitude': serializer.toJson<double>(longitude),
      'headingDeg': serializer.toJson<double?>(headingDeg),
      'dbAvg': serializer.toJson<double?>(dbAvg),
      'photoPath': serializer.toJson<String?>(photoPath),
      'glbPath': serializer.toJson<String?>(glbPath),
      'glbSizeBytes': serializer.toJson<int?>(glbSizeBytes),
      'createdAt': serializer.toJson<DateTime>(createdAt),
    };
  }

  Spot copyWith({
    int? id,
    String? title,
    Value<String?> tag = const Value.absent(),
    Value<String?> notes = const Value.absent(),
    double? latitude,
    double? longitude,
    Value<double?> headingDeg = const Value.absent(),
    Value<double?> dbAvg = const Value.absent(),
    Value<String?> photoPath = const Value.absent(),
    Value<String?> glbPath = const Value.absent(),
    Value<int?> glbSizeBytes = const Value.absent(),
    DateTime? createdAt,
  }) => Spot(
    id: id ?? this.id,
    title: title ?? this.title,
    tag: tag.present ? tag.value : this.tag,
    notes: notes.present ? notes.value : this.notes,
    latitude: latitude ?? this.latitude,
    longitude: longitude ?? this.longitude,
    headingDeg: headingDeg.present ? headingDeg.value : this.headingDeg,
    dbAvg: dbAvg.present ? dbAvg.value : this.dbAvg,
    photoPath: photoPath.present ? photoPath.value : this.photoPath,
    glbPath: glbPath.present ? glbPath.value : this.glbPath,
    glbSizeBytes: glbSizeBytes.present ? glbSizeBytes.value : this.glbSizeBytes,
    createdAt: createdAt ?? this.createdAt,
  );
  Spot copyWithCompanion(SpotsCompanion data) {
    return Spot(
      id: data.id.present ? data.id.value : this.id,
      title: data.title.present ? data.title.value : this.title,
      tag: data.tag.present ? data.tag.value : this.tag,
      notes: data.notes.present ? data.notes.value : this.notes,
      latitude: data.latitude.present ? data.latitude.value : this.latitude,
      longitude: data.longitude.present ? data.longitude.value : this.longitude,
      headingDeg: data.headingDeg.present
          ? data.headingDeg.value
          : this.headingDeg,
      dbAvg: data.dbAvg.present ? data.dbAvg.value : this.dbAvg,
      photoPath: data.photoPath.present ? data.photoPath.value : this.photoPath,
      glbPath: data.glbPath.present ? data.glbPath.value : this.glbPath,
      glbSizeBytes: data.glbSizeBytes.present
          ? data.glbSizeBytes.value
          : this.glbSizeBytes,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Spot(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('tag: $tag, ')
          ..write('notes: $notes, ')
          ..write('latitude: $latitude, ')
          ..write('longitude: $longitude, ')
          ..write('headingDeg: $headingDeg, ')
          ..write('dbAvg: $dbAvg, ')
          ..write('photoPath: $photoPath, ')
          ..write('glbPath: $glbPath, ')
          ..write('glbSizeBytes: $glbSizeBytes, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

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
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Spot &&
          other.id == this.id &&
          other.title == this.title &&
          other.tag == this.tag &&
          other.notes == this.notes &&
          other.latitude == this.latitude &&
          other.longitude == this.longitude &&
          other.headingDeg == this.headingDeg &&
          other.dbAvg == this.dbAvg &&
          other.photoPath == this.photoPath &&
          other.glbPath == this.glbPath &&
          other.glbSizeBytes == this.glbSizeBytes &&
          other.createdAt == this.createdAt);
}

class SpotsCompanion extends UpdateCompanion<Spot> {
  final Value<int> id;
  final Value<String> title;
  final Value<String?> tag;
  final Value<String?> notes;
  final Value<double> latitude;
  final Value<double> longitude;
  final Value<double?> headingDeg;
  final Value<double?> dbAvg;
  final Value<String?> photoPath;
  final Value<String?> glbPath;
  final Value<int?> glbSizeBytes;
  final Value<DateTime> createdAt;
  const SpotsCompanion({
    this.id = const Value.absent(),
    this.title = const Value.absent(),
    this.tag = const Value.absent(),
    this.notes = const Value.absent(),
    this.latitude = const Value.absent(),
    this.longitude = const Value.absent(),
    this.headingDeg = const Value.absent(),
    this.dbAvg = const Value.absent(),
    this.photoPath = const Value.absent(),
    this.glbPath = const Value.absent(),
    this.glbSizeBytes = const Value.absent(),
    this.createdAt = const Value.absent(),
  });
  SpotsCompanion.insert({
    this.id = const Value.absent(),
    required String title,
    this.tag = const Value.absent(),
    this.notes = const Value.absent(),
    required double latitude,
    required double longitude,
    this.headingDeg = const Value.absent(),
    this.dbAvg = const Value.absent(),
    this.photoPath = const Value.absent(),
    this.glbPath = const Value.absent(),
    this.glbSizeBytes = const Value.absent(),
    required DateTime createdAt,
  }) : title = Value(title),
       latitude = Value(latitude),
       longitude = Value(longitude),
       createdAt = Value(createdAt);
  static Insertable<Spot> custom({
    Expression<int>? id,
    Expression<String>? title,
    Expression<String>? tag,
    Expression<String>? notes,
    Expression<double>? latitude,
    Expression<double>? longitude,
    Expression<double>? headingDeg,
    Expression<double>? dbAvg,
    Expression<String>? photoPath,
    Expression<String>? glbPath,
    Expression<int>? glbSizeBytes,
    Expression<DateTime>? createdAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (title != null) 'title': title,
      if (tag != null) 'tag': tag,
      if (notes != null) 'notes': notes,
      if (latitude != null) 'latitude': latitude,
      if (longitude != null) 'longitude': longitude,
      if (headingDeg != null) 'heading_deg': headingDeg,
      if (dbAvg != null) 'db_avg': dbAvg,
      if (photoPath != null) 'photo_path': photoPath,
      if (glbPath != null) 'glb_path': glbPath,
      if (glbSizeBytes != null) 'glb_size_bytes': glbSizeBytes,
      if (createdAt != null) 'created_at': createdAt,
    });
  }

  SpotsCompanion copyWith({
    Value<int>? id,
    Value<String>? title,
    Value<String?>? tag,
    Value<String?>? notes,
    Value<double>? latitude,
    Value<double>? longitude,
    Value<double?>? headingDeg,
    Value<double?>? dbAvg,
    Value<String?>? photoPath,
    Value<String?>? glbPath,
    Value<int?>? glbSizeBytes,
    Value<DateTime>? createdAt,
  }) {
    return SpotsCompanion(
      id: id ?? this.id,
      title: title ?? this.title,
      tag: tag ?? this.tag,
      notes: notes ?? this.notes,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      headingDeg: headingDeg ?? this.headingDeg,
      dbAvg: dbAvg ?? this.dbAvg,
      photoPath: photoPath ?? this.photoPath,
      glbPath: glbPath ?? this.glbPath,
      glbSizeBytes: glbSizeBytes ?? this.glbSizeBytes,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (tag.present) {
      map['tag'] = Variable<String>(tag.value);
    }
    if (notes.present) {
      map['notes'] = Variable<String>(notes.value);
    }
    if (latitude.present) {
      map['latitude'] = Variable<double>(latitude.value);
    }
    if (longitude.present) {
      map['longitude'] = Variable<double>(longitude.value);
    }
    if (headingDeg.present) {
      map['heading_deg'] = Variable<double>(headingDeg.value);
    }
    if (dbAvg.present) {
      map['db_avg'] = Variable<double>(dbAvg.value);
    }
    if (photoPath.present) {
      map['photo_path'] = Variable<String>(photoPath.value);
    }
    if (glbPath.present) {
      map['glb_path'] = Variable<String>(glbPath.value);
    }
    if (glbSizeBytes.present) {
      map['glb_size_bytes'] = Variable<int>(glbSizeBytes.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SpotsCompanion(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('tag: $tag, ')
          ..write('notes: $notes, ')
          ..write('latitude: $latitude, ')
          ..write('longitude: $longitude, ')
          ..write('headingDeg: $headingDeg, ')
          ..write('dbAvg: $dbAvg, ')
          ..write('photoPath: $photoPath, ')
          ..write('glbPath: $glbPath, ')
          ..write('glbSizeBytes: $glbSizeBytes, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }
}

class $Spot3dWaypointsTable extends Spot3dWaypoints
    with TableInfo<$Spot3dWaypointsTable, Spot3dWaypoint> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $Spot3dWaypointsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _spotIdMeta = const VerificationMeta('spotId');
  @override
  late final GeneratedColumn<int> spotId = GeneratedColumn<int>(
    'spot_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES spots (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _posXMeta = const VerificationMeta('posX');
  @override
  late final GeneratedColumn<double> posX = GeneratedColumn<double>(
    'pos_x',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _posYMeta = const VerificationMeta('posY');
  @override
  late final GeneratedColumn<double> posY = GeneratedColumn<double>(
    'pos_y',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _posZMeta = const VerificationMeta('posZ');
  @override
  late final GeneratedColumn<double> posZ = GeneratedColumn<double>(
    'pos_z',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _dbValueMeta = const VerificationMeta(
    'dbValue',
  );
  @override
  late final GeneratedColumn<double> dbValue = GeneratedColumn<double>(
    'db_value',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _offsetMsMeta = const VerificationMeta(
    'offsetMs',
  );
  @override
  late final GeneratedColumn<int> offsetMs = GeneratedColumn<int>(
    'offset_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    spotId,
    posX,
    posY,
    posZ,
    dbValue,
    offsetMs,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'spot3d_waypoints';
  @override
  VerificationContext validateIntegrity(
    Insertable<Spot3dWaypoint> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('spot_id')) {
      context.handle(
        _spotIdMeta,
        spotId.isAcceptableOrUnknown(data['spot_id']!, _spotIdMeta),
      );
    } else if (isInserting) {
      context.missing(_spotIdMeta);
    }
    if (data.containsKey('pos_x')) {
      context.handle(
        _posXMeta,
        posX.isAcceptableOrUnknown(data['pos_x']!, _posXMeta),
      );
    } else if (isInserting) {
      context.missing(_posXMeta);
    }
    if (data.containsKey('pos_y')) {
      context.handle(
        _posYMeta,
        posY.isAcceptableOrUnknown(data['pos_y']!, _posYMeta),
      );
    } else if (isInserting) {
      context.missing(_posYMeta);
    }
    if (data.containsKey('pos_z')) {
      context.handle(
        _posZMeta,
        posZ.isAcceptableOrUnknown(data['pos_z']!, _posZMeta),
      );
    } else if (isInserting) {
      context.missing(_posZMeta);
    }
    if (data.containsKey('db_value')) {
      context.handle(
        _dbValueMeta,
        dbValue.isAcceptableOrUnknown(data['db_value']!, _dbValueMeta),
      );
    } else if (isInserting) {
      context.missing(_dbValueMeta);
    }
    if (data.containsKey('offset_ms')) {
      context.handle(
        _offsetMsMeta,
        offsetMs.isAcceptableOrUnknown(data['offset_ms']!, _offsetMsMeta),
      );
    } else if (isInserting) {
      context.missing(_offsetMsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Spot3dWaypoint map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Spot3dWaypoint(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      spotId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}spot_id'],
      )!,
      posX: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}pos_x'],
      )!,
      posY: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}pos_y'],
      )!,
      posZ: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}pos_z'],
      )!,
      dbValue: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}db_value'],
      )!,
      offsetMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}offset_ms'],
      )!,
    );
  }

  @override
  $Spot3dWaypointsTable createAlias(String alias) {
    return $Spot3dWaypointsTable(attachedDatabase, alias);
  }
}

class Spot3dWaypoint extends DataClass implements Insertable<Spot3dWaypoint> {
  final int id;
  final int spotId;
  final double posX;
  final double posY;
  final double posZ;
  final double dbValue;
  final int offsetMs;
  const Spot3dWaypoint({
    required this.id,
    required this.spotId,
    required this.posX,
    required this.posY,
    required this.posZ,
    required this.dbValue,
    required this.offsetMs,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['spot_id'] = Variable<int>(spotId);
    map['pos_x'] = Variable<double>(posX);
    map['pos_y'] = Variable<double>(posY);
    map['pos_z'] = Variable<double>(posZ);
    map['db_value'] = Variable<double>(dbValue);
    map['offset_ms'] = Variable<int>(offsetMs);
    return map;
  }

  Spot3dWaypointsCompanion toCompanion(bool nullToAbsent) {
    return Spot3dWaypointsCompanion(
      id: Value(id),
      spotId: Value(spotId),
      posX: Value(posX),
      posY: Value(posY),
      posZ: Value(posZ),
      dbValue: Value(dbValue),
      offsetMs: Value(offsetMs),
    );
  }

  factory Spot3dWaypoint.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Spot3dWaypoint(
      id: serializer.fromJson<int>(json['id']),
      spotId: serializer.fromJson<int>(json['spotId']),
      posX: serializer.fromJson<double>(json['posX']),
      posY: serializer.fromJson<double>(json['posY']),
      posZ: serializer.fromJson<double>(json['posZ']),
      dbValue: serializer.fromJson<double>(json['dbValue']),
      offsetMs: serializer.fromJson<int>(json['offsetMs']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'spotId': serializer.toJson<int>(spotId),
      'posX': serializer.toJson<double>(posX),
      'posY': serializer.toJson<double>(posY),
      'posZ': serializer.toJson<double>(posZ),
      'dbValue': serializer.toJson<double>(dbValue),
      'offsetMs': serializer.toJson<int>(offsetMs),
    };
  }

  Spot3dWaypoint copyWith({
    int? id,
    int? spotId,
    double? posX,
    double? posY,
    double? posZ,
    double? dbValue,
    int? offsetMs,
  }) => Spot3dWaypoint(
    id: id ?? this.id,
    spotId: spotId ?? this.spotId,
    posX: posX ?? this.posX,
    posY: posY ?? this.posY,
    posZ: posZ ?? this.posZ,
    dbValue: dbValue ?? this.dbValue,
    offsetMs: offsetMs ?? this.offsetMs,
  );
  Spot3dWaypoint copyWithCompanion(Spot3dWaypointsCompanion data) {
    return Spot3dWaypoint(
      id: data.id.present ? data.id.value : this.id,
      spotId: data.spotId.present ? data.spotId.value : this.spotId,
      posX: data.posX.present ? data.posX.value : this.posX,
      posY: data.posY.present ? data.posY.value : this.posY,
      posZ: data.posZ.present ? data.posZ.value : this.posZ,
      dbValue: data.dbValue.present ? data.dbValue.value : this.dbValue,
      offsetMs: data.offsetMs.present ? data.offsetMs.value : this.offsetMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Spot3dWaypoint(')
          ..write('id: $id, ')
          ..write('spotId: $spotId, ')
          ..write('posX: $posX, ')
          ..write('posY: $posY, ')
          ..write('posZ: $posZ, ')
          ..write('dbValue: $dbValue, ')
          ..write('offsetMs: $offsetMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, spotId, posX, posY, posZ, dbValue, offsetMs);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Spot3dWaypoint &&
          other.id == this.id &&
          other.spotId == this.spotId &&
          other.posX == this.posX &&
          other.posY == this.posY &&
          other.posZ == this.posZ &&
          other.dbValue == this.dbValue &&
          other.offsetMs == this.offsetMs);
}

class Spot3dWaypointsCompanion extends UpdateCompanion<Spot3dWaypoint> {
  final Value<int> id;
  final Value<int> spotId;
  final Value<double> posX;
  final Value<double> posY;
  final Value<double> posZ;
  final Value<double> dbValue;
  final Value<int> offsetMs;
  const Spot3dWaypointsCompanion({
    this.id = const Value.absent(),
    this.spotId = const Value.absent(),
    this.posX = const Value.absent(),
    this.posY = const Value.absent(),
    this.posZ = const Value.absent(),
    this.dbValue = const Value.absent(),
    this.offsetMs = const Value.absent(),
  });
  Spot3dWaypointsCompanion.insert({
    this.id = const Value.absent(),
    required int spotId,
    required double posX,
    required double posY,
    required double posZ,
    required double dbValue,
    required int offsetMs,
  }) : spotId = Value(spotId),
       posX = Value(posX),
       posY = Value(posY),
       posZ = Value(posZ),
       dbValue = Value(dbValue),
       offsetMs = Value(offsetMs);
  static Insertable<Spot3dWaypoint> custom({
    Expression<int>? id,
    Expression<int>? spotId,
    Expression<double>? posX,
    Expression<double>? posY,
    Expression<double>? posZ,
    Expression<double>? dbValue,
    Expression<int>? offsetMs,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (spotId != null) 'spot_id': spotId,
      if (posX != null) 'pos_x': posX,
      if (posY != null) 'pos_y': posY,
      if (posZ != null) 'pos_z': posZ,
      if (dbValue != null) 'db_value': dbValue,
      if (offsetMs != null) 'offset_ms': offsetMs,
    });
  }

  Spot3dWaypointsCompanion copyWith({
    Value<int>? id,
    Value<int>? spotId,
    Value<double>? posX,
    Value<double>? posY,
    Value<double>? posZ,
    Value<double>? dbValue,
    Value<int>? offsetMs,
  }) {
    return Spot3dWaypointsCompanion(
      id: id ?? this.id,
      spotId: spotId ?? this.spotId,
      posX: posX ?? this.posX,
      posY: posY ?? this.posY,
      posZ: posZ ?? this.posZ,
      dbValue: dbValue ?? this.dbValue,
      offsetMs: offsetMs ?? this.offsetMs,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (spotId.present) {
      map['spot_id'] = Variable<int>(spotId.value);
    }
    if (posX.present) {
      map['pos_x'] = Variable<double>(posX.value);
    }
    if (posY.present) {
      map['pos_y'] = Variable<double>(posY.value);
    }
    if (posZ.present) {
      map['pos_z'] = Variable<double>(posZ.value);
    }
    if (dbValue.present) {
      map['db_value'] = Variable<double>(dbValue.value);
    }
    if (offsetMs.present) {
      map['offset_ms'] = Variable<int>(offsetMs.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('Spot3dWaypointsCompanion(')
          ..write('id: $id, ')
          ..write('spotId: $spotId, ')
          ..write('posX: $posX, ')
          ..write('posY: $posY, ')
          ..write('posZ: $posZ, ')
          ..write('dbValue: $dbValue, ')
          ..write('offsetMs: $offsetMs')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $WalkSessionsTable walkSessions = $WalkSessionsTable(this);
  late final $SoundReadingsTable soundReadings = $SoundReadingsTable(this);
  late final $SpotsTable spots = $SpotsTable(this);
  late final $Spot3dWaypointsTable spot3dWaypoints = $Spot3dWaypointsTable(
    this,
  );
  late final Index idxSoundReadingsRecordedAt = Index(
    'idx_sound_readings_recorded_at',
    'CREATE INDEX idx_sound_readings_recorded_at ON sound_readings (recorded_at)',
  );
  late final Index idxSoundReadingsLatLng = Index(
    'idx_sound_readings_lat_lng',
    'CREATE INDEX idx_sound_readings_lat_lng ON sound_readings (latitude, longitude)',
  );
  late final Index idxSpotsTag = Index(
    'idx_spots_tag',
    'CREATE INDEX idx_spots_tag ON spots (tag)',
  );
  late final Index idxSpot3dWaypointsSpotId = Index(
    'idx_spot_3d_waypoints_spot_id',
    'CREATE INDEX idx_spot_3d_waypoints_spot_id ON spot3d_waypoints (spot_id)',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    walkSessions,
    soundReadings,
    spots,
    spot3dWaypoints,
    idxSoundReadingsRecordedAt,
    idxSoundReadingsLatLng,
    idxSpotsTag,
    idxSpot3dWaypointsSpotId,
  ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules([
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'walk_sessions',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('sound_readings', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'spots',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('spot3d_waypoints', kind: UpdateKind.delete)],
    ),
  ]);
}

typedef $$WalkSessionsTableCreateCompanionBuilder =
    WalkSessionsCompanion Function({
      Value<int> id,
      required DateTime startedAt,
      Value<DateTime?> endedAt,
      Value<double> distanceMeters,
      Value<double?> avgDb,
    });
typedef $$WalkSessionsTableUpdateCompanionBuilder =
    WalkSessionsCompanion Function({
      Value<int> id,
      Value<DateTime> startedAt,
      Value<DateTime?> endedAt,
      Value<double> distanceMeters,
      Value<double?> avgDb,
    });

final class $$WalkSessionsTableReferences
    extends BaseReferences<_$AppDatabase, $WalkSessionsTable, WalkSession> {
  $$WalkSessionsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$SoundReadingsTable, List<SoundReading>>
  _soundReadingsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.soundReadings,
    aliasName: 'walk_sessions__id__sound_readings__session_id',
  );

  $$SoundReadingsTableProcessedTableManager get soundReadingsRefs {
    final manager = $$SoundReadingsTableTableManager(
      $_db,
      $_db.soundReadings,
    ).filter((f) => f.sessionId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_soundReadingsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$WalkSessionsTableFilterComposer
    extends Composer<_$AppDatabase, $WalkSessionsTable> {
  $$WalkSessionsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get startedAt => $composableBuilder(
    column: $table.startedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get endedAt => $composableBuilder(
    column: $table.endedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get distanceMeters => $composableBuilder(
    column: $table.distanceMeters,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get avgDb => $composableBuilder(
    column: $table.avgDb,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> soundReadingsRefs(
    Expression<bool> Function($$SoundReadingsTableFilterComposer f) f,
  ) {
    final $$SoundReadingsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.soundReadings,
      getReferencedColumn: (t) => t.sessionId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SoundReadingsTableFilterComposer(
            $db: $db,
            $table: $db.soundReadings,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$WalkSessionsTableOrderingComposer
    extends Composer<_$AppDatabase, $WalkSessionsTable> {
  $$WalkSessionsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get startedAt => $composableBuilder(
    column: $table.startedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get endedAt => $composableBuilder(
    column: $table.endedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get distanceMeters => $composableBuilder(
    column: $table.distanceMeters,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get avgDb => $composableBuilder(
    column: $table.avgDb,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$WalkSessionsTableAnnotationComposer
    extends Composer<_$AppDatabase, $WalkSessionsTable> {
  $$WalkSessionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<DateTime> get startedAt =>
      $composableBuilder(column: $table.startedAt, builder: (column) => column);

  GeneratedColumn<DateTime> get endedAt =>
      $composableBuilder(column: $table.endedAt, builder: (column) => column);

  GeneratedColumn<double> get distanceMeters => $composableBuilder(
    column: $table.distanceMeters,
    builder: (column) => column,
  );

  GeneratedColumn<double> get avgDb =>
      $composableBuilder(column: $table.avgDb, builder: (column) => column);

  Expression<T> soundReadingsRefs<T extends Object>(
    Expression<T> Function($$SoundReadingsTableAnnotationComposer a) f,
  ) {
    final $$SoundReadingsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.soundReadings,
      getReferencedColumn: (t) => t.sessionId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SoundReadingsTableAnnotationComposer(
            $db: $db,
            $table: $db.soundReadings,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$WalkSessionsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $WalkSessionsTable,
          WalkSession,
          $$WalkSessionsTableFilterComposer,
          $$WalkSessionsTableOrderingComposer,
          $$WalkSessionsTableAnnotationComposer,
          $$WalkSessionsTableCreateCompanionBuilder,
          $$WalkSessionsTableUpdateCompanionBuilder,
          (WalkSession, $$WalkSessionsTableReferences),
          WalkSession,
          PrefetchHooks Function({bool soundReadingsRefs})
        > {
  $$WalkSessionsTableTableManager(_$AppDatabase db, $WalkSessionsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$WalkSessionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$WalkSessionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$WalkSessionsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<DateTime> startedAt = const Value.absent(),
                Value<DateTime?> endedAt = const Value.absent(),
                Value<double> distanceMeters = const Value.absent(),
                Value<double?> avgDb = const Value.absent(),
              }) => WalkSessionsCompanion(
                id: id,
                startedAt: startedAt,
                endedAt: endedAt,
                distanceMeters: distanceMeters,
                avgDb: avgDb,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required DateTime startedAt,
                Value<DateTime?> endedAt = const Value.absent(),
                Value<double> distanceMeters = const Value.absent(),
                Value<double?> avgDb = const Value.absent(),
              }) => WalkSessionsCompanion.insert(
                id: id,
                startedAt: startedAt,
                endedAt: endedAt,
                distanceMeters: distanceMeters,
                avgDb: avgDb,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$WalkSessionsTable, WalkSession>(table),
                  $$WalkSessionsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({soundReadingsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [
                if (soundReadingsRefs) db.soundReadings,
              ],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (soundReadingsRefs)
                    await $_getPrefetchedDataByColumns<
                      WalkSession,
                      $WalkSessionsTable,
                      SoundReading,
                      $SoundReadingsTable
                    >(
                      currentTable: table,
                      referencedTable: $$WalkSessionsTableReferences
                          ._soundReadingsRefsTable(db),
                      managerFromTypedResult: (p0) =>
                          $$WalkSessionsTableReferences(
                            db,
                            table,
                            p0,
                          ).soundReadingsRefs,
                      currentColumn: 'id',
                      referencedColumn: 'session_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$WalkSessionsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $WalkSessionsTable,
      WalkSession,
      $$WalkSessionsTableFilterComposer,
      $$WalkSessionsTableOrderingComposer,
      $$WalkSessionsTableAnnotationComposer,
      $$WalkSessionsTableCreateCompanionBuilder,
      $$WalkSessionsTableUpdateCompanionBuilder,
      (WalkSession, $$WalkSessionsTableReferences),
      WalkSession,
      PrefetchHooks Function({bool soundReadingsRefs})
    >;
typedef $$SoundReadingsTableCreateCompanionBuilder =
    SoundReadingsCompanion Function({
      Value<int> id,
      Value<int?> sessionId,
      required double latitude,
      required double longitude,
      required double accuracyM,
      required double dbAvg,
      required double dbMin,
      required double dbMax,
      required DateTime recordedAt,
      Value<double?> nowDb,
    });
typedef $$SoundReadingsTableUpdateCompanionBuilder =
    SoundReadingsCompanion Function({
      Value<int> id,
      Value<int?> sessionId,
      Value<double> latitude,
      Value<double> longitude,
      Value<double> accuracyM,
      Value<double> dbAvg,
      Value<double> dbMin,
      Value<double> dbMax,
      Value<DateTime> recordedAt,
      Value<double?> nowDb,
    });

final class $$SoundReadingsTableReferences
    extends BaseReferences<_$AppDatabase, $SoundReadingsTable, SoundReading> {
  $$SoundReadingsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $WalkSessionsTable _sessionIdTable(_$AppDatabase db) => db.walkSessions
      .createAlias('sound_readings__session_id__walk_sessions__id');

  $$WalkSessionsTableProcessedTableManager? get sessionId {
    final $_column = $_itemColumn<int>('session_id');
    if ($_column == null) return null;
    final manager = $$WalkSessionsTableTableManager(
      $_db,
      $_db.walkSessions,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_sessionIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$SoundReadingsTableFilterComposer
    extends Composer<_$AppDatabase, $SoundReadingsTable> {
  $$SoundReadingsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get latitude => $composableBuilder(
    column: $table.latitude,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get longitude => $composableBuilder(
    column: $table.longitude,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get accuracyM => $composableBuilder(
    column: $table.accuracyM,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get dbAvg => $composableBuilder(
    column: $table.dbAvg,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get dbMin => $composableBuilder(
    column: $table.dbMin,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get dbMax => $composableBuilder(
    column: $table.dbMax,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get recordedAt => $composableBuilder(
    column: $table.recordedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get nowDb => $composableBuilder(
    column: $table.nowDb,
    builder: (column) => ColumnFilters(column),
  );

  $$WalkSessionsTableFilterComposer get sessionId {
    final $$WalkSessionsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.sessionId,
      referencedTable: $db.walkSessions,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$WalkSessionsTableFilterComposer(
            $db: $db,
            $table: $db.walkSessions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$SoundReadingsTableOrderingComposer
    extends Composer<_$AppDatabase, $SoundReadingsTable> {
  $$SoundReadingsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get latitude => $composableBuilder(
    column: $table.latitude,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get longitude => $composableBuilder(
    column: $table.longitude,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get accuracyM => $composableBuilder(
    column: $table.accuracyM,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get dbAvg => $composableBuilder(
    column: $table.dbAvg,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get dbMin => $composableBuilder(
    column: $table.dbMin,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get dbMax => $composableBuilder(
    column: $table.dbMax,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get recordedAt => $composableBuilder(
    column: $table.recordedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get nowDb => $composableBuilder(
    column: $table.nowDb,
    builder: (column) => ColumnOrderings(column),
  );

  $$WalkSessionsTableOrderingComposer get sessionId {
    final $$WalkSessionsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.sessionId,
      referencedTable: $db.walkSessions,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$WalkSessionsTableOrderingComposer(
            $db: $db,
            $table: $db.walkSessions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$SoundReadingsTableAnnotationComposer
    extends Composer<_$AppDatabase, $SoundReadingsTable> {
  $$SoundReadingsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<double> get latitude =>
      $composableBuilder(column: $table.latitude, builder: (column) => column);

  GeneratedColumn<double> get longitude =>
      $composableBuilder(column: $table.longitude, builder: (column) => column);

  GeneratedColumn<double> get accuracyM =>
      $composableBuilder(column: $table.accuracyM, builder: (column) => column);

  GeneratedColumn<double> get dbAvg =>
      $composableBuilder(column: $table.dbAvg, builder: (column) => column);

  GeneratedColumn<double> get dbMin =>
      $composableBuilder(column: $table.dbMin, builder: (column) => column);

  GeneratedColumn<double> get dbMax =>
      $composableBuilder(column: $table.dbMax, builder: (column) => column);

  GeneratedColumn<DateTime> get recordedAt => $composableBuilder(
    column: $table.recordedAt,
    builder: (column) => column,
  );

  GeneratedColumn<double> get nowDb =>
      $composableBuilder(column: $table.nowDb, builder: (column) => column);

  $$WalkSessionsTableAnnotationComposer get sessionId {
    final $$WalkSessionsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.sessionId,
      referencedTable: $db.walkSessions,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$WalkSessionsTableAnnotationComposer(
            $db: $db,
            $table: $db.walkSessions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$SoundReadingsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SoundReadingsTable,
          SoundReading,
          $$SoundReadingsTableFilterComposer,
          $$SoundReadingsTableOrderingComposer,
          $$SoundReadingsTableAnnotationComposer,
          $$SoundReadingsTableCreateCompanionBuilder,
          $$SoundReadingsTableUpdateCompanionBuilder,
          (SoundReading, $$SoundReadingsTableReferences),
          SoundReading,
          PrefetchHooks Function({bool sessionId})
        > {
  $$SoundReadingsTableTableManager(_$AppDatabase db, $SoundReadingsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SoundReadingsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SoundReadingsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SoundReadingsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int?> sessionId = const Value.absent(),
                Value<double> latitude = const Value.absent(),
                Value<double> longitude = const Value.absent(),
                Value<double> accuracyM = const Value.absent(),
                Value<double> dbAvg = const Value.absent(),
                Value<double> dbMin = const Value.absent(),
                Value<double> dbMax = const Value.absent(),
                Value<DateTime> recordedAt = const Value.absent(),
                Value<double?> nowDb = const Value.absent(),
              }) => SoundReadingsCompanion(
                id: id,
                sessionId: sessionId,
                latitude: latitude,
                longitude: longitude,
                accuracyM: accuracyM,
                dbAvg: dbAvg,
                dbMin: dbMin,
                dbMax: dbMax,
                recordedAt: recordedAt,
                nowDb: nowDb,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int?> sessionId = const Value.absent(),
                required double latitude,
                required double longitude,
                required double accuracyM,
                required double dbAvg,
                required double dbMin,
                required double dbMax,
                required DateTime recordedAt,
                Value<double?> nowDb = const Value.absent(),
              }) => SoundReadingsCompanion.insert(
                id: id,
                sessionId: sessionId,
                latitude: latitude,
                longitude: longitude,
                accuracyM: accuracyM,
                dbAvg: dbAvg,
                dbMin: dbMin,
                dbMax: dbMax,
                recordedAt: recordedAt,
                nowDb: nowDb,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SoundReadingsTable, SoundReading>(table),
                  $$SoundReadingsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({sessionId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (sessionId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.sessionId,
                        referencedTable: $$SoundReadingsTableReferences
                            ._sessionIdTable(db),
                        referencedColumn: $$SoundReadingsTableReferences
                            ._sessionIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$SoundReadingsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SoundReadingsTable,
      SoundReading,
      $$SoundReadingsTableFilterComposer,
      $$SoundReadingsTableOrderingComposer,
      $$SoundReadingsTableAnnotationComposer,
      $$SoundReadingsTableCreateCompanionBuilder,
      $$SoundReadingsTableUpdateCompanionBuilder,
      (SoundReading, $$SoundReadingsTableReferences),
      SoundReading,
      PrefetchHooks Function({bool sessionId})
    >;
typedef $$SpotsTableCreateCompanionBuilder = SpotsCompanion Function({
  Value<int> id,
  required String title,
  Value<String?> tag,
  Value<String?> notes,
  required double latitude,
  required double longitude,
  Value<double?> headingDeg,
  Value<double?> dbAvg,
  Value<String?> photoPath,
  Value<String?> glbPath,
  Value<int?> glbSizeBytes,
  required DateTime createdAt,
});
typedef $$SpotsTableUpdateCompanionBuilder = SpotsCompanion Function({
  Value<int> id,
  Value<String> title,
  Value<String?> tag,
  Value<String?> notes,
  Value<double> latitude,
  Value<double> longitude,
  Value<double?> headingDeg,
  Value<double?> dbAvg,
  Value<String?> photoPath,
  Value<String?> glbPath,
  Value<int?> glbSizeBytes,
  Value<DateTime> createdAt,
});

final class $$SpotsTableReferences
    extends BaseReferences<_$AppDatabase, $SpotsTable, Spot> {
  $$SpotsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$Spot3dWaypointsTable, List<Spot3dWaypoint>>
  _spot3dWaypointsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.spot3dWaypoints,
    aliasName: 'spots__id__spot3d_waypoints__spot_id',
  );

  $$Spot3dWaypointsTableProcessedTableManager get spot3dWaypointsRefs {
    final manager = $$Spot3dWaypointsTableTableManager(
      $_db,
      $_db.spot3dWaypoints,
    ).filter((f) => f.spotId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _spot3dWaypointsRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$SpotsTableFilterComposer extends Composer<_$AppDatabase, $SpotsTable> {
  $$SpotsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get tag => $composableBuilder(
    column: $table.tag,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get notes => $composableBuilder(
    column: $table.notes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get latitude => $composableBuilder(
    column: $table.latitude,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get longitude => $composableBuilder(
    column: $table.longitude,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get headingDeg => $composableBuilder(
    column: $table.headingDeg,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get dbAvg => $composableBuilder(
    column: $table.dbAvg,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get photoPath => $composableBuilder(
    column: $table.photoPath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get glbPath => $composableBuilder(
    column: $table.glbPath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get glbSizeBytes => $composableBuilder(
    column: $table.glbSizeBytes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> spot3dWaypointsRefs(
    Expression<bool> Function($$Spot3dWaypointsTableFilterComposer f) f,
  ) {
    final $$Spot3dWaypointsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.spot3dWaypoints,
      getReferencedColumn: (t) => t.spotId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$Spot3dWaypointsTableFilterComposer(
            $db: $db,
            $table: $db.spot3dWaypoints,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$SpotsTableOrderingComposer
    extends Composer<_$AppDatabase, $SpotsTable> {
  $$SpotsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get tag => $composableBuilder(
    column: $table.tag,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get notes => $composableBuilder(
    column: $table.notes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get latitude => $composableBuilder(
    column: $table.latitude,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get longitude => $composableBuilder(
    column: $table.longitude,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get headingDeg => $composableBuilder(
    column: $table.headingDeg,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get dbAvg => $composableBuilder(
    column: $table.dbAvg,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get photoPath => $composableBuilder(
    column: $table.photoPath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get glbPath => $composableBuilder(
    column: $table.glbPath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get glbSizeBytes => $composableBuilder(
    column: $table.glbSizeBytes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SpotsTableAnnotationComposer
    extends Composer<_$AppDatabase, $SpotsTable> {
  $$SpotsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get tag =>
      $composableBuilder(column: $table.tag, builder: (column) => column);

  GeneratedColumn<String> get notes =>
      $composableBuilder(column: $table.notes, builder: (column) => column);

  GeneratedColumn<double> get latitude =>
      $composableBuilder(column: $table.latitude, builder: (column) => column);

  GeneratedColumn<double> get longitude =>
      $composableBuilder(column: $table.longitude, builder: (column) => column);

  GeneratedColumn<double> get headingDeg => $composableBuilder(
    column: $table.headingDeg,
    builder: (column) => column,
  );

  GeneratedColumn<double> get dbAvg =>
      $composableBuilder(column: $table.dbAvg, builder: (column) => column);

  GeneratedColumn<String> get photoPath =>
      $composableBuilder(column: $table.photoPath, builder: (column) => column);

  GeneratedColumn<String> get glbPath =>
      $composableBuilder(column: $table.glbPath, builder: (column) => column);

  GeneratedColumn<int> get glbSizeBytes => $composableBuilder(
    column: $table.glbSizeBytes,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  Expression<T> spot3dWaypointsRefs<T extends Object>(
    Expression<T> Function($$Spot3dWaypointsTableAnnotationComposer a) f,
  ) {
    final $$Spot3dWaypointsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.spot3dWaypoints,
      getReferencedColumn: (t) => t.spotId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$Spot3dWaypointsTableAnnotationComposer(
            $db: $db,
            $table: $db.spot3dWaypoints,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$SpotsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SpotsTable,
          Spot,
          $$SpotsTableFilterComposer,
          $$SpotsTableOrderingComposer,
          $$SpotsTableAnnotationComposer,
          $$SpotsTableCreateCompanionBuilder,
          $$SpotsTableUpdateCompanionBuilder,
          (Spot, $$SpotsTableReferences),
          Spot,
          PrefetchHooks Function({bool spot3dWaypointsRefs})
        > {
  $$SpotsTableTableManager(_$AppDatabase db, $SpotsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SpotsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SpotsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SpotsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String?> tag = const Value.absent(),
                Value<String?> notes = const Value.absent(),
                Value<double> latitude = const Value.absent(),
                Value<double> longitude = const Value.absent(),
                Value<double?> headingDeg = const Value.absent(),
                Value<double?> dbAvg = const Value.absent(),
                Value<String?> photoPath = const Value.absent(),
                Value<String?> glbPath = const Value.absent(),
                Value<int?> glbSizeBytes = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
              }) => SpotsCompanion(
                id: id,
                title: title,
                tag: tag,
                notes: notes,
                latitude: latitude,
                longitude: longitude,
                headingDeg: headingDeg,
                dbAvg: dbAvg,
                photoPath: photoPath,
                glbPath: glbPath,
                glbSizeBytes: glbSizeBytes,
                createdAt: createdAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String title,
                Value<String?> tag = const Value.absent(),
                Value<String?> notes = const Value.absent(),
                required double latitude,
                required double longitude,
                Value<double?> headingDeg = const Value.absent(),
                Value<double?> dbAvg = const Value.absent(),
                Value<String?> photoPath = const Value.absent(),
                Value<String?> glbPath = const Value.absent(),
                Value<int?> glbSizeBytes = const Value.absent(),
                required DateTime createdAt,
              }) => SpotsCompanion.insert(
                id: id,
                title: title,
                tag: tag,
                notes: notes,
                latitude: latitude,
                longitude: longitude,
                headingDeg: headingDeg,
                dbAvg: dbAvg,
                photoPath: photoPath,
                glbPath: glbPath,
                glbSizeBytes: glbSizeBytes,
                createdAt: createdAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SpotsTable, Spot>(table),
                  $$SpotsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({spot3dWaypointsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [
                if (spot3dWaypointsRefs) db.spot3dWaypoints,
              ],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (spot3dWaypointsRefs)
                    await $_getPrefetchedDataByColumns<
                      Spot,
                      $SpotsTable,
                      Spot3dWaypoint,
                      $Spot3dWaypointsTable
                    >(
                      currentTable: table,
                      referencedTable: $$SpotsTableReferences
                          ._spot3dWaypointsRefsTable(db),
                      managerFromTypedResult: (p0) => $$SpotsTableReferences(
                        db,
                        table,
                        p0,
                      ).spot3dWaypointsRefs,
                      currentColumn: 'id',
                      referencedColumn: 'spot_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$SpotsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SpotsTable,
      Spot,
      $$SpotsTableFilterComposer,
      $$SpotsTableOrderingComposer,
      $$SpotsTableAnnotationComposer,
      $$SpotsTableCreateCompanionBuilder,
      $$SpotsTableUpdateCompanionBuilder,
      (Spot, $$SpotsTableReferences),
      Spot,
      PrefetchHooks Function({bool spot3dWaypointsRefs})
    >;
typedef $$Spot3dWaypointsTableCreateCompanionBuilder =
    Spot3dWaypointsCompanion Function({
      Value<int> id,
      required int spotId,
      required double posX,
      required double posY,
      required double posZ,
      required double dbValue,
      required int offsetMs,
    });
typedef $$Spot3dWaypointsTableUpdateCompanionBuilder =
    Spot3dWaypointsCompanion Function({
      Value<int> id,
      Value<int> spotId,
      Value<double> posX,
      Value<double> posY,
      Value<double> posZ,
      Value<double> dbValue,
      Value<int> offsetMs,
    });

final class $$Spot3dWaypointsTableReferences
    extends
        BaseReferences<_$AppDatabase, $Spot3dWaypointsTable, Spot3dWaypoint> {
  $$Spot3dWaypointsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $SpotsTable _spotIdTable(_$AppDatabase db) =>
      db.spots.createAlias('spot3d_waypoints__spot_id__spots__id');

  $$SpotsTableProcessedTableManager get spotId {
    final $_column = $_itemColumn<int>('spot_id')!;

    final manager = $$SpotsTableTableManager(
      $_db,
      $_db.spots,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_spotIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$Spot3dWaypointsTableFilterComposer
    extends Composer<_$AppDatabase, $Spot3dWaypointsTable> {
  $$Spot3dWaypointsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get posX => $composableBuilder(
    column: $table.posX,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get posY => $composableBuilder(
    column: $table.posY,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get posZ => $composableBuilder(
    column: $table.posZ,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get dbValue => $composableBuilder(
    column: $table.dbValue,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get offsetMs => $composableBuilder(
    column: $table.offsetMs,
    builder: (column) => ColumnFilters(column),
  );

  $$SpotsTableFilterComposer get spotId {
    final $$SpotsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.spotId,
      referencedTable: $db.spots,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SpotsTableFilterComposer(
            $db: $db,
            $table: $db.spots,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$Spot3dWaypointsTableOrderingComposer
    extends Composer<_$AppDatabase, $Spot3dWaypointsTable> {
  $$Spot3dWaypointsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get posX => $composableBuilder(
    column: $table.posX,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get posY => $composableBuilder(
    column: $table.posY,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get posZ => $composableBuilder(
    column: $table.posZ,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get dbValue => $composableBuilder(
    column: $table.dbValue,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get offsetMs => $composableBuilder(
    column: $table.offsetMs,
    builder: (column) => ColumnOrderings(column),
  );

  $$SpotsTableOrderingComposer get spotId {
    final $$SpotsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.spotId,
      referencedTable: $db.spots,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SpotsTableOrderingComposer(
            $db: $db,
            $table: $db.spots,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$Spot3dWaypointsTableAnnotationComposer
    extends Composer<_$AppDatabase, $Spot3dWaypointsTable> {
  $$Spot3dWaypointsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<double> get posX =>
      $composableBuilder(column: $table.posX, builder: (column) => column);

  GeneratedColumn<double> get posY =>
      $composableBuilder(column: $table.posY, builder: (column) => column);

  GeneratedColumn<double> get posZ =>
      $composableBuilder(column: $table.posZ, builder: (column) => column);

  GeneratedColumn<double> get dbValue =>
      $composableBuilder(column: $table.dbValue, builder: (column) => column);

  GeneratedColumn<int> get offsetMs =>
      $composableBuilder(column: $table.offsetMs, builder: (column) => column);

  $$SpotsTableAnnotationComposer get spotId {
    final $$SpotsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.spotId,
      referencedTable: $db.spots,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SpotsTableAnnotationComposer(
            $db: $db,
            $table: $db.spots,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$Spot3dWaypointsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $Spot3dWaypointsTable,
          Spot3dWaypoint,
          $$Spot3dWaypointsTableFilterComposer,
          $$Spot3dWaypointsTableOrderingComposer,
          $$Spot3dWaypointsTableAnnotationComposer,
          $$Spot3dWaypointsTableCreateCompanionBuilder,
          $$Spot3dWaypointsTableUpdateCompanionBuilder,
          (Spot3dWaypoint, $$Spot3dWaypointsTableReferences),
          Spot3dWaypoint,
          PrefetchHooks Function({bool spotId})
        > {
  $$Spot3dWaypointsTableTableManager(
    _$AppDatabase db,
    $Spot3dWaypointsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$Spot3dWaypointsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$Spot3dWaypointsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$Spot3dWaypointsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> spotId = const Value.absent(),
                Value<double> posX = const Value.absent(),
                Value<double> posY = const Value.absent(),
                Value<double> posZ = const Value.absent(),
                Value<double> dbValue = const Value.absent(),
                Value<int> offsetMs = const Value.absent(),
              }) => Spot3dWaypointsCompanion(
                id: id,
                spotId: spotId,
                posX: posX,
                posY: posY,
                posZ: posZ,
                dbValue: dbValue,
                offsetMs: offsetMs,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int spotId,
                required double posX,
                required double posY,
                required double posZ,
                required double dbValue,
                required int offsetMs,
              }) => Spot3dWaypointsCompanion.insert(
                id: id,
                spotId: spotId,
                posX: posX,
                posY: posY,
                posZ: posZ,
                dbValue: dbValue,
                offsetMs: offsetMs,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$Spot3dWaypointsTable, Spot3dWaypoint>(table),
                  $$Spot3dWaypointsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({spotId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (spotId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.spotId,
                        referencedTable: $$Spot3dWaypointsTableReferences
                            ._spotIdTable(db),
                        referencedColumn: $$Spot3dWaypointsTableReferences
                            ._spotIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$Spot3dWaypointsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $Spot3dWaypointsTable,
      Spot3dWaypoint,
      $$Spot3dWaypointsTableFilterComposer,
      $$Spot3dWaypointsTableOrderingComposer,
      $$Spot3dWaypointsTableAnnotationComposer,
      $$Spot3dWaypointsTableCreateCompanionBuilder,
      $$Spot3dWaypointsTableUpdateCompanionBuilder,
      (Spot3dWaypoint, $$Spot3dWaypointsTableReferences),
      Spot3dWaypoint,
      PrefetchHooks Function({bool spotId})
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$WalkSessionsTableTableManager get walkSessions =>
      $$WalkSessionsTableTableManager(_db, _db.walkSessions);
  $$SoundReadingsTableTableManager get soundReadings =>
      $$SoundReadingsTableTableManager(_db, _db.soundReadings);
  $$SpotsTableTableManager get spots =>
      $$SpotsTableTableManager(_db, _db.spots);
  $$Spot3dWaypointsTableTableManager get spot3dWaypoints =>
      $$Spot3dWaypointsTableTableManager(_db, _db.spot3dWaypoints);
}
