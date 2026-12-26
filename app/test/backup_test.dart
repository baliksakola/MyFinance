import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:fintrack/backup/codec.dart';
import 'package:fintrack/backup/service.dart';
import 'package:fintrack/security/vault.dart';
import 'package:fintrack_data/fintrack_data.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';
import 'package:flutter_test/flutter_test.dart';

class MemoryStore implements SecretStore {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async => values[key] = value;
  @override
  Future<void> delete(String key) async => values.remove(key);
}

void main() {
  late Directory dir;
  late FinTrackDatabase db;
  late LedgerRepository repo;
  late BackupService service;
  var now = DateTime(2026, 12, 26, 13);
  final key = BackupKey.derive('sandi-rahasia', iterations: 2);

  setUp(() async {
    now = DateTime(2026, 12, 26, 13);
    dir = await Directory.systemTemp.createTemp('backup');
    db = FinTrackDatabase(NativeDatabase.memory());
    repo = LedgerRepository(db);
    service = BackupService(
      db,
      MemoryStore(),
      () async => dir,
      clock: () => now,
    );
    await service.setKey(key);
    await repo.createAccount(
      name: 'REKENING-RAHASIA',
      kind: AccountKind.bank,
      date: '2026-12-26',
      openingBalance: 5000,
    );
  });

  tearDown(() async {
    await db.close();
    await dir.delete(recursive: true);
  });

  Future<List<String>> names() async => [
    for (final a in await db.select(db.accounts).get()) a.name,
  ];

  Future<void> addAccount(String name) => repo.createAccount(
    name: name,
    kind: AccountKind.cash,
    date: '2026-12-26',
    openingBalance: 100,
  );

  test('pulih persis seperti saat backup', () async {
    final file = await service.create();
    expect(String.fromCharCodes(file), isNot(contains('REKENING-RAHASIA')));
    await addAccount('Tunai');
    await db.importData(await decodeBackup(file, 'sandi-rahasia'));
    expect(await names(), ['REKENING-RAHASIA']);
    expect(await repo.netWorth(), 5000);
    // Perlindungan jurnal terpasang lagi.
    await expectLater(db.delete(db.journalLines).go(), throwsA(anything));
  });

  test('berjalan di isolate terpisah', () async {
    final derived = await deriveKeyInBackground('sandi-rahasia');
    await service.setKey(derived);
    final file = await service.create();
    final data = await decodeInBackground(file, 'sandi-rahasia');
    expect(data['schema'], 2);
    await expectLater(
      decodeInBackground(file, 'salah-sekali'),
      throwsA(isA<BackupError>()),
    );
  });

  test('sandi salah atau file diubah ditolak', () async {
    final file = await service.create();
    await expectLater(
      decodeBackup(file, 'salah-sekali'),
      throwsA(isA<BackupError>()),
    );
    final changed = Uint8List.fromList(file)..[file.length - 1] ^= 1;
    await expectLater(
      decodeBackup(changed, 'sandi-rahasia'),
      throwsA(isA<BackupError>()),
    );
    await expectLater(
      decodeBackup(Uint8List(10), 'sandi-rahasia'),
      throwsA(isA<BackupError>()),
    );
  });

  test('pemulihan yang gagal tidak mengubah data', () async {
    final data = await decodeBackup(await service.create(), 'sandi-rahasia');
    final lines = (data['tables'] as Map)['journal_lines'] as List;
    (lines.first as Map)['amount'] = 1; // Jurnal jadi tidak seimbang.
    await addAccount('Tunai');
    await expectLater(db.importData(data), throwsA(isA<LedgerError>()));
    expect(await names(), ['REKENING-RAHASIA', 'Tunai']);
    expect(await repo.netWorth(), 5100);
    await expectLater(db.delete(db.journalLines).go(), throwsA(anything));
  });

  test('otomatis sesuai jadwal dan menyimpan 7 salinan terakhir', () async {
    expect(await service.runIfDue(), isFalse); // Mati secara bawaan.
    await service.setSchedule(AutoBackup.daily);
    expect(await service.runIfDue(), isTrue);
    expect(await service.runIfDue(), isFalse);
    for (var i = 0; i < 9; i++) {
      now = now.add(const Duration(days: 1));
      expect(await service.runIfDue(), isTrue);
    }
    final files = await service.autoBackups();
    expect(files.length, keptBackups);
    expect(files.first.path, contains('2027-01-04'));
  });
}
