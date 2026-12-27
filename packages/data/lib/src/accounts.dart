import 'package:drift/drift.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';

import 'database.dart';
import 'repository.dart';

/// Pengelolaan rekening. Rekening tidak pernah dihapus agar riwayatnya utuh.
extension LedgerAccountManagement on LedgerRepository {
  /// Rekening arsip yang benar-benar tersembunyi, yaitu bersaldo nol.
  Future<List<AccountRow>> archivedAccounts() => db.transaction(() async {
    final rows = await (db.select(
      db.accounts,
    )..where((a) => a.isArchived)).get();
    return [
      for (final a in rows)
        if (await balance(a.ledgerAccountId) == 0) a,
    ];
  });

  /// Nama harus unik karena import mencocokkan rekening lewat namanya.
  Future<void> editAccount(
    String id, {
    required String name,
    required AccountKind kind,
  }) => db.transaction(() async {
    final clean = name.trim();
    if (clean.isEmpty) throw const LedgerError('Nama wajib diisi.');
    final all = await db.select(db.accounts).get();
    if (all.any(
      (a) => a.id != id && a.name.trim().toLowerCase() == clean.toLowerCase(),
    )) {
      throw const LedgerError('Nama rekening sudah dipakai.');
    }
    final account = all.firstWhere((a) => a.id == id);
    await (db.update(db.accounts)..where((a) => a.id.equals(id))).write(
      AccountsCompanion(name: Value(clean), kind: Value(kind)),
    );
    await (db.update(db.ledgerAccounts)
          ..where((l) => l.id.equals(account.ledgerAccountId)))
        .write(LedgerAccountsCompanion(name: Value(clean)));
  });

  /// Hanya boleh jika tidak ada uang, draft, atau jadwal aktif yang
  /// bergantung pada rekening ini.
  Future<void> setAccountArchived(String id, bool archived) =>
      db.transaction(() async {
        final account = await (db.select(
          db.accounts,
        )..where((a) => a.id.equals(id))).getSingle();
        if (archived) {
          final ledger = account.ledgerAccountId;
          if (await balance(ledger) != 0) {
            throw const LedgerError(
              'Saldo belum nol. Pindahkan dananya lebih dulu.',
            );
          }
          final drafts =
              await (db.select(db.transactions)..where(
                    (t) =>
                        t.status.equalsValue(TxStatus.draft) &
                        (t.debitLedgerAccountId.equals(ledger) |
                            t.creditLedgerAccountId.equals(ledger)),
                  ))
                  .get();
          if (drafts.isNotEmpty) {
            throw const LedgerError('Masih ada draft pada rekening ini.');
          }
          final rules =
              await (db.select(db.recurringRules)..where(
                    (r) =>
                        r.isActive &
                        (r.accountId.equals(ledger) | r.otherId.equals(ledger)),
                  ))
                  .get();
          if (rules.isNotEmpty) {
            throw const LedgerError(
              'Masih dipakai tagihan atau transaksi rutin yang aktif.',
            );
          }
        }
        await (db.update(db.accounts)..where((a) => a.id.equals(id))).write(
          AccountsCompanion(isArchived: Value(archived)),
        );
      });
}
