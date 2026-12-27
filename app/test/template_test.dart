import 'package:drift/native.dart';
import 'package:fintrack_data/fintrack_data.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FinTrackDatabase db;
  late LedgerRepository repo;
  late String bank;
  late String food;

  setUp(() async {
    db = FinTrackDatabase(NativeDatabase.memory());
    repo = LedgerRepository(db);
    bank = (await repo.createAccount(
      name: 'Bank',
      kind: AccountKind.bank,
      date: '2026-12-01',
      openingBalance: 100000,
    )).ledgerAccountId;
    food = await repo.createLedgerAccount('Makanan', LedgerType.expense);
  });
  tearDown(() => db.close());

  test('duplikat menjadi draft tanpa mengubah saldo', () async {
    final id = await repo.createDraft(
      kind: TxKind.expense,
      amount: 25000,
      debitLedgerAccountId: food,
      creditLedgerAccountId: bank,
      date: '2026-12-02',
      description: 'Kopi',
    );
    await repo.post(id);

    final copy = await repo.transaction(
      await repo.duplicateAsDraft(id, date: '2026-12-27'),
    );
    expect(
      (copy.status, copy.amount, copy.date, copy.description),
      (TxStatus.draft, 25000, '2026-12-27', 'Kopi'),
    );
    expect(await repo.balance(bank), 75000);

    final opening = (await db.select(db.transactions).get()).firstWhere(
      (t) => t.kind == TxKind.openingBalance,
    );
    await expectLater(
      repo.duplicateAsDraft(opening.id, date: '2026-12-27'),
      throwsA(isA<LedgerError>()),
    );
  });

  test('template bernama sama ditimpa dan ikut backup', () async {
    await repo.saveTemplate(name: 'Kopi', kind: TxKind.expense, amount: 5000);
    await repo.saveTemplate(
      name: ' kopi ',
      kind: TxKind.expense,
      amount: 6000,
      accountId: bank,
      otherId: food,
    );
    final saved = (await repo.watchTemplates().first).single;
    expect((saved.name, saved.amount, saved.accountId), ('kopi', 6000, bank));

    final backup = await db.exportData();
    await repo.deleteTemplate(saved.id);
    await db.importData(backup);
    expect(await repo.watchTemplates().first, hasLength(1));

    // Backup lama tanpa tabel template tetap bisa dipulihkan.
    (backup['tables'] as Map).remove('transaction_templates');
    await db.importData({...backup, 'schema': 6});
    expect(await repo.watchTemplates().first, isEmpty);
  });
}
