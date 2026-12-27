import 'package:fintrack_data/fintrack_data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../dashboard/config.dart';
import '../dashboard/widgets.dart';
import '../format.dart';
import '../providers.dart';
import '../theme.dart';
import '../widgets.dart';
import 'budget.dart';
import 'debt.dart';
import 'insights.dart';
import 'recurring.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t;
    final hidden = ref.watch(hideAmountsProvider);
    final layout = ref.watch(dashboardProvider);
    final text = Theme.of(context).textTheme;
    final today = ref.watch(clockProvider)();
    String money(int v) => rupiah(context, v, hidden: hidden);

    Widget summary(Key key, String label, int amount, IconData icon) =>
        Expanded(
          child: Card(
            key: key,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(height: 8),
                  Text(label, style: text.bodySmall),
                  FittedBox(
                    child: Text(money(amount), style: text.titleMedium),
                  ),
                ],
              ),
            ),
          ),
        );

    Widget empty(String title, String route) => DashboardCard(
      title: title,
      route: route,
      children: [Text(t.noData, style: text.bodySmall)],
    );

    Widget balanceCard(Snapshot data) => Container(
      key: const Key('totalBalance'),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [emerald, deepGreen]),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t.totalBalance,
                  style: text.bodyMedium?.copyWith(color: Colors.white),
                ),
                FittedBox(
                  child: Text(
                    money(data.totalBalance),
                    style: text.headlineMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            color: Colors.white,
            tooltip: hidden ? t.showAmounts : t.hideAmounts,
            icon: Icon(hidden ? Icons.visibility_off : Icons.visibility),
            onPressed: () =>
                ref.read(hideAmountsProvider.notifier).state = !hidden,
          ),
        ],
      ),
    );

    List<Widget> section(DashboardWidget widget, Snapshot data) {
      switch (widget) {
        case DashboardWidget.balance:
          return [balanceCard(data)];
        case DashboardWidget.incomeExpense:
          return [
            Row(
              children: [
                summary(
                  const Key('incomeMonth'),
                  t.incomeMonth,
                  data.income,
                  Icons.south_west,
                ),
                const SizedBox(width: 12),
                summary(
                  const Key('expenseMonth'),
                  t.expenseMonth,
                  data.expense,
                  Icons.north_east,
                ),
              ],
            ),
          ];
        case DashboardWidget.cashFlow:
          return [CashFlowCard(data.cashFlow, hidden: hidden)];
        case DashboardWidget.budgets:
          final active = data.budgets.where((b) => isActive(b, today));
          if (active.isEmpty) return [empty(t.budget, '/budget')];
          return [
            Text(t.budget, style: text.titleMedium),
            for (final b in active) BudgetCard(b, hidden: hidden),
          ];
        case DashboardWidget.bills:
          return [
            dueSoon(data.recurring, today).isEmpty
                ? empty(t.bills, '/bills')
                : DueSoonCard(data, hidden: hidden),
          ];
        case DashboardWidget.debts:
          return [
            data.debts.any((d) => d.remaining > 0)
                ? DebtSummary(data.debts, hidden: hidden)
                : empty(t.debt, '/debt'),
          ];
        case DashboardWidget.accounts:
          if (data.accounts.isEmpty) {
            return [empty(t.myAccounts, '/accounts')];
          }
          return [
            DashboardCard(
              title: t.myAccounts,
              route: '/accounts',
              children: [
                for (final a in data.accounts)
                  amountRow(context, a.account.name, money(a.balance)),
              ],
            ),
          ];
        case DashboardWidget.netWorth:
          return [
            DashboardCard(
              title: t.netWorthTitle,
              route: '/reports',
              children: [Text(money(data.netWorth), style: text.titleLarge)],
            ),
          ];
        case DashboardWidget.insights:
          return [InsightCard(hidden: hidden)];
        case DashboardWidget.recent:
          return [
            Text(t.recent, style: text.titleMedium),
            if (data.transactions.isEmpty)
              EmptyState(t.noTransactions)
            else
              for (final tx in data.transactions.take(5))
                TransactionTile(tx, data),
          ];
      }
    }

    return SnapshotView(
      builder: (context, data) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'FinTrack',
                      style: text.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      DateFormat.yMMMMEEEEd(context.localeName).format(today),
                      style: text.bodySmall,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: t.customizeHome,
                icon: const Icon(Icons.dashboard_customize_outlined),
                onPressed: () => context.go('/dashboard'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          for (final item in layout)
            if (item.visible) ...[
              for (final child in section(item.widget, data)) ...[
                child,
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 8),
            ],
        ],
      ),
    );
  }
}
