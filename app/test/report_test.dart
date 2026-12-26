import 'package:drift/native.dart';
import 'package:fintrack/search/filter.dart';
import 'package:fintrack_data/fintrack_data.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  late FinTrackDatabase db;
  late LedgerRepository repo;
  late AccountRow bank;
  late AccountRow cash;
  late String food;
  final today = DateTime(2026, 12, 26);

  Future<String> add(
    TxKind kind,
    int amount,
    String debit,
    String credit, {
    String date = '2026-12-10',
    String note = '',
  }) async {
    final id = await repo.createDraft(
      kind: kind,
      amount: amount,
      debitLedgerAccountId: debit,
      creditLedgerAccountId: credit,
      date: date,
      description: note,
    );
    await repo.post(id);
    return id;
  }

  setUpAll(() => initializeDateFormatting('en'));

  setUp(() async {
    db = FinTrackDatabase(NativeDatabase.memory());
    repo = LedgerRepository(db);
    bank = await repo.createAccount(
      name: 'Bank',
      kind: AccountKind.bank,
      date: '2026-11-01',
      openingBalance: 1000000,
    );
    cash = await repo.createAccount(
      name: 'Dompet',
      kind: AccountKind.cash,
      date: '2026-11-01',
    );
    await repo.createCategory('Makanan', LedgerType.expense);
    food = (await db.select(db.categories).get()).single.ledgerAccountId;
    await add(
      TxKind.expense,
      50000,
      food,
      bank.ledgerAccountId,
      note: 'Nasi Padang',
    );
    await add(
      TxKind.transfer,
      200000,
      cash.ledgerAccountId,
      bank.ledgerAccountId,
    );
    await add(
      TxKind.expense,
      30000,
      food,
      cash.ledgerAccountId,
      date: '2026-11-20',
    );
  });
  tearDown(() => db.close());

  Future<List<TransactionRow>> find(TxFilter filter) async {
    final data = await repo.snapshot('2026-12');
    return filterTransactions(data.transactions, data.names, filter, today);
  }

  test('rentang periode', () {
    expect(periodDates(Period.week, today), ('2026-12-21', '2026-12-27'));
    expect(periodDates(Period.lastMonth, DateTime(2027, 1, 5)), (
      '2026-12-01',
      '2026-12-31',
    ));
  });

  test('pencarian dan kombinasi filter', () async {
    expect(await find(const TxFilter(query: 'padang')), hasLength(1));
    expect(await find(const TxFilter(query: 'makanan 50.000')), hasLength(1));
    expect(await find(const TxFilter(query: 'tidak ada')), isEmpty);
    expect(
      await find(TxFilter(period: Period.lastMonth, categoryId: food)),
      hasLength(1),
    );
    expect(
      await find(
        TxFilter(accountId: cash.ledgerAccountId, kind: TxKind.transfer),
      ),
      hasLength(1),
    );
  });

  test('transfer tidak masuk pemasukan, pengeluaran, atau arus kas', () async {
    final r = await repo.report('2026-12-01', '2026-12-31');
    expect((r.income, r.expense), (0, 50000));
    expect((r.cashIn, r.cashOut), (0, 50000));
    expect(r.expenseByCategory, [('Makanan', 50000)]);
    expect(r.netWorth, 920000);
    expect(r.expenseRatio, isNull);
    final wallet = r.accounts.firstWhere((a) => a.name == 'Dompet');
    expect((wallet.moneyIn, wallet.closing), (200000, 170000));
  });

  test('filter rekening menghitung transfer sebagai arus rekening', () async {
    final r = await repo.report(
      '2026-12-01',
      '2026-12-31',
      accountId: cash.ledgerAccountId,
    );
    expect((r.cashIn, r.cashOut, r.expense), (200000, 0, 0));
  });
}
