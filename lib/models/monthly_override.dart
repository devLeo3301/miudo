import 'package:cloud_firestore/cloud_firestore.dart';

import 'bill.dart';
import 'saving_box.dart';

/// A per-month planning adjustment created via the Miúdo AI WhatsApp assistant
/// and stored at `/families/{familyId}/monthly_overrides/{YYYY-MM}`.
class MonthlyOverride {
  const MonthlyOverride({
    required this.monthKey,
    required this.summary,
    required this.emergencyReserveMonthlyCents,
    required this.groceryBudgetMonthlyCents,
    required this.minWeeklyFreeCents,
    this.spreadEvenly = true,
    this.billMaxWeeks = const <String, int>{},
    this.confirmed = false,
    this.billAmountOverrides = const <String, int>{},
  });

  final String monthKey;
  final String summary;
  final int emergencyReserveMonthlyCents;
  final int groceryBudgetMonthlyCents;
  final int minWeeklyFreeCents;
  final bool spreadEvenly;
  final Map<String, int> billMaxWeeks;

  /// True once the user reviewed fixed bills and informed variable bills for this month.
  final bool confirmed;

  /// Per-month confirmed amount overrides (`billId -> amountCents`) without mutating base [Bill].
  final Map<String, int> billAmountOverrides;

  /// Applies this month's Mercado / Imprevistos overrides onto the family's
  /// real [SavingBox] list for this month only (without mutating Firestore).
  List<SavingBox> applyToBoxes(List<SavingBox> boxes) {
    return boxes.map((box) {
      if (box.isBillBox) return box;
      final lower = box.name.toLowerCase();
      int? nextAlloc;
      if (lower.contains('imprevist') || lower.contains('emerg')) {
        nextAlloc = emergencyReserveMonthlyCents;
      } else if (lower.contains('mercado') || lower.contains('supermercado')) {
        nextAlloc = groceryBudgetMonthlyCents;
      }
      if (nextAlloc == null) return box;
      return SavingBox(
        id: box.id,
        name: box.name,
        icon: box.icon,
        allocationCents: nextAlloc,
        period: box.period,
        balanceCents: box.balanceCents,
        goalCents: box.goalCents,
        assigneeUid: box.assigneeUid,
        billId: box.billId,
        isReplacement: box.isReplacement,
        intervalCount: box.intervalCount,
        createdBy: box.createdBy,
      );
    }).toList(growable: false);
  }

  /// Applies this month's confirmed bill amounts without mutating base bills.
  List<Bill> applyToBills(List<Bill> bills) {
    if (billAmountOverrides.isEmpty) return bills;
    return bills.map((bill) {
      final overridden = billAmountOverrides[bill.id];
      if (overridden == null || overridden < 0) return bill;
      return bill.copyWith(amountCents: overridden);
    }).toList(growable: false);
  }

  factory MonthlyOverride.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? <String, dynamic>{};
    final rawBillMax = data['billMaxWeeks'];
    final parsedBillMax = <String, int>{};
    if (rawBillMax is Map) {
      for (final entry in rawBillMax.entries) {
        final k = entry.key.toString().trim().toLowerCase();
        final v = entry.value;
        if (k.isNotEmpty && v is num && v >= 1 && v <= 5) {
          parsedBillMax[k] = v.toInt();
        }
      }
    }
    final rawAmountOverrides = data['billAmountOverrides'];
    final parsedAmountOverrides = <String, int>{};
    if (rawAmountOverrides is Map) {
      for (final entry in rawAmountOverrides.entries) {
        final k = entry.key.toString().trim();
        final v = entry.value;
        if (k.isNotEmpty && v is num && v >= 0) {
          parsedAmountOverrides[k] = v.toInt();
        }
      }
    }
    return MonthlyOverride(
      monthKey: (data['monthKey'] as String?) ?? doc.id,
      summary: (data['summary'] as String?) ?? 'Ajuste mensal criado pelo Miúdo IA',
      emergencyReserveMonthlyCents:
          (data['emergencyReserveMonthlyCents'] as num?)?.toInt() ?? 0,
      groceryBudgetMonthlyCents:
          (data['groceryBudgetMonthlyCents'] as num?)?.toInt() ?? 0,
      minWeeklyFreeCents:
          (data['minWeeklyFreeCents'] as num?)?.toInt() ?? 0,
      spreadEvenly: data['spreadEvenly'] as bool? ?? true,
      billMaxWeeks: parsedBillMax,
      confirmed: data['confirmed'] as bool? ?? false,
      billAmountOverrides: parsedAmountOverrides,
    );
  }
}
