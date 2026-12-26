import 'package:drift_flutter/drift_flutter.dart';
import 'package:fintrack_data/fintrack_data.dart';
import 'package:sqlite3/sqlite3.dart';

const databaseName = 'fintrack_secure';

/// Gagal tertutup: tanpa dukungan cipher, database tidak dibuka.
void applyKey(Database db, String key) {
  if (db.select('PRAGMA cipher;').isEmpty) {
    throw StateError('Enkripsi database tidak tersedia.');
  }
  db.execute("PRAGMA key = '$key';");
  db.execute('PRAGMA temp_store = MEMORY;');
}

void Function(Database) _setup(String key) =>
    (db) => applyKey(db, key);

FinTrackDatabase openEncryptedDatabase(String key) => FinTrackDatabase(
  driftDatabase(
    name: databaseName,
    native: DriftNativeOptions(setup: _setup(key)),
  ),
);
