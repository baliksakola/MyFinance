import 'dart:io';

import 'package:drift/native.dart';
import 'package:fintrack/importing/parser.dart';
import 'package:fintrack/importing/reader.dart';
import 'package:fintrack_data/fintrack_data.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';
import 'package:flutter_test/flutter_test.dart';

Parsed parse(List<List<String>> rows) {
  final header = findHeader(rows);
  return parseRows(
    rows,
    header,
    guessMapping(rows[header]),
    defaultAccount: '',
    otherIncome: 'Lain',
    otherExpense: 'Lain',
  );
}

void main() {
  test('tanggal dan nominal', () {
    for (final text in [
      '2026-12-26',
      '26/12/2026',
      '26-12-26',
      '26 Desember 2026',
      '2026-12-26 10:30:00',
    ]) {
      expect(parseDate(text), '2026-12-26', reason: text);
    }
    expect(parseDate('31/02/2026'), null);
    expect(parseDate('kemarin'), null);
    expect(parseMoney('Rp 1.500.000'), 1500000);
    expect(parseMoney('1,500,000'), 1500000);
    expect(parseMoney('50.000,00'), 50000);
    expect(parseMoney('50000.0'), 50000);
    expect(parseMoney('-25.000'), -25000);
    expect(parseMoney('1500,50'), null);
    expect(parseMoney('abc'), null);
  });

  test('CSV titik koma dengan tanda kutip', () {
    final rows = readCsv(
      'Tanggal;Keterangan;Jumlah\r\n'
      '26/12/2026;"Beli; ""kopi""";-25.000\r\n',
    );
    expect(rows[1], ['26/12/2026', 'Beli; "kopi"', '-25.000']);
  });

  test('kolom pemasukan dan pengeluaran terpisah, serta baris bermasalah', () {
    final parsed = parse([
      ['Laporan 2026'],
      ['Tanggal', 'Keterangan', 'Pemasukan', 'Pengeluaran', 'Rekening'],
      ['01/12/2026', 'Gaji', '6.000.000', '', 'BCA'],
      ['02/12/2026', 'Kopi', '', '25.000', 'BCA'],
      ['salah', 'x', '1', '', 'BCA'],
      ['03/12/2026', 'x', '', '', 'BCA'],
      ['', '', '', '', ''],
    ]);
    expect(parsed.rows.map((r) => r.kind), [TxKind.income, TxKind.expense]);
    expect(parsed.problems, [(5, RowProblem.date), (6, RowProblem.amount)]);
  });

  test('impor template XLSX: draft, posting, lalu batalkan batch', () async {
    final sheets = readXlsx(File('test/data/contoh.xlsx').readAsBytesSync());
    final parsed = parse(sheets.first.rows);
    expect(parsed.problems, isEmpty);
    expect(parsed.rows.map((r) => r.date).first, '2026-12-01');

    final db = FinTrackDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = LedgerRepository(db);
    var check = await repo.checkImport(parsed.rows);
    expect(check.duplicates, isEmpty);
    expect(check.newAccounts, ['BCA', 'DANA']);

    final batch = await repo.importDrafts('contoh.xlsx', parsed.rows);
    expect(await repo.netWorth(), 0); // Draft belum berdampak.
    check = await repo.checkImport(parsed.rows);
    expect(check.duplicates.length, parsed.rows.length);
    expect(check.newAccounts, isEmpty);

    await repo.postBatch(batch);
    expect(await repo.netWorth(), 10950000);
    await repo.cancelBatch(batch);
    expect(await repo.netWorth(), 0);
    expect((await repo.importBatches()).single.posted, 0);
  });

  test('format ekspor FinTrack lama: garis bawah, jam, saldo sekarang', () {
    final parsed = parse(
      readCsv(
        'tanggal;jenis;rekening;rekening_tujuan;nominal;kategori;keterangan\n'
        '2026-12-03 14:28:53;transfer;Krom;Gopay;100000;;Transfer\n'
        '2026-12-04 09:05:00;pengeluaran;Gopay;;75000;Lainnya;Pulsa\n',
      ),
    );
    expect(parsed.problems, isEmpty);
    expect(parsed.rows.first.target, 'Gopay');
    expect(parsed.rows.first.time, '14:28');

    final opening = openingRows(parsed.rows, {'Krom': 50000, 'Gopay': 30000});
    expect(opening.negative, isEmpty);
    expect(opening.rows.map((r) => (r.account, r.amount)), [
      ('Krom', 150000),
      ('Gopay', 5000),
    ]);
    expect(openingRows(parsed.rows, {'Gopay': 0}).negative, ['Gopay']);
    expect(guessAccountKind('Shopeepay'), AccountKind.eWallet);
    expect(guessAccountKind('Digi Bjb'), AccountKind.bank);
    expect(guessAccountKind('Dompet'), AccountKind.cash);
  });

  test('database versi 1 dinaikkan tanpa kehilangan data', () async {
    final dir = await Directory.systemTemp.createTemp('migrasi');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/uji.sqlite');
    var db = FinTrackDatabase(NativeDatabase(file));
    await LedgerRepository(db).createAccount(
      name: 'BCA',
      kind: AccountKind.bank,
      date: '2026-12-26',
      openingBalance: 1000,
    );
    final old = await db.exportData();
    // Tiru skema versi 1.
    await db.customStatement('DROP TABLE transaction_tags');
    await db.customStatement('DROP TABLE tags');
    await db.customStatement('DROP TABLE transaction_templates');
    await db.customStatement('DROP TABLE recurring_occurrences');
    await db.customStatement('DROP TABLE recurring_rules');
    await db.customStatement('DROP TABLE import_items');
    await db.customStatement('DROP TABLE import_batches');
    await db.customStatement('DROP TABLE budgets');
    await db.customStatement('DROP TABLE debt_entries');
    await db.customStatement('DROP TABLE debts');
    await db.customStatement('ALTER TABLE transactions DROP COLUMN time');
    await db.customStatement('ALTER TABLE categories DROP COLUMN icon');
    await db.customStatement('ALTER TABLE categories DROP COLUMN color');
    await db.customStatement('PRAGMA user_version = 1');
    await db.close();

    db = FinTrackDatabase(NativeDatabase(file));
    addTearDown(db.close);
    expect(await LedgerRepository(db).netWorth(), 1000);
    expect(await LedgerRepository(db).importBatches(), isEmpty);

    // Backup buatan versi 1 tetap bisa dipulihkan.
    (old['tables'] as Map)
      ..remove('transaction_templates')
      ..remove('tags')
      ..remove('transaction_tags')
      ..remove('budgets')
      ..remove('debts')
      ..remove('recurring_rules')
      ..remove('recurring_occurrences')
      ..remove('debt_entries')
      ..remove('import_items')
      ..remove('import_batches');
    await db.importData({...old, 'schema': 1});
    expect(await LedgerRepository(db).netWorth(), 1000);
  });
}
