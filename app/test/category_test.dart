import 'package:drift/native.dart';
import 'package:fintrack_data/fintrack_data.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FinTrackDatabase db;
  late LedgerRepository repo;

  setUp(() async {
    db = FinTrackDatabase(NativeDatabase.memory());
    repo = LedgerRepository(db);
    await repo.addCategory('Makanan', LedgerType.expense);
  });
  tearDown(() => db.close());

  Matcher fails() => throwsA(isA<LedgerError>());

  test('nama unik per jenis', () async {
    await expectLater(
      repo.addCategory(' makanan ', LedgerType.expense),
      fails(),
    );
    await expectLater(repo.addCategory('  ', LedgerType.expense), fails());
    await repo.addCategory('Makanan', LedgerType.income);
    expect(await repo.allCategories(), hasLength(2));
  });

  test('subkategori ikut anggaran, filter, dan arsip induknya', () async {
    final parent = (await repo.allCategories()).single.category.id;
    await repo.addCategory('Jajan', LedgerType.expense, parentId: parent);
    final child = (await repo.allCategories())
        .firstWhere((c) => c.category.name == 'Jajan')
        .category
        .id;
    await expectLater(
      repo.addCategory('Gaji', LedgerType.income, parentId: parent),
      fails(),
    );
    await expectLater(
      repo.addCategory('Cucu', LedgerType.expense, parentId: child),
      fails(),
    );

    final bank = await repo.createAccount(
      name: 'Bank',
      kind: AccountKind.bank,
      date: '2026-12-01',
      openingBalance: 100000,
    );
    final tx = await repo.createDraft(
      kind: TxKind.expense,
      amount: 25000,
      debitLedgerAccountId: child,
      creditLedgerAccountId: bank.ledgerAccountId,
      date: '2026-12-10',
    );
    await repo.post(tx);
    for (final category in [parent, child]) {
      await repo.createBudget(
        categoryId: category,
        amount: 100000,
        period: BudgetPeriod.monthly,
        start: '2026-12-01',
        end: '2026-12-31',
      );
    }
    final data = await repo.snapshot('2026-12');
    expect(data.budgets.map((b) => b.spent), [25000, 25000]);
    expect(data.families[parent], {parent, child});
    final report = await repo.report(
      '2026-12-01',
      '2026-12-31',
      categoryId: parent,
    );
    expect(report.expense, 25000);

    await repo.setCategoryArchived(parent, true);
    expect((await repo.snapshot('2026-12')).categories, isEmpty);
    await expectLater(repo.setCategoryArchived(child, false), fails());
    await repo.setCategoryArchived(parent, false);
    await repo.setCategoryArchived(child, false);
    expect((await repo.snapshot('2026-12')).categories, hasLength(2));
  });

  test('ganti nama ikut tampil di riwayat; arsip tidak menghapus', () async {
    final id = (await repo.allCategories()).single.category.id;
    await repo.renameCategory(id, 'Makan & Minum');
    var data = await repo.snapshot('2026-12');
    expect(data.names[id], 'Makan & Minum');
    await repo.renameCategory(id, 'makan & minum');

    await repo.setCategoryArchived(id, true);
    data = await repo.snapshot('2026-12');
    expect(data.categories, isEmpty);
    expect(data.names[id], 'makan & minum');
    await expectLater(
      repo.addCategory('Makan & Minum', LedgerType.expense),
      fails(),
    );
    await repo.setCategoryArchived(id, false);
    expect((await repo.snapshot('2026-12')).categories, hasLength(1));
  });

  test('kembalikan bawaan tanpa mengubah kategori buatan sendiri', () async {
    await repo.addCategory('Makanan', LedgerType.expense);
    await repo.addCategory('Hobi', LedgerType.expense);
    final list = await repo.allCategories();
    final food = list.firstWhere((c) => c.category.name == 'Makanan');
    final hobby = list.firstWhere((c) => c.category.name == 'Hobi');
    await repo.setCategoryStyle(food.category.id, icon: 'food', color: 2);
    await repo.setCategoryStyle(hobby.category.id, icon: 'bike', color: 1);
    await repo.setCategoryArchived(food.category.id, true);

    await repo.restoreDefaultCategories(
      income: ['Gaji'],
      expense: ['Makanan', 'Transportasi'],
    );

    final after = {
      for (final c in await repo.allCategories()) c.category.name: c.category,
    };
    expect(after.keys, hasLength(4));
    expect(after['Makanan']!.isArchived, isFalse);
    expect(after['Makanan']!.icon, isNull);
    expect((after['Hobi']!.icon, after['Hobi']!.color), ('bike', 1));
  });
}
