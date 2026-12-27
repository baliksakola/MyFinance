import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../dashboard/config.dart';
import '../format.dart';

String dashboardLabel(BuildContext context, DashboardWidget w) {
  final t = context.t;
  return switch (w) {
    DashboardWidget.balance => t.totalBalance,
    DashboardWidget.incomeExpense => t.incomeExpense,
    DashboardWidget.cashFlow => t.cashFlow,
    DashboardWidget.budgets => t.budget,
    DashboardWidget.bills => t.bills,
    DashboardWidget.debts => t.debt,
    DashboardWidget.accounts => t.myAccounts,
    DashboardWidget.netWorth => t.netWorthTitle,
    DashboardWidget.insights => t.insights,
    DashboardWidget.recent => t.recent,
  };
}

class DashboardSettingsScreen extends ConsumerWidget {
  const DashboardSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(dashboardProvider);
    void save(List<DashboardItem> next) =>
        ref.read(dashboardProvider.notifier).save(next);

    return ReorderableListView(
      padding: const EdgeInsets.all(16),
      header: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.t.customizeHome,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            Text(context.t.customizeHint),
          ],
        ),
      ),
      onReorder: (from, to) {
        final next = [...items];
        final moved = next.removeAt(from);
        next.insert(to > from ? to - 1 : to, moved);
        save(next);
      },
      children: [
        for (final item in items)
          SwitchListTile(
            key: ValueKey(item.widget),
            title: Text(dashboardLabel(context, item.widget)),
            value: item.visible,
            // Beri ruang untuk pegangan geser di kanan.
            contentPadding: const EdgeInsets.only(left: 16, right: 48),
            onChanged: (v) => save([
              for (final other in items)
                other.widget == item.widget
                    ? (widget: item.widget, visible: v)
                    : other,
            ]),
          ),
      ],
    );
  }
}
