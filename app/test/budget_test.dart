import 'package:drift/native.dart';
import 'package:fintrack_data/fintrack_data.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('rentang periode', () {
    expect(periodRange(BudgetPeriod.weekly, '2026-12-26'), (
      '2026-12-21',
      '2026-12-27',
    ));
    expect(periodRange(BudgetPeriod.monthly, '2027-02-10'), (
      '2027-02-01',
      '2027-02-28',
    ));
    expect(nextRange(BudgetPeriod.monthly, '2026-12-01', '2026-12-31'), (
      '2027-01-01',
      '2027-01-31',
    ));
    expect(nextRange(BudgetPeriod.custom, '2026-12-25', '2027-01-03'), (
      '2027-01-04',
      '2027-01-13',
    ));
  });

  test('realisasi, reversal, transfer, dan tumpang tindih', () async {
    final db = FinTrackDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = LedgerRepository(db);
    final bank = await repo.createAccount(
      name: 'Bank',
      kind: AccountKind.bank,
      date: '2026-12-01',
      openingBalance: 1000000,
    );
    final wallet = await repo.createAccount(
      name: 'Dompet',
      kind: AccountKind.cash,
      date: '2026-12-01',
    );
    final food = await repo.createLedgerAccount('Makanan', LedgerType.expense);

    Future<String> post(
      TxKind kind,
      int amount,
      String debit,
      String date,
    ) async {
      final id = await repo.createDraft(
        kind: kind,
        amount: amount,
        debitLedgerAccountId: debit,
        creditLedgerAccountId: bank.ledgerAccountId,
        date: date,
      );
      await repo.post(id);
      return id;
    }

    Future<void> budget(String? category) => repo.createBudget(
      categoryId: category,
      amount: 100000,
      period: BudgetPeriod.monthly,
      start: '2026-12-01',
      end: '2026-12-31',
    );
    await budget(food);
    await budget(null);
    await expectLater(budget(food), throwsA(isA<LedgerError>()));

    final first = await post(TxKind.expense, 50000, food, '2026-12-05');
    await post(TxKind.expense, 35000, food, '2026-12-31');
    await post(TxKind.expense, 90000, food, '2027-01-01'); // Di luar periode.
    await post(TxKind.transfer, 200000, wallet.ledgerAccountId, '2026-12-06');

    var status = await repo.budgetStatuses();
    expect(status.map((s) => s.spent), [85000, 85000]);
    expect(status.every((s) => s.near), isTrue);
    await repo.reverse(first);
    status = await repo.budgetStatuses();
    expect(status.map((s) => s.spent), [35000, 35000]);

    await repo.copyBudget(
      status.firstWhere((s) => s.budget.categoryId == food).budget,
    );
    status = await repo.budgetStatuses();
    expect(status.first.budget.startDate, '2027-01-01');
    expect(status.first.spent, 90000);
  });
}
