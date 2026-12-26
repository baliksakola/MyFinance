import 'package:drift/drift.dart';
import 'package:fintrack_ledger/fintrack_ledger.dart';
import 'package:uuid/uuid.dart';

import 'database.dart';
import 'repository.dart';

/// [custom] = setiap sekian hari.
enum Frequency { daily, weekly, monthly, yearly, custom }

/// Jadwal ke-[index] (mulai 0). Tanggal yang tidak ada di suatu bulan dipindah
/// ke akhir bulan, lalu kembali ke tanggal asal di bulan berikutnya.
/// Akhir pekan tidak digeser.
String scheduleDate(
  String start,
  Frequency frequency,
  int interval,
  int index,
) {
  final first = DateTime.parse('${start}T00:00:00Z');
  DateTime monthly(int months) {
    final last = DateTime.utc(first.year, first.month + months + 1, 0).day;
    return DateTime.utc(
      first.year,
      first.month + months,
      first.day > last ? last : first.day,
    );
  }

  DateTime days(int count) =>
      DateTime.utc(first.year, first.month, first.day + count);

  final date = switch (frequency) {
    Frequency.daily => days(index),
    Frequency.weekly => days(7 * index),
    Frequency.monthly => monthly(index),
    Frequency.yearly => monthly(12 * index),
    Frequency.custom => days(interval * index),
  };
  return date.toIso8601String().substring(0, 10);
}

class Occurrence {
  const Occurrence(this.dueDate, this.date);

  /// Tanggal asli menurut jadwal; menjadi identitas occurrence.
  final String dueDate;

  /// Tanggal setelah ditunda, atau sama dengan [dueDate].
  final String date;
}

class OccurrenceRecord {
  const OccurrenceRecord(this.row, this.transaction);
  final OccurrenceRow row;
  final TransactionRow? transaction;

  /// Transaksi yang direversal membuat jadwalnya menunggu lagi.
  bool get done =>
      row.skipped ||
      transaction?.status == TxStatus.posted ||
      transaction?.status == TxStatus.replaced;
}

class RecurringStatus {
  const RecurringStatus(this.rule, this.records);
  final RecurringRuleRow rule;

  /// Terbaru lebih dulu.
  final List<OccurrenceRecord> records;

  /// Semua yang sudah jatuh tempo sampai [today] ditambah satu berikutnya,
  /// paling banyak 100, urut tanggal. Kosong jika aturan nonaktif.
  List<Occurrence> pending(String today) {
    if (!rule.isActive) return const [];
    final byDue = {for (final r in records) r.row.dueDate: r};
    final result = <Occurrence>[];
    for (var i = 0; result.length < 100; i++) {
      final due = scheduleDate(
        rule.startDate,
        rule.frequency,
        rule.interval,
        i,
      );
      final record = byDue[due];
      if (record?.done ?? false) continue;
      result.add(Occurrence(due, record?.row.movedTo ?? due));
      if (due.compareTo(today) > 0) break;
    }
    return result..sort((a, b) => a.date.compareTo(b.date));
  }
}

extension LedgerRecurring on LedgerRepository {
  /// Membuat aturan baru, atau mengubah aturan [id]. Transaksi yang sudah
  /// diposting tidak ikut berubah.
  Future<String> saveRule({
    String? id,
    required String name,
    required TxKind kind,
    required String accountId,
    required String otherId,
    required Frequency frequency,
    required String startDate,
    int? amount,
    bool allowOverride = true,
    int interval = 1,
  }) => db.transaction(() async {
    if (name.trim().isEmpty) throw const LedgerError('Nama wajib diisi.');
    if (!const {
      TxKind.income,
      TxKind.expense,
      TxKind.transfer,
    }.contains(kind)) {
      throw const LedgerError('Jenis transaksi rutin tidak didukung.');
    }
    if (accountId == otherId) {
      throw const LedgerError('Rekening asal dan tujuan harus berbeda.');
    }
    if (amount != null) checkAmount(amount);
    if (interval < 1 || interval > 3650) {
      throw const LedgerError('Jarak hari harus 1 sampai 3650.');
    }
    final ruleId = id ?? const Uuid().v4();
    await db
        .into(db.recurringRules)
        .insertOnConflictUpdate(
          RecurringRulesCompanion.insert(
            id: ruleId,
            name: name.trim(),
            kind: kind,
            amount: Value(amount),
            allowOverride: allowOverride,
            accountId: accountId,
            otherId: otherId,
            frequency: frequency,
            interval: interval,
            startDate: startDate,
          ),
        );
    return ruleId;
  });

  Future<void> setRuleActive(String ruleId, bool active) =>
      (db.update(db.recurringRules)..where((r) => r.id.equals(ruleId))).write(
        RecurringRulesCompanion(isActive: Value(active)),
      );

  Future<RecurringStatus> _status(RecurringRuleRow rule) async {
    final query =
        db.select(db.recurringOccurrences).join([
            leftOuterJoin(
              db.transactions,
              db.transactions.id.equalsExp(
                db.recurringOccurrences.transactionId,
              ),
            ),
          ])
          ..where(db.recurringOccurrences.ruleId.equals(rule.id))
          ..orderBy([OrderingTerm.desc(db.recurringOccurrences.dueDate)]);
    return RecurringStatus(rule, [
      for (final r in await query.get())
        OccurrenceRecord(
          r.readTable(db.recurringOccurrences),
          r.readTableOrNull(db.transactions),
        ),
    ]);
  }

  Future<List<RecurringStatus>> recurringStatuses() async {
    final rules = await (db.select(
      db.recurringRules,
    )..orderBy([(r) => OrderingTerm.asc(r.name)])).get();
    return [for (final rule in rules) await _status(rule)];
  }

  /// Aturan aktif yang occurrence [dueDate]-nya masih menunggu.
  Future<(RecurringRuleRow, OccurrenceRecord?)> _open(
    String ruleId,
    String dueDate,
  ) async {
    final rule = await (db.select(
      db.recurringRules,
    )..where((r) => r.id.equals(ruleId))).getSingle();
    if (!rule.isActive) throw const LedgerError('Aturan sudah nonaktif.');
    final record = (await _status(rule)).records
        .where((r) => r.row.dueDate == dueDate)
        .firstOrNull;
    if (record?.done ?? false) {
      throw const LedgerError('Jadwal ini sudah diselesaikan.');
    }
    if (record == null) {
      var i = 0;
      String at() =>
          scheduleDate(rule.startDate, rule.frequency, rule.interval, i);
      while (at().compareTo(dueDate) < 0) {
        i++;
      }
      if (at() != dueDate) {
        throw const LedgerError('Tanggal tidak ada dalam jadwal.');
      }
    }
    return (rule, record);
  }

  Future<void> _record(
    String ruleId,
    String dueDate, {
    String? movedTo,
    bool skipped = false,
    String? transactionId,
  }) => db
      .into(db.recurringOccurrences)
      .insertOnConflictUpdate(
        RecurringOccurrencesCompanion.insert(
          ruleId: ruleId,
          dueDate: dueDate,
          movedTo: Value(movedTo),
          skipped: skipped,
          transactionId: Value(transactionId),
        ),
      );

  /// Konfirmasi pengguna: satu-satunya jalan jadwal menjadi transaksi.
  /// [amount] wajib untuk nominal yang berubah-ubah.
  Future<String> confirmOccurrence(
    String ruleId,
    String dueDate, {
    required String date,
    int? amount,
  }) => db.transaction(() async {
    final (rule, record) = await _open(ruleId, dueDate);
    final fixed = rule.amount;
    final value = amount ?? fixed;
    if (value == null) throw const LedgerError('Isi nominalnya.');
    if (fixed != null && !rule.allowOverride && value != fixed) {
      throw const LedgerError('Nominal aturan ini tidak boleh diubah.');
    }
    final income = rule.kind == TxKind.income;
    final id = await createDraft(
      kind: rule.kind,
      amount: value,
      debitLedgerAccountId: income ? rule.accountId : rule.otherId,
      creditLedgerAccountId: income ? rule.otherId : rule.accountId,
      date: date,
      description: rule.name,
    );
    await post(id);
    await _record(
      ruleId,
      dueDate,
      movedTo: record?.row.movedTo,
      transactionId: id,
    );
    return id;
  });

  Future<void> skipOccurrence(String ruleId, String dueDate) =>
      db.transaction(() async {
        await _open(ruleId, dueDate);
        await _record(ruleId, dueDate, skipped: true);
      });

  Future<void> postponeOccurrence(
    String ruleId,
    String dueDate,
    String newDate,
  ) => db.transaction(() async {
    final (_, record) = await _open(ruleId, dueDate);
    await _record(
      ruleId,
      dueDate,
      movedTo: newDate,
      transactionId: record?.row.transactionId,
    );
  });
}
