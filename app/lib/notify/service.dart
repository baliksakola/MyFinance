import 'package:fintrack_data/fintrack_data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../format.dart';
import '../l10n/gen/app_localizations.dart';
import '../providers.dart';
import '../security/vault.dart';
import 'notifier.dart';
import 'planner.dart';

final notifierProvider = Provider<LocalNotifier>((ref) => DeviceNotifier());

/// Dinaikkan saat pengaturan berubah agar jadwal disusun ulang.
final notifyRevisionProvider = StateProvider<int>((ref) => 0);

Future<NotifySettings> loadNotifySettings(SecretStore store) async =>
    NotifySettings.decode(await store.read('notify'));

/// Menyusun ulang jadwal dan mengirim peringatan anggaran yang baru.
Future<void> syncNotifications(
  LocalNotifier notifier,
  SecretStore store,
  Snapshot data,
  DateTime now,
  AppLocalizations t,
) async {
  final settings = await loadNotifySettings(store);
  await notifier.replaceScheduled(planReminders(data, settings, now, t));
  final sent = {...?(await store.read('notified'))?.split(',')};
  var changed = false;
  for (final alert in budgetAlerts(data, settings, now, t)) {
    if (!sent.add(alert.key)) continue;
    changed = true;
    // ID di atas jangkauan jadwal.
    await notifier.showNow(1000 + sent.length, alert.title, alert.body);
  }
  if (changed) await store.write('notified', sent.join(','));
}

class NotificationRunner extends ConsumerStatefulWidget {
  const NotificationRunner({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<NotificationRunner> createState() => _NotificationRunnerState();
}

class _NotificationRunnerState extends ConsumerState<NotificationRunner>
    with WidgetsBindingObserver {
  Future<void> _queue = Future.value();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ref.listenManual(snapshotProvider, (_, __) => _sync());
    ref.listenManual(notifyRevisionProvider, (_, __) => _sync());
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _sync();
  }

  /// Dijalankan berurutan agar dua penyusunan tidak saling menimpa.
  void _sync() {
    _queue = _queue.then((_) async {
      if (!mounted) return;
      final data = ref.read(snapshotProvider).valueOrNull;
      if (data == null) return;
      try {
        await syncNotifications(
          ref.read(notifierProvider),
          ref.read(vaultProvider).store,
          data,
          ref.read(clockProvider)(),
          context.t,
        );
      } catch (e) {
        // Notifikasi gagal tidak boleh mengganggu aplikasi.
        debugPrint('Notifikasi gagal: $e');
      }
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
