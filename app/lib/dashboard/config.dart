import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import '../security/vault.dart';

/// Widget beranda dalam urutan bawaan.
enum DashboardWidget {
  balance,
  incomeExpense,
  cashFlow,
  budgets,
  bills,
  debts,
  accounts,
  netWorth,
  insights,
  recent,
}

typedef DashboardItem = ({DashboardWidget widget, bool visible});

/// Format simpan: "balance,-debts,..."; tanda minus berarti disembunyikan.
/// Widget yang belum ada di simpanan ditaruh di akhir.
List<DashboardItem> decodeDashboard(String? text) {
  final result = <DashboardItem>[];
  final seen = <DashboardWidget>{};
  for (var name in (text ?? '').split(',')) {
    final visible = !name.startsWith('-');
    if (!visible) name = name.substring(1);
    final widget = DashboardWidget.values.asNameMap()[name];
    if (widget != null && seen.add(widget)) {
      result.add((widget: widget, visible: visible));
    }
  }
  return [
    ...result,
    for (final w in DashboardWidget.values)
      if (!seen.contains(w)) (widget: w, visible: true),
  ];
}

String encodeDashboard(List<DashboardItem> items) =>
    [for (final i in items) '${i.visible ? '' : '-'}${i.widget.name}']
        .join(',');

class DashboardNotifier extends StateNotifier<List<DashboardItem>> {
  DashboardNotifier(this._store) : super(decodeDashboard(null)) {
    _load();
  }

  final SecretStore _store;
  var _changed = false;

  Future<void> _load() async {
    try {
      final saved = await _store.read('dashboard');
      // Perubahan pengguna selagi memuat tidak ditimpa.
      if (mounted && !_changed) state = decodeDashboard(saved);
    } catch (_) {
      // Penyimpanan tidak tersedia: pakai susunan bawaan.
    }
  }

  Future<void> save(List<DashboardItem> items) async {
    _changed = true;
    state = items;
    await _store.write('dashboard', encodeDashboard(items));
  }
}

final dashboardProvider =
    StateNotifierProvider<DashboardNotifier, List<DashboardItem>>(
      (ref) => DashboardNotifier(ref.watch(vaultProvider).store),
    );
