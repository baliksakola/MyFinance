import 'package:drift/drift.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';

import 'database.dart';
import 'queries.dart';
import 'repository.dart';

/// Pengelolaan kategori oleh pengguna. Kategori tidak pernah dihapus agar
/// riwayat transaksinya tetap utuh.
extension LedgerCategories on LedgerRepository {
  /// Semua kategori termasuk yang diarsipkan, urut nama.
  Future<List<CategoryInfo>> allCategories() async {
    final types = {
      for (final l in await db.select(db.ledgerAccounts).get()) l.id: l.type,
    };
    final rows = [...await db.select(db.categories).get()]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return [for (final c in rows) CategoryInfo(c, types[c.ledgerAccountId]!)];
  }

  /// Nama harus unik per jenis, termasuk terhadap kategori yang diarsipkan.
  Future<String> _checkName(String name, LedgerType type, [String? id]) async {
    final clean = name.trim();
    if (clean.isEmpty) throw const LedgerError('Nama wajib diisi.');
    for (final c in await allCategories()) {
      if (c.category.id != id &&
          c.type == type &&
          c.category.name.toLowerCase() == clean.toLowerCase()) {
        throw LedgerError(
          c.category.isArchived
              ? 'Nama ini ada di arsip. Pulihkan kategori tersebut.'
              : 'Nama kategori sudah dipakai.',
        );
      }
    }
    return clean;
  }

  Future<void> addCategory(String name, LedgerType type) => db.transaction(
    () async => createCategory(await _checkName(name, type), type),
  );

  /// Nama baru juga tampil pada riwayat.
  Future<void> renameCategory(String id, String name) =>
      db.transaction(() async {
        final current = (await allCategories()).firstWhere(
          (c) => c.category.id == id,
        );
        final clean = await _checkName(name, current.type, id);
        await (db.update(db.categories)..where((c) => c.id.equals(id))).write(
          CategoriesCompanion(name: Value(clean)),
        );
        await (db.update(db.ledgerAccounts)
              ..where((l) => l.id.equals(current.category.ledgerAccountId)))
            .write(LedgerAccountsCompanion(name: Value(clean)));
      });

  Future<void> setCategoryArchived(String id, bool archived) =>
      (db.update(db.categories)..where((c) => c.id.equals(id))).write(
        CategoriesCompanion(isArchived: Value(archived)),
      );
}
