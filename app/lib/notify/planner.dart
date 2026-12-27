import 'dart:convert';

import 'package:fintrack_data/fintrack_data.dart';
import 'package:intl/intl.dart';

import '../format.dart';
import '../l10n/gen/app_localizations.dart';

class NotifySettings {
  const NotifySettings({
    this.bills = false,
    this.debts = false,
    this.budgets = false,
    this.details = false,
    this.daysBefore = 1,
    this.hour = 9,
    this.minute = 0,
  });

  final bool bills;
  final bool debts;
  final bool budgets;

  /// Tampilkan nama dan nominal. Bawaan mati karena tampil di layar kunci.
  final bool details;
  final int daysBefore;
  final int hour;
  final int minute;

  bool get any => bills || debts || budgets;

  NotifySettings copyWith({
    bool? bills,
    bool? debts,
    bool? budgets,
    bool? details,
    int? daysBefore,
    int? hour,
    int? minute,
  }) => NotifySettings(
    bills: bills ?? this.bills,
    debts: debts ?? this.debts,
    budgets: budgets ?? this.budgets,
    details: details ?? this.details,
    daysBefore: daysBefore ?? this.daysBefore,
    hour: hour ?? this.hour,
    minute: minute ?? this.minute,
  );

  String encode() => jsonEncode({
    'bills': bills,
    'debts': debts,
    'budgets': budgets,
    'details': details,
    'daysBefore': daysBefore,
    'hour': hour,
    'minute': minute,
  });

  static NotifySettings decode(String? text) {
    if (text == null) return const NotifySettings();
    final m = jsonDecode(text) as Map<String, Object?>;
    return NotifySettings(
      bills: m['bills'] == true,
      debts: m['debts'] == true,
      budgets: m['budgets'] == true,
      details: m['details'] == true,
      daysBefore: m['daysBefore'] as int? ?? 1,
      hour: m['hour'] as int? ?? 9,
      minute: m['minute'] as int? ?? 0,
    );
  }
}

class Reminder {
  const Reminder(this.at, this.title, this.body);
  final DateTime at;
  final String title;
  final String body;
}

class BudgetAlert {
  const BudgetAlert(this.key, this.title, this.body);

  /// Satu anggaran hanya diberitahukan sekali per tingkat.
  final String key;
  final String title;
  final String body;
}

/// iOS menyimpan paling banyak 64 notifikasi terjadwal.
const maxScheduled = 40;

/// Pengingat tagihan dan utang untuk 90 hari ke depan, terdekat lebih dulu.
List<Reminder> planReminders(
  Snapshot data,
  NotifySettings settings,
  DateTime now,
  AppLocalizations t,
) {
  final horizon = isoDate(DateTime(now.year, now.month, now.day + 90));
  final number = NumberFormat.decimalPattern(t.localeName);
  final result = <Reminder>[];

  void add(
    String date,
    String title,
    String generic,
    String name,
    int? amount, {
    bool sameDay = false,
  }) {
    final due = DateTime.parse(date);
    final at = DateTime(
      due.year,
      due.month,
      due.day - settings.daysBefore,
      settings.hour,
      settings.minute,
    );
    if (date.compareTo(horizon) > 0) return;
    final detail = [
      name,
      DateFormat.MMMd(t.localeName).format(due),
      if (amount != null) 'Rp${number.format(amount)}',
    ].join(' · ');
    final body = settings.details ? detail : generic;
    if (at.isAfter(now)) result.add(Reminder(at, title, body));
    // Tagihan diingatkan sekali lagi pada hari jatuh temponya.
    final onDue = DateTime(
      due.year,
      due.month,
      due.day,
      settings.hour,
      settings.minute,
    );
    if (sameDay && settings.daysBefore > 0 && onDue.isAfter(now)) {
      result.add(Reminder(onDue, title, body));
    }
  }

  if (settings.bills) {
    for (final s in data.recurring) {
      for (final o in s.pending(horizon)) {
        add(
          o.date,
          t.notifyBillTitle,
          t.notifyBill,
          s.rule.name,
          s.rule.amount,
          sameDay: true,
        );
      }
    }
  }
  if (settings.debts) {
    for (final s in data.debts) {
      var covered = s.paid;
      for (final item in s.plan) {
        final left = item.amount - covered;
        covered = covered > item.amount ? covered - item.amount : 0;
        if (left <= 0 || s.remaining <= 0) continue;
        final owe = s.debt.type == DebtType.debt;
        add(
          item.date,
          owe ? t.notifyDebtTitle : t.notifyReceivableTitle,
          t.notifyDebt,
          s.debt.party,
          left < item.amount ? left : item.amount,
        );
      }
    }
  }
  result.sort((a, b) => a.at.compareTo(b.at));
  return result.take(maxScheduled).toList();
}

/// Anggaran yang sedang berjalan dan hampir habis atau terlampaui.
List<BudgetAlert> budgetAlerts(
  Snapshot data,
  NotifySettings settings,
  DateTime now,
  AppLocalizations t,
) {
  if (!settings.budgets) return const [];
  final today = isoDate(now);
  return [
    for (final b in data.budgets)
      if (b.budget.startDate.compareTo(today) <= 0 &&
          b.budget.endDate.compareTo(today) >= 0 &&
          (b.near || b.over))
        BudgetAlert(
          '${b.budget.id}:${b.over ? 'over' : 'near'}',
          b.over ? t.notifyOverTitle : t.notifyNearTitle,
          settings.details
              ? '${b.name ?? t.budget} · ${b.percent}%'
              : t.notifyBudget,
        ),
  ];
}
