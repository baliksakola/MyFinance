import 'package:fintrack_data/fintrack_data.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../format.dart';
import 'filter.dart';

String periodLabel(BuildContext context, Period p) => switch (p) {
  Period.all => context.t.periodAll,
  Period.today => context.t.periodToday,
  Period.week => context.t.periodWeek,
  Period.month => context.t.periodMonth,
  Period.lastMonth => context.t.periodLastMonth,
  Period.year => context.t.periodYear,
  Period.lastYear => context.t.periodLastYear,
  Period.custom => context.t.periodCustom,
};

String dayRange(BuildContext context, (String, String) range) {
  final format = DateFormat.yMMMd(context.localeName);
  return '${format.format(DateTime.parse(range.$1))} – '
      '${format.format(DateTime.parse(range.$2))}';
}

/// Lembar pilihan filter; mengembalikan filter baru atau null bila ditutup.
Future<TxFilter?> showFilterSheet(
  BuildContext context,
  Snapshot data,
  TxFilter filter,
) => showModalBottomSheet<TxFilter>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  builder: (_) => SafeArea(child: _FilterForm(data, filter)),
);

class _FilterForm extends StatefulWidget {
  const _FilterForm(this.data, this.filter);
  final Snapshot data;
  final TxFilter filter;

  @override
  State<_FilterForm> createState() => _FilterFormState();
}

class _FilterFormState extends State<_FilterForm> {
  late var _period = widget.filter.period;
  late var _custom = widget.filter.custom;
  late var _account = widget.filter.accountId;
  late var _category = widget.filter.categoryId;
  late var _kind = widget.filter.kind;

  Future<void> _pickRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      setState(() => _custom = (isoDate(picked.start), isoDate(picked.end)));
    }
  }

  Widget _picker<T>(
    String label,
    Map<T, String> options,
    T? value,
    ValueChanged<T?> onChanged,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: DropdownButtonFormField<T?>(
      initialValue: options.containsKey(value) ? value : null,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        DropdownMenuItem<T?>(value: null, child: Text(context.t.anyOption)),
        for (final e in options.entries)
          DropdownMenuItem<T?>(value: e.key, child: Text(e.value)),
      ],
      onChanged: onChanged,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          DropdownButtonFormField<Period>(
            initialValue: _period,
            decoration: InputDecoration(labelText: t.period),
            items: [
              for (final p in Period.values)
                DropdownMenuItem(
                  value: p,
                  child: Text(periodLabel(context, p)),
                ),
            ],
            onChanged: (p) {
              setState(() => _period = p!);
              if (p == Period.custom) _pickRange();
            },
          ),
          const SizedBox(height: 12),
          if (_period == Period.custom)
            OutlinedButton.icon(
              icon: const Icon(Icons.date_range),
              label: Text(
                _custom == null ? t.periodCustom : dayRange(context, _custom!),
              ),
              onPressed: _pickRange,
            ),
          _picker<String>(
            t.account,
            {
              for (final a in widget.data.accounts)
                a.account.ledgerAccountId: a.account.name,
            },
            _account,
            (v) => _account = v,
          ),
          _picker<String>(
            t.category,
            {
              for (final c in widget.data.categories)
                c.category.ledgerAccountId: c.category.name,
            },
            _category,
            (v) => _category = v,
          ),
          _picker<TxKind>(
            t.txType,
            {
              TxKind.expense: t.expense,
              TxKind.income: t.income,
              TxKind.transfer: t.transfer,
            },
            _kind,
            (v) => _kind = v,
          ),
          Row(
            children: [
              TextButton(
                onPressed: () => Navigator.pop(
                  context,
                  TxFilter(query: widget.filter.query),
                ),
                child: Text(t.resetFilter),
              ),
              const Spacer(),
              FilledButton(
                onPressed: () => Navigator.pop(
                  context,
                  TxFilter(
                    query: widget.filter.query,
                    period: _period,
                    custom: _custom,
                    accountId: _account,
                    categoryId: _category,
                    kind: _kind,
                  ),
                ),
                child: Text(t.applyFilter),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
