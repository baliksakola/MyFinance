import 'dart:io';
import 'dart:typed_data';

import 'package:fintrack_data/fintrack_data.dart';

import '../security/vault.dart';
import 'codec.dart';

enum AutoBackup {
  off(null),
  daily(Duration(days: 1)),
  weekly(Duration(days: 7));

  const AutoBackup(this.every);
  final Duration? every;
}

const keptBackups = 7;

class BackupService {
  BackupService(
    this.db,
    this.store,
    this.directory, {
    DateTime Function()? clock,
  }) : _now = clock ?? DateTime.now;

  final FinTrackDatabase db;
  final SecretStore store;

  /// Folder backup otomatis.
  final Future<Directory> Function() directory;
  final DateTime Function() _now;

  Future<bool> get hasPassword async => await store.read('backupKey') != null;

  Future<void> setKey(BackupKey key) =>
      store.write('backupKey', key.serialize());

  Future<AutoBackup> get schedule async =>
      AutoBackup.values.asNameMap()[await store.read('autoBackup')] ??
      AutoBackup.off;

  Future<void> setSchedule(AutoBackup value) =>
      store.write('autoBackup', value.name);

  Future<DateTime?> get lastSuccess async =>
      DateTime.tryParse(await store.read('lastBackup') ?? '');

  Future<bool> get lastFailed async => await store.read('backupFailed') == '1';

  String fileName() {
    final stamp = _now().toIso8601String().replaceAll(RegExp(r'[:.]'), '-');
    return 'fintrack-$stamp.ftbk';
  }

  Future<Uint8List> create() async {
    final key = BackupKey.parse((await store.read('backupKey'))!);
    final data = await db.exportData();
    data['createdAt'] = _now().toIso8601String();
    return encodeBackup(data, key);
  }

  Future<void> markSaved() async {
    await store.write('lastBackup', _now().toIso8601String());
    await store.delete('backupFailed');
  }

  /// Best-effort: dipanggil saat aplikasi dibuka atau kembali ke depan.
  Future<bool> runIfDue() async {
    final every = (await schedule).every;
    if (every == null || !await hasPassword) return false;
    final last = DateTime.tryParse(await store.read('lastAuto') ?? '');
    if (last != null && _now().difference(last) < every) return false;
    try {
      final folder = await directory();
      await folder.create(recursive: true);
      final name = fileName();
      final part = File('${folder.path}/$name.part');
      await part.writeAsBytes(await create(), flush: true);
      await part.rename('${folder.path}/$name');
      final files = await autoBackups();
      for (final old in files.skip(keptBackups)) {
        await old.delete();
      }
      await store.write('lastAuto', _now().toIso8601String());
      await markSaved();
      return true;
    } catch (_) {
      await store.write('backupFailed', '1');
      return false;
    }
  }

  /// Terbaru lebih dulu.
  Future<List<File>> autoBackups() async {
    final folder = await directory();
    if (!await folder.exists()) return [];
    final files = [
      await for (final f in folder.list())
        if (f is File && f.path.endsWith('.ftbk')) f,
    ];
    return files..sort((a, b) => b.path.compareTo(a.path));
  }
}
