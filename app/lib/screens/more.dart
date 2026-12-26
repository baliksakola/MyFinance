import 'package:flutter/material.dart';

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
            title: Text(t.notEncrypted),
          ),
        ),
        const SizedBox(height: 16),
        for (final (icon, label) in [
          (Icons.pie_chart_outline, t.budget),
          (Icons.handshake_outlined, t.debt),
          (Icons.savings_outlined, t.goals),
          (Icons.event_repeat_outlined, t.bills),
          (Icons.bar_chart_outlined, t.reports),
          (Icons.lock_outline, t.security),
          (Icons.backup_outlined, t.backup),
        ])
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
