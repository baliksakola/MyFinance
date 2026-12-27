import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:drift/native.dart';
import 'package:fintrack/export/complete_archive.dart';
import 'package:fintrack_data/fintrack_data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('arsip memuat CSV dan seluruh tabel', () async {
    final db = FinTrackDatabase(NativeDatabase.memory());
    await LedgerRepository(db).createAccount(
      name: 'BCA',
      kind: AccountKind.bank,
      date: '2026-12-01',
      openingBalance: 250000,
    );

    final zip = ZipDecoder().decodeBytes(await writeArchive(db));
    String read(String path) =>
        utf8.decode(zip.findFile(path)!.content as List<int>);

    for (final table in db.allTables) {
      expect(zip.findFile('data/${table.actualTableName}.json'), isNotNull);
    }
    final accounts = jsonDecode(read('data/accounts.json')) as List;
    expect((accounts.single as Map)['name'], 'BCA');
    expect(read('transaksi.csv'), contains('saldo awal;BCA;;250000'));
    expect(zip.findFile('BACA-SAYA.txt'), isNotNull);
    await db.close();
  });
}
