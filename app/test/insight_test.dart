import 'package:drift/native.dart';
import 'package:fintrack_data/fintrack_data.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FinTrackDatabase db;
  late LedgerRepository repo;
  late String bank;
  late String food;
  late String fuel;

  setUp(() async {
    db = FinTrackDatabase(NativeDatabase.memory());
    repo = LedgerRepository(db);
    bank = (await repo.createAccount(
      name: 'Bank',
      kind: AccountKind.bank,
      date: '2026-01-01',
      openingBalance: 1000000,
    )).ledgerAccountId;
    food = await repo.createLedgerAccount('Makanan', LedgerType.expense);
    fuel = await repo.createLedgerAccount('Bensin', LedgerType.expense);
  });
  tearDown(() => db.close());

  Future<void> spend(String category, int amount, String date) async {
    final id = await repo.createDraft(
      kind: TxKind.expense,
      amount: amount,
      debitLedgerAccountId: category,
      creditLedgerAccountId: bank,
      date: date,
    );
    await repo.post(id);
  }

  test('menandai kenaikan minimal 20% pada rentang yang sama', () async {
    await spend(food, 100000, '2026-11-05');
    await spend(fuel, 100000, '2026-11-05');
    // Di luar rentang pembanding (setelah tanggal 10).
    await spend(food, 900000, '2026-11-20');
    await spend(food, 120000, '2026-12-03');
    await spend(fuel, 119999, '2026-12-03');

    final result = await repo.spendingInsight('2026-12-10');
    expect(result.previousEnd, '2026-11-10');
    expect(result.previous, 200000);
    expect(result.current, 239999);
    final only = result.increases.single;
    expect((only.name, only.percent), ('Makanan', 20));
  });

  test('tanpa data pembanding tidak menyimpulkan apa pun', () async {
    await spend(food, 50000, '2026-12-03');
    final result = await repo.spendingInsight('2026-12-10');
    expect(result.hasEnoughData, isFalse);
    expect(result.increases, isEmpty);
  });

  test('akhir bulan membandingkan bulan lalu secara penuh', () async {
    expect(
      (await repo.spendingInsight('2026-02-28')).previousEnd,
      '2026-01-31',
    );
    expect(
      (await repo.spendingInsight('2026-03-30')).previousEnd,
      '2026-02-28',
    );
  });
}
