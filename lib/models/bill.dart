import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

enum BillCategory {
  rent('rent', 'Aluguel', Icons.home_rounded),
  electricity('electricity', 'Luz', Icons.bolt_rounded),
  water('water', 'Água', Icons.water_drop_rounded),
  internet('internet', 'Internet', Icons.wifi_rounded),
  gas('gas', 'Gás', Icons.local_fire_department_rounded),
  phone('phone', 'Telefone', Icons.smartphone_rounded),
  condo('condo', 'Condomínio', Icons.apartment_rounded),
  other('other', 'Outra', Icons.receipt_long_rounded);

  const BillCategory(this.key, this.label, this.icon);

  final String key;
  final String label;
  final IconData icon;

  static BillCategory fromKey(String? raw) {
    for (final c in BillCategory.values) {
      if (c.key == raw) {
        return c;
      }
    }
    return BillCategory.other;
  }
}

class Bill {
  const Bill({
    required this.id,
    required this.name,
    required this.category,
    required this.amountCents,
    required this.dueDay,
    this.invoiceOpenDay = 0,
    this.assigneeUid = '',
    this.autoDeduct = false,
    this.paidWeek = 0,
    this.isVariable = false,
    this.amountInputDay = 0,
    this.isInstallment = false,
    this.isGoal = false,
    this.goalMonths = 0,
    this.totalDebtCents = 0,
    this.downPaymentCents = 0,
    this.paidInstallmentsCents = 0,
    this.paidMonths = const <String>[],
    this.monthlyAmounts = const <String, int>{},
    this.createdBy = '',
  });

  final String id;
  final String name;
  final BillCategory category;
  final int amountCents;
  final int dueDay;

  /// Optional day of month (1..31) when the invoice opens and can already be paid.
  /// 0 = not set (defaults to paying on [dueDay]).
  final int invoiceOpenDay;

  /// Empty = shared by the whole family (split proportionally to income).
  final String assigneeUid;

  /// When true, the amount is discounted automatically from the income of
  /// [assigneeUid] (that person pays it directly and never receives the money).
  final bool autoDeduct;

  /// 0 = derive from [dueDay]; 1..4 = week of the month it is paid (4 = last).
  final int paidWeek;

  /// True when the bill amount changes every month (e.g. electricity, water).
  final bool isVariable;

  /// Day of month (1..31) when the user gets notified to inform the variable amount.
  final int amountInputDay;

  /// True for an installment purchase / debt (e.g. PS5 of R$ 4.400 with R$ 1.000 down).
  final bool isInstallment;

  /// True for a future purchase goal where the user saves over [goalMonths] (1..10).
  final bool isGoal;
  final int goalMonths;
  final int totalDebtCents;
  final int downPaymentCents;
  final int paidInstallmentsCents;

  /// Month keys (`YYYY-MM`) in which this bill has already been paid.
  final List<String> paidMonths;

  /// Historical confirmed amounts by month (`YYYY-MM -> amountCents`) for variable bills.
  final Map<String, int> monthlyAmounts;
  final String createdBy;

  /// Average of the last [maxMonths] positive historical amounts for variable bills.
  /// Falls back to [amountCents] when no history exists yet.
  int averageVariableAmountCents({int maxMonths = 6}) {
    if (!isVariable || monthlyAmounts.isEmpty) {
      return max(0, amountCents);
    }
    final keys = monthlyAmounts.keys
        .where((k) => (monthlyAmounts[k] ?? 0) > 0)
        .toList()
      ..sort((a, b) => b.compareTo(a));
    if (keys.isEmpty) {
      return max(0, amountCents);
    }
    final sample = keys.take(maxMonths).toList();
    final sum = sample.fold<int>(0, (acc, k) => acc + monthlyAmounts[k]!);
    return (sum / sample.length).round();
  }

  static String monthKey(int year, int month) =>
      '$year-${month.toString().padLeft(2, '0')}';

  bool isPaidFor(int year, int month) =>
      paidMonths.contains(monthKey(year, month));

  String get linkedBoxId => 'bill_$id';

  /// Remaining debt for an installment purchase or remaining amount to save for a goal.
  int get remainingDebtCents {
    if (!isInstallment && !isGoal) {
      return 0;
    }
    return max(0, totalDebtCents - downPaymentCents - paidInstallmentsCents);
  }

  bool get isInstallmentPaidOff =>
      (isInstallment || isGoal) && remainingDebtCents <= 0;

  /// Number of monthly installments / saving months remaining.
  int get remainingInstallmentsCount {
    if ((!isInstallment && !isGoal) ||
        remainingDebtCents <= 0 ||
        amountCents <= 0) {
      return 0;
    }
    return (remainingDebtCents / amountCents).ceil();
  }

  /// Effective amount due in the current month (capped by remaining debt on final parcel).
  int get effectiveMonthlyAmountCents {
    if (!isInstallment && !isGoal) {
      return max(0, amountCents);
    }
    return min(max(0, amountCents), remainingDebtCents);
  }

  /// Whether there is still another installment/month after this month's payment.
  bool get hasNextMonthInstallment {
    if (!isInstallment && !isGoal) {
      return true;
    }
    return remainingDebtCents > effectiveMonthlyAmountCents;
  }

  bool get isShared => assigneeUid.isEmpty;

  /// Week (1..4) used by the planner. Days 22+ all belong to week 4.
  int get effectiveWeek => paidWeek > 0 ? paidWeek : weekOfDay(dueDay);

  static int weekOfDay(int day) => min(4, ((day - 1) ~/ 7) + 1);

  static String weekLabel(int week) {
    if (week >= 4) {
      return 'Última semana';
    }
    return '$weekª semana';
  }

  DateTime nextDueDate(DateTime now) {
    DateTime candidate(int year, int month) {
      final lastDay = DateTime(year, month + 1, 0).day;
      return DateTime(year, month, min(dueDay, lastDay));
    }

    final today = DateTime(now.year, now.month, now.day);
    final thisMonth = candidate(now.year, now.month);
    if (!thisMonth.isBefore(today)) {
      return thisMonth;
    }
    return candidate(now.year, now.month + 1);
  }

  Bill copyWith({
    String? id,
    String? name,
    BillCategory? category,
    int? amountCents,
    int? dueDay,
    int? invoiceOpenDay,
    String? assigneeUid,
    bool? autoDeduct,
    int? paidWeek,
    bool? isVariable,
    int? amountInputDay,
    bool? isInstallment,
    bool? isGoal,
    int? goalMonths,
    int? totalDebtCents,
    int? downPaymentCents,
    int? paidInstallmentsCents,
    List<String>? paidMonths,
    Map<String, int>? monthlyAmounts,
    String? createdBy,
  }) {
    return Bill(
      id: id ?? this.id,
      name: name ?? this.name,
      category: category ?? this.category,
      amountCents: amountCents ?? this.amountCents,
      dueDay: dueDay ?? this.dueDay,
      invoiceOpenDay: invoiceOpenDay ?? this.invoiceOpenDay,
      assigneeUid: assigneeUid ?? this.assigneeUid,
      autoDeduct: autoDeduct ?? this.autoDeduct,
      paidWeek: paidWeek ?? this.paidWeek,
      isVariable: isVariable ?? this.isVariable,
      amountInputDay: amountInputDay ?? this.amountInputDay,
      isInstallment: isInstallment ?? this.isInstallment,
      isGoal: isGoal ?? this.isGoal,
      goalMonths: goalMonths ?? this.goalMonths,
      totalDebtCents: totalDebtCents ?? this.totalDebtCents,
      downPaymentCents: downPaymentCents ?? this.downPaymentCents,
      paidInstallmentsCents:
          paidInstallmentsCents ?? this.paidInstallmentsCents,
      paidMonths: paidMonths ?? this.paidMonths,
      monthlyAmounts: monthlyAmounts ?? this.monthlyAmounts,
      createdBy: createdBy ?? this.createdBy,
    );
  }

  Map<String, dynamic> toWriteMap() => <String, dynamic>{
    'name': name,
    'category': category.key,
    'amountCents': amountCents,
    'dueDay': dueDay,
    'invoiceOpenDay': invoiceOpenDay,
    'assigneeUid': assigneeUid,
    'autoDeduct': autoDeduct,
    'paidWeek': paidWeek,
    'isVariable': isVariable,
    'amountInputDay': isVariable ? amountInputDay : 0,
    'isInstallment': isInstallment,
    'isGoal': isGoal,
    'goalMonths': isGoal ? goalMonths : 0,
    'totalDebtCents': (isInstallment || isGoal) ? totalDebtCents : 0,
    'downPaymentCents': (isInstallment || isGoal) ? downPaymentCents : 0,
    'paidInstallmentsCents': (isInstallment || isGoal)
        ? paidInstallmentsCents
        : 0,
    'paidMonths': paidMonths,
    if (monthlyAmounts.isNotEmpty) 'monthlyAmounts': monthlyAmounts,
  };

  factory Bill.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? <String, dynamic>{};
    return Bill.fromMap(doc.id, data);
  }

  factory Bill.fromMap(String id, Map<String, dynamic> data) {
    final rawPaid = data['paidMonths'];
    final paid = rawPaid is Iterable
        ? rawPaid.whereType<String>().toList(growable: false)
        : const <String>[];
    final rawMonthlyAmounts = data['monthlyAmounts'];
    final parsedMonthlyAmounts = <String, int>{};
    if (rawMonthlyAmounts is Map) {
      for (final entry in rawMonthlyAmounts.entries) {
        final k = entry.key.toString().trim();
        final v = entry.value;
        if (k.isNotEmpty && v is num && v >= 0) {
          parsedMonthlyAmounts[k] = v.toInt();
        }
      }
    }
    return Bill(
      id: id,
      name: data['name'] as String? ?? '',
      category: BillCategory.fromKey(data['category'] as String?),
      amountCents: (data['amountCents'] as num?)?.toInt() ?? 0,
      dueDay: (data['dueDay'] as num?)?.toInt() ?? 1,
      invoiceOpenDay: (data['invoiceOpenDay'] as num?)?.toInt() ?? 0,
      assigneeUid: data['assigneeUid'] as String? ?? '',
      autoDeduct: data['autoDeduct'] as bool? ?? false,
      paidWeek: (data['paidWeek'] as num?)?.toInt() ?? 0,
      isVariable: data['isVariable'] as bool? ?? false,
      amountInputDay: (data['amountInputDay'] as num?)?.toInt() ?? 0,
      isInstallment: data['isInstallment'] as bool? ?? false,
      isGoal: data['isGoal'] as bool? ?? false,
      goalMonths: (data['goalMonths'] as num?)?.toInt() ?? 0,
      totalDebtCents: (data['totalDebtCents'] as num?)?.toInt() ?? 0,
      downPaymentCents: (data['downPaymentCents'] as num?)?.toInt() ?? 0,
      paidInstallmentsCents:
          (data['paidInstallmentsCents'] as num?)?.toInt() ?? 0,
      paidMonths: paid,
      monthlyAmounts: parsedMonthlyAmounts,
      createdBy: data['createdBy'] as String? ?? '',
    );
  }
}
