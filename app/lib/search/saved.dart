import 'dart:convert';

import 'package:fintrack_ledger/fintrack_ledger.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import '../security/vault.dart';
import 'filter.dart';

typedef SavedFilter = ({String name, TxFilter filter});
typedef SearchMemory = ({List<SavedFilter> filters, List<String> history});

const historyLimit = 5;

String encodeSearch(SearchMemory memory) => jsonEncode({
  'filters': [
    for (final (:name, :filter) in memory.filters)
      {
        'name': name,
        'query': filter.query,
        'period': filter.period.name,
        if (filter.custom != null)
          'custom': [filter.custom!.$1, filter.custom!.$2],
        'account': filter.accountId,
        'category': filter.categoryId,
        'kind': filter.kind?.name,
      },
  ],
  'history': memory.history,
});

/// Isi yang rusak atau tidak dikenal dianggap kosong.
SearchMemory decodeSearch(String? text) {
  try {
    final data = jsonDecode(text!) as Map<String, dynamic>;
    return (
      filters: [
        for (final f in data['filters'] as List)
          (
            name: f['name'] as String,
            filter: TxFilter(
              query: f['query'] as String,
              period: Period.values.byName(f['period'] as String),
              custom: f['custom'] == null
                  ? null
                  : (f['custom'][0] as String, f['custom'][1] as String),
              accountId: f['account'] as String?,
              categoryId: f['category'] as String?,
              kind: f['kind'] == null
                  ? null
                  : TxKind.values.byName(f['kind'] as String),
            ),
          ),
      ],
      history: (data['history'] as List).cast<String>(),
    );
  } catch (_) {
    return (filters: const [], history: const []);
  }
}

/// Disimpan di penyimpanan aman perangkat karena kata kunci bisa pribadi.
class SearchMemoryNotifier extends StateNotifier<SearchMemory> {
  SearchMemoryNotifier(this._store) : super(decodeSearch(null)) {
    _loaded = _load();
  }

  final SecretStore _store;
  late final Future<void> _loaded;

  Future<void> _load() async {
    try {
      final saved = await _store.read('search');
      if (mounted) state = decodeSearch(saved);
    } catch (_) {
      // Penyimpanan tidak tersedia: mulai kosong.
    }
  }

  Future<void> _change(SearchMemory Function(SearchMemory) change) async {
    // Tunggu muatan awal agar simpanan lama tidak tertimpa.
    await _loaded;
    if (!mounted) return;
    state = change(state);
    try {
      await _store.write('search', encodeSearch(state));
    } catch (_) {
      // Tetap berlaku selama aplikasi terbuka.
    }
  }

  Future<void> remember(String query) {
    final clean = query.trim();
    if (clean.isEmpty) return Future.value();
    return _change(
      (m) => (
        filters: m.filters,
        history: [
          clean,
          ...m.history.where((q) => q.toLowerCase() != clean.toLowerCase()),
        ].take(historyLimit).toList(),
      ),
    );
  }

  Future<void> clearHistory() =>
      _change((m) => (filters: m.filters, history: const []));

  /// Nama yang sama menimpa filter lama.
  Future<void> save(String name, TxFilter filter) => _change(
    (m) => (
      filters: [
        ...m.filters.where((f) => f.name != name),
        (name: name, filter: filter),
      ],
      history: m.history,
    ),
  );

  Future<void> remove(String name) => _change(
    (m) => (
      filters: [...m.filters.where((f) => f.name != name)],
      history: m.history,
    ),
  );
}

final searchMemoryProvider =
    StateNotifierProvider<SearchMemoryNotifier, SearchMemory>(
      (ref) => SearchMemoryNotifier(ref.watch(vaultProvider).store),
    );
