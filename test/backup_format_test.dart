import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:fitness_app/services/backup_service.dart';

/// Pure tests for the `.hfbackup` envelope: encode → decode round-trip and
/// every rejection path that stands between a picked file and the live
/// database. No device, no plugins — `flutter test` runs these as-is.
void main() {
  // 16-byte SQLite magic + padding — enough to pass the header check.
  final dbBytes = Uint8List.fromList([
    ...'SQLite format 3\u0000'.codeUnits,
    ...List<int>.filled(48, 0),
  ]);

  BackupPayload payload({Uint8List? db, Map<String, dynamic>? prefs}) =>
      BackupPayload(
        appVersion: '1.0.1',
        createdAt: DateTime.utc(2026, 11, 29, 12, 30),
        schemaVersion: 3,
        tables: const ['sets', 'steps', 'workouts'],
        dbBytes: db ?? dbBytes,
        dbWalBytes: null,
        prefs: prefs ?? const {'hit.themeMode': 2, 'hit.amoled': true},
      );

  group('backup envelope', () {
    test('round-trips payload through encode and decode', () {
      final text = BackupService.encodeEnvelope(payload());
      final back = BackupService.decodeEnvelope(text);

      expect(back.appVersion, '1.0.1');
      expect(back.schemaVersion, 3);
      expect(back.tables, ['sets', 'steps', 'workouts']);
      expect(back.dbBytes, dbBytes);
      expect(back.prefs['hit.themeMode'], 2);
      expect(back.prefs['hit.amoled'], true);
      expect(back.createdAt, DateTime.utc(2026, 11, 29, 12, 30));
    });

    test('starts with the magic header line', () {
      final text = BackupService.encodeEnvelope(payload());
      expect(text.startsWith('HITFINITY-BACKUP-V1\n'), isTrue);
    });

    test('rejects a file without the header', () {
      expect(
        () => BackupService.decodeEnvelope('just some random text'),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects a foreign file type', () {
      expect(
        () => BackupService.decodeEnvelope(
            'SOMEOTHERAPP-V1\n{"format":"hitfinity-backup"}'),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects an unsupported format version', () {
      final map = <String, Object?>{
        'format': 'hitfinity-backup',
        'formatVersion': 99,
        'dbBase64': base64Encode(dbBytes),
      };
      final text = 'HITFINITY-BACKUP-V1\n${jsonEncode(map)}';
      expect(
        () => BackupService.decodeEnvelope(text),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects a checksum mismatch', () {
      final map = <String, Object?>{
        'format': 'hitfinity-backup',
        'formatVersion': 1,
        'appVersion': '1.0.1',
        'createdAt': '2026-11-29T12:30:00.000Z',
        'schemaVersion': 3,
        'tables': <String>[],
        'dbSha256': 'deadbeef',
        'dbBase64': base64Encode(dbBytes),
        'prefs': <String, Object?>{},
      };
      final text = 'HITFINITY-BACKUP-V1\n${jsonEncode(map)}';
      expect(
        () => BackupService.decodeEnvelope(text),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects bytes that are not a SQLite database', () {
      final notDb = Uint8List.fromList(List<int>.filled(64, 0x41));
      final text = BackupService.encodeEnvelope(payload(db: notDb));
      expect(
        () => BackupService.decodeEnvelope(text),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects a truncated base64 database', () {
      final map = <String, Object?>{
        'format': 'hitfinity-backup',
        'formatVersion': 1,
        'dbBase64': 'not-valid-base64!!',
      };
      final text = 'HITFINITY-BACKUP-V1\n${jsonEncode(map)}';
      expect(
        () => BackupService.decodeEnvelope(text),
        throwsA(isA<FormatException>()),
      );
    });

    test('detects the SQLite header helper', () {
      expect(BackupService.hasSqliteHeader(dbBytes), isTrue);
      expect(
        BackupService.hasSqliteHeader(List<int>.filled(16, 0)),
        isFalse,
      );
      expect(BackupService.hasSqliteHeader(const [1, 2, 3]), isFalse);
    });
  });
}
