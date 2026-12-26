import 'dart:convert';
import 'dart:io';

import 'package:fintrack/export/pdf.dart';
import 'package:fintrack/export/tables.dart';
import 'package:fintrack/export/writers.dart';
import 'package:fintrack/importing/parser.dart';
import 'package:fintrack/importing/reader.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const rows = <List<Object>>[
    csvHeader,
    [
      '2026-12-26 14:28',
      'pengeluaran',
      'Bank',
      '',
      50000,
      'Makanan',
      'Nasi; "Padang" & <teh>',
    ],
    ['2026-12-26', 'transfer', 'Bank', 'Dompet', 200000, '', '=1+1'],
  ];

  test('CSV bisa diimport kembali dan rumus dinetralkan', () {
    final read = readCsv(utf8.decode(writeCsv(rows)));
    expect(read[2].last, "'=1+1");
    final parsed = parseRows(
      read,
      0,
      guessMapping(read[0]),
      defaultAccount: 'Bank',
      otherIncome: 'Lain',
      otherExpense: 'Lain',
    );
    expect(parsed.problems, isEmpty);
    expect(parsed.rows.map((r) => (r.kind, r.amount)), [
      (TxKind.expense, 50000),
      (TxKind.transfer, 200000),
    ]);
    expect(parsed.rows.first.description, 'Nasi; "Padang" & <teh>');
  });

  test('XLSX terbaca kembali, angka tetap angka', () {
    final sheets = readXlsx(
      writeXlsx(const [ExportSheet('Ringkasan/Uji', rows)]),
    );
    expect(sheets.single.name, 'Ringkasan Uji');
    expect(sheets.single.rows[1][4], '50000');
    expect(sheets.single.rows[1][6], 'Nasi; "Padang" & <teh>');
  });

  test('PDF terbentuk dengan font aplikasi', () async {
    final font = File('assets/fonts/PlusJakartaSans.ttf').readAsBytesSync();
    final bytes = await writePdf(
      'Laporan',
      const [ExportSheet('Ringkasan', rows)],
      font.buffer.asByteData(),
      'en',
    );
    expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
  });
}
