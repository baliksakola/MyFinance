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

  /// [parentId] membuat subkategori. Hanya satu tingkat, dengan jenis yang
  /// sama dengan induknya.
  Future<void> addCategory(String name, LedgerType type, {String? parentId}) =>
      db.transaction(() async {
        final clean = await _checkName(name, type);
        if (parentId != null) {
          final parent = (await allCategories()).firstWhere(
            (c) => c.category.id == parentId,
          );
          if (parent.type != type) {
            throw const LedgerError('Jenis harus sama dengan induknya.');
          }
          if (parent.category.parentId != null || parent.category.isArchived) {
            throw const LedgerError('Kategori ini tidak bisa jadi induk.');
          }
        }
        await createCategory(clean, type);
        if (parentId != null) {
          final created = (await allCategories()).firstWhere(
            (c) => c.type == type && c.category.name == clean,
          );
          await (db.update(db.categories)
                ..where((c) => c.id.equals(created.category.id)))
              .write(CategoriesCompanion(parentId: Value(parentId)));
        }
      });

  Future<void> setCategoryStyle(String id, {String? icon, int? color}) =>
      (db.update(db.categories)..where((c) => c.id.equals(id))).write(
        CategoriesCompanion(icon: Value(icon), color: Value(color)),
      );

  /// Memunculkan lagi kategori bawaan dan mengosongkan ikon serta warnanya.
  /// Yang hilang dibuat ulang. Kategori lain, termasuk bawaan yang sudah
  /// diganti namanya, tidak disentuh.
  Future<void> restoreDefaultCategories({
    required List<String> income,
    required List<String> expense,
  }) => db.transaction(() async {
    final existing = await allCategories();
    for (final (type, names) in [
      (LedgerType.income, income),
      (LedgerType.expense, expense),
    ]) {
      for (final name in names) {
        final found = existing.where(
          (c) =>
              c.type == type &&
              c.category.name.toLowerCase() == name.toLowerCase(),
        );
        if (found.isEmpty) {
          await createCategory(name, type);
          continue;
        }
        final category = found.first.category;
        final parent = category.parentId;
        if (parent != null &&
            existing.any(
              (c) => c.category.id == parent && c.category.isArchived,
            )) {
          await setCategoryArchived(parent, false);
        }
        if (category.isArchived) {
          await setCategoryArchived(category.id, false);
        }
        await setCategoryStyle(category.id);
      }
    }
  });

  /// Akun ledger tiap kategori beserta semua subkategorinya, termasuk yang
  /// diarsipkan agar riwayatnya tetap terhitung.
  Future<Map<String, Set<String>>> categoryFamilies() async {
    final rows = await db.select(db.categories).get();
    return {
      for (final parent in rows)
        parent.ledgerAccountId: {
          parent.ledgerAccountId,
          for (final child in rows)
            if (child.parentId == parent.id) child.ledgerAccountId,
        },
    };
  }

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

  /// Mengarsipkan induk ikut mengarsipkan subkategorinya. Subkategori hanya
  /// bisa dipulihkan setelah induknya aktif.
  Future<void> setCategoryArchived(String id, bool archived) =>
      db.transaction(() async {
        if (!archived) {
          final all = await allCategories();
          final parentId = all
              .firstWhere((c) => c.category.id == id)
              .category
              .parentId;
          if (all.any(
            (c) => c.category.id == parentId && c.category.isArchived,
          )) {
            throw const LedgerError('Pulihkan kategori induknya lebih dulu.');
          }
        }
        await (db.update(db.categories)..where(
              (c) => archived
                  ? c.id.equals(id) | c.parentId.equals(id)
                  : c.id.equals(id),
            ))
            .write(CategoriesCompanion(isArchived: Value(archived)));
      });
}
