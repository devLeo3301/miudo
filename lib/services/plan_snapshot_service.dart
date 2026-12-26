import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/bill.dart';
import '../models/credit_card.dart';
import '../models/family.dart';
import '../models/monthly_override.dart';
import '../models/saving_box.dart';
import '../models/user_profile.dart';
import '../utils/currency_utils.dart';
import '../utils/month_planner.dart';
import '../utils/week_calendar.dart';

typedef PlanSnapshotLoader = Future<Map<String, dynamic>> Function({
  required Family family,
  required List<FamilyMember> members,
  required List<Bill> bills,
  required List<SavingBox> boxes,
  required List<CreditCard> cards,
  required int year,
  required int month,
  MonthlyOverride? override,
});

/// Immutable family schedules. A new schedule is created only when the
/// family's financial settings or the approved monthly override changes.
class PlanSnapshotService {
  PlanSnapshotService._();
  static final instance = PlanSnapshotService._();
  final _loads = <String, Future<Map<String, dynamic>>>{};

  static String revisionFor({
    required Family family,
    MonthlyOverride? override,
    required List<CreditCard> cards,
    required List<FamilyMember> members,
  }) {
    final keys = family.memberSplitPercents.keys.toList()..sort();
    final billKeys = (override?.billMaxWeeks.keys.toList() ?? <String>[])
      ..sort();
    final amountOverrideKeys =
        (override?.billAmountOverrides.keys.toList() ?? <String>[])..sort();
    final memberIds = List<String>.from(family.memberIds)..sort();
    final sortedCards = List<CreditCard>.from(cards)
      ..sort((a, b) => a.id.compareTo(b.id));
    final sortedMembers = List<FamilyMember>.from(members)
      ..sort((a, b) => a.uid.compareTo(b.uid));
    final config = jsonEncode([
      memberIds,
      2,
      family.splitMode,
      [
        for (final key in keys) [key, family.memberSplitPercents[key]],
      ],
      family.emergencyReserveMonthlyCents,
      family.groceryBudgetMonthlyCents,
      family.minWeeklyFreeCents,
      family.nextMonthReservePercent,
      [
        for (final m in sortedMembers)
          [
            m.uid,
            m.workDaysPerPeriod,
            List<String>.from(m.missedWorkDates)..sort(),
          ],
      ],
      [
        for (final c in sortedCards)
          [
            c.id,
            c.dueDay,
            c.closingDay,
            c.totalMonthlyDueCents,
            c.purchases.length,
            c.subscriptions.length,
          ],
      ],
      if (override != null) ...[
        override.emergencyReserveMonthlyCents,
        override.groceryBudgetMonthlyCents,
        override.minWeeklyFreeCents,
        override.spreadEvenly,
        override.confirmed,
        [
          for (final key in billKeys) [key, override.billMaxWeeks[key]],
        ],
        [
          for (final key in amountOverrideKeys)
            [key, override.billAmountOverrides[key]],
        ],
      ],
    ]);
    // Stable across devices and Dart processes.
    var a = 2166136261;
    var b = 5381;
    for (final unit in utf8.encode(config)) {
      a = ((a ^ unit) * 16777619) & 0xffffffff;
      b = ((b * 33) ^ unit) & 0xffffffff;
    }
    return '${a.toRadixString(16)}-${b.toRadixString(16)}';
  }

  /// Pure in-memory computation of encoded family plans (used inside Firestore
  /// transactions and by automated tests without Firebase).
  static Map<String, dynamic> buildPlansInMemory({
    required Family family,
    required List<FamilyMember> members,
    required List<Bill> bills,
    required List<SavingBox> boxes,
    required List<CreditCard> cards,
    required int year,
    required int month,
    MonthlyOverride? override,
    DateTime? referenceDate,
  }) {
    final effectiveFamily = override == null
        ? family
        : family.copyWith(
            emergencyReserveMonthlyCents: override.emergencyReserveMonthlyCents,
            groceryBudgetMonthlyCents: override.groceryBudgetMonthlyCents,
            minWeeklyFreeCents: override.minWeeklyFreeCents,
          );
    final effectiveBoxes = override?.applyToBoxes(boxes) ?? boxes;
    final effectiveBills = override?.applyToBills(bills) ?? bills;
    final now = referenceDate ?? DateTime.now();
    final plans = <String, dynamic>{};
    for (final m in members) {
      final profile = UserProfile(
        uid: m.uid,
        name: m.name,
        email: m.email,
        familyId: family.id,
        role: m.role,
        inviteCodeUsed: '',
        createdAt: m.joinedAt,
        updatedAt: m.joinedAt,
        incomeFrequency: m.incomeFrequency,
        incomeCents: m.incomeCents,
        paydayOfWeek: m.paydayOfWeek,
        paydayOfMonth: m.paydayOfMonth,
        workDaysPerPeriod: m.workDaysPerPeriod,
        missedWorkDates: m.missedWorkDates,
      );
      final plan = MonthPlanner.build(
        profile: profile,
        family: effectiveFamily,
        members: members,
        bills: effectiveBills,
        boxes: effectiveBoxes,
        cards: cards,
        referenceDate: now,
        targetYear: year,
        targetMonth: month,
        spreadEvenly: override?.spreadEvenly ?? false,
        billMaxWeeks: override?.billMaxWeeks ?? const <String, int>{},
      );
      plans[m.uid] = _encodePlan(plan);
    }
    return plans;
  }

  Future<Map<String, dynamic>> loadOrCreate({
    required Family family,
    required List<FamilyMember> members,
    required List<Bill> bills,
    required List<SavingBox> boxes,
    required List<CreditCard> cards,
    required int year,
    required int month,
    MonthlyOverride? override,
  }) {
    final revision = revisionFor(
      family: family,
      override: override,
      cards: cards,
      members: members,
    );
    final key = '$year-${month.toString().padLeft(2, '0')}_$revision';
    final cacheKey = '${family.id}/$key';
    return _loads.putIfAbsent(cacheKey, () async {
      try {
        final db = FirebaseFirestore.instance;
        final ref = db
            .collection('families')
            .doc(family.id)
            .collection('plan_snapshots')
            .doc(key);
        final cached = await ref.get();
        if (cached.exists) {
          return jsonDecode(cached.data()!['payload'] as String)
              as Map<String, dynamic>;
        }
        return await db.runTransaction((tx) async {
          final existing = await tx.get(ref);
          if (existing.exists) {
            return jsonDecode(existing.data()!['payload'] as String)
                as Map<String, dynamic>;
          }
          final plans = buildPlansInMemory(
            family: family,
            members: members,
            bills: bills,
            boxes: boxes,
            cards: cards,
            year: year,
            month: month,
            override: override,
          );
          final payload = jsonEncode(plans);
          tx.set(ref, {
            'payload': payload,
            'createdAt': FieldValue.serverTimestamp(),
          });
          return plans;
        });
      } catch (_) {
        _loads.remove(cacheKey);
        rethrow;
      }
    });
  }

  static Map<String, dynamic> _encodePlan(MonthPlan p) => {
    'frequency': p.frequency.key,
    'totals': [
      p.incomeCents,
      p.monthlyIncomeCents,
      p.autoDeductedCents,
      p.netIncomeCents,
      p.billsCents,
      p.nextMonthReserveTotalCents,
      p.boxesCents,
      p.freeMonthlyCents,
      p.freeWeeklyCents,
      p.minWeeklyFreeCents,
    ],
    'below': p.belowMinimum,
    'bills': [
      for (final b in p.bills)
        {
          'id': b.bill.id,
          'bill': b.bill.toWriteMap(),
          'share': b.shareCents,
          'auto': b.autoDeducted,
          'boxId': b.boxId,
          'balance': b.boxBalanceCents,
          'paid': b.isPaidThisMonth,
        },
    ],
    'boxes': [
      for (final b in p.boxes)
        {
          'id': b.box.id,
          'share': b.shareCents,
          'monthly': b.monthlyCents,
          'weekly': b.weeklyCents,
        },
    ],
    'weeks': [
      for (final w in p.weeks)
        {
          'week': w.week,
          'amounts': [
            w.incomeCents,
            w.autoDeductedCents,
            w.billsProvisionCents,
            w.nextMonthReserveCents,
            w.boxesCents,
            w.freeCents,
          ],
          'boxAmounts': w.boxAmountsById,
          'due': [for (final b in w.billsDue) b.bill.id],
          'seps': [
            for (final s in w.separations)
              {
                'label': s.label,
                'amount': s.amountCents,
                'due': s.dueDay,
                'part': s.partIndex,
                'parts': s.partTotal,
                'next': s.isNextMonthReserve,
                'variable': s.isVariable,
                'box': s.boxId,
                'bill': s.billId,
                'balance': s.currentBoxBalanceCents,
                'expected': s.expectedBoxBalanceCents,
                'covered': s.isAlreadyCovered,
                'goal': s.isGoal,
                'installment': s.isInstallment,
                'target': s.totalTargetCents,
                'progress': s.totalProgressAfterCents,
              },
          ],
        },
    ],
  };

  static int _shareBalance(SavingBox? box, int share, int total, int fallback) {
    if (box == null) return fallback;
    if (share > 0 && total > 0 && share < total) {
      return (box.balanceCents * share / total).round();
    }
    return box.balanceCents;
  }

  static MonthPlan decodePlan({
    required Map<String, dynamic> raw,
    required int year,
    required int month,
    required List<Bill> bills,
    required List<SavingBox> boxes,
    required List<CreditCard> cards,
    UserProfile? profile,
  }) {
    final liveBills = {for (final b in bills) b.id: b};
    final liveBoxes = {for (final b in boxes) b.id: b};
    final liveCards = {for (final c in cards) c.linkedBoxId: c};
    final plannedBills = <String, PlannedBill>{};
    for (final entry in raw['bills'] as List) {
      final b = Map<String, dynamic>.from(entry as Map);
      final id = b['id'] as String;
      final saved = Bill.fromMap(
        id,
        Map<String, dynamic>.from(b['bill'] as Map),
      );
      final live = liveBills[id];
      final card = liveCards[id];
      final paid =
          live?.isPaidFor(year, month) ??
          card?.isPaidFor(year, month) ??
          b['paid'] as bool;
      final boxId = b['boxId'] as String;
      plannedBills[id] = PlannedBill(
        bill: live ?? saved,
        shareCents: b['share'] as int,
        autoDeducted: b['auto'] as bool,
        isPaidThisMonth: paid,
        boxId: boxId,
        boxBalanceCents: _shareBalance(
          liveBoxes[boxId],
          saved.isShared ? b['share'] as int : 0,
          saved.effectiveMonthlyAmountCents,
          b['balance'] as int,
        ),
      );
    }
    final plannedBoxes = <PlannedBox>[];
    for (final entry in raw['boxes'] as List) {
      final b = Map<String, dynamic>.from(entry as Map);
      final box = liveBoxes[b['id']];
      if (box == null) continue;
      plannedBoxes.add(
        PlannedBox(
          box: box,
          shareCents: b['share'] as int,
          monthlyCents: b['monthly'] as int,
          weeklyCents: b['weekly'] as int,
        ),
      );
    }
    final calendar = WeekCalendar.weeksOfMonth(year, month);
    final today = DateTime.now();
    final current = WeekCalendar.weekIndexForDate(calendar, today);
    final totals = (raw['totals'] as List).cast<int>();
    final weeks = <WeekPlan>[];
    for (final entry in raw['weeks'] as List) {
      final w = Map<String, dynamic>.from(entry as Map);
      final index = (w['week'] as int) - 1;
      final amounts = (w['amounts'] as List).cast<int>();
      final seps = <WeekSeparationItem>[];
      var removedPaidCents = 0;
      for (final item in w['seps'] as List) {
        final s = Map<String, dynamic>.from(item as Map);
        final isNext = s['next'] as bool;
        final billId = s['bill'] as String;
        final liveBill = liveBills[billId];
        final liveCard = liveCards[billId];
        final isPaidNow =
            (liveBill?.isPaidFor(year, month) ?? false) ||
            (liveCard?.isPaidFor(year, month) ?? false);
        // If this bill/card/installment is ALREADY PAID for (year, month),
        // remove its separation from the week and return its value to freeCents!
        if (!isNext && isPaidNow) {
          removedPaidCents += s['amount'] as int;
          continue;
        }
        final bill = plannedBills[billId];
        final box = liveBoxes[s['box']];
        final balance = bill != null
            ? bill.boxBalanceCents
            : _shareBalance(box, 0, 0, s['balance'] as int);
        seps.add(
          WeekSeparationItem(
            label: s['label'] as String,
            amountCents: s['amount'] as int,
            dueDay: s['due'] as int,
            partIndex: s['part'] as int,
            partTotal: s['parts'] as int,
            isNextMonthReserve: isNext,
            isVariable: s['variable'] as bool,
            boxId: s['box'] as String,
            billId: billId,
            currentBoxBalanceCents: balance,
            expectedBoxBalanceCents:
                balance +
                ((s['expected'] as int) - (s['balance'] as int)).clamp(
                  0,
                  0x7fffffff,
                ),
            isAlreadyCovered: s['covered'] as bool,
            isGoal: s['goal'] as bool,
            isInstallment: s['installment'] as bool,
            totalTargetCents: s['target'] as int,
            totalProgressAfterCents: s['progress'] as int,
          ),
        );
      }
      final isPast = current >= 0 && index < current;
      final adjBillsProv = (amounts[2] - removedPaidCents).clamp(0, 0x7fffffff);
      final adjFree = amounts[5] + removedPaidCents;
      final rawBoxAmounts = w['boxAmounts'];
      weeks.add(
        WeekPlan(
          week: index + 1,
          calendarWeek: calendar[index],
          isCurrentWeek: index == current,
          isPastWeek: isPast,
          incomeCents: amounts[0],
          autoDeductedCents: amounts[1],
          billsProvisionCents: adjBillsProv,
          nextMonthReserveCents: amounts[3],
          boxesCents: amounts[4],
          freeCents: adjFree,
          separations: seps,
          billsDue: [
            for (final id in w['due'] as List)
              if (plannedBills[id] != null) plannedBills[id]!,
          ],
          belowMinimum: !isPast && adjFree < totals[9],
          boxAmountsById: rawBoxAmounts is Map
              ? Map<String, int>.from(rawBoxAmounts)
              : const <String, int>{},
        ),
      );
    }
    final liveBelowMinimum = weeks.isNotEmpty
        ? weeks.any((w) => w.belowMinimum)
        : raw['below'] as bool;
    return MonthPlan(
      year: year,
      month: month,
      frequency: IncomeFrequency.fromKey(raw['frequency'] as String),
      incomeCents: totals[0],
      monthlyIncomeCents: totals[1],
      autoDeductedCents: totals[2],
      netIncomeCents: totals[3],
      billsCents: totals[4],
      nextMonthReserveTotalCents: totals[5],
      boxesCents: totals[6],
      freeMonthlyCents: totals[7],
      freeWeeklyCents: totals[8],
      minWeeklyFreeCents: totals[9],
      belowMinimum: liveBelowMinimum,
      bills: plannedBills.values.toList(),
      boxes: plannedBoxes,
      weeks: weeks,
      currentWeekIndex: current < 0 ? 0 : current,
    );
  }
}
