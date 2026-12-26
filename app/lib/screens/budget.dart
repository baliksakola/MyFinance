import 'package:fintrack_data/fintrack_data.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../format.dart';
import '../providers.dart';
import '../widgets.dart';

bool isActive(BudgetStatus status, DateTime today) {
  final date = isoDate(today);
  return status.budget.startDate.compareTo(date) <= 0 &&
      status.budget.endDate.compareTo(date) >= 0;
}

String _day(BuildContext context, String date) =>
    DateFormat.yMMMd(context.localeName).format(DateTime.parse(date));

class BudgetCard extends StatelessWidget {
  const BudgetCard(this.status, {super.key, this.hidden = false, this.onTap});
  final BudgetStatus status;
  final bool hidden;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final scheme = Theme.of(context).colorScheme;
    // Status memakai ikon dan teks, tidak hanya warna.
    final (icon, label, color) = status.over
        ? (Icons.error_outline, t.budgetOver, scheme.error)
        : status.near
        ? (Icons.warning_amber, t.budgetNear, Colors.orange.shade800)
        : (Icons.check_circle_outline, t.budgetOk, scheme.primary);
    String money(int v) => rupiah(context, v, hidden: hidden);
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      status.name ?? t.allExpenses,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  Icon(icon, size: 18, color: color),
                  const SizedBox(width: 4),
                  Text('$label · ${status.percent}%'),
                ],
              ),
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: (status.spent / status.budget.amount).clamp(0, 1),
                color: color,
                minHeight: 8,
                borderRadius: BorderRadius.circular(4),
              ),
              const SizedBox(height: 8),
              Text(t.spentOf(money(status.spent), money(status.budget.amount))),
              Text(
                '${t.remainingAmount(money(status.remaining))} · '
                '${_day(context, status.budget.startDate)} – '
                '${_day(context, status.budget.endDate)}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class BudgetScreen extends ConsumerWidget {
  const BudgetScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t;
    final title = Theme.of(context).textTheme;
    final today = ref.watch(clockProvider)();
    final hidden = ref.watch(hideAmountsProvider);
    return SnapshotView(
      builder: (context, data) {
        final active = data.budgets.where((b) => isActive(b, today)).toList();
        final other = data.budgets.where((b) => !isActive(b, today)).toList();
        List<Widget> cards(List<BudgetStatus> items) => [
          for (final b in items) ...[
            BudgetCard(
              b,
              hidden: hidden,
              onTap: () => _actions(context, ref, b),
            ),
            const SizedBox(height: 8),
          ],
        ];
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(t.budget, style: title.headlineSmall),
            const SizedBox(height: 12),
            if (data.budgets.isEmpty) EmptyState(t.noBudgets),
            if (active.isNotEmpty) Text(t.activeBudgets),
            ...cards(active),
            if (other.isNotEmpty) Text(t.otherBudgets),
            ...cards(other),
            const SizedBox(height: 8),
            FilledButton.icon(
              icon: const Icon(Icons.add),
              label: Text(t.addBudget),
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                useRootNavigator: true,
                isScrollControlled: true,
                builder: (_) => _BudgetForm(data),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _actions(
    BuildContext context,
    WidgetRef ref,
    BudgetStatus status,
  ) async {
    final repo = ref.read(repositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final action = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.copy),
              title: Text(context.t.copyNext),
              onTap: () => Navigator.pop(sheet, 'copy'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: Text(context.t.deleteBudget),
              onTap: () => Navigator.pop(sheet, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (action == null || !context.mounted) return;
    final saved = context.t.saved;
    try {
      if (action == 'copy') {
        await repo.copyBudget(status.budget);
        messenger.showSnackBar(SnackBar(content: Text(saved)));
      } else if (await confirm(context, context.t.confirmDeleteBudget)) {
        await repo.deleteBudget(status.budget.id);
      }
    } on LedgerError catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }
}

class _BudgetForm extends ConsumerStatefulWidget {
  const _BudgetForm(this.data);
  final Snapshot data;

  @override
  ConsumerState<_BudgetForm> createState() => _BudgetFormState();
}

class _BudgetFormState extends ConsumerState<_BudgetForm> {
  final _form = GlobalKey<FormState>();
  final _amount = TextEditingController();
  var _category = '';
  var _period = BudgetPeriod.monthly;
  DateTimeRange? _range;
  var _error = '';
  var _saving = false;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  (String, String) get _dates {
    final range = _range;
    if (_period == BudgetPeriod.custom && range != null) {
      return (isoDate(range.start), isoDate(range.end));
    }
    return periodRange(_period, isoDate(ref.read(clockProvider)()));
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final (start, end) = _dates;
    try {
      await ref
          .read(repositoryProvider)
          .createBudget(
            categoryId: _category.isEmpty ? null : _category,
            amount: parseAmount(_amount.text)!,
            period: _period,
            start: start,
            end: end,
          );
      if (mounted) Navigator.pop(context);
    } on LedgerError catch (e) {
      // Ditampilkan di dalam lembar agar tidak tertutup.
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final (start, end) = _dates;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        24,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: _category,
                decoration: InputDecoration(labelText: t.category),
                items: [
                  DropdownMenuItem(value: '', child: Text(t.allExpenses)),
                  for (final c in widget.data.categories)
                    if (c.type == LedgerType.expense)
                      DropdownMenuItem(
                        value: c.category.ledgerAccountId,
                        child: Text(c.category.name),
                      ),
                ],
                onChanged: (v) => _category = v!,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<BudgetPeriod>(
                initialValue: _period,
                decoration: InputDecoration(labelText: t.period),
                items: [
                  for (final (value, label) in [
                    (BudgetPeriod.daily, t.daily),
                    (BudgetPeriod.weekly, t.weekly),
                    (BudgetPeriod.monthly, t.monthly),
                    (BudgetPeriod.yearly, t.yearly),
                    (BudgetPeriod.custom, t.custom),
                  ])
                    DropdownMenuItem(value: value, child: Text(label)),
                ],
                onChanged: (v) => setState(() => _period = v!),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                icon: const Icon(Icons.date_range),
                label: Text('${_day(context, start)} – ${_day(context, end)}'),
                onPressed: _period != BudgetPeriod.custom
                    ? null
                    : () async {
                        final picked = await showDateRangePicker(
                          context: context,
                          firstDate: DateTime(2000),
                          lastDate: DateTime(2100),
                        );
                        if (picked != null) setState(() => _range = picked);
                      },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _amount,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: t.budgetLimit,
                  prefixText: 'Rp ',
                ),
                validator: (v) =>
                    (parseAmount(v ?? '') ?? 0) > 0 ? null : t.invalidAmount,
              ),
              if (_error.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  _error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(onPressed: _save, child: Text(t.save)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
