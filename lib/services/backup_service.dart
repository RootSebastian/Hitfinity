import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../database/app_database.dart';
import '../database/database_provider.dart';

const _backupFormat = 'hitfinity-backup';
const _backupFormatVersion = 1;
const _maximumBackupBytes = 64 * 1024 * 1024;
const _backupMagic = 'HITFINITY-BACKUP-V1';
const _sqliteHeader = 'SQLite format 3\u0000';

class BackupException implements Exception {
  const BackupException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// System file access for user-controlled, portable backup files.
abstract interface class BackupFileGateway {
  Future<Uri?> saveFile(Uint8List bytes, {required String fileName});
  Future<Uint8List?> pickFile();
}

class PlatformBackupFileGateway implements BackupFileGateway {
  const PlatformBackupFileGateway();

  @override
  Future<Uri?> saveFile(Uint8List bytes, {required String fileName}) {
    return FilePicker.saveFile(
      dialogTitle: 'Save Hitfinity backup',
      fileName: fileName,
      bytes: bytes,
      mimeType: 'application/json',
    );
  }

  @override
  Future<Uint8List?> pickFile() async {
    final file = await FilePicker.pickFile(
      dialogTitle: 'Choose a Hitfinity backup',
      type: FileType.custom,
      allowedExtensions: const ['json'],
    );
    if (file == null) return null;

    final length = await file.length();
    if (length != null && length > _maximumBackupBytes) {
      throw const BackupException('This backup file is too large to open.');
    }
    final bytes = await file.readAsBytes();
    if (bytes.length > _maximumBackupBytes) {
      throw const BackupException('This backup file is too large to open.');
    }
    return bytes;
  }
}

class BackupSummary {
  const BackupSummary({
    required this.createdAt,
    required this.workoutCount,
    required this.setCount,
    required this.walkCount,
    required this.bodyWeightCount,
    required this.foodEntryCount,
    required this.waterEntryCount,
    required this.plannedExerciseCount,
  });

  final DateTime createdAt;
  final int workoutCount;
  final int setCount;
  final int walkCount;
  final int bodyWeightCount;
  final int foodEntryCount;
  final int waterEntryCount;
  final int plannedExerciseCount;
}

class BackupSelection {
  const BackupSelection._({required this.summary, required this._rows});

  final BackupSummary summary;
  final _BackupRows _rows;
}

class BackupService {
  BackupService({
    required this.database,
    required this.fileGateway,
    DateTime Function()? clock,
  }) : clock = clock ?? DateTime.now;

  final AppDatabase database;
  final BackupFileGateway fileGateway;
  final DateTime Function() clock;

  // Static `.hfbackup` implementation used by BackupScreen.
  static String databaseFileName = 'pulsetrack';
  static const String kLastBackupPref = 'hit.lastBackupAt';

  static Future<EnvelopeBackupResult> createDatabaseBackup() async {
    try {
      await DatabaseProvider.instance
          .customSelect('PRAGMA wal_checkpoint(TRUNCATE)')
          .get();
    } catch (_) {}

    final dbFile = await _locateDatabaseFile();
    final dbBytes = await dbFile.readAsBytes();

    Uint8List? walBytes;
    final wal = File('${dbFile.path}-wal');
    if (await wal.exists()) {
      final bytes = await wal.readAsBytes();
      if (bytes.isNotEmpty) walBytes = bytes;
    }

    final prefs = await _exportPrefs();
    final package = await PackageInfo.fromPlatform();
    final tables = _liveTableNames();
    final payload = BackupPayload(
      appVersion: package.version,
      createdAt: DateTime.now().toUtc(),
      schemaVersion: DatabaseProvider.instance.schemaVersion,
      tables: tables,
      dbBytes: dbBytes,
      dbWalBytes: walBytes,
      prefs: prefs,
    );

    final directory = await getTemporaryDirectory();
    final stamp = _dateStamp(payload.createdAt.toLocal());
    final file = File('${directory.path}/hitfinity-backup-$stamp.hfbackup');
    await file.writeAsString(encodeEnvelope(payload), flush: true);

    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      kLastBackupPref,
      payload.createdAt.toIso8601String(),
    );

    return EnvelopeBackupResult(
      file: file,
      fileName: file.uri.pathSegments.last,
      sizeBytes: await file.length(),
      createdAt: payload.createdAt,
      tableCount: tables.length,
      prefCount: prefs.length,
      dbBytes: dbBytes.length,
    );
  }

  static Future<void> shareBackup(File file, {String? message}) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        text: message ?? 'Hitfinity backup - keep this file somewhere safe.',
      ),
    );
  }

  static Future<File?> pickBackupFile() async {
    final result = await FilePicker.pickFile(type: FileType.any);
    return result?.path == null ? null : File(result!.path!);
  }

  static Future<ValidatedBackup> inspect(File file) async {
    final payload = decodeEnvelope(await file.readAsString());
    final preview = await validatePayload(payload);
    return ValidatedBackup(payload: payload, preview: preview);
  }

  static Future<BackupPreview> validatePayload(BackupPayload payload) async {
    final directory = await getTemporaryDirectory();
    final probeFile = File(
      '${directory.path}/hitfinity-probe-${DateTime.now().millisecondsSinceEpoch}.sqlite',
    );
    await probeFile.writeAsBytes(payload.dbBytes, flush: true);

    try {
      final probe = AppDatabase(NativeDatabase(probeFile));
      try {
        final integrity = await probe
            .customSelect('PRAGMA integrity_check')
            .getSingle();
        if (integrity.read<String>('integrity_check') != 'ok') {
          throw const FormatException(
            'Backup database failed the integrity check.',
          );
        }

        final rows = await probe
            .customSelect(
              "SELECT name FROM sqlite_master "
              "WHERE type = 'table' AND name NOT LIKE 'sqlite_%'",
            )
            .get();
        final backupTables = rows.map((row) => row.read<String>('name')).toSet()
          ..removeWhere((name) => name.isEmpty);

        final live = _liveTableNames();
        final missing = live
            .where((table) => !backupTables.contains(table))
            .toList();
        if (backupTables.isEmpty ||
            (live.isNotEmpty && missing.length == live.length)) {
          throw const FormatException(
            'This file does not contain Hitfinity data.',
          );
        }

        return BackupPreview(
          createdAt: payload.createdAt,
          appVersion: payload.appVersion,
          schemaVersion: payload.schemaVersion,
          tableCount: backupTables.length,
          dbSizeBytes: payload.dbBytes.length,
          prefCount: payload.prefs.length,
          missingTables: missing,
        );
      } finally {
        await probe.close();
      }
    } finally {
      if (await probeFile.exists()) await probeFile.delete();
    }
  }

  static Future<void> restore(BackupPayload payload) async {
    await DatabaseProvider.instance.close();

    try {
      final dbFile = await _locateDatabaseFile();
      final wal = File('${dbFile.path}-wal');
      final shm = File('${dbFile.path}-shm');
      if (await wal.exists()) await wal.delete();
      if (await shm.exists()) await shm.delete();

      await dbFile.writeAsBytes(payload.dbBytes, flush: true);
      if (payload.dbWalBytes != null && payload.dbWalBytes!.isNotEmpty) {
        await wal.writeAsBytes(payload.dbWalBytes!, flush: true);
      }
      await _importPrefs(payload.prefs);
    } catch (error) {
      throw FormatException(
        'Restore could not finish - restart Hitfinity and try again. ($error)',
      );
    }
  }

  static Future<DateTime?> lastBackupAt() async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(kLastBackupPref);
    return raw == null ? null : DateTime.tryParse(raw);
  }

  static String encodeEnvelope(BackupPayload payload) {
    final map = <String, Object?>{
      'format': _backupFormat,
      'formatVersion': _backupFormatVersion,
      'app': 'Hitfinity',
      'appVersion': payload.appVersion,
      'createdAt': payload.createdAt.toUtc().toIso8601String(),
      'schemaVersion': payload.schemaVersion,
      'tables': payload.tables,
      'dbSha256': sha256.convert(payload.dbBytes).toString(),
      'dbBase64': base64Encode(payload.dbBytes),
      if (payload.dbWalBytes != null && payload.dbWalBytes!.isNotEmpty)
        'dbWalBase64': base64Encode(payload.dbWalBytes!),
      'prefs': payload.prefs,
    };
    return '$_backupMagic\n${jsonEncode(map)}';
  }

  static BackupPayload decodeEnvelope(String content) {
    final newline = content.indexOf('\n');
    if (newline < 0) {
      throw const FormatException('Not a Hitfinity backup - no header found.');
    }
    if (content.substring(0, newline).trim() != _backupMagic) {
      throw const FormatException(
        'Not a Hitfinity backup - unknown file type.',
      );
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(content.substring(newline + 1));
    } on FormatException {
      throw const FormatException(
        'Backup file is corrupted (unreadable data).',
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException(
        'Backup file is corrupted (unexpected layout).',
      );
    }

    if (decoded['format'] != _backupFormat ||
        decoded['formatVersion'] != _backupFormatVersion) {
      throw const FormatException(
        'This backup format is not supported by this app version.',
      );
    }

    final base64Db = decoded['dbBase64'];
    if (base64Db is! String || base64Db.isEmpty) {
      throw const FormatException('Backup contains no database.');
    }

    final Uint8List dbBytes;
    try {
      dbBytes = base64Decode(base64Db);
    } on FormatException {
      throw const FormatException('Backup database is corrupted.');
    }

    final declaredChecksum = decoded['dbSha256'];
    if (declaredChecksum is! String ||
        declaredChecksum != sha256.convert(dbBytes).toString()) {
      throw const FormatException(
        'Backup failed its checksum - the file was altered or truncated.',
      );
    }
    if (!hasSqliteHeader(dbBytes)) {
      throw const FormatException(
        'Backup database is not a valid SQLite file.',
      );
    }

    Uint8List? walBytes;
    final base64Wal = decoded['dbWalBase64'];
    if (base64Wal is String && base64Wal.isNotEmpty) {
      try {
        walBytes = base64Decode(base64Wal);
      } on FormatException {
        throw const FormatException('Backup WAL data is corrupted.');
      }
    }

    final prefsRaw = decoded['prefs'];
    if (prefsRaw is! Map<String, dynamic>) {
      throw const FormatException('Backup preferences are corrupted.');
    }

    final tablesRaw = decoded['tables'];
    if (tablesRaw is! List) {
      throw const FormatException('Backup table metadata is corrupted.');
    }

    final createdAtRaw = decoded['createdAt'];
    final createdAt = createdAtRaw is String
        ? DateTime.tryParse(createdAtRaw)
        : null;
    if (createdAt == null) {
      throw const FormatException('Backup date is missing or invalid.');
    }

    final schemaVersion = decoded['schemaVersion'];
    if (schemaVersion is! int || schemaVersion < 1) {
      throw const FormatException(
        'Backup database version is missing or invalid.',
      );
    }

    return BackupPayload(
      appVersion: (decoded['appVersion'] ?? 'unknown').toString(),
      createdAt: createdAt.toUtc(),
      schemaVersion: schemaVersion,
      tables: tablesRaw.map((table) => table.toString()).toList(),
      dbBytes: dbBytes,
      dbWalBytes: walBytes,
      prefs: Map<String, dynamic>.from(prefsRaw),
    );
  }

  @visibleForTesting
  static bool hasSqliteHeader(List<int> bytes) {
    if (bytes.length < _sqliteHeader.length) return false;
    for (var i = 0; i < _sqliteHeader.length; i++) {
      if (bytes[i] != _sqliteHeader.codeUnitAt(i)) return false;
    }
    return true;
  }

  Future<Uri?> createBackup() async {
    final createdAt = clock().toUtc();
    // Read every table from the same SQLite snapshot so concurrent writes
    // cannot produce a backup with mismatched foreign-key references.
    final data = await database.transaction(() => _readDatabase());
    final dataJson = jsonEncode(data);
    final checksum = sha256.convert(utf8.encode(dataJson)).toString();
    final document = <String, Object?>{
      'format': _backupFormat,
      'formatVersion': _backupFormatVersion,
      'schemaVersion': database.schemaVersion,
      'createdAt': createdAt.toIso8601String(),
      'checksum': checksum,
      'data': data,
    };
    final bytes = Uint8List.fromList(utf8.encode(jsonEncode(document)));
    if (bytes.length > _maximumBackupBytes) {
      throw const BackupException('The backup is too large to save.');
    }
    final fileName = 'hitfinity-backup-${_dateStamp(createdAt)}.json';
    return fileGateway.saveFile(bytes, fileName: fileName);
  }

  Future<BackupSelection?> pickBackup() async {
    final bytes = await fileGateway.pickFile();
    if (bytes == null) return null;
    if (bytes.length > _maximumBackupBytes) {
      throw const BackupException('This backup file is too large to open.');
    }

    final document = _decodeDocument(
      bytes,
      supportedSchemaVersion: database.schemaVersion,
    );
    final rows = _BackupRows.fromJson(
      document.data,
      schemaVersion: document.schemaVersion,
    );
    _validateRows(rows);

    return BackupSelection._(
      rows: rows,
      summary: BackupSummary(
        createdAt: document.createdAt,
        workoutCount: rows.workoutSessions.length,
        setCount: rows.setLogs.length,
        walkCount: rows.walkSessions.length,
        bodyWeightCount: rows.bodyWeights.length,
        foodEntryCount: rows.foodEntries.length,
        waterEntryCount: rows.waterEntries.length,
        plannedExerciseCount: rows.scheduledExercises.length,
      ),
    );
  }

  /// Replaces the current local database in one transaction.
  /// The selection must be confirmed by the user before calling this method.
  Future<void> restoreBackup(BackupSelection selection) async {
    final rows = selection._rows;

    await database.transaction(() async {
      // Clear dependent rows before their referenced rows.
      await database.delete(database.setLogs).go();
      await database.delete(database.scheduledExercises).go();
      await database.delete(database.foodEntries).go();
      await database.delete(database.waterEntries).go();
      await database.delete(database.walkSessions).go();
      await database.delete(database.bodyWeights).go();
      await database.delete(database.workoutSessions).go();
      await database.delete(database.settings).go();
      await database.delete(database.exercises).go();

      await database.batch((batch) {
        if (rows.exercises.isNotEmpty) {
          batch.insertAll(
            database.exercises,
            rows.exercises.map((row) => row.toCompanion(false)).toList(),
          );
        }
        if (rows.workoutSessions.isNotEmpty) {
          batch.insertAll(
            database.workoutSessions,
            rows.workoutSessions.map((row) => row.toCompanion(false)).toList(),
          );
        }
        if (rows.setLogs.isNotEmpty) {
          batch.insertAll(
            database.setLogs,
            rows.setLogs.map((row) => row.toCompanion(false)).toList(),
          );
        }
        if (rows.walkSessions.isNotEmpty) {
          batch.insertAll(
            database.walkSessions,
            rows.walkSessions.map((row) => row.toCompanion(false)).toList(),
          );
        }
        if (rows.bodyWeights.isNotEmpty) {
          batch.insertAll(
            database.bodyWeights,
            rows.bodyWeights.map((row) => row.toCompanion(false)).toList(),
          );
        }
        if (rows.settings.isNotEmpty) {
          batch.insertAll(
            database.settings,
            rows.settings.map((row) => row.toCompanion(false)).toList(),
          );
        }
        if (rows.foodEntries.isNotEmpty) {
          batch.insertAll(
            database.foodEntries,
            rows.foodEntries.map((row) => row.toCompanion(false)).toList(),
          );
        }
        if (rows.waterEntries.isNotEmpty) {
          batch.insertAll(
            database.waterEntries,
            rows.waterEntries.map((row) => row.toCompanion(false)).toList(),
          );
        }
        if (rows.scheduledExercises.isNotEmpty) {
          batch.insertAll(
            database.scheduledExercises,
            rows.scheduledExercises
                .map((row) => row.toCompanion(false))
                .toList(),
          );
        }
      });
    });
  }

  Future<Map<String, Object?>> _readDatabase() async {
    Future<List<Map<String, dynamic>>> jsonRows<T extends DataClass>(
      TableInfo<Table, T> table,
    ) async {
      final rows = await database.select(table).get();
      return rows.map((row) => row.toJson()).toList();
    }

    return <String, Object?>{
      'exercises': await jsonRows(database.exercises),
      'workoutSessions': await jsonRows(database.workoutSessions),
      'setLogs': await jsonRows(database.setLogs),
      'walkSessions': await jsonRows(database.walkSessions),
      'bodyWeights': await jsonRows(database.bodyWeights),
      'settings': await jsonRows(database.settings),
      'foodEntries': await jsonRows(database.foodEntries),
      'waterEntries': await jsonRows(database.waterEntries),
      'scheduledExercises': await jsonRows(database.scheduledExercises),
    };
  }
}

Future<File> _locateDatabaseFile() async {
  final directories = <Directory>[];
  try {
    directories.add(await getApplicationSupportDirectory());
  } catch (_) {}
  try {
    directories.add(await getApplicationDocumentsDirectory());
  } catch (_) {}

  for (final directory in directories) {
    final file = File('${directory.path}/${BackupService.databaseFileName}');
    if (await file.exists()) return file;
  }

  for (final directory in directories) {
    try {
      await for (final entity in directory.list()) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.last.toLowerCase();
        if (!name.endsWith('.sqlite') && !name.endsWith('.db')) continue;
        if (await _looksLikeSqlite(entity)) return entity;
      }
    } catch (_) {}
  }

  final fallback = directories.isNotEmpty
      ? directories.first
      : await getApplicationSupportDirectory();
  return File('${fallback.path}/${BackupService.databaseFileName}');
}

Future<bool> _looksLikeSqlite(File file) async {
  try {
    final handle = await file.open();
    try {
      return BackupService.hasSqliteHeader(await handle.read(16));
    } finally {
      await handle.close();
    }
  } catch (_) {
    return false;
  }
}

List<String> _liveTableNames() => const [
  'exercises',
  'workout_sessions',
  'set_logs',
  'walk_sessions',
  'body_weights',
  'settings',
  'food_entries',
  'water_entries',
  'scheduled_exercises',
];

Future<Map<String, dynamic>> _exportPrefs() async {
  final preferences = await SharedPreferences.getInstance();
  final result = <String, dynamic>{};
  for (final key in preferences.getKeys()) {
    result[key] = preferences.get(key);
  }
  return result;
}

Future<void> _importPrefs(Map<String, dynamic> prefs) async {
  final preferences = await SharedPreferences.getInstance();
  await preferences.clear();
  for (final entry in prefs.entries) {
    final value = entry.value;
    if (value is bool) {
      await preferences.setBool(entry.key, value);
    } else if (value is int) {
      await preferences.setInt(entry.key, value);
    } else if (value is double) {
      await preferences.setDouble(entry.key, value);
    } else if (value is String) {
      await preferences.setString(entry.key, value);
    } else if (value is List) {
      await preferences.setStringList(
        entry.key,
        value.map((item) => item.toString()).toList(),
      );
    }
  }
  await preferences.reload();
}

class _BackupDocument {
  const _BackupDocument({
    required this.schemaVersion,
    required this.createdAt,
    required this.data,
  });

  final int schemaVersion;
  final DateTime createdAt;
  final Map<String, dynamic> data;
}

_BackupDocument _decodeDocument(
  Uint8List bytes, {
  required int supportedSchemaVersion,
}) {
  if (bytes.isEmpty) {
    throw const BackupException('The selected file is empty.');
  }

  final dynamic decoded;
  try {
    decoded = jsonDecode(utf8.decode(bytes));
  } on FormatException {
    throw const BackupException('This is not a valid Hitfinity backup file.');
  }
  if (decoded is! Map<String, dynamic>) {
    throw const BackupException('This is not a valid Hitfinity backup file.');
  }

  if (decoded['format'] != _backupFormat) {
    throw const BackupException('This file is not a Hitfinity backup.');
  }
  if (decoded['formatVersion'] != _backupFormatVersion) {
    throw const BackupException(
      'This backup format is not supported by this app version.',
    );
  }

  final schemaVersion = decoded['schemaVersion'];
  if (schemaVersion is! int || schemaVersion < 1) {
    throw const BackupException('The backup has an invalid database version.');
  }
  if (schemaVersion > supportedSchemaVersion) {
    throw const BackupException(
      'This backup was made by a newer version of Hitfinity. Update the app '
      'before restoring it.',
    );
  }

  final createdAtValue = decoded['createdAt'];
  final createdAt = createdAtValue is String
      ? DateTime.tryParse(createdAtValue)
      : null;
  if (createdAt == null) {
    throw const BackupException('The backup date is missing or invalid.');
  }

  final rawData = decoded['data'];
  if (rawData is! Map<String, dynamic>) {
    throw const BackupException('The backup data is missing or invalid.');
  }
  final checksum = decoded['checksum'];
  final actualChecksum = sha256
      .convert(utf8.encode(jsonEncode(rawData)))
      .toString();
  if (checksum is! String || checksum != actualChecksum) {
    throw const BackupException(
      'This backup is damaged or has been changed. The current data was not '
      'modified.',
    );
  }

  return _BackupDocument(
    schemaVersion: schemaVersion,
    createdAt: createdAt,
    data: rawData,
  );
}

class _BackupRows {
  const _BackupRows({
    required this.exercises,
    required this.workoutSessions,
    required this.setLogs,
    required this.walkSessions,
    required this.bodyWeights,
    required this.settings,
    required this.foodEntries,
    required this.waterEntries,
    required this.scheduledExercises,
  });

  final List<ExerciseRow> exercises;
  final List<WorkoutSessionRow> workoutSessions;
  final List<SetLogRow> setLogs;
  final List<WalkSessionRow> walkSessions;
  final List<BodyWeightRow> bodyWeights;
  final List<SettingRow> settings;
  final List<FoodEntryRow> foodEntries;
  final List<WaterEntryRow> waterEntries;
  final List<ScheduledExerciseRow> scheduledExercises;

  factory _BackupRows.fromJson(
    Map<String, dynamic> data, {
    required int schemaVersion,
  }) {
    return _BackupRows(
      exercises: _readRows(data, 'exercises', ExerciseRow.fromJson),
      workoutSessions: _readRows(
        data,
        'workoutSessions',
        WorkoutSessionRow.fromJson,
      ),
      setLogs: _readRows(data, 'setLogs', SetLogRow.fromJson),
      walkSessions: _readRows(data, 'walkSessions', WalkSessionRow.fromJson),
      bodyWeights: _readRows(data, 'bodyWeights', BodyWeightRow.fromJson),
      settings: _readRows(
        data,
        'settings',
        SettingRow.fromJson,
        minSchemaVersion: 2,
        schemaVersion: schemaVersion,
      ),
      foodEntries: _readRows(
        data,
        'foodEntries',
        FoodEntryRow.fromJson,
        minSchemaVersion: 3,
        schemaVersion: schemaVersion,
      ),
      waterEntries: _readRows(
        data,
        'waterEntries',
        WaterEntryRow.fromJson,
        minSchemaVersion: 4,
        schemaVersion: schemaVersion,
      ),
      scheduledExercises: _readRows(
        data,
        'scheduledExercises',
        ScheduledExerciseRow.fromJson,
        minSchemaVersion: 5,
        schemaVersion: schemaVersion,
      ),
    );
  }
}

List<T> _readRows<T>(
  Map<String, dynamic> data,
  String key,
  T Function(Map<String, dynamic>) fromJson, {
  int minSchemaVersion = 1,
  int schemaVersion = 1,
}) {
  final raw = data[key];
  if (raw == null && schemaVersion < minSchemaVersion) return <T>[];
  if (raw is! List) {
    throw BackupException('The backup is missing its $key data.');
  }

  try {
    return raw.map((row) {
      if (row is! Map<String, dynamic>) {
        throw const FormatException('A database row is not an object.');
      }
      return fromJson(row);
    }).toList();
  } on Object {
    throw BackupException('The backup contains invalid $key data.');
  }
}

void _validateRows(_BackupRows rows) {
  if (rows.exercises.isEmpty) {
    throw const BackupException('The backup has no exercise catalog.');
  }

  void validateIds(String table, Iterable<int> ids) {
    final seen = <int>{};
    for (final id in ids) {
      if (id <= 0 || !seen.add(id)) {
        throw BackupException('The backup has invalid $table records.');
      }
    }
  }

  validateIds('exercise', rows.exercises.map((row) => row.id));
  validateIds('workout', rows.workoutSessions.map((row) => row.id));
  validateIds('set', rows.setLogs.map((row) => row.id));
  validateIds('walk', rows.walkSessions.map((row) => row.id));
  validateIds('body-weight', rows.bodyWeights.map((row) => row.id));
  validateIds('setting', rows.settings.map((row) => row.id));
  validateIds('food', rows.foodEntries.map((row) => row.id));
  validateIds('water', rows.waterEntries.map((row) => row.id));
  validateIds('planned exercise', rows.scheduledExercises.map((row) => row.id));

  final exerciseIds = rows.exercises.map((row) => row.id).toSet();
  final sessionIds = rows.workoutSessions.map((row) => row.id).toSet();
  for (final set in rows.setLogs) {
    if (!exerciseIds.contains(set.exerciseId) ||
        !sessionIds.contains(set.sessionId)) {
      throw const BackupException(
        'The backup has workout sets with missing references.',
      );
    }
  }
  final settingsKeys = rows.settings.map((row) => row.settingsKey).toSet();
  if (settingsKeys.length != rows.settings.length) {
    throw const BackupException('The backup has duplicate settings.');
  }
  if (rows.scheduledExercises.any(
    (row) => row.dayOfWeek < 1 || row.dayOfWeek > 7,
  )) {
    throw const BackupException('The backup has an invalid weekly plan.');
  }
}

String _dateStamp(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}-'
    '${date.hour.toString().padLeft(2, '0')}'
    '${date.minute.toString().padLeft(2, '0')}'
    '${date.second.toString().padLeft(2, '0')}'
    '${date.millisecond.toString().padLeft(3, '0')}Z';

class BackupPayload {
  const BackupPayload({
    required this.appVersion,
    required this.createdAt,
    required this.schemaVersion,
    required this.tables,
    required this.dbBytes,
    required this.dbWalBytes,
    required this.prefs,
  });

  final String appVersion;
  final DateTime createdAt;
  final int schemaVersion;
  final List<String> tables;
  final Uint8List dbBytes;
  final Uint8List? dbWalBytes;
  final Map<String, dynamic> prefs;
}

class EnvelopeBackupResult {
  const EnvelopeBackupResult({
    required this.file,
    required this.fileName,
    required this.sizeBytes,
    required this.createdAt,
    required this.tableCount,
    required this.prefCount,
    required this.dbBytes,
  });

  final File file;
  final String fileName;
  final int sizeBytes;
  final DateTime createdAt;
  final int tableCount;
  final int prefCount;
  final int dbBytes;
}

class BackupPreview {
  const BackupPreview({
    required this.createdAt,
    required this.appVersion,
    required this.schemaVersion,
    required this.tableCount,
    required this.dbSizeBytes,
    required this.prefCount,
    required this.missingTables,
  });

  final DateTime createdAt;
  final String appVersion;
  final int schemaVersion;
  final int tableCount;
  final int dbSizeBytes;
  final int prefCount;
  final List<String> missingTables;
}

class ValidatedBackup {
  const ValidatedBackup({required this.payload, required this.preview});

  final BackupPayload payload;
  final BackupPreview preview;
}
