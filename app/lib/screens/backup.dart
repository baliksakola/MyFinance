import 'dart:isolate';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:fintrack_data/fintrack_data.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../backup/codec.dart';
import '../backup/providers.dart';
import '../backup/service.dart';
import '../format.dart';
import '../widgets.dart';

class BackupScreen extends ConsumerStatefulWidget {
  const BackupScreen({super.key});

  @override
  ConsumerState<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends ConsumerState<BackupScreen> {
  var _hasPassword = false;
  var _schedule = AutoBackup.off;
  DateTime? _last;
  var _failed = false;
  var _busy = false;
  var _copies = 0;

  BackupService get _service => ref.read(backupServiceProvider);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final service = _service;
    final hasPassword = await service.hasPassword;
    final schedule = await service.schedule;
    final last = await service.lastSuccess;
    final failed = await service.lastFailed;
    final copies = (await service.autoBackups()).length;
    if (!mounted) return;
    setState(() {
      _hasPassword = hasPassword;
      _schedule = schedule;
      _last = last;
      _failed = failed;
      _copies = copies;
    });
  }

  void _show(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    final failed = context.t.backupFailed;
    setState(() => _busy = true);
    try {
      await action();
    } on BackupError {
      if (mounted) _show(context.t.backupWrong);
    } on LedgerError catch (e) {
      _show(e.message);
    } catch (_) {
      _show(failed);
    } finally {
      if (mounted) setState(() => _busy = false);
      await _load();
    }
  }

  Future<String?> _askPassword(String title, {bool isNew = false}) =>
      showDialog<String>(
        context: context,
        builder: (_) => _PasswordDialog(title: title, isNew: isNew),
      );

  Future<void> _setPassword() => _run(() async {
    final password = await _askPassword(context.t.backupPassword, isNew: true);
    if (password == null) return;
    // Penurunan kunci berat; dijalankan di luar thread UI.
    final key = await Isolate.run(() => BackupKey.derive(password));
    await _service.setKey(key);
  });

  Future<void> _save() => _run(() async {
    final t = context.t;
    final bytes = await _service.create();
    final path = await FilePicker.platform.saveFile(
      fileName: _service.fileName(),
      bytes: bytes,
    );
    if (path == null) return;
    await _service.markSaved();
    _show(t.saved);
  });

  Future<void> _restoreFromFile() => _run(() async {
    final picked = await FilePicker.platform.pickFiles(withData: true);
    final bytes = picked?.files.single.bytes;
    if (bytes != null) await _restore(bytes);
  });

  Future<void> _restoreLatest() => _run(() async {
    final files = await _service.autoBackups();
    if (files.isNotEmpty) await _restore(await files.first.readAsBytes());
  });

  Future<void> _restore(Uint8List bytes) async {
    if (!mounted) return;
    final t = context.t;
    final db = _service.db;
    final password = await _askPassword(t.enterBackupPassword);
    if (password == null) return;
    final data = await Isolate.run(() => decodeBackup(bytes, password));
    if (!mounted) return;
    final tables = data['tables'] as Map;
    final created = DateTime.tryParse('${data['createdAt']}');
    final summary = t.restoreSummary(
      created == null
          ? '?'
          : DateFormat.yMMMd(context.localeName).add_Hm().format(created),
      (tables['accounts'] as List).length,
      (tables['transactions'] as List).length,
    );
    if (!await confirm(context, summary)) return;
    await db.importData(data);
    _show(t.restored);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final last = _last;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(t.backup, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        Text(t.backupWarning),
        const SizedBox(height: 16),
        if (_busy) const LinearProgressIndicator(),
        Card(
          child: ListTile(
            leading: Icon(_failed ? Icons.error_outline : Icons.history),
            title: Text(
              _failed
                  ? t.backupFailed
                  : last == null
                  ? t.neverBackedUp
                  : t.lastBackup(
                      DateFormat.yMMMd(context.localeName)
                          .add_Hm()
                          .format(last),
                    ),
            ),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.password),
          title: Text(t.backupPassword),
          onTap: _setPassword,
        ),
        ListTile(
          enabled: _hasPassword,
          leading: const Icon(Icons.save_alt),
          title: Text(t.saveBackup),
          onTap: _save,
        ),
        ListTile(
          leading: const Icon(Icons.restore),
          title: Text(t.restoreFile),
          onTap: _restoreFromFile,
        ),
        const Divider(),
        Text(t.autoBackup, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        SegmentedButton<AutoBackup>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(value: AutoBackup.off, label: Text(t.off)),
            ButtonSegment(value: AutoBackup.daily, label: Text(t.daily)),
            ButtonSegment(value: AutoBackup.weekly, label: Text(t.weekly)),
          ],
          selected: {_schedule},
          onSelectionChanged: _hasPassword
              ? (s) => _run(() async {
                  await _service.setSchedule(s.first);
                  await _service.runIfDue();
                })
              : null,
        ),
        const SizedBox(height: 8),
        Text(t.autoBackupNote),
        if (_copies > 0)
          ListTile(
            leading: const Icon(Icons.settings_backup_restore),
            title: Text(t.restoreLatest(_copies)),
            onTap: _restoreLatest,
          ),
      ],
    );
  }
}

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog({required this.title, required this.isNew});
  final String title;
  final bool isNew;

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _form = GlobalKey<FormState>();
  final _password = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  void _submit() {
    if (_form.currentState!.validate()) {
      Navigator.pop(context, _password.text);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AlertDialog(
      title: Text(widget.title),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _password,
              obscureText: true,
              autofocus: true,
              decoration: InputDecoration(labelText: t.password),
              validator: (v) => (v ?? '').isEmpty
                  ? t.required
                  : widget.isNew && v!.length < minPasswordLength
                  ? t.passwordShort
                  : null,
            ),
            if (widget.isNew) ...[
              const SizedBox(height: 12),
              TextFormField(
                obscureText: true,
                decoration: InputDecoration(labelText: t.repeatPassword),
                validator: (v) =>
                    v == _password.text ? null : t.passwordMismatch,
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t.cancel),
        ),
        FilledButton(onPressed: _submit, child: const Text('OK')),
      ],
    );
  }
}
