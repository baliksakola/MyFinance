import 'package:fintrack_data/fintrack_data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../dashboard/widgets.dart';
import '../format.dart';
import '../providers.dart';

final insightProvider = FutureProvider.autoDispose<SpendingInsight>((ref) {
  // Dihitung ulang setiap kali data berubah.
  ref.watch(snapshotProvider);
  return ref
      .watch(repositoryProvider)
      .spendingInsight(isoDate(ref.watch(clockProvider)()));
});

/// Penanda kategori yang naik; bisa dimatikan pengguna.
final recommendationsProvider = FutureProvider<bool>((ref) async {
  try {
    return await ref.watch(vaultProvider).store.read('insights') != '0';
  } catch (_) {
    return true;
  }
});

String _range(BuildContext context, String start, String end) {
  final format = DateFormat.yMMMd(context.localeName);
  return '${format.format(DateTime.parse(start))} – '
      '${format.format(DateTime.parse(end))}';
}

Widget _increaseRow(BuildContext context, CategoryIncrease c, bool hidden) =>
    amountRow(
      context,
      '${c.name} (+${c.percent}%)',
      '${rupiah(context, c.previous, hidden: hidden)} → '
          '${rupiah(context, c.current, hidden: hidden)}',
    );

/// Ringkasan di beranda; maksimal tiga kategori.
class InsightCard extends ConsumerWidget {
  const InsightCard({super.key, required this.hidden});
  final bool hidden;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t;
    if (ref.watch(recommendationsProvider).valueOrNull != true) {
      return const SizedBox.shrink();
    }
    final data = ref.watch(insightProvider).valueOrNull;
    if (data == null) return const SizedBox.shrink();
    return DashboardCard(
      title: t.insights,
      route: '/insights',
      children: [
        if (!data.hasEnoughData)
          Text(t.insightNoData)
        else if (data.increases.isEmpty)
          Text(t.insightNoIncrease(spendingIncreasePercent))
        else
          for (final c in data.increases.take(3))
            _increaseRow(context, c, hidden),
      ],
    );
  }
}

class InsightScreen extends ConsumerWidget {
  const InsightScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t;
    final hidden = ref.watch(hideAmountsProvider);
    final enabled = ref.watch(recommendationsProvider).valueOrNull ?? true;
    final data = ref.watch(insightProvider).valueOrNull;
    final text = Theme.of(context).textTheme;
    if (data == null) return const Center(child: CircularProgressIndicator());
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(t.insights, style: text.headlineSmall),
        const SizedBox(height: 12),
        DashboardCard(
          title: t.spendingComparison,
          children: [
            amountRow(
              context,
              _range(context, data.start, data.end),
              rupiah(context, data.current, hidden: hidden),
            ),
            amountRow(
              context,
              _range(context, data.previousStart, data.previousEnd),
              rupiah(context, data.previous, hidden: hidden),
            ),
            if (!data.hasEnoughData) Text(t.insightNoData),
          ],
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          title: Text(t.showIncreases),
          value: enabled,
          onChanged: (v) async {
            await ref
                .read(vaultProvider)
                .store
                .write('insights', v ? '1' : '0');
            ref.invalidate(recommendationsProvider);
          },
        ),
        if (enabled && data.hasEnoughData) ...[
          DashboardCard(
            title: t.risingCategories,
            children: [
              if (data.increases.isEmpty)
                Text(t.insightNoIncrease(spendingIncreasePercent))
              else
                for (final c in data.increases)
                  _increaseRow(context, c, hidden),
            ],
          ),
          const SizedBox(height: 8),
          Text(t.insightBasis(spendingIncreasePercent), style: text.bodySmall),
        ],
      ],
    );
  }
}
