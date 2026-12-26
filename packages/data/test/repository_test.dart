import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:fintrack_data/fintrack_data.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';
import 'package:test/test.dart';

void main() {
  late FinTrackDatabase db;
  late LedgerRepository repo;
  late AccountRow bank;
  late String food;
  const date = '2026-12-26';
  final throwsLedgerError = throwsA(isA<LedgerError>());

  setUp(() async {
    db = FinTrackDatabase(NativeDatabase.memory());
    repo = LedgerRepository(db);
    bank = await repo.createAccount(
      name: 'Bank',
      kind: AccountKind.bank,
      date: date,
      openingBalance: 1000000,
    );
    food = await repo.createLedgerAccount('Makanan', LedgerType.expense);
  });

  tearDown(() => db.close());

  Future<String> draft(int amount) => repo.createDraft(
    kind: TxKind.expense,
    amount: amount,
    debitLedgerAccountId: food,
    creditLedgerAccountId: bank.ledgerAccountId,
    date: date,
  );

  Future<int> bankBalance() => repo.balance(bank.ledgerAccountId);

  test('saldo awal masuk ke ekuitas', () async {
    expect(await bankBalance(), 1000000);
    expect(await repo.balance(openingEquityId), 1000000);
  });

  test('draft tidak mengubah saldo, posting mengubah', () async {
    final id = await draft(50000);
    expect(await bankBalance(), 1000000);
    await repo.post(id);
    expect(await bankBalance(), 950000);
    expect(await repo.netWorth(), 950000);
  });

  test('tidak bisa diposting atau direversal dua kali', () async {
    final id = await draft(50000);
    await repo.post(id);
    await expectLater(repo.post(id), throwsLedgerError);
    await repo.reverse(id);
    await expectLater(repo.reverse(id), throwsLedgerError);
    expect(await bankBalance(), 1000000);
  });

  test('draft dibatalkan tidak bisa diposting', () async {
    final id = await draft(50000);
    await repo.cancelDraft(id);
    await expectLater(repo.post(id), throwsLedgerError);
  });

  test('replace mengganti dampak transaksi lama', () async {
    final id = await draft(50000);
    await repo.post(id);
    final newId = await repo.replace(
      id,
      amount: 70000,
      debitLedgerAccountId: food,
      creditLedgerAccountId: bank.ledgerAccountId,
      date: date,
    );
    expect(await bankBalance(), 930000);
    expect((await repo.transaction(id)).status, TxStatus.replaced);
    expect((await repo.transaction(newId)).replacesId, id);
  });

  test('replace yang gagal tidak meninggalkan perubahan sebagian', () async {
    final id = await draft(50000);
    await repo.post(id);
    await expectLater(
      repo.replace(
        id,
        amount: -1,
        debitLedgerAccountId: food,
        creditLedgerAccountId: bank.ledgerAccountId,
        date: date,
      ),
      throwsLedgerError,
    );
    expect(await bankBalance(), 950000);
    expect((await repo.transaction(id)).status, TxStatus.posted);
  });

  test('pokok utang tidak bisa dibayar berlebih', () async {
    final loan = await repo.createLedgerAccount('Utang', LedgerType.liability);
    final id = await repo.createDraft(
      kind: TxKind.debtPrincipalPayment,
      amount: 1000,
      debitLedgerAccountId: loan,
      creditLedgerAccountId: bank.ledgerAccountId,
      date: date,
    );
    await expectLater(repo.post(id), throwsLedgerError);
    expect(await bankBalance(), 1000000);
    expect((await repo.transaction(id)).status, TxStatus.draft);
  });

  test('menolak tanggal yang tidak ada', () async {
    await expectLater(
      repo.createDraft(
        kind: TxKind.expense,
        amount: 1,
        debitLedgerAccountId: food,
        creditLedgerAccountId: bank.ledgerAccountId,
        date: '2026-02-31',
      ),
      throwsLedgerError,
    );
  });

  test('database menolak jurnal diubah atau dihapus', () async {
    await expectLater(db.delete(db.journalLines).go(), throwsA(anything));
    await expectLater(
      db
          .update(db.journalLines)
          .write(const JournalLinesCompanion(amount: Value(1))),
      throwsA(anything),
    );
  });
}
