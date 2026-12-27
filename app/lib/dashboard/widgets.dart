import 'dart:math';

import 'package:fintrack_data/fintrack_data.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../format.dart';

/// Kartu dengan judul; dipakai widget beranda, termasuk saat belum ada data.
class DashboardCard extends StatelessWidget {
  const DashboardCard({
    super.key,
    required this.title,
    required this.children,
    this.route,
  });
  final String title;
  final List<Widget> children;
  final String? route;

  @override
  Widget build(BuildContext context) => Card(
    child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: route == null ? null : () => context.go(route!),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            ...children,
          ],
        ),
      ),
    ),
  );
}

Widget amountRow(BuildContext context, String label, String value) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 4),
  child: Row(
    children: [
      Expanded(child: Text(label)),
      const SizedBox(width: 8),
      Text(value, style: Theme.of(context).textTheme.titleSmall),
    ],
  ),
);

/// Arus kas bersih bulan ini dan batang masuk/keluar enam bulan terakhir.
class CashFlowCard extends StatelessWidget {
  const CashFlowCard(this.months, {super.key, required this.hidden});
  final List<MonthFlow> months;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final colors = Theme.of(context).colorScheme;
    final small = Theme.of(context).textTheme.bodySmall;
    final top = months.fold(0, (m, f) => max(m, max(f.moneyIn, f.moneyOut)));
    final current = months.last;
    final net = current.moneyIn - current.moneyOut;
    String money(int v) => rupiah(context, v, hidden: hidden);
    String month(MonthFlow f) =>
        DateFormat.MMM(context.localeName)
            .format(DateTime.parse('${f.month}-01'));

    Widget bar(int value, Color color) => Container(
      width: 10,
      height: top == 0 ? 2 : max(2.0, 96 * value / top),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(3),
      ),
    );
    Widget legend(Color color, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 10, height: 10, color: color),
        const SizedBox(width: 4),
        Text(label, style: small),
      ],
    );

    return DashboardCard(
      title: t.cashFlow,
      route: '/reports',
      children: [
        amountRow(context, t.netFlowMonth, money(net)),
        if (top == 0)
          Text(t.noTransactions, style: small)
        else ...[
          const SizedBox(height: 8),
          SizedBox(
            height: 120,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final f in months)
                  Expanded(
                    child: Semantics(
                      label:
                          '${month(f)}: ${t.moneyIn} ${money(f.moneyIn)}, '
                          '${t.moneyOut} ${money(f.moneyOut)}',
                      excludeSemantics: true,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              bar(f.moneyIn, colors.primary),
                              const SizedBox(width: 3),
                              bar(f.moneyOut, colors.error),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(month(f), style: small),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 16,
            children: [
              legend(colors.primary, t.moneyIn),
              legend(colors.error, t.moneyOut),
            ],
          ),
        ],
      ],
    );
  }
}
