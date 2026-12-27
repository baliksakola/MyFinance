import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../format.dart';
import '../providers.dart';
import '../search/filter.dart';
import '../search/filter_form.dart';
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
      );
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
                        onChanged: (v) =>
                            setState(() => _filter = _filter.withQuery(v)),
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
              ],
            ),
          );
        },
      );
    },
  );
}
