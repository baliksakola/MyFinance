import 'package:fintrack_data/fintrack_data.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../default_account.dart';
import '../format.dart';
import '../providers.dart';
import '../widgets.dart';

/// Quick Mode: nominal, jenis, kategori, rekening, lalu draft atau posting.
final _templatesProvider = StreamProvider.autoDispose<List<TemplateRow>>(
  (ref) => ref.watch(repositoryProvider).watchTemplates(),
);

class AddScreen extends ConsumerStatefulWidget {
  const AddScreen({super.key});

  @override
  ConsumerState<AddScreen> createState() => _AddScreenState();
}

class _AddScreenState extends ConsumerState<AddScreen> {
  final _form = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _description = TextEditingController();
  final _tags = TextEditingController();
  var _kind = TxKind.expense;
  String? _account;
  String? _other;
  DateTime? _date;
  var _saving = false;

  /// Dinaikkan agar pilihan dibangun ulang setelah template diterapkan.
  var _version = 0;

  void _apply(TemplateRow t) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _kind = t.kind;
      _account = t.accountId;
      _other = t.otherId;
      _amount.text = t.amount?.toString() ?? '';
      _description.text = t.description;
      _date = null;
      _version++;
    });
  }

  Future<void> _saveTemplate() async {
    var name = _description.text.trim();
    final picked = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(context.t.saveFavorite),
        content: TextFormField(
          key: const Key('template-name'),
          initialValue: name,
          autofocus: true,
          maxLength: 30,
          decoration: InputDecoration(labelText: context.t.templateName),
          onChanged: (v) => name = v,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(context.t.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, name.trim()),
            child: Text(context.t.save),
          ),
        ],
      ),
    );
    if (picked == null || picked.isEmpty || !mounted) return;
    await ref
        .read(repositoryProvider)
        .saveTemplate(
          name: picked,
          kind: _kind,
          amount: switch (parseAmount(_amount.text)) {
            final value? when value > 0 => value,
            _ => null,
          },
          accountId: _account,
          otherId: _other,
          description: _description.text,
        );
  }

  @override
  void dispose() {
    _amount.dispose();
    _description.dispose();
    _tags.dispose();
    super.dispose();
  }

  Future<void> _save({required bool post}) async {
    if (_saving || !_form.currentState!.validate()) return;
    final t = context.t;
    final messenger = ScaffoldMessenger.of(context);
    if (post && !await confirm(context, t.confirmPost)) return;
    if (!mounted) return;
    setState(() => _saving = true);
    final repo = ref.read(repositoryProvider);
    try {
      // Draft dan posting dalam satu transaksi agar tidak setengah jadi.
      await repo.db.transaction(() async {
        final id = await repo.createDraft(
          kind: _kind,
          amount: parseAmount(_amount.text)!,
          debitLedgerAccountId: _kind == TxKind.income ? _account! : _other!,
          creditLedgerAccountId: _kind == TxKind.income ? _other! : _account!,
          date: isoDate(_date ?? ref.read(clockProvider)()),
          // Jam hanya diketahui untuk transaksi hari ini.
          time: _date == null
              ? DateFormat('HH:mm', 'en').format(ref.read(clockProvider)())
              : null,
          description: _description.text.trim(),
        );
        await repo.setTags(id, parseTags(_tags.text));
        if (post) await repo.post(id);
      });
      messenger.showSnackBar(SnackBar(content: Text(t.saved)));
      _amount.clear();
      _description.clear();
      _tags.clear();
    } on LedgerError catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('${t.failed}: ${e.message}')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return SnapshotView(
      builder: (context, data) {
        if (data.accounts.isEmpty) {
          return Center(child: EmptyState(t.noAccounts));
        }
        final accounts = {
          for (final a in data.accounts)
            a.account.ledgerAccountId: a.account.name,
        };
        final type = _kind == TxKind.income
            ? LedgerType.income
            : LedgerType.expense;
        final others = _kind == TxKind.transfer
            ? accounts
            : {
                for (final c in data.categories)
                  if (c.type == type)
                    c.category.ledgerAccountId: c.category.name,
              };

        final preferred = ref.watch(defaultAccountProvider).valueOrNull;
        if (_account == null && accounts.containsKey(preferred)) {
          _account = preferred;
        }

        final usedTags = {for (final names in data.tags.values) ...names};

        final templates = ref.watch(_templatesProvider).valueOrNull ?? const [];

        Widget picker(
          String label,
          Map<String, String> options,
          String? value,
          ValueChanged<String?> onChanged, {
          Key? key,
          String? Function(String?)? validator,
        }) => DropdownButtonFormField<String>(
          key: key,
          initialValue: options.containsKey(value) ? value : null,
          decoration: InputDecoration(labelText: label),
          items: [
            for (final e in options.entries)
              DropdownMenuItem(value: e.key, child: Text(e.value)),
          ],
          onChanged: onChanged,
          validator: validator ?? (v) => v == null ? t.required : null,
        );

        return Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (templates.isNotEmpty) ...[
                Wrap(
                  spacing: 8,
                  children: [
                    for (final template in templates)
                      InputChip(
                        avatar: const Icon(Icons.star_outline),
                        label: Text(template.name),
                        onPressed: () => _apply(template),
                        onDeleted: () async {
                          if (await confirm(context, t.deleteTemplate)) {
                            await ref
                                .read(repositoryProvider)
                                .deleteTemplate(template.id);
                          }
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
              SegmentedButton<TxKind>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(value: TxKind.expense, label: Text(t.expense)),
                  ButtonSegment(value: TxKind.income, label: Text(t.income)),
                  ButtonSegment(
                    value: TxKind.transfer,
                    label: Text(t.transfer),
                  ),
                ],
                selected: {_kind},
                onSelectionChanged: (s) => setState(() {
                  _kind = s.first;
                  _other = null;
                }),
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const Key('amount'),
                controller: _amount,
                keyboardType: TextInputType.number,
                style: Theme.of(context).textTheme.headlineMedium,
                decoration: InputDecoration(
                  labelText: t.amount,
                  prefixText: 'Rp ',
                ),
                validator: (v) =>
                    (parseAmount(v ?? '') ?? 0) > 0 ? null : t.invalidAmount,
              ),
              const SizedBox(height: 12),
              // Dibangun ulang saat rekening default selesai dimuat.
              KeyedSubtree(
                key: ValueKey((preferred, _version)),
                child: picker(
                  _kind == TxKind.transfer ? t.fromAccount : t.account,
                  accounts,
                  _account,
                  (v) => setState(() => _account = v),
                  key: const Key('account'),
                ),
              ),
              const SizedBox(height: 12),
              KeyedSubtree(
                key: ValueKey(_version),
                child: picker(
                  _kind == TxKind.transfer ? t.toAccount : t.category,
                  others,
                  _other,
                  (v) => setState(() => _other = v),
                  key: Key('other-${_kind.name}'),
                  validator: (v) => v == null
                      ? t.required
                      : v == _account
                      ? t.sameAccount
                      : null,
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                icon: const Icon(Icons.calendar_today_outlined),
                label: Text(
                  '${t.date}: '
                  '${DateFormat.yMMMd(context.localeName).format(_date ?? ref.read(clockProvider)())}',
                ),
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _date ?? ref.read(clockProvider)(),
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                  );
                  if (picked != null) setState(() => _date = picked);
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _description,
                decoration: InputDecoration(labelText: t.description),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('tags'),
                controller: _tags,
                decoration: InputDecoration(
                  labelText: t.tags,
                  hintText: t.tagsHint,
                ),
                validator: (v) {
                  final names = parseTags(v ?? '');
                  return names.length > maxTags ||
                          names.any((n) => n.length > maxTagLength)
                      ? t.badTags
                      : null;
                },
              ),
              if (usedTags.isNotEmpty)
                Wrap(
                  spacing: 8,
                  children: [
                    for (final tag in usedTags.take(8))
                      ActionChip(
                        label: Text('#$tag'),
                        onPressed: () =>
                            _tags.text = parseTags('${_tags.text},$tag')
                                .join(', '),
                      ),
                  ],
                ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => _save(post: true),
                child: Text(t.post),
              ),
              TextButton(
                onPressed: () => _save(post: false),
                child: Text(t.saveDraft),
              ),
              TextButton.icon(
                icon: const Icon(Icons.star_outline),
                label: Text(t.saveFavorite),
                onPressed: _saveTemplate,
              ),
            ],
          ),
        );
      },
    );
  }
}
