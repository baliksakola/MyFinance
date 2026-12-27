import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../format.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: ListTile(
            leading: const Icon(Icons.info_outline),
            title: Text(t.notBackedUp),
          ),
        ),
        const SizedBox(height: 16),
        ListTile(
          leading: const Icon(Icons.lock_outline),
          title: Text(t.security),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.go('/security'),
        ),
        ListTile(
          leading: const Icon(Icons.backup_outlined),
          title: Text(t.backup),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.go('/backup'),
        ),
        ListTile(
          leading: const Icon(Icons.upload_file),
          title: Text(t.importData),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.go('/import'),
        ),
        ListTile(
          leading: const Icon(Icons.pie_chart_outline),
          title: Text(t.budget),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.go('/budget'),
        ),
        ListTile(
          leading: const Icon(Icons.handshake_outlined),
          title: Text(t.debt),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.go('/debt'),
        ),
        ListTile(
          leading: const Icon(Icons.event_repeat_outlined),
          title: Text(t.bills),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.go('/bills'),
        ),
        ListTile(
          leading: const Icon(Icons.notifications_outlined),
          title: Text(t.notifications),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.go('/notifications'),
        ),
        ListTile(
          leading: const Icon(Icons.bar_chart_outlined),
          title: Text(t.reports),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.go('/reports'),
        ),
        ListTile(
          leading: const Icon(Icons.category_outlined),
          title: Text(t.manageCategories),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.go('/categories'),
        ),
        for (final (icon, label) in [(Icons.savings_outlined, t.goals)])
          ListTile(
            enabled: false,
            leading: Icon(icon),
            title: Text(label),
            subtitle: Text(t.comingSoon),
          ),
      ],
    );
  }
}
