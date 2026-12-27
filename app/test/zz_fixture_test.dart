import 'dart:io';

import 'package:drift/native.dart';
import 'package:fintrack/backup/codec.dart';
import 'package:fintrack_data/fintrack_data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('backup buatan luar bisa dipulihkan', () async {
    final db = FinTrackDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final data = await decodeBackup(
      File('test/data/contoh.ftbk').readAsBytesSync(),
      'sandi-contoh-123',
    );
    await db.importData(data);
    final repo = LedgerRepository(db);
    final snapshot = await repo.snapshot('2026-12');
    expect(
      {for (final a in snapshot.accounts) a.account.name: a.balance},
      {'Krom': 300000, 'Dompet': 125000, 'Gopay': -5000},
    );
    expect((snapshot.income, snapshot.expense), (510000, 90000));
    expect(snapshot.transactions, hasLength(5));
    final report = await repo.report('2026-12-01', '2026-12-31');
    expect(report.netWorth, 420000);
    expect((await db.exportData())['schema'], 6);
  });
}
