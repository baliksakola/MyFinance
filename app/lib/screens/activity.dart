import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../format.dart';
import '../providers.dart';
import '../search/filter.dart';
import '../search/filter_form.dart';
import '../search/saved.dart';
import '../widgets.dart';

class ActivityScreen extends ConsumerStatefulWidget {
  const ActivityScreen({super.key});

  @override
  ConsumerState<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends ConsumerState<ActivityScreen> {
  final _query = TextEditingController();
  var _filter = const TxFilter();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _apply(TxFilter filter) {
    _query.text = filter.query;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _filter = filter);
  }

  Future<void> _save() async {
    var name = '';
    final picked = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(context.t.saveFilter),
        content: TextField(
          key: const Key('filter-name'),
          autofocus: true,
          maxLength: 30,
          decoration: InputDecoration(labelText: context.t.filterName),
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
    await ref.read(searchMemoryProvider.notifier).save(picked, _filter);
  }

  @override
  Widget build(BuildContext context) => SnapshotView(
    builder: (context, data) {
      final t = context.t;
      if (data.transactions.isEmpty) {
        return Center(child: EmptyState(t.noTransactions));
      }
      final found = filterTransactions(
        data.transactions,
        data.names,
        _filter,
        ref.watch(clockProvider)(),
        families: data.families,
        tags: data.tags,
      );
      final memory = ref.watch(searchMemoryProvider);
      final notifier = ref.read(searchMemoryProvider.notifier);
      final active = _filter.count > 0 || _filter.query.trim().isNotEmpty;
      return ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: found.length + 1,
        itemBuilder: (context, i) {
          if (i > 0) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: TransactionTile(found[i - 1], data),
            );
          }
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('search'),
                        controller: _query,
                        decoration: InputDecoration(
                          hintText: t.searchHint,
                          prefixIcon: const Icon(Icons.search),
                        ),
                        textInputAction: TextInputAction.search,
                        onChanged: (v) =>
                            setState(() => _filter = _filter.withQuery(v)),
                        onSubmitted: notifier.remember,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Badge(
                      isLabelVisible: _filter.count > 0,
                      label: Text('${_filter.count}'),
                      child: IconButton.filledTonal(
                        tooltip: t.filter,
                        icon: const Icon(Icons.tune),
                        onPressed: () async {
                          final next = await showFilterSheet(
                            context,
                            data,
                            _filter,
                          );
                          if (next != null && mounted) {
                            setState(() => _filter = next);
                          }
                        },
                      ),
                    ),
                  ],
                ),
                if (_filter.count > 0 || _filter.query.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    found.isEmpty ? t.noResults : t.resultCount(found.length),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
                if (memory.filters.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final (:name, :filter) in memory.filters)
                        InputChip(
                          avatar: const Icon(Icons.bookmark_outline),
                          label: Text(name),
                          onPressed: () => _apply(filter),
                          onDeleted: () => notifier.remove(name),
                        ),
                    ],
                  ),
                ],
                if (!active && memory.history.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      for (final q in memory.history)
                        ActionChip(
                          avatar: const Icon(Icons.history),
                          label: Text(q),
                          onPressed: () => _apply(_filter.withQuery(q)),
                        ),
                      TextButton(
                        onPressed: notifier.clearHistory,
                        child: Text(t.clearHistory),
                      ),
                    ],
                  ),
                ],
                if (active)
                  TextButton.icon(
                    icon: const Icon(Icons.bookmark_add_outlined),
                    label: Text(t.saveFilter),
                    onPressed: _save,
                  ),
              ],
            ),
          );
        },
      );
    },
  );
}
