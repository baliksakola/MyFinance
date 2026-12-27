import 'package:fintrack/search/filter.dart';
import 'package:fintrack/search/saved.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';
import 'package:flutter_test/flutter_test.dart';

import 'security_test.dart' show MemoryStore;

void main() {
  test('filter tersimpan dan riwayat bertahan setelah dibuka lagi', () async {
    final store = MemoryStore();
    final first = SearchMemoryNotifier(store);
    await first.save(
      'Jajan',
      const TxFilter(
        query: 'kopi',
        period: Period.custom,
        custom: ('2026-12-01', '2026-12-10'),
        categoryId: 'c1',
        kind: TxKind.expense,
      ),
    );
    for (final q in ['a', 'b', 'c', 'd', 'e', 'f', ' B ', '  ']) {
      await first.remember(q);
    }

    final second = SearchMemoryNotifier(store);
    await second.remember('g');
    final memory = decodeSearch(store.values['search']);
    expect(memory.history, ['g', 'B', 'f', 'e', 'd']);
    final (:name, :filter) = memory.filters.single;
    expect(
      (name, filter.query, filter.kind),
      ('Jajan', 'kopi', TxKind.expense),
    );
    expect(filter.custom, ('2026-12-01', '2026-12-10'));

    await second.remove('Jajan');
    expect(decodeSearch(store.values['search']).filters, isEmpty);
  });

  test('simpanan rusak dianggap kosong', () {
    expect(decodeSearch('{"filters":1}').filters, isEmpty);
    expect(decodeSearch('bukan json').history, isEmpty);
  });
}
