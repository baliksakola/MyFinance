import 'package:fintrack_data/fintrack_data.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../category_style.dart';
import '../default_categories.dart';
import '../format.dart';
import '../providers.dart';
import '../widgets.dart';

class CategoryScreen extends ConsumerStatefulWidget {
  const CategoryScreen({super.key});

  @override
  ConsumerState<CategoryScreen> createState() => _CategoryScreenState();
}

class _CategoryScreenState extends ConsumerState<CategoryScreen> {
  var _type = LedgerType.expense;

  Future<List<CategoryInfo>>? _list;

  // Harus berbadan blok: setState menolak closure yang mengembalikan Future.
  void _reload() {
    setState(() {
      _list = ref.read(repositoryProvider).allCategories();
    });
  }

  Future<void> _edit({CategoryInfo? current, CategoryInfo? parent}) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _NameDialog(
        title: current != null
            ? context.t.renameItem
            : parent != null
            ? '${context.t.addSubcategory}: ${parent.category.name}'
            : context.t.addCategory,
        initial: current?.category.name,
        onSave: (name) {
          final repo = ref.read(repositoryProvider);
          return current == null
              ? repo.addCategory(name, _type, parentId: parent?.category.id)
              : repo.renameCategory(current.category.id, name);
        },
      ),
    );
    if (mounted) _reload();
  }

  Future<void> _style(CategoryInfo c) async {
    final picked = await showDialog<(String?, int?)>(
      context: context,
      builder: (_) => _StyleDialog(c.category),
    );
    if (picked == null) return;
    await ref
        .read(repositoryProvider)
        .setCategoryStyle(c.category.id, icon: picked.$1, color: picked.$2);
    if (mounted) _reload();
  }

  Future<void> _restoreDefaults() async {
    if (!await confirm(context, context.t.restoreDefaultsConfirm)) return;
    if (!mounted) return;
    final names = defaultCategories(context.t);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(repositoryProvider)
          .restoreDefaultCategories(
            income: names.income,
            expense: names.expense,
          );
    } on LedgerError catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
    if (mounted) _reload();
  }

  Future<void> _archive(CategoryInfo c) async {
    final archived = c.category.isArchived;
    if (!archived &&
        !await confirm(context, context.t.archiveCategoryConfirm)) {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(repositoryProvider)
          .setCategoryArchived(c.category.id, !archived);
    } on LedgerError catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    _list ??= ref.read(repositoryProvider).allCategories();

    return FutureBuilder(
      future: _list,
      builder: (context, snapshot) {
        final items = [
          for (final c in snapshot.data ?? const <CategoryInfo>[])
            if (c.type == _type) c,
        ];
        Widget tile(CategoryInfo c) {
          final active = !c.category.isArchived;
          return ListTile(
            contentPadding: EdgeInsets.only(
              left: c.category.parentId == null ? 16 : 40,
              right: 8,
            ),
            leading: IconButton(
              tooltip: t.iconAndColor,
              color: categoryColor(c.category),
              icon: Icon(categoryIcon(c.category, Icons.label_outline)),
              onPressed: active ? () => _style(c) : null,
            ),
            title: Text(c.category.name),
            onTap: active ? () => _edit(current: c) : null,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (active && c.category.parentId == null)
                  IconButton(
                    tooltip: t.addSubcategory,
                    icon: const Icon(Icons.subdirectory_arrow_right),
                    onPressed: () => _edit(parent: c),
                  ),
                IconButton(
                  tooltip: active ? t.archive : t.restoreItem,
                  icon: Icon(
                    active ? Icons.archive_outlined : Icons.unarchive_outlined,
                  ),
                  onPressed: () => _archive(c),
                ),
              ],
            ),
          );
        }

        // Subkategori tepat di bawah induknya.
        final active = [
          for (final c in items)
            if (!c.category.isArchived && c.category.parentId == null) ...[
              c,
              for (final child in items)
                if (!child.category.isArchived &&
                    child.category.parentId == c.category.id)
                  child,
            ],
        ];

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              t.manageCategories,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 12),
            SegmentedButton<LedgerType>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: LedgerType.expense,
                  label: Text(t.expense),
                ),
                ButtonSegment(value: LedgerType.income, label: Text(t.income)),
              ],
              selected: {_type},
              onSelectionChanged: (s) => setState(() => _type = s.first),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              icon: const Icon(Icons.add),
              label: Text(t.addCategory),
              onPressed: () => _edit(),
            ),
            for (final c in active) tile(c),
            if (items.any((c) => c.category.isArchived)) ...[
              const Divider(),
              ListTile(title: Text(t.archived)),
              for (final c in items)
                if (c.category.isArchived) tile(c),
            ],
            const SizedBox(height: 12),
            TextButton.icon(
              icon: const Icon(Icons.restore),
              label: Text(t.restoreDefaults),
              onPressed: _restoreDefaults,
            ),
          ],
        );
      },
    );
  }
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.title, required this.onSave, this.initial});
  final String title;
  final String? initial;
  final Future<void> Function(String) onSave;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _name = TextEditingController(text: widget.initial);
  String? _error;
  var _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    _saving = true;
    try {
      await widget.onSave(_name.text);
      if (mounted) Navigator.pop(context);
    } on LedgerError catch (e) {
      _saving = false;
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      key: const Key('category-name'),
      controller: _name,
      autofocus: true,
      maxLength: 40,
      decoration: InputDecoration(errorText: _error, errorMaxLines: 3),
      onSubmitted: (_) => _save(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
      ),
      FilledButton(onPressed: _save, child: Text(context.t.save)),
    ],
  );
}

/// Mengembalikan (kunci ikon, indeks warna); null berarti dibatalkan.
class _StyleDialog extends StatefulWidget {
  const _StyleDialog(this.category);
  final CategoryRow category;

  @override
  State<_StyleDialog> createState() => _StyleDialogState();
}

class _StyleDialogState extends State<_StyleDialog> {
  late var _icon = widget.category.icon;
  late var _color = widget.category.color;

  @override
  Widget build(BuildContext context) {
    final selected = Theme.of(context).colorScheme.primaryContainer;
    return AlertDialog(
      title: Text(context.t.iconAndColor),
      content: SizedBox(
        width: 300,
        child: SingleChildScrollView(
          child: Column(
            children: [
              Wrap(
                children: [
                  for (final MapEntry(:key, :value) in categoryIcons.entries)
                    IconButton(
                      key: Key('icon-$key'),
                      style: IconButton.styleFrom(
                        backgroundColor: _icon == key ? selected : null,
                      ),
                      icon: Icon(value),
                      onPressed: () => setState(() => _icon = key),
                    ),
                ],
              ),
              const Divider(),
              Wrap(
                children: [
                  for (final (i, color) in categoryColors.indexed)
                    IconButton(
                      key: Key('color-$i'),
                      color: color,
                      icon: Icon(
                        _color == i ? Icons.check_circle : Icons.circle,
                      ),
                      onPressed: () => setState(() => _color = i),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, (null, null)),
          child: Text(context.t.useDefault),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, (_icon, _color)),
          child: Text(context.t.save),
        ),
      ],
    );
  }
}
