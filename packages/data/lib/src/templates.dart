import 'package:drift/drift.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';
import 'package:uuid/uuid.dart';

import 'database.dart';
import 'repository.dart';
import 'tags.dart';

const _simple = {TxKind.income, TxKind.expense, TxKind.transfer};

/// Template favorit dan duplikasi. Keduanya tidak pernah memposting sendiri.
extension LedgerTemplates on LedgerRepository {
  Stream<List<TemplateRow>> watchTemplates() => (db.select(
    db.transactionTemplates,
  )..orderBy([(t) => OrderingTerm.asc(t.name)])).watch();

  /// Nama yang sama (tanpa membedakan huruf besar) menimpa template lama.
  Future<void> saveTemplate({
    required String name,
    required TxKind kind,
    int? amount,
    String? accountId,
    String? otherId,
    String description = '',
  }) => db.transaction(() async {
    final clean = name.trim();
    if (clean.isEmpty) throw const LedgerError('Nama wajib diisi.');
    if (!_simple.contains(kind)) {
      throw const LedgerError('Jenis ini tidak bisa jadi template.');
    }
    for (final old in await db.select(db.transactionTemplates).get()) {
      if (old.name.toLowerCase() == clean.toLowerCase()) {
        await deleteTemplate(old.id);
      }
    }
    await db
        .into(db.transactionTemplates)
        .insert(
          TransactionTemplatesCompanion.insert(
            id: const Uuid().v4(),
            name: clean,
            kind: kind,
            amount: Value(amount),
            accountId: Value(accountId),
            otherId: Value(otherId),
            description: Value(description.trim()),
          ),
        );
  });

  Future<void> deleteTemplate(String id) =>
      (db.delete(db.transactionTemplates)..where((t) => t.id.equals(id))).go();

  /// Draft baru dengan isi yang sama, bertanggal [date].
  Future<String> duplicateAsDraft(String id, {required String date}) =>
      db.transaction(() async {
        final old = await transaction(id);
        if (!_simple.contains(old.kind)) {
          throw const LedgerError('Transaksi ini tidak bisa diduplikasi.');
        }
        final copy = await createDraft(
          kind: old.kind,
          amount: old.amount,
          debitLedgerAccountId: old.debitLedgerAccountId,
          creditLedgerAccountId: old.creditLedgerAccountId,
          date: date,
          description: old.description,
        );
        await copyTags(id, copy);
        return copy;
      });
}
