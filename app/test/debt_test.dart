import 'package:drift/native.dart';
import 'package:fintrack_data/fintrack_data.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FinTrackDatabase db;
  late LedgerRepository repo;
  late AccountRow bank;
  const today = '2026-12-26';

  setUp(() async {
    db = FinTrackDatabase(NativeDatabase.memory());
    repo = LedgerRepository(db);
    bank = await repo.createAccount(
      name: 'Bank',
      kind: AccountKind.bank,
      date: today,
      openingBalance: 1000000,
    );
  });
  tearDown(() => db.close());

  Future<int> money() => repo.balance(bank.ledgerAccountId);
  Future<DebtStatus> only() async => (await repo.debtStatuses()).single;

  test('jadwal cicilan: sisa di akhir dan tanggal dipindah', () {
    final plan = installmentPlan(1000, 3, '2027-01-31');
    expect(plan.map((i) => i.date), ['2027-01-31', '2027-02-28', '2027-03-31']);
    expect(plan.map((i) => i.amount), [333, 333, 334]);
  });

  test('utang berjalan: uang tidak berubah sampai dibayar', () async {
    final id = await repo.createDebt(
      type: DebtType.debt,
      party: 'PayLater',
      principal: 600000,
      startDate: today,
      dueDate: '2027-01-10',
      installments: 3,
    );
    expect(await money(), 1000000);
    expect(await repo.netWorth(), 400000);
    expect((await only()).state(today), DebtState.active);
    expect((await only()).state('2027-01-11'), DebtState.overdue);

    await repo.payDebt(
      id,
      accountId: bank.ledgerAccountId,
      date: today,
      principal: 200000,
      interest: 15000,
    );
    var status = await only();
    expect(await money(), 785000);
    expect(status.remaining, 400000);
    expect(status.next!.date, '2027-02-10');
    expect(status.state('2027-01-11'), DebtState.partiallyPaid);

    // Bayar berlebih ditolak seluruhnya, termasuk bunganya.
    await expectLater(
      repo.payDebt(
        id,
        accountId: bank.ledgerAccountId,
        date: today,
        principal: 500000,
        interest: 1000,
      ),
      throwsA(isA<LedgerError>()),
    );
    expect(await money(), 785000);

    // Pencatatan awal tidak bisa dibalik sendirian setelah ada pembayaran.
    final opening = status.history.firstWhere(
      (t) => t.kind == TxKind.openingDebt,
    );
    await expectLater(repo.reverse(opening.id), throwsA(isA<LedgerError>()));

    await repo.removeDebt(id);
    expect(await money(), 1000000);
    expect(await repo.netWorth(), 1000000);
    expect(await repo.debtStatuses(), isEmpty);
  });

  test('piutang: uang keluar lalu kembali sampai lunas', () async {
    final id = await repo.createDebt(
      type: DebtType.receivable,
      party: 'Budi',
      principal: 100000,
      startDate: today,
      accountId: bank.ledgerAccountId,
    );
    expect(await money(), 900000);
    expect(await repo.netWorth(), 1000000);
    await repo.payDebt(
      id,
      accountId: bank.ledgerAccountId,
      date: today,
      principal: 100000,
    );
    expect(await money(), 1000000);
    expect((await only()).state(today), DebtState.paid);
  });
}
