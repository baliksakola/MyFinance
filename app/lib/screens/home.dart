import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../format.dart';
import '../providers.dart';
import '../theme.dart';
import '../widgets.dart';
import 'budget.dart';
import 'debt.dart';
import 'recurring.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t;
    final hidden = ref.watch(hideAmountsProvider);
    final text = Theme.of(context).textTheme;
    final today = ref.watch(clockProvider)();

    Widget summary(String label, int amount, IconData icon) => Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 8),
              Text(label, style: text.bodySmall),
              FittedBox(
                child: Text(
                  rupiah(context, amount, hidden: hidden),
                  style: text.titleMedium,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return SnapshotView(
      builder: (context, data) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'FinTrack',
            style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          Text(
            DateFormat.yMMMMEEEEd(context.localeName).format(today),
            style: text.bodySmall,
          ),
          const SizedBox(height: 16),
          Container(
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
                          rupiah(context, data.totalBalance, hidden: hidden),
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
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              summary(t.incomeMonth, data.income, Icons.south_west),
              const SizedBox(width: 12),
              summary(t.expenseMonth, data.expense, Icons.north_east),
            ],
          ),
          const SizedBox(height: 24),
          if (data.budgets.any((b) => isActive(b, today))) ...[
            Text(t.budget, style: text.titleMedium),
            const SizedBox(height: 8),
            for (final b in data.budgets.where((b) => isActive(b, today))) ...[
              BudgetCard(b, hidden: hidden),
              const SizedBox(height: 8),
            ],
            const SizedBox(height: 16),
          ],
          if (dueSoon(data.recurring, today).isNotEmpty) ...[
            DueSoonCard(data, hidden: hidden),
            const SizedBox(height: 16),
          ],
          if (data.debts.any((d) => d.remaining > 0)) ...[
            DebtSummary(data.debts, hidden: hidden),
            const SizedBox(height: 16),
          ],
          Text(t.recent, style: text.titleMedium),
          const SizedBox(height: 8),
          if (data.transactions.isEmpty)
            EmptyState(t.noTransactions)
          else
            for (final tx in data.transactions.take(5)) ...[
              TransactionTile(tx, data),
              const SizedBox(height: 8),
            ],
        ],
      ),
    );
  }
}
