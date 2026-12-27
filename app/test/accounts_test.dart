import 'package:drift/native.dart';
import 'package:fintrack_data/fintrack_data.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FinTrackDatabase db;
  late LedgerRepository repo;
  late AccountRow bank;
  late String food;

  setUp(() async {
    db = FinTrackDatabase(NativeDatabase.memory());
    repo = LedgerRepository(db);
    bank = await repo.createAccount(
      name: 'Bank',
      kind: AccountKind.bank,
      date: '2026-12-01',
    );
    food = await repo.createLedgerAccount('Makanan', LedgerType.expense);
  });
  tearDown(() => db.close());

  Matcher fails() => throwsA(isA<LedgerError>());

  test('ubah nama ikut ke ledger dan harus unik', () async {
    await repo.createAccount(
      name: 'Tunai',
      kind: AccountKind.cash,
      date: '2026-12-01',
    );
    await expectLater(
      repo.editAccount(bank.id, name: ' tunai ', kind: AccountKind.bank),
      fails(),
    );
    await repo.editAccount(bank.id, name: 'BCA', kind: AccountKind.savings);
    final data = await repo.snapshot('2026-12');
    expect(data.names[bank.ledgerAccountId], 'BCA');
    expect(
      data.accounts.map((a) => a.account.kind),
      contains(AccountKind.savings),
    );
  });

  test('arsip ditolak selama ada saldo atau draft', () async {
    final draft = await repo.createDraft(
      kind: TxKind.expense,
      amount: 5000,
      debitLedgerAccountId: food,
      creditLedgerAccountId: bank.ledgerAccountId,
      date: '2026-12-02',
    );
    await expectLater(repo.setAccountArchived(bank.id, true), fails());
    await repo.post(draft);
    await expectLater(repo.setAccountArchived(bank.id, true), fails());

    await repo.reverse(draft);
    await repo.setAccountArchived(bank.id, true);
    expect((await repo.snapshot('2026-12')).accounts, isEmpty);
    expect((await repo.archivedAccounts()).single.id, bank.id);
    await repo.setAccountArchived(bank.id, false);
    expect((await repo.snapshot('2026-12')).accounts, hasLength(1));
  });

  test('rekening arsip yang bersaldo lagi tetap terlihat', () async {
    final id = await repo.createDraft(
      kind: TxKind.expense,
      amount: 5000,
      debitLedgerAccountId: food,
      creditLedgerAccountId: bank.ledgerAccountId,
      date: '2026-12-02',
    );
    await repo.post(id);
    // Saldo -5000 dinolkan, diarsipkan, lalu pemasukannya dibalik.
    final topUp = await repo.createDraft(
      kind: TxKind.income,
      amount: 5000,
      debitLedgerAccountId: bank.ledgerAccountId,
      creditLedgerAccountId: await repo.createLedgerAccount(
        'Gaji',
        LedgerType.income,
      ),
      date: '2026-12-03',
    );
    await repo.post(topUp);
    await repo.setAccountArchived(bank.id, true);
    await repo.reverse(topUp);
    expect((await repo.snapshot('2026-12')).accounts.single.balance, -5000);
    expect(await repo.archivedAccounts(), isEmpty);
  });
}
