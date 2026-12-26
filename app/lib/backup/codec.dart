import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import '../security/vault.dart';

/// Format: "FTBK1" | iterasi (4) | salt (16) | nonce (12) | cipher | mac (16).
/// Isi: JSON yang dikompresi gzip, AES-256-GCM.
const _magic = 'FTBK1';
const _header = 5 + 4 + 16;
const minPasswordLength = 8;
const backupIterations = 200000;

class BackupKey {
  const BackupKey(this.bytes, this.salt, this.iterations);
  final List<int> bytes;
  final List<int> salt;
  final int iterations;

  static BackupKey derive(
    String password, {
    List<int>? salt,
    int iterations = backupIterations,
  }) {
    final random = Random.secure();
    salt ??= [for (var i = 0; i < 16; i++) random.nextInt(256)];
    return BackupKey(
      pbkdf2(utf8.encode(password), salt, iterations),
      salt,
      iterations,
    );
  }

  String serialize() =>
      '$iterations:${base64Encode(salt)}:${base64Encode(bytes)}';

  static BackupKey parse(String text) {
    final parts = text.split(':');
    return BackupKey(
      base64Decode(parts[2]),
      base64Decode(parts[1]),
      int.parse(parts[0]),
    );
  }
}

class BackupError implements Exception {
  const BackupError();
}

Future<Uint8List> encodeBackup(Map<String, Object?> data, BackupKey key) async {
  final box = await AesGcm.with256bits().encrypt(
    gzip.encode(utf8.encode(jsonEncode(data))),
    secretKey: SecretKey(key.bytes),
  );
  return Uint8List.fromList([
    ...ascii.encode(_magic),
    ...(ByteData(4)..setUint32(0, key.iterations)).buffer.asUint8List(),
    ...key.salt,
    ...box.concatenation(),
  ]);
}

/// Melempar [BackupError] jika sandi salah atau file rusak.
Future<Map<String, Object?>> decodeBackup(
  Uint8List file,
  String password,
) async {
  try {
    if (file.length < _header + 28 ||
        ascii.decode(file.sublist(0, 5)) != _magic) {
      throw const BackupError();
    }
    final iterations = ByteData.sublistView(file, 5, 9).getUint32(0);
    if (iterations < 1 || iterations > 2000000) throw const BackupError();
    final key = BackupKey.derive(
      password,
      salt: file.sublist(9, _header),
      iterations: iterations,
    );
    final clear = await AesGcm.with256bits().decrypt(
      SecretBox.fromConcatenation(
        file.sublist(_header),
        nonceLength: 12,
        macLength: 16,
      ),
      secretKey: SecretKey(key.bytes),
    );
    return jsonDecode(utf8.decode(gzip.decode(clear))) as Map<String, Object?>;
  } catch (_) {
    throw const BackupError();
  }
}

// Fungsi tingkat atas agar isolate hanya membawa argumennya, bukan state UI.
Future<BackupKey> deriveKeyInBackground(String password) =>
    Isolate.run(() => BackupKey.derive(password));

Future<Map<String, Object?>> decodeInBackground(
  Uint8List file,
  String password,
) => Isolate.run(() => decodeBackup(file, password));
