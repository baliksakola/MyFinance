import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../format.dart';
import '../notify/planner.dart';
import '../notify/service.dart';
import '../providers.dart';

class NotificationScreen extends ConsumerStatefulWidget {
  const NotificationScreen({super.key});

  @override
  ConsumerState<NotificationScreen> createState() => _NotificationScreenState();
}

class _NotificationScreenState extends ConsumerState<NotificationScreen> {
  NotifySettings? _settings;

  @override
  void initState() {
    super.initState();
    loadNotifySettings(ref.read(vaultProvider).store).then((s) {
      if (mounted) setState(() => _settings = s);
    });
  }

  Future<void> _save(NotifySettings next, {bool enabling = false}) async {
    final messenger = ScaffoldMessenger.of(context);
    final denied = context.t.notifyDenied;
    if (enabling && !await ref.read(notifierProvider).requestPermission()) {
      messenger.showSnackBar(SnackBar(content: Text(denied)));
      return;
    }
    if (!mounted) return;
    await ref.read(vaultProvider).store.write('notify', next.encode());
    if (!mounted) return;
    setState(() => _settings = next);
    ref.read(notifyRevisionProvider.notifier).state++;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final s = _settings;
    if (s == null) return const Center(child: CircularProgressIndicator());

    Widget toggle(
      String label,
      bool value,
      NotifySettings Function(bool) set,
    ) => SwitchListTile(
      title: Text(label),
      value: value,
      onChanged: (v) => _save(set(v), enabling: v),
    );

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(t.notifications, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 12),
        toggle(t.bills, s.bills, (v) => s.copyWith(bills: v)),
        toggle(t.debt, s.debts, (v) => s.copyWith(debts: v)),
        toggle(t.budget, s.budgets, (v) => s.copyWith(budgets: v)),
        const Divider(),
        ListTile(
          title: Text(t.remindDays),
          trailing: DropdownButton<int>(
            value: s.daysBefore,
            items: [
              for (final d in const [0, 1, 3, 7])
                DropdownMenuItem(
                  value: d,
                  child: Text(d == 0 ? t.sameDay : 'H-$d'),
                ),
            ],
            onChanged: (v) => _save(s.copyWith(daysBefore: v)),
          ),
        ),
        ListTile(
          title: Text(t.remindTime),
          trailing: Text(
            TimeOfDay(hour: s.hour, minute: s.minute).format(context),
          ),
          onTap: () async {
            final picked = await showTimePicker(
              context: context,
              initialTime: TimeOfDay(hour: s.hour, minute: s.minute),
            );
            if (picked != null) {
              await _save(s.copyWith(hour: picked.hour, minute: picked.minute));
            }
          },
        ),
        SwitchListTile(
          title: Text(t.notifyDetails),
          subtitle: Text(t.notifyDetailsHint),
          value: s.details,
          onChanged: (v) => _save(s.copyWith(details: v)),
        ),
        const SizedBox(height: 8),
        Text(t.notifyHint, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}
