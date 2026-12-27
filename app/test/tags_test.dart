import 'package:drift/native.dart';
import 'package:fintrack/search/filter.dart';
import 'package:fintrack_data/fintrack_data.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(initializeDateFormatting);

  test('tag: dirapikan, dicari, ikut koreksi, duplikat, dan backup', () async {
    final db = FinTrackDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = LedgerRepository(db);
    final bank = await repo.createAccount(
      name: 'Bank',
      kind: AccountKind.bank,
      date: '2026-12-01',
      openingBalance: 100000,
    );
    await repo.createCategory('Makanan', LedgerType.expense);
    final food = (await db.select(db.categories).get()).single.ledgerAccountId;
    Future<String> expense() => repo.createDraft(
      kind: TxKind.expense,
      amount: 10000,
      debitLedgerAccountId: food,
      creditLedgerAccountId: bank.ledgerAccountId,
      date: '2026-12-10',
    );

    expect(parseTags(' #Liburan, liburan ,, kantor  pusat'), [
      'Liburan',
      'kantor pusat',
    ]);
    final first = await expense();
    await repo.setTags(first, ['Liburan']);
    await repo.post(first);
    final second = await expense();
    await repo.setTags(second, ['#liburan', 'kantor']);
    expect(await db.select(db.tags).get(), hasLength(2));

    var data = await repo.snapshot('2026-12');
    List<String> find(String query) => [
      for (final t in filterTransactions(
        data.transactions,
        data.names,
        TxFilter(query: query),
        DateTime(2026, 12, 26),
        tags: data.tags,
      ))
        t.id,
    ];
    expect(find('#liburan'), unorderedEquals([first, second]));
    expect(find('kantor'), [second]);

    final fixed = await repo.replace(
      first,
      amount: 12000,
      debitLedgerAccountId: food,
      creditLedgerAccountId: bank.ledgerAccountId,
      date: '2026-12-10',
    );
    final copy = await repo.duplicateAsDraft(fixed, date: '2026-12-11');
    final backup = await db.exportData();
    await repo.setTags(fixed, []);
    await db.importData(backup);
    data = await repo.snapshot('2026-12');
    expect(data.tags[fixed], ['Liburan']);
    expect(data.tags[copy], ['Liburan']);
    await expectLater(
      repo.setTags(copy, ['x' * 31]),
      throwsA(isA<LedgerError>()),
    );
  });
}
