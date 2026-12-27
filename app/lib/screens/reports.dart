import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../export/export_sheet.dart';
import '../format.dart';
import '../providers.dart';
import '../search/filter.dart';
import '../search/filter_form.dart';
import '../widgets.dart';

class ReportScreen extends ConsumerStatefulWidget {
  const ReportScreen({super.key});

  @override
  ConsumerState<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends ConsumerState<ReportScreen> {
  var _filter = const TxFilter(period: Period.month);

  @override
  Widget build(BuildContext context) => SnapshotView(
    builder: (context, data) {
      final t = context.t;
      final hidden = ref.watch(hideAmountsProvider);
      final today = ref.watch(clockProvider)();
      var range = periodDates(_filter.period, today, _filter.custom);
      // "Semua" dimulai dari transaksi pertama, bukan tahun 1900.
      final everything =
          _filter.period == Period.all ||
          (_filter.period == Period.custom && _filter.custom == null);
      // Posisi saldo tidak boleh memasukkan tanggal di masa depan.
      final now = isoDate(today);
      final end = range.$2.compareTo(now) > 0 ? now : range.$2;
      range = (range.$1, end);
      String money(int v) => rupiah(context, v, hidden: hidden);

      Widget row(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(child: Text(label)),
            const SizedBox(width: 8),
            Text(value, style: Theme.of(context).textTheme.titleSmall),
          ],
        ),
      );
      Widget card(String title, List<Widget> children) => Card(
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
      );
      Widget breakdown(String title, List<(String, int)> items, int total) =>
          card(title, [
            if (items.isEmpty) Text(t.noTransactions),
            for (final (name, amount) in items) ...[
              row(name, money(amount)),
              LinearProgressIndicator(
                value: total <= 0 ? 0 : (amount / total).clamp(0.0, 1.0),
              ),
            ],
          ]);

      final report = ref.watch(
        reportProvider((
          start: range.$1,
          end: range.$2,
          accountId: _filter.accountId,
          categoryId: _filter.categoryId,
          kind: _filter.kind,
        )),
      );

      final label = everything
          ? periodLabel(context, Period.all)
          : dayRange(context, range);

      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  t.reports,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
              Badge(
                isLabelVisible: _filter.count > 0,
                label: Text('${_filter.count}'),
                child: IconButton.filledTonal(
                  tooltip: t.filter,
                  icon: const Icon(Icons.tune),
                  onPressed: () async {
                    final next = await showFilterSheet(context, data, _filter);
                    if (next != null && mounted) {
                      setState(() => _filter = next);
                    }
                  },
                ),
              ),
            ],
          ),
          Text(label),
          const SizedBox(height: 12),
          ...report.when(
            loading: () => [const Center(child: CircularProgressIndicator())],
            error: (_, __) => [Text(t.loadError)],
            data: (r) => [
              card(t.summary, [
                row(t.income, money(r.income)),
                row(t.expense, money(r.expense)),
                row(t.difference, money(r.income - r.expense)),
                row(
                  t.expenseRatio,
                  r.expenseRatio == null ? '—' : '${r.expenseRatio}%',
                ),
              ]),
              card(t.cashFlow, [
                row(t.moneyIn, money(r.cashIn)),
                row(t.moneyOut, money(r.cashOut)),
                row(t.netFlow, money(r.cashIn - r.cashOut)),
              ]),
              breakdown(t.expenseByCategory, r.expenseByCategory, r.expense),
              breakdown(t.incomeByCategory, r.incomeByCategory, r.income),
              card(t.accountReport, [
                for (final a in r.accounts) ...[
                  row(a.name, money(a.closing)),
                  Text(
                    '${t.moneyIn} ${money(a.moneyIn)} · '
                    '${t.moneyOut} ${money(a.moneyOut)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ]),
              card(t.netWorthTitle, [
                row(t.assets, money(r.assets)),
                row(t.liabilities, money(r.liabilities)),
                row(t.netWorthTitle, money(r.netWorth)),
              ]),
              FilledButton.icon(
                icon: const Icon(Icons.ios_share),
                label: Text(t.export),
                onPressed: () => exportReport(
                  context,
                  report: r,
                  period: label,
                  transactions: filterTransactions(
                    data.transactions,
                    data.names,
                    TxFilter(
                      period: Period.custom,
                      custom: range,
                      accountId: _filter.accountId,
                      categoryId: _filter.categoryId,
                      kind: _filter.kind,
                    ),
                    today,
                    families: data.families,
                    tags: data.tags,
                  ),
                  names: data.names,
                ),
              ),
            ],
          ),
        ],
      );
    },
  );
}
