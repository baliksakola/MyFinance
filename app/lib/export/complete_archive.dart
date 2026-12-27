import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:fintrack_data/fintrack_data.dart';

import 'tables.dart';
import 'writers.dart';

const _readme = '''
Arsip lengkap FinTrack / FinTrack complete archive

transaksi.csv : transaksi terposting (dibuka di Excel).
                Posted transactions.
data/*.json   : seluruh isi tabel, termasuk draft dan jurnal.
                Every table, including drafts and journal entries.

Nominal dalam Rupiah utuh. Waktu dalam data/*.json berupa detik Unix.
Amounts are whole Rupiah. Timestamps in data/*.json are Unix seconds.

File ini TIDAK dienkripsi dan bukan file backup untuk pemulihan.
This file is NOT encrypted and is not a restorable backup.
''';

/// ZIP berisi data terbuka (PRD 4.13). Tidak memuat PIN maupun kunci,
/// karena keduanya tidak disimpan di database.
Future<Uint8List> writeArchive(FinTrackDatabase db) async {
  final files = <String, List<int>>{'BACA-SAYA.txt': utf8.encode(_readme)};
  await db.transaction(() async {
    for (final table in db.allTables) {
      final name = table.actualTableName;
      final rows = await db.customSelect('SELECT * FROM "$name"').get();
      files['data/$name.json'] = utf8.encode(
        const JsonEncoder.withIndent('  ')
            .convert([for (final row in rows) row.data]),
      );
    }
    final names = {
      for (final l in await db.select(db.ledgerAccounts).get()) l.id: l.name,
    };
    // Terbaru dulu, seperti yang diharapkan transactionRows.
    final transactions = [...await db.select(db.transactions).get()]
      ..sort(
        (a, b) =>
            '${b.date} ${b.time ?? ''}'.compareTo('${a.date} ${a.time ?? ''}'),
      );
    files['transaksi.csv'] = writeCsv(transactionRows(transactions, names));
  });

  final zip = Archive();
  for (final MapEntry(key: path, value: bytes) in files.entries) {
    zip.addFile(ArchiveFile(path, bytes.length, bytes));
  }
  return Uint8List.fromList(ZipEncoder().encode(zip));
}
