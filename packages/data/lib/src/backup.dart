import 'package:drift/drift.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';

import 'database.dart';

/// Isi database sebagai data polos, untuk backup dan pemulihan.
extension BackupData on FinTrackDatabase {
  Future<Map<String, Object?>> exportData() => transaction(() async {
    final tables = <String, Object?>{};
    for (final table in allTables) {
      final rows = await customSelect('SELECT * FROM ${table.actualTableName}')
          .get();
      tables[table.actualTableName] = [for (final row in rows) row.data];
    }
    return {'schema': schemaVersion, 'tables': tables};
  });

  /// Mengganti seluruh isi database. Atomik: jika gagal, data lama tetap ada.
  Future<void> importData(Map<String, Object?> data) async {
    final schema = data['schema'];
    if (schema is! int || schema < 1 || schema > schemaVersion) {
      throw const LedgerError('Versi backup tidak didukung.');
    }
    var found = data['tables'];
    // Backup lama belum punya tabel yang ditambahkan kemudian.
    if (found is Map) {
      found = {
        if (schema < 2) 'import_batches': <Object?>[],
        if (schema < 2) 'import_items': <Object?>[],
        if (schema < 3) 'budgets': <Object?>[],
        if (schema < 4) 'debts': <Object?>[],
        if (schema < 4) 'debt_entries': <Object?>[],
        if (schema < 5) 'recurring_rules': <Object?>[],
        if (schema < 5) 'recurring_occurrences': <Object?>[],
        if (schema < 7) 'transaction_templates': <Object?>[],
        if (schema < 9) 'tags': <Object?>[],
        if (schema < 9) 'transaction_tags': <Object?>[],
        ...found,
      };
    }
    final tables = found;
    if (tables is! Map ||
        !allTables.every((t) => tables[t.actualTableName] is List)) {
      throw const LedgerError('Isi backup tidak lengkap.');
    }
    await transaction(() async {
      await customStatement('PRAGMA defer_foreign_keys = ON');
      // Jurnal dilindungi trigger; dilepas sementara di dalam transaksi ini.
      final triggers = await customSelect(
        "SELECT name, sql FROM sqlite_master WHERE type = 'trigger'",
      ).get();
      for (final trigger in triggers) {
        await customStatement('DROP TRIGGER ${trigger.read<String>('name')}');
      }
      for (final table in allTables.toList().reversed) {
        await customStatement('DELETE FROM ${table.actualTableName}');
      }
      for (final table in allTables) {
        final known = {for (final c in table.$columns) c.name};
        for (final row in tables[table.actualTableName] as List) {
          if (row is! Map || !row.keys.every(known.contains)) {
            throw const LedgerError('Isi backup tidak dikenali.');
          }
          final names = row.keys.join(', ');
          final marks = List.filled(row.length, '?').join(', ');
          await customStatement(
            'INSERT INTO ${table.actualTableName} ($names) VALUES ($marks)',
            row.values.toList(),
          );
        }
      }
      for (final trigger in triggers) {
        await customStatement(trigger.read<String>('sql'));
      }
      await _verify();
    });
    notifyUpdates({for (final t in allTables) TableUpdate.onTable(t)});
  }

  Future<void> _verify() async {
    final broken = await customSelect('PRAGMA foreign_key_check').get();
    final unbalanced = await customSelect(
      'SELECT entry_id FROM journal_lines GROUP BY entry_id '
      "HAVING SUM(CASE side WHEN 'debit' THEN amount ELSE -amount END) <> 0",
    ).get();
    if (broken.isNotEmpty || unbalanced.isNotEmpty) {
      throw const LedgerError('Backup rusak: jurnal atau relasi tidak sah.');
    }
  }
}
