import 'package:fintrack_data/fintrack_data.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../format.dart';
import '../providers.dart';
import '../widgets.dart';

String _day(BuildContext context, String date) =>
    DateFormat.yMMMd(context.localeName).format(DateTime.parse(date));

/// Ringkasan sisa utang dan piutang.
class DebtSummary extends StatelessWidget {
  const DebtSummary(this.items, {super.key, this.hidden = false});
  final List<DebtStatus> items;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    int total(DebtType type) => items
        .where((s) => s.debt.type == type)
        .fold(0, (sum, s) => sum + s.remaining);
    Widget row(String label, int amount) => Row(
      children: [
        Expanded(child: Text(label)),
        Text(
          rupiah(context, amount, hidden: hidden),
          style: Theme.of(context).textTheme.titleSmall,
        ),
      ],
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            row(context.t.totalDebt, total(DebtType.debt)),
            const SizedBox(height: 8),
            row(context.t.totalReceivable, total(DebtType.receivable)),
          ],
        ),
      ),
    );
  }
}

class DebtScreen extends ConsumerWidget {
  const DebtScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t;
    final today = isoDate(ref.watch(clockProvider)());
    final hidden = ref.watch(hideAmountsProvider);
    String money(int v) => rupiah(context, v, hidden: hidden);

    return SnapshotView(
      builder: (context, data) {
        // Yang belum lunas di atas, diurutkan menurut jatuh tempo.
        final items = [...data.debts]
          ..sort((a, b) {
            String key(DebtStatus s) =>
                '${s.remaining > 0 ? 0 : 1}${s.next?.date ?? '9999'}';
            return key(a).compareTo(key(b));
          });
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(t.debt, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 12),
            if (items.isEmpty)
              EmptyState(t.noDebts)
            else
              DebtSummary(items, hidden: hidden),
            const SizedBox(height: 12),
            for (final s in items) ...[
              Card(
                child: ListTile(
                  title: Text(
                    '${s.debt.party} · '
                    '${s.debt.type == DebtType.debt ? t.debtKind : t.receivableKind}',
                  ),
                  subtitle: Text(
                    [
                      switch (s.state(today)) {
                        DebtState.active => t.stateActive,
                        DebtState.upcoming => t.stateUpcoming,
                        DebtState.overdue => t.stateOverdue,
                        DebtState.partiallyPaid => t.statePartial,
                        DebtState.paid => t.statePaid,
                      },
                      t.remainingOf(money(s.remaining), money(s.principal)),
                      if (s.next case final next?)
                        t.nextDue(_day(context, next.date), money(next.amount)),
                    ].join('\n'),
                  ),
                  trailing: Icon(
                    s.state(today) == DebtState.overdue
                        ? Icons.error_outline
                        : s.remaining <= 0
                        ? Icons.check_circle_outline
                        : Icons.chevron_right,
                  ),
                  onTap: () => _actions(context, ref, data, s),
                ),
              ),
              const SizedBox(height: 8),
            ],
            FilledButton.icon(
              icon: const Icon(Icons.add),
              label: Text(t.addDebt),
              onPressed: () => _sheet(context, _DebtForm(data)),
            ),
          ],
        );
      },
    );
  }

  Future<void> _sheet(BuildContext context, Widget child) =>
      showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        builder: (sheet) => Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            24,
            16,
            16 + MediaQuery.viewInsetsOf(sheet).bottom,
          ),
          child: SingleChildScrollView(child: child),
        ),
      );

  Future<void> _actions(
    BuildContext context,
    WidgetRef ref,
    Snapshot data,
    DebtStatus status,
  ) async {
    final repo = ref.read(repositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final action = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheet).height * 0.75,
          ),
          child: ListView(
            shrinkWrap: true,
            children: [
              if (status.remaining > 0)
                ListTile(
                  leading: const Icon(Icons.payments_outlined),
                  title: Text(context.t.pay),
                  onTap: () => Navigator.pop(sheet, 'pay'),
                ),
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: Text(context.t.removeDebt),
                onTap: () => Navigator.pop(sheet, 'remove'),
              ),
              const Divider(),
              ListTile(title: Text(context.t.paymentHistory)),
              for (final tx in status.history)
                ListTile(
                  dense: true,
                  title: Text(_day(context, tx.date)),
                  subtitle: Text(
                    tx.kind == TxKind.interestExpense ||
                            tx.kind == TxKind.interestIncome
                        ? context.t.interestAmount
                        : statusLabel(context, tx.status),
                  ),
                  trailing: Text(
                    rupiah(context, tx.amount),
                    style: TextStyle(
                      decoration: tx.status == TxStatus.posted
                          ? null
                          : TextDecoration.lineThrough,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (action == null || !context.mounted) return;
    if (action == 'pay') {
      await _sheet(context, _PaymentForm(data, status));
    } else if (await confirm(context, context.t.confirmRemoveDebt)) {
      try {
        await repo.removeDebt(status.debt.id);
      } on LedgerError catch (e) {
        messenger.showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }
}

Map<String, String> _accounts(Snapshot data) => {
  for (final a in data.accounts) a.account.ledgerAccountId: a.account.name,
};

Widget _accountPicker(
  BuildContext context,
  Snapshot data,
  ValueChanged<String?> onChanged,
) => DropdownButtonFormField<String>(
  decoration: InputDecoration(labelText: context.t.account),
  items: [
    for (final e in _accounts(data).entries)
      DropdownMenuItem(value: e.key, child: Text(e.value)),
  ],
  onChanged: onChanged,
  validator: (v) => v == null ? context.t.required : null,
);

class _DebtForm extends ConsumerStatefulWidget {
  const _DebtForm(this.data);
  final Snapshot data;

  @override
  ConsumerState<_DebtForm> createState() => _DebtFormState();
}

class _DebtFormState extends ConsumerState<_DebtForm> {
  final _form = GlobalKey<FormState>();
  final _party = TextEditingController();
  final _amount = TextEditingController();
  final _count = TextEditingController(text: '1');
  var _type = DebtType.debt;
  var _ongoing = true;
  String? _account;
  DateTime? _due;
  var _error = '';
  var _saving = false;

  @override
  void dispose() {
    _party.dispose();
    _amount.dispose();
    _count.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(repositoryProvider)
          .createDebt(
            type: _type,
            party: _party.text,
            principal: parseAmount(_amount.text)!,
            startDate: isoDate(ref.read(clockProvider)()),
            accountId: _ongoing ? null : _account,
            dueDate: _due == null ? null : isoDate(_due!),
            installments: _due == null ? 1 : int.parse(_count.text),
          );
      if (mounted) Navigator.pop(context);
    } on LedgerError catch (e) {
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
    const gap = SizedBox(height: 12);
    return Form(
      key: _form,
      child: Column(
        children: [
          SegmentedButton<DebtType>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: DebtType.debt, label: Text(t.debtKind)),
              ButtonSegment(
                value: DebtType.receivable,
                label: Text(t.receivableKind),
              ),
            ],
            selected: {_type},
            onSelectionChanged: (s) => setState(() => _type = s.first),
          ),
          gap,
          TextFormField(
            controller: _party,
            decoration: InputDecoration(labelText: t.party),
            validator: (v) => (v ?? '').trim().isEmpty ? t.required : null,
          ),
          gap,
          TextFormField(
            controller: _amount,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: t.principalAmount,
              prefixText: 'Rp ',
            ),
            validator: (v) =>
                (parseAmount(v ?? '') ?? 0) > 0 ? null : t.invalidAmount,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(t.ongoing),
            value: _ongoing,
            onChanged: (v) => setState(() => _ongoing = v),
          ),
          if (!_ongoing) ...[
            _accountPicker(context, widget.data, (v) => _account = v),
            gap,
          ],
          OutlinedButton.icon(
            icon: const Icon(Icons.event),
            label: Text(
              _due == null
                  ? t.noDue
                  : '${t.firstDue}: ${_day(context, isoDate(_due!))}',
            ),
            onPressed: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _due ?? ref.read(clockProvider)(),
                firstDate: DateTime(2000),
                lastDate: DateTime(2100),
              );
              if (picked != null) setState(() => _due = picked);
            },
          ),
          if (_due != null) ...[
            gap,
            TextFormField(
              controller: _count,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: t.installmentCount),
              validator: (v) {
                final n = int.tryParse(v ?? '');
                return n == null || n < 1 || n > 360 ? t.badCount : null;
              },
            ),
          ],
          if (_error.isNotEmpty) ...[
            gap,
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
    );
  }
}

class _PaymentForm extends ConsumerStatefulWidget {
  const _PaymentForm(this.data, this.status);
  final Snapshot data;
  final DebtStatus status;

  @override
  ConsumerState<_PaymentForm> createState() => _PaymentFormState();
}

class _PaymentFormState extends ConsumerState<_PaymentForm> {
  final _form = GlobalKey<FormState>();
  late final _principal = TextEditingController(
    text: '${widget.status.next?.amount ?? widget.status.remaining}',
  );
  final _interest = TextEditingController();
  String? _account;
  var _error = '';
  var _saving = false;

  @override
  void dispose() {
    _principal.dispose();
    _interest.dispose();
    super.dispose();
  }

  int? _value(TextEditingController c) =>
      c.text.trim().isEmpty ? 0 : parseAmount(c.text);

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(repositoryProvider)
          .payDebt(
            widget.status.debt.id,
            accountId: _account!,
            date: isoDate(ref.read(clockProvider)()),
            principal: _value(_principal)!,
            interest: _value(_interest)!,
          );
      if (mounted) Navigator.pop(context);
    } on LedgerError catch (e) {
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
    const gap = SizedBox(height: 12);
    Widget amount(TextEditingController c, String label) => TextFormField(
      controller: c,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(labelText: label, prefixText: 'Rp '),
      validator: (_) => _value(c) == null ? t.invalidAmount : null,
    );
    return Form(
      key: _form,
      child: Column(
        children: [
          Text(
            '${widget.status.debt.party} · '
            '${rupiah(context, widget.status.remaining)}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          gap,
          amount(_principal, t.principalAmount),
          gap,
          amount(_interest, t.interestAmount),
          gap,
          _accountPicker(context, widget.data, (v) => _account = v),
          if (_error.isNotEmpty) ...[
            gap,
            Text(
              _error,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(onPressed: _save, child: Text(t.pay)),
          ),
        ],
      ),
    );
  }
}
