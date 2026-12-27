import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../export/complete_archive.dart';
import '../format.dart';
import '../providers.dart';
import '../widgets.dart';

class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
          leading: const Icon(Icons.lightbulb_outline),
          title: Text(t.insights),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.go('/insights'),
        ),
        ListTile(
          leading: const Icon(Icons.category_outlined),
          title: Text(t.manageCategories),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.go('/categories'),
        ),
        ListTile(
          leading: const Icon(Icons.folder_zip_outlined),
          title: Text(t.completeArchive),
          subtitle: Text(t.completeArchiveHint),
          onTap: () => _saveArchive(context, ref),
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

Future<void> _saveArchive(BuildContext context, WidgetRef ref) async {
  final t = context.t;
  final messenger = ScaffoldMessenger.of(context);
  final db = ref.read(repositoryProvider).db;
  final today = isoDate(ref.read(clockProvider)());
  if (!await confirm(context, t.exportWarning)) return;
  try {
    final path = await FilePicker.platform.saveFile(
      fileName: 'fintrack-arsip-$today.zip',
      bytes: await writeArchive(db),
    );
    if (path != null) messenger.showSnackBar(SnackBar(content: Text(t.saved)));
  } catch (e) {
    debugPrint('Arsip gagal: $e');
    messenger.showSnackBar(SnackBar(content: Text(t.failed)));
  }
}
