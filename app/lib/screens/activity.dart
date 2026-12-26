import 'package:flutter/material.dart';

import '../format.dart';
import '../widgets.dart';

class ActivityScreen extends StatelessWidget {
  const ActivityScreen({super.key});

  @override
  Widget build(BuildContext context) => SnapshotView(
    builder: (context, data) => data.transactions.isEmpty
        ? Center(child: EmptyState(context.t.noTransactions))
        : ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: data.transactions.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, i) =>
                TransactionTile(data.transactions[i], data),
          ),
  );
}
