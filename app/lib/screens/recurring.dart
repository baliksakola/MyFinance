import 'package:fintrack_data/fintrack_data.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../format.dart';
import '../providers.dart';
import '../widgets.dart';

String _day(BuildContext context, String date) =>
    DateFormat.yMMMd(context.localeName).format(DateTime.parse(date));

/// Jadwal yang jatuh tempo dalam 7 hari atau sudah lewat.
List<(RecurringStatus, Occurrence)> dueSoon(
  List<RecurringStatus> items,
  DateTime today,
) {
  final limit = isoDate(DateTime(today.year, today.month, today.day + 7));
  return [
    for (final s in items)
      for (final o in s.pending(isoDate(today)))
        if (o.date.compareTo(limit) <= 0) (s, o),
  ]..sort((a, b) => a.$2.date.compareTo(b.$2.date));
}

class DueSoonCard extends ConsumerWidget {
  const DueSoonCard(this.data, {super.key, this.hidden = false});
  final Snapshot data;
  final bool hidden;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = dueSoon(data.recurring, ref.watch(clockProvider)());
    return Card(
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.event_repeat_outlined),
            title: Text(context.t.dueSoon),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.go('/bills'),
          ),
          for (final (s, o) in items.take(3))
            ListTile(
              dense: true,
              title: Text(s.rule.name),
              subtitle: Text(_day(context, o.date)),
              trailing: Text(
                s.rule.amount == null
                    ? context.t.amountVaries
                    : rupiah(context, s.rule.amount!, hidden: hidden),
              ),
              onTap: () => context.go('/bills'),
            ),
        ],
      ),
    );
  }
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

class RecurringScreen extends ConsumerStatefulWidget {
  const RecurringScreen({super.key});

  @override
  ConsumerState<RecurringScreen> createState() => _RecurringScreenState();
}

class _RecurringScreenState extends ConsumerState<RecurringScreen> {
  var _byLoan = false;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final now = ref.watch(clockProvider)();
    final today = isoDate(now);
    final monthEnd = isoDate(DateTime(now.year, now.month + 1, 0));
    final hidden = ref.watch(hideAmountsProvider);
    final theme = Theme.of(context);
    String money(int amount) => rupiah(context, amount, hidden: hidden);

    return SnapshotView(
      builder: (context, data) {
        final bills = [
          for (final s in data.recurring)
            if (s.rule.kind == TxKind.expense) s,
        ];
        final waiting = [
          for (final s in bills)
            for (final o in s.pending(monthEnd)) (s, o),
        ]..sort((a, b) => a.$2.date.compareTo(b.$2.date));
        final thisMonth = [
          for (final w in waiting)
            if (w.$2.date.compareTo(monthEnd) <= 0) w,
        ];
        final varies = thisMonth.where((w) => w.$1.rule.amount == null).length;
        final loans = [
          for (final s in bills)
            if (s.rule.isActive && s.allDates.length > 1) s,
        ];
        final paid = [
          for (final s in bills)
            for (final r in s.records)
              if (r.done && r.transaction != null) (s, r.transaction!),
        ]..sort((a, b) => b.$2.date.compareTo(a.$2.date));
        final months = <String, List<(RecurringStatus, Occurrence)>>{};
        for (final w in waiting) {
          months.putIfAbsent(w.$2.date.substring(0, 7), () => []).add(w);
        }
        int total(Iterable<(RecurringStatus, Occurrence)> items) =>
            items.fold(0, (sum, w) => sum + (w.$1.rule.amount ?? 0));

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(t.bills, style: theme.textTheme.headlineSmall),
            const SizedBox(height: 12),
            if (data.recurring.isEmpty) EmptyState(t.noRules),
            if (bills.isNotEmpty) ...[
              Card(
                color: theme.colorScheme.primaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t.billsDueMonth),
                      Text(
                        money(total(thisMonth)),
                        key: const Key('bills-due'),
                        style: theme.textTheme.headlineMedium,
                      ),
                      Text(
                        t.billsSummary(
                          bills.where((s) => s.rule.isActive).length,
                          thisMonth.length,
                        ),
                      ),
                      if (varies > 0) Text(t.billsVaries(varies)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (loans.isNotEmpty) ...[
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(value: false, label: Text(t.byMonth)),
                    ButtonSegment(value: true, label: Text(t.byLoan)),
                  ],
                  selected: {_byLoan},
                  onSelectionChanged: (s) => setState(() => _byLoan = s.first),
                ),
                const SizedBox(height: 12),
              ],
            ],
            if (_byLoan && loans.isNotEmpty) ...[
              ListTile(
                title: Text(t.loanRemaining),
                trailing: Text(
                  money(
                    loans.fold(
                      0,
                      (sum, s) =>
                          sum + s.pending(today).length * (s.rule.amount ?? 0),
                    ),
                  ),
                  style: theme.textTheme.titleMedium,
                ),
              ),
              for (final s in loans) _loan(data, s, today, money),
            ] else ...[
              if (bills.isNotEmpty && waiting.isEmpty)
                EmptyState(t.upcomingEmpty),
              for (final (i, month) in months.entries.indexed)
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: ExpansionTile(
                    key: PageStorageKey('month-${month.key}'),
                    initiallyExpanded: i == 0,
                    shape: const Border(),
                    title: Text(
                      DateFormat.yMMMM(context.localeName)
                          .format(DateTime.parse('${month.key}-01')),
                    ),
                    subtitle: Text(
                      t.monthSummary(
                        month.value.length,
                        money(total(month.value)),
                      ),
                    ),
                    children: [
                      for (final (s, o) in month.value)
                        _occurrence(data, s, o, today, money),
                    ],
                  ),
                ),
              if (paid.isNotEmpty) ...[
                _heading(t.paidHistory),
                Card(
                  child: Column(
                    children: [
                      for (final (s, tx) in paid.take(5))
                        ListTile(
                          dense: true,
                          leading: const Icon(Icons.check_circle_outline),
                          title: Text(s.rule.name),
                          subtitle: Text(t.paidOn(_day(context, tx.date))),
                          trailing: Text(money(tx.amount)),
                        ),
                    ],
                  ),
                ),
              ],
            ],
            for (final s in data.recurring)
              if (s.rule.kind != TxKind.expense)
                for (final o in s.pending(today))
                  Card(child: _occurrence(data, s, o, today, money)),
            if (data.recurring.isNotEmpty) ...[
              _heading(t.allBills),
              Card(
                child: Column(
                  children: [
                    for (final s in data.recurring)
                      ListTile(
                        title: Text(s.rule.name),
                        subtitle: Text(
                          [
                            _frequency(context, s.rule.frequency),
                            s.rule.amount == null
                                ? t.amountVaries
                                : money(s.rule.amount!),
                            if (!s.rule.isActive) t.ruleOff,
                          ].join(' · '),
                        ),
                        trailing: const Icon(Icons.more_horiz),
                        onTap: () => _ruleActions(context, ref, data, s),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            FilledButton.icon(
              icon: const Icon(Icons.add),
              label: Text(t.addRule),
              onPressed: () => _sheet(context, _RuleForm(data)),
            ),
          ],
        );
      },
    );
  }

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );

  Widget _occurrence(
    Snapshot data,
    RecurringStatus s,
    Occurrence o,
    String today,
    String Function(int) money,
  ) {
    final t = context.t;
    final due = DateTime.parse(o.date);
    // UTC agar selisih hari tidak terpengaruh perubahan jam.
    final days = DateTime.utc(
      due.year,
      due.month,
      due.day,
    ).difference(DateTime.parse('${today}T00:00:00Z')).inDays;
    final color = days < 0
        ? Theme.of(context).colorScheme.error
        : days <= 3
        ? Colors.orange.shade800
        : null;
    return ListTile(
      leading: CircleAvatar(
        child: Text(
          '${due.day}/${due.month}',
          style: const TextStyle(fontSize: 12),
        ),
      ),
      title: Text(s.rule.name),
      subtitle: Text(
        days < 0
            ? t.daysLate(-days)
            : days == 0
            ? t.periodToday
            : t.daysLeft(days),
        style: TextStyle(color: color),
      ),
      trailing: Text(
        s.rule.amount == null ? t.amountVaries : money(s.rule.amount!),
      ),
      onTap: () => _occurrenceActions(context, ref, data, s, o),
    );
  }

  Widget _loan(
    Snapshot data,
    RecurringStatus s,
    String today,
    String Function(int) money,
  ) {
    final t = context.t;
    final dates = s.allDates;
    final open = s.pending(today);
    final amount = s.rule.amount;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.rule.name,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  if (amount != null)
                    Text(t.loanLeft(money(open.length * amount))),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(value: s.paidCount / dates.length),
                  const SizedBox(height: 8),
                  Text(
                    t.loanProgress(
                      s.paidCount,
                      dates.length,
                      _day(context, dates.last),
                    ),
                  ),
                  if (open.isNotEmpty)
                    Text(
                      t.nextDue(
                        _day(context, open.first.date),
                        amount == null ? t.amountVaries : money(amount),
                      ),
                    ),
                ],
              ),
            ),
            if (open.isNotEmpty)
              ExpansionTile(
                key: PageStorageKey('loan-${s.rule.id}'),
                shape: const Border(),
                title: Text(t.byMonth),
                children: [
                  for (final o in open) _occurrence(data, s, o, today, money),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Future<String?> _choose(BuildContext context, List<Widget> children) =>
      showModalBottomSheet<String>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        builder: (sheet) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheet).height * 0.75,
            ),
            child: ListView(shrinkWrap: true, children: children),
          ),
        ),
      );

  Widget _option(IconData icon, String label, String value) => Builder(
    builder: (context) => ListTile(
      leading: Icon(icon),
      title: Text(label),
      onTap: () => Navigator.pop(context, value),
    ),
  );

  Future<void> _ruleActions(
    BuildContext context,
    WidgetRef ref,
    Snapshot data,
    RecurringStatus status,
  ) async {
    final t = context.t;
    final rule = status.rule;
    final action = await _choose(context, [
      _option(Icons.edit_outlined, t.editRule, 'edit'),
      _option(
        rule.isActive ? Icons.pause_circle_outline : Icons.play_circle_outline,
        rule.isActive ? t.deactivate : t.activate,
        'toggle',
      ),
      if (!status.records.any((r) => r.transaction != null))
        _option(Icons.delete_outline, t.deleteRule, 'delete'),
      const Divider(),
      ListTile(title: Text(t.paymentHistory)),
      for (final r in status.records)
        if (r.done)
          ListTile(
            dense: true,
            title: Text(_day(context, r.transaction?.date ?? r.row.dueDate)),
            subtitle: Text(r.row.skipped ? t.skipped : t.statusPosted),
            trailing: r.transaction == null
                ? null
                : Text(rupiah(context, r.transaction!.amount)),
          ),
    ]);
    if (action == null || !context.mounted) return;
    if (action == 'edit') {
      await _sheet(context, _RuleForm(data, status: status));
    } else if (action == 'delete') {
      final messenger = ScaffoldMessenger.of(context);
      if (!await confirm(context, '${t.deleteRule}?')) return;
      try {
        await ref.read(repositoryProvider).deleteRule(rule.id);
      } on LedgerError catch (e) {
        messenger.showSnackBar(SnackBar(content: Text(e.message)));
      }
    } else {
      await ref.read(repositoryProvider).setRuleActive(rule.id, !rule.isActive);
    }
  }

  Future<void> _occurrenceActions(
    BuildContext context,
    WidgetRef ref,
    Snapshot data,
    RecurringStatus status,
    Occurrence occurrence,
  ) async {
    final t = context.t;
    final repo = ref.read(repositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final action = await _choose(context, [
      ListTile(
        title: Text(status.rule.name),
        subtitle: Text(_day(context, occurrence.date)),
      ),
      _option(
        Icons.check,
        status.rule.kind == TxKind.expense ? t.payBill : t.confirmOccurrence,
        'confirm',
      ),
      _option(Icons.edit_outlined, t.editRule, 'edit'),
      _option(Icons.event, t.postpone, 'postpone'),
      _option(Icons.skip_next_outlined, t.skipOccurrence, 'skip'),
    ]);
    if (action == null || !context.mounted) return;
    try {
      switch (action) {
        case 'confirm':
          await _sheet(context, _ConfirmForm(data, status.rule, occurrence));
        case 'edit':
          await _sheet(context, _RuleForm(data, status: status));
        case 'postpone':
          final now = ref.read(clockProvider)();
          final picked = await showDatePicker(
            context: context,
            initialDate: DateTime(now.year, now.month, now.day + 1),
            firstDate: now,
            lastDate: DateTime(2100),
          );
          if (picked != null) {
            await repo.postponeOccurrence(
              status.rule.id,
              occurrence.dueDate,
              isoDate(picked),
            );
          }
        case 'skip':
          if (await confirm(context, '${t.skipOccurrence}?')) {
            await repo.skipOccurrence(status.rule.id, occurrence.dueDate);
          }
      }
    } on LedgerError catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }
}

String _frequency(BuildContext context, Frequency f) => switch (f) {
  Frequency.daily => context.t.freqDaily,
  Frequency.weekly => context.t.freqWeekly,
  Frequency.monthly => context.t.freqMonthly,
  Frequency.yearly => context.t.freqYearly,
  Frequency.custom => context.t.freqCustom,
  Frequency.once => context.t.freqOnce,
};

Widget _picker(
  BuildContext context,
  String label,
  Map<String, String> options,
  String? value,
  ValueChanged<String?> onChanged, {
  Key? key,
}) => DropdownButtonFormField<String>(
  key: key,
  initialValue: options.containsKey(value) ? value : null,
  decoration: InputDecoration(labelText: label),
  items: [
    for (final e in options.entries)
      DropdownMenuItem(value: e.key, child: Text(e.value)),
  ],
  onChanged: onChanged,
  validator: (v) => v == null ? context.t.required : null,
);

Widget _error(BuildContext context, String message) => Padding(
  padding: const EdgeInsets.only(top: 12),
  child: Text(
    message,
    style: TextStyle(color: Theme.of(context).colorScheme.error),
  ),
);

class _RuleForm extends ConsumerStatefulWidget {
  const _RuleForm(this.data, {this.status});
  final Snapshot data;
  final RecurringStatus? status;

  @override
  ConsumerState<_RuleForm> createState() => _RuleFormState();
}

class _RuleFormState extends ConsumerState<_RuleForm> {
  final _form = GlobalKey<FormState>();
  late final _rule = widget.status?.rule;
  late final _name = TextEditingController(text: _rule?.name);
  late final _amount = TextEditingController(text: '${_rule?.amount ?? ''}');
  late final _days = TextEditingController(text: '${_rule?.interval ?? 30}');
  late var _kind = _rule?.kind ?? TxKind.expense;
  late var _frequencyValue = _rule?.frequency ?? Frequency.monthly;
  late var _override = _rule?.allowOverride ?? true;
  late var _limited = _rule?.endDate != null;
  late final _count = TextEditingController(
    text: _rule?.endDate == null ? '6' : '${widget.status!.allDates.length}',
  );
  late String? _account = _rule?.accountId;
  late String? _other = _rule?.otherId;

  /// Saat mengubah aturan, mulai dari jadwal terlama yang masih menunggu.
  late DateTime _first = () {
    final now = ref.read(clockProvider)();
    // Aturan berbatas dan sekali bayar tetap dihitung dari jadwal awalnya.
    if (_rule != null &&
        (_rule.endDate != null || _rule.frequency == Frequency.once)) {
      return DateTime.parse(_rule.startDate);
    }
    final pending = widget.status?.pending(isoDate(now));
    if (pending != null && pending.isNotEmpty) {
      return DateTime.parse(pending.first.dueDate);
    }
    return _rule == null
        ? DateTime(now.year, now.month, now.day)
        : DateTime.parse(_rule.startDate);
  }();
  var _message = '';
  var _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    _days.dispose();
    _count.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final interval = _frequencyValue == Frequency.custom
        ? int.parse(_days.text)
        : 1;
    try {
      await ref
          .read(repositoryProvider)
          .saveRule(
            id: _rule?.id,
            name: _name.text,
            kind: _kind,
            accountId: _account!,
            otherId: _other!,
            frequency: _frequencyValue,
            startDate: isoDate(_first),
            amount: _amount.text.trim().isEmpty
                ? null
                : parseAmount(_amount.text),
            allowOverride: _override,
            interval: interval,
            endDate: _limited && _frequencyValue != Frequency.once
                ? scheduleDate(
                    isoDate(_first),
                    _frequencyValue,
                    interval,
                    int.parse(_count.text) - 1,
                  )
                : null,
          );
      if (mounted) Navigator.pop(context);
    } on LedgerError catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _message = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    const gap = SizedBox(height: 12);
    final accounts = {
      for (final a in widget.data.accounts)
        a.account.ledgerAccountId: a.account.name,
    };
    final type = _kind == TxKind.income
        ? LedgerType.income
        : LedgerType.expense;
    final others = _kind == TxKind.transfer
        ? accounts
        : {
            for (final c in widget.data.categories)
              if (c.type == type) c.category.ledgerAccountId: c.category.name,
          };
    return Form(
      key: _form,
      child: Column(
        children: [
          SegmentedButton<TxKind>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: TxKind.expense, label: Text(t.expense)),
              ButtonSegment(value: TxKind.income, label: Text(t.income)),
              ButtonSegment(value: TxKind.transfer, label: Text(t.transfer)),
            ],
            selected: {_kind},
            onSelectionChanged: (s) => setState(() {
              _kind = s.first;
              _other = null;
            }),
          ),
          gap,
          TextFormField(
            key: const Key('rule-name'),
            controller: _name,
            decoration: InputDecoration(labelText: t.ruleName),
            validator: (v) => (v ?? '').trim().isEmpty ? t.required : null,
          ),
          gap,
          TextFormField(
            key: const Key('rule-amount'),
            controller: _amount,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: t.ruleAmount,
              prefixText: 'Rp ',
            ),
            validator: (v) =>
                (v ?? '').trim().isEmpty || (parseAmount(v!) ?? 0) > 0
                ? null
                : t.invalidAmount,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(t.allowOverride),
            value: _override,
            onChanged: (v) => setState(() => _override = v),
          ),
          _picker(
            context,
            _kind == TxKind.transfer ? t.fromAccount : t.account,
            accounts,
            _account,
            (v) => _account = v,
          ),
          gap,
          _picker(
            context,
            _kind == TxKind.transfer ? t.toAccount : t.category,
            others,
            _other,
            (v) => _other = v,
            key: Key('rule-other-${_kind.name}'),
          ),
          gap,
          DropdownButtonFormField<Frequency>(
            initialValue: _frequencyValue,
            decoration: InputDecoration(labelText: t.frequency),
            items: [
              for (final f in Frequency.values)
                DropdownMenuItem(value: f, child: Text(_frequency(context, f))),
            ],
            onChanged: (v) => setState(() => _frequencyValue = v!),
          ),
          if (_frequencyValue == Frequency.custom) ...[
            gap,
            TextFormField(
              controller: _days,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: t.everyDays),
              validator: (v) {
                final n = int.tryParse(v ?? '');
                return n == null || n < 1 || n > 3650 ? t.badDays : null;
              },
            ),
          ],
          if (_frequencyValue != Frequency.once)
            SwitchListTile(
              key: const Key('rule-limit'),
              contentPadding: EdgeInsets.zero,
              title: Text(t.hasLimit),
              value: _limited,
              onChanged: (v) => setState(() => _limited = v),
            ),
          if (_limited && _frequencyValue != Frequency.once)
            TextFormField(
              key: const Key('rule-count'),
              controller: _count,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: t.limitCount),
              validator: (v) {
                final n = int.tryParse(v ?? '');
                return n == null || n < 1 || n > 360 ? t.badCount : null;
              },
            ),
          gap,
          OutlinedButton.icon(
            icon: const Icon(Icons.event),
            label: Text('${t.firstDate}: ${_day(context, isoDate(_first))}'),
            onPressed: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _first,
                firstDate: DateTime(2000),
                lastDate: DateTime(2100),
              );
              if (picked != null) setState(() => _first = picked);
            },
          ),
          if (_message.isNotEmpty) _error(context, _message),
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

class _ConfirmForm extends ConsumerStatefulWidget {
  const _ConfirmForm(this.data, this.rule, this.occurrence);
  final Snapshot data;
  final RecurringRuleRow rule;
  final Occurrence occurrence;

  @override
  ConsumerState<_ConfirmForm> createState() => _ConfirmFormState();
}

class _ConfirmFormState extends ConsumerState<_ConfirmForm> {
  final _form = GlobalKey<FormState>();
  late final _amount = TextEditingController(
    text: '${widget.rule.amount ?? ''}',
  );
  late DateTime _date = ref.read(clockProvider)();
  late String? _account = widget.rule.accountId;
  var _message = '';
  var _saving = false;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(repositoryProvider)
          .confirmOccurrence(
            widget.rule.id,
            widget.occurrence.dueDate,
            date: isoDate(_date),
            amount: parseAmount(_amount.text),
            accountId: _account,
          );
      if (mounted) Navigator.pop(context);
    } on LedgerError catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _message = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final locked = widget.rule.amount != null && !widget.rule.allowOverride;
    return Form(
      key: _form,
      child: Column(
        children: [
          Text(
            widget.rule.name,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const Key('confirm-amount'),
            controller: _amount,
            readOnly: locked,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: t.amount, prefixText: 'Rp '),
            validator: (v) =>
                (parseAmount(v ?? '') ?? 0) > 0 ? null : t.invalidAmount,
          ),
          const SizedBox(height: 12),
          _picker(
            context,
            t.account,
            {
              for (final a in widget.data.accounts)
                a.account.ledgerAccountId: a.account.name,
            },
            _account,
            (v) => _account = v,
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            icon: const Icon(Icons.calendar_today_outlined),
            label: Text('${t.date}: ${_day(context, isoDate(_date))}'),
            onPressed: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _date,
                firstDate: DateTime(2000),
                lastDate: ref.read(clockProvider)(),
              );
              if (picked != null) setState(() => _date = picked);
            },
          ),
          if (_message.isNotEmpty) _error(context, _message),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _save,
              child: Text(
                widget.rule.kind == TxKind.expense
                    ? t.payBill
                    : t.confirmOccurrence,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
