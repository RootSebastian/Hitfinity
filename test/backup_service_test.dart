import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:fitness_app/database/app_database.dart';
import 'package:fitness_app/services/backup_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'backup restores workouts, walks, plans, food, weight and settings',
    () async {
      final source = AppDatabase(NativeDatabase.memory());
      addTearDown(source.close);
      await source.customSelect('SELECT 1').get();

      final exerciseId = await source.exerciseIdByName('Bench Press');
      await source.insertWorkoutWithSets(
        startTime: DateTime.utc(2026, 11, 21, 8),
        duration: const Duration(minutes: 45),
        sets: [
          NewSetLog(
            exerciseId: exerciseId,
            setNumber: 1,
            reps: 8,
            weightKg: 50,
          ),
        ],
      );
      await source.insertWalk(
        startTime: DateTime.utc(2026, 11, 20, 7),
        duration: const Duration(minutes: 30),
        distanceMeters: 3200,
        steps: 4200,
        mode: 'outdoor',
        route: [GeoPointData(lat: 12.9, lng: 77.5)],
      );
      await source.insertBodyWeight(
        date: DateTime.utc(2026, 11, 21),
        weightKg: 74.2,
      );
      await source.insertFoodEntry(
        date: DateTime.utc(2026, 11, 21, 9),
        name: 'Oats',
        calories: 300,
        proteinG: 12,
        carbsG: 45,
        fatG: 6,
        servingLabel: '1 bowl',
      );
      await source.insertWaterEntry(
        date: DateTime.utc(2026, 11, 21, 10),
        amountMl: 350,
      );
      await source.insertScheduledExercise(
        dayOfWeek: 1,
        exerciseName: 'Bench Press',
      );
      await source.setSetting('step_goal', '10000');
      await source.setSetting('workout_draft', '{"exercise":"Bench Press"}');

      final files = _MemoryBackupFiles();
      final exporter = BackupService(
        database: source,
        fileGateway: files,
        clock: () => DateTime.utc(2026, 11, 21, 12),
      );
      final saved = await exporter.createBackup();
      expect(saved, isNotNull);
      expect(files.fileName, 'hitfinity-backup-2026-11-21-120000000Z.json');

      await source.insertBodyWeight(
        date: DateTime.utc(2026, 11, 1),
        weightKg: 99,
      );

      final importer = BackupService(database: source, fileGateway: files);
      final selected = await importer.pickBackup();
      expect(selected, isNotNull);
      expect(selected!.summary.workoutCount, 1);
      expect(selected.summary.walkCount, 1);
      expect(selected.summary.foodEntryCount, 1);
      expect(selected.summary.bodyWeightCount, 1);

      await importer.restoreBackup(selected);

      expect(await source.select(source.workoutSessions).get(), hasLength(1));
      expect(await source.select(source.setLogs).get(), hasLength(1));
      expect(await source.select(source.walkSessions).get(), hasLength(1));
      expect(await source.select(source.bodyWeights).get(), hasLength(1));
      expect(await source.select(source.foodEntries).get(), hasLength(1));
      expect(await source.select(source.waterEntries).get(), hasLength(1));
      expect(
        await source.select(source.scheduledExercises).get(),
        hasLength(1),
      );
      expect(await source.select(source.settings).get(), hasLength(2));

      final restoredSet = (await source.select(source.setLogs).get()).single;
      expect(restoredSet.weightKg, 50);
      expect(await source.exerciseIdByName('Bench Press'), exerciseId);
      final restoredWalk =
          (await source.select(source.walkSessions).get()).single;
      expect(restoredWalk.routeJson, '[{"lat":12.9,"lng":77.5}]');
      expect(
        (await source.select(source.bodyWeights).get()).single.weightKg,
        74.2,
      );
    },
  );

  test('rejects a damaged backup without changing current data', () async {
    final database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    await database.customSelect('SELECT 1').get();
    await database.insertBodyWeight(
      date: DateTime.utc(2026, 11, 21),
      weightKg: 74.2,
    );

    final files = _MemoryBackupFiles();
    await BackupService(database: database, fileGateway: files).createBackup();
    final document =
        jsonDecode(utf8.decode(files.bytes!)) as Map<String, dynamic>;
    document['checksum'] = '0' * 64;
    files.bytes = Uint8List.fromList(utf8.encode(jsonEncode(document)));

    await database.insertBodyWeight(
      date: DateTime.utc(2026, 11, 22),
      weightKg: 75,
    );
    final service = BackupService(database: database, fileGateway: files);

    await expectLater(service.pickBackup(), throwsA(isA<BackupException>()));
    final weights = await database.select(database.bodyWeights).get();
    expect(weights, hasLength(2));
    expect(weights.map((row) => row.weightKg), containsAll([74.2, 75]));
  });

  test('rejects backups from a newer database schema', () async {
    final database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    await database.customSelect('SELECT 1').get();

    final files = _MemoryBackupFiles();
    await BackupService(database: database, fileGateway: files).createBackup();
    final document =
        jsonDecode(utf8.decode(files.bytes!)) as Map<String, dynamic>;
    document['schemaVersion'] = database.schemaVersion + 1;
    files.bytes = Uint8List.fromList(utf8.encode(jsonEncode(document)));

    await expectLater(
      BackupService(database: database, fileGateway: files).pickBackup(),
      throwsA(isA<BackupException>()),
    );
  });
}

class _MemoryBackupFiles implements BackupFileGateway {
  Uint8List? bytes;
  String? fileName;

  @override
  Future<Uri?> saveFile(Uint8List bytes, {required String fileName}) async {
    this.bytes = Uint8List.fromList(bytes);
    this.fileName = fileName;
    return Uri.file('/backups/$fileName');
  }

  @override
  Future<Uint8List?> pickFile() async => bytes;
}
