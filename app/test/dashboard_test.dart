import 'package:drift/native.dart';
import 'package:fintrack/dashboard/config.dart';
import 'package:fintrack_data/fintrack_data.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('susunan beranda tersimpan dan widget baru ikut muncul', () {
    final items = decodeDashboard('recent,-balance,tidak_ada,recent');
    expect(items.first.widget, DashboardWidget.recent);
    expect(items[1], (widget: DashboardWidget.balance, visible: false));
    expect(items.length, DashboardWidget.values.length);
    expect(
      decodeDashboard(encodeDashboard(items)),
      items,
    );
  });

  test('arus kas tidak menghitung saldo awal dan transfer', () async {
    final db = FinTrackDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = LedgerRepository(db);
    Future<AccountRow> account(String name, int opening) => repo.createAccount(
      name: name,
      kind: AccountKind.bank,
      date: '2026-11-01',
      openingBalance: opening,
    );
    final bank = await account('Bank', 1000000);
    final other = await account('Lain', 0);
    await repo.createCategory('Makanan', LedgerType.expense);
    final food = (await db.select(db.categories).get()).single.ledgerAccountId;
    for (final (kind, debit, date) in [
      (TxKind.expense, food, '2026-12-10'),
      (TxKind.transfer, other.ledgerAccountId, '2026-12-11'),
    ]) {
      await repo.post(
        await repo.createDraft(
          kind: kind,
          amount: 40000,
          debitLedgerAccountId: debit,
          creditLedgerAccountId: bank.ledgerAccountId,
          date: date,
        ),
      );
    }

    final data = await repo.snapshot('2026-12');
    expect(data.cashFlow.map((f) => f.month), [
      '2026-07',
      '2026-08',
      '2026-09',
      '2026-10',
      '2026-11',
      '2026-12',
    ]);
    expect(data.cashFlow[4].moneyIn, 0);
    expect(
      (data.cashFlow.last.moneyIn, data.cashFlow.last.moneyOut),
      (0, 40000),
    );
    expect(data.netWorth, 960000);
    expect((await repo.report('2026-11-01', '2026-11-30')).cashIn, 0);
  });
}
