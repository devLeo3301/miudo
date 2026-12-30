import 'dart:math';

import '../models/bill.dart';
import '../models/credit_card.dart';
import '../models/family.dart';
import '../models/monthly_override.dart';
import '../models/saving_box.dart';
import '../models/user_profile.dart';
import 'currency_utils.dart';
import 'week_calendar.dart';

enum GoalDeadlineMode { byMonths, byDate }

enum GoalFeasibilityStatus { comfortable, tight, unfeasible }

class GoalMonthAllocation {
  const GoalMonthAllocation({
    required this.year,
    required this.month,
    required this.plannedCents,
    required this.comfortableCapacityCents,
    required this.maxCapacityCents,
    required this.cumulativeSavedCents,
    required this.isTight,
  });

  final int year;
  final int month;
  final int plannedCents;
  final int comfortableCapacityCents;
  final int maxCapacityCents;
  final int cumulativeSavedCents;
  final bool isTight;

  String get shortLabel {
    const names = [
      'Jan',
      'Fev',
      'Mar',
      'Abr',
      'Mai',
      'Jun',
      'Jul',
      'Ago',
      'Set',
      'Out',
      'Nov',
      'Dez',
    ];
    final yShort = (year % 100).toString().padLeft(2, '0');
    return '${names[month - 1]}/$yShort';
  }
}

class GoalAlternativeOption {
  const GoalAlternativeOption({
    required this.months,
    required this.targetDate,
    required this.monthlyCents,
    required this.weeklyCents,
    required this.status,
    required this.label,
    required this.reason,
  });

  final int months;
  final DateTime targetDate;
  final int monthlyCents;
  final int weeklyCents;
  final GoalFeasibilityStatus status;
  final String label;
  final String reason;
}

class GoalAnalysis {
  const GoalAnalysis({
    required this.mode,
    required this.targetAmountCents,
    required this.alreadySavedCents,
    required this.remainingCents,
    required this.fullRemainingCents,
    required this.targetMonths,
    required this.startDate,
    required this.targetDate,
    required this.startOffsetMonths,
    required this.startAfterTarget,
    required this.weeksRemaining,
    required this.requiredMonthlyCents,
    required this.fullRequiredMonthlyCents,
    required this.requiredWeeklyCents,
    required this.status,
    required this.minComfortableCapacityCents,
    required this.avgComfortableCapacityCents,
    required this.minMaxCapacityCents,
    required this.avgMaxCapacityCents,
    required this.maxAchievableInDeadlineCents,
    required this.maxComfortableInDeadlineCents,
    required this.monthlyShortfallCents,
    required this.estimatedVariableBillNames,
    required this.monthlySchedule,
    required this.alternatives,
  });

  final GoalDeadlineMode mode;
  final int targetAmountCents;
  final int alreadySavedCents;
  final int remainingCents;
  final int fullRemainingCents;
  final int targetMonths;
  final DateTime startDate;
  final DateTime targetDate;
  final int startOffsetMonths;
  final bool startAfterTarget;
  final int weeksRemaining;
  final int requiredMonthlyCents;
  final int fullRequiredMonthlyCents;
  final int requiredWeeklyCents;
  final GoalFeasibilityStatus status;
  final int minComfortableCapacityCents;
  final int avgComfortableCapacityCents;
  final int minMaxCapacityCents;
  final int avgMaxCapacityCents;
  final int maxAchievableInDeadlineCents;
  final int maxComfortableInDeadlineCents;
  final int monthlyShortfallCents;

  /// Names of variable bills that were not confirmed for the month and
  /// therefore used their recent historical average.
  final List<String> estimatedVariableBillNames;
  final List<GoalMonthAllocation> monthlySchedule;
  final List<GoalAlternativeOption> alternatives;

  bool get isFeasible => status != GoalFeasibilityStatus.unfeasible;
}

class _ProjectedMonthCapacity {
  const _ProjectedMonthCapacity({
    required this.year,
    required this.month,
    required this.comfortableCents,
    required this.maxCents,
  });

  final int year;
  final int month;
  final int comfortableCents;
  final int maxCents;
}

/// Evaluates whether a purchase goal fits inside a family's real budget over
/// a chosen number of months OR up to a specific target date.
///
/// Unconfirmed variable bills automatically use the average of their last
/// confirmed monthly amounts ([Bill.averageVariableAmountCents]), installments
/// and other goals free up capacity once paid off, and credit cards drop
/// one-time purchases after the current invoice.
class GoalPlanner {
  const GoalPlanner._();

  static const int maxHorizonMonths = 120;

  static String formatDateBr(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/'
      '${date.month.toString().padLeft(2, '0')}/'
      '${date.year}';

  static int _wholeRealCeiling(int cents) {
    if (cents <= 0) return 0;
    return ((cents + 99) ~/ 100) * 100;
  }

  static DateTime _addMonthsClamped(DateTime base, int months, {int? day}) {
    final target = DateTime(base.year, base.month + months, 1);
    final lastDay = DateTime(target.year, target.month + 1, 0).day;
    final desiredDay = day ?? base.day;
    return DateTime(target.year, target.month, desiredDay.clamp(1, lastDay));
  }

  static int monthsUntilDate(DateTime from, DateTime targetDate) {
    final start = DateTime(from.year, from.month, from.day);
    final end = DateTime(targetDate.year, targetDate.month, targetDate.day);
    if (!end.isAfter(start)) {
      return 1;
    }
    final raw = (end.year - start.year) * 12 + (end.month - start.month);
    if (raw <= 0) return 1;
    return raw.clamp(1, maxHorizonMonths);
  }

  static int weeksUntilDate(DateTime from, DateTime targetDate) {
    final start = DateTime(from.year, from.month, from.day);
    final end = DateTime(targetDate.year, targetDate.month, targetDate.day);
    final days = end.difference(start).inDays;
    if (days <= 0) return 1;
    if (days < 7) return 1;
    return max(1, (days / 7).floor());
  }

  static GoalAnalysis analyze({
    required int targetAmountCents,
    required int alreadySavedCents,
    required GoalDeadlineMode mode,
    required int selectedMonths,
    required DateTime? targetDate,
    DateTime? startDate,
    required UserProfile profile,
    required Family family,
    required List<FamilyMember> members,
    required List<Bill> bills,
    required List<SavingBox> boxes,
    required List<CreditCard> cards,
    Map<String, MonthlyOverride> monthlyOverrides =
        const <String, MonthlyOverride>{},
    String editingBillId = '',
    String assigneeUid = '',
    DateTime? referenceDate,
  }) {
    final now = referenceDate ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final owner = WeekCalendar.ownerMonthOf(today);
    final safeTarget = max(0, targetAmountCents);
    final safeSaved = max(0, alreadySavedCents);
    final remaining = max(0, safeTarget - safeSaved);

    final effectiveStartDate = (startDate != null &&
            DateTime(startDate.year, startDate.month, startDate.day)
                .isAfter(today))
        ? DateTime(startDate.year, startDate.month, startDate.day)
        : today;
    final startOffsetMonths = max(
      0,
      (effectiveStartDate.year - owner.year) * 12 +
          (effectiveStartDate.month - owner.month),
    );
    final rawTargetDate = mode == GoalDeadlineMode.byDate && targetDate != null
        ? DateTime(targetDate.year, targetDate.month, targetDate.day)
        : null;
    final startAfterTarget =
        rawTargetDate != null && !rawTargetDate.isAfter(effectiveStartDate);

    final effectiveMonths =
        mode == GoalDeadlineMode.byDate && rawTargetDate != null
            ? (startAfterTarget
                ? 1
                : monthsUntilDate(effectiveStartDate, rawTargetDate))
            : selectedMonths.clamp(1, maxHorizonMonths);
    final effectiveTargetDate =
        mode == GoalDeadlineMode.byDate && rawTargetDate != null
            ? rawTargetDate
            : _addMonthsClamped(effectiveStartDate, effectiveMonths);
    final weeksLeft = max(
      1,
      mode == GoalDeadlineMode.byDate && rawTargetDate != null
          ? (startAfterTarget
              ? 1
              : weeksUntilDate(effectiveStartDate, effectiveTargetDate))
          : effectiveMonths * 4,
    );

    // Determine which member's share we are evaluating.
    final subjectUid =
        assigneeUid.isNotEmpty ? assigneeUid : profile.uid;
    final subjectMember = members
        .where((m) => m.uid == subjectUid)
        .firstOrNull;
    final subjectMonthlyIncome = subjectUid == profile.uid
        ? profile.monthlyIncomeCents
        : (subjectMember?.monthlyIncomeCents ?? profile.monthlyIncomeCents);
    final subjectFrequency = subjectUid == profile.uid
        ? profile.incomeFrequency
        : (subjectMember?.incomeFrequency ?? profile.incomeFrequency);

    // Compute how many months ahead we need to simulate (at least 60 from the
    // start month so we can find realistic alternative dates).
    final horizon = min(
      maxHorizonMonths + startOffsetMonths,
      max(startOffsetMonths + 60, startOffsetMonths + effectiveMonths + 12),
    );

    // Track unconfirmed variable bills using their historical average.
    final estimatedVarNames = <String>{};
    final currentMonthKey = Bill.monthKey(owner.year, owner.month);
    final currentOverride = monthlyOverrides[currentMonthKey];
    for (final b in bills) {
      if (b.id == editingBillId || b.isInstallmentPaidOff || !b.isVariable) {
        continue;
      }
      final hasOverrideAmount =
          currentOverride?.billAmountOverrides.containsKey(b.id) ?? false;
      final hasConfirmedMonth =
          (b.monthlyAmounts[currentMonthKey] ?? 0) > 0;
      if (!hasOverrideAmount && !hasConfirmedMonth) {
        estimatedVarNames.add(b.name);
      }
    }

    // Separate general saving boxes (excluding bill-linked boxes to avoid double counting).
    final generalBoxes = <SavingBox>[
      for (final box in boxes)
        if (!box.isBillBox) box,
    ];
    final effectiveBoxes = <SavingBox>[...generalBoxes];
    if (family.setupCompleted) {
      final hasMarket = generalBoxes.any(
        (b) =>
            b.icon == BoxIconKind.cart ||
            b.name.toLowerCase().contains('mercado'),
      );
      final hasEmergency = generalBoxes.any(
        (b) =>
            b.icon == BoxIconKind.shield ||
            b.name.toLowerCase().contains('imprevist'),
      );
      if (!hasEmergency && family.emergencyReserveMonthlyCents > 0) {
        effectiveBoxes.add(
          SavingBox(
            id: '_family_emergency',
            name: 'Imprevistos (família)',
            icon: BoxIconKind.shield,
            allocationCents: family.emergencyReserveMonthlyCents,
            period: IncomeFrequency.monthly,
          ),
        );
      }
      if (!hasMarket && family.groceryBudgetMonthlyCents > 0) {
        effectiveBoxes.add(
          SavingBox(
            id: '_family_market',
            name: 'Mercado (família)',
            icon: BoxIconKind.cart,
            allocationCents: family.groceryBudgetMonthlyCents,
            period: IncomeFrequency.monthly,
          ),
        );
      }
    }

    final incomes = <String, int>{
      for (final m in members) m.uid: m.monthlyIncomeCents,
    };
    incomes[profile.uid] = profile.monthlyIncomeCents;
    final totalIncome = incomes.values.fold<int>(0, (s, v) => s + v);

    // Helper: scale current month proportionally if the user is paid weekly and
    // we're already partway through the month.
    final currentCalWeeks = WeekCalendar.weeksOfMonth(owner.year, owner.month);
    final rawWeekIdx = WeekCalendar.weekIndexForDate(currentCalWeeks, today);
    final remainingWeekRatio =
        (subjectFrequency == IncomeFrequency.weekly &&
                currentCalWeeks.isNotEmpty &&
                rawWeekIdx >= 0)
            ? ((currentCalWeeks.length - rawWeekIdx) / currentCalWeeks.length)
                .clamp(0.25, 1.0)
            : 1.0;

    // Project month-by-month capacities using historical averages for
    // unconfirmed variable bills and advancing installments, goals and cards.
    var simBills = <Bill>[
      for (final b in bills)
        if (b.id != editingBillId) b,
    ];
    var simCards = List<CreditCard>.from(cards);
    final capacities = <_ProjectedMonthCapacity>[];

    for (var step = 0; step < horizon; step++) {
      final cursor = DateTime(owner.year, owner.month + step, 1);
      final mKey = Bill.monthKey(cursor.year, cursor.month);
      final ov = monthlyOverrides[mKey];

      // Build effective bills for this month (confirmed override -> confirmed
      // monthlyAmounts -> recent historical average for unconfirmed variables).
      final monthBills = <Bill>[];
      for (final b in simBills) {
        if (b.isInstallmentPaidOff) continue;
        if (b.isGoal && !b.hasGoalStartedFor(cursor.year, cursor.month)) {
          continue;
        }
        final overrideAmt = ov?.billAmountOverrides[b.id];
        if (overrideAmt != null && overrideAmt >= 0) {
          monthBills.add(b.copyWith(amountCents: overrideAmt));
          continue;
        }
        if (b.isVariable) {
          final confirmedForMonth = b.monthlyAmounts[mKey];
          if (confirmedForMonth != null && confirmedForMonth > 0) {
            monthBills.add(b.copyWith(amountCents: confirmedForMonth));
          } else {
            // Unconfirmed variable bill -> use average of last months!
            monthBills.add(
              b.copyWith(amountCents: b.averageVariableAmountCents(maxMonths: 6)),
            );
          }
          continue;
        }
        monthBills.add(b);
      }

      // Match MonthPlanner's net-income split logic.
      final exclusiveByUid = <String, int>{};
      for (final b in monthBills) {
        if (b.assigneeUid.isEmpty) continue;
        final amt = b.effectiveMonthlyAmountCents;
        if (amt <= 0) continue;
        exclusiveByUid[b.assigneeUid] =
            (exclusiveByUid[b.assigneeUid] ?? 0) + amt;
      }
      final netIncomes = <String, int>{
        for (final entry in incomes.entries)
          entry.key: max(0, entry.value - (exclusiveByUid[entry.key] ?? 0)),
      };
      final totalNetIncome = netIncomes.values.fold<int>(0, (s, v) => s + v);
      final subjectNet = netIncomes[subjectUid] ?? subjectMonthlyIncome;

      int shareFor(int amount, String billAssigneeUid) {
        if (billAssigneeUid.isNotEmpty) {
          return billAssigneeUid == subjectUid ? amount : 0;
        }
        if (family.isCustomSplit) {
          final totalPct = family.memberSplitPercents.values.fold<int>(
            0,
            (s, v) => s + v,
          );
          if (totalPct > 0) {
            final pct = family.memberSplitPercents[subjectUid] ?? 0;
            return (amount * pct / totalPct).round();
          }
        }
        if (totalNetIncome > 0) {
          return (amount * subjectNet / totalNetIncome).round();
        }
        if (totalIncome > 0) {
          return (amount * subjectMonthlyIncome / totalIncome).round();
        }
        return (amount / max(1, incomes.length)).round();
      }

      var autoDeduct = 0;
      var nonAutoBills = 0;
      for (final b in monthBills) {
        final amt = b.effectiveMonthlyAmountCents;
        if (amt <= 0) continue;
        if (b.autoDeduct && b.assigneeUid.isNotEmpty) {
          if (b.assigneeUid == subjectUid) autoDeduct += amt;
        } else {
          nonAutoBills += shareFor(amt, b.assigneeUid);
        }
      }

      for (final card in simCards) {
        final due = card.dueCentsForMonth(
          isCurrentMonth: step == 0,
          todayDay: today.day,
        );
        if (due > 0) {
          nonAutoBills += shareFor(due, card.assigneeUid);
        }
      }

      var boxesMonthly = 0;
      for (final box in effectiveBoxes) {
        final mine = shareFor(box.allocationCents, box.assigneeUid);
        if (mine <= 0) continue;
        boxesMonthly += box.period == IncomeFrequency.monthly
            ? mine
            : CurrencyUtils.toMonthlyCents(mine, IncomeFrequency.weekly);
      }

      final minMonthlyFloor = shareFor(family.minWeeklyFreeCents * 4, '');
      final rawMax = max(
        0,
        subjectMonthlyIncome - autoDeduct - nonAutoBills - boxesMonthly,
      );
      final rawComfort = max(0, rawMax - minMonthlyFloor);

      // On the current month, reduce capacity if only part of the month remains.
      final maxCap = step == 0
          ? ((rawMax * remainingWeekRatio) ~/ 100) * 100
          : rawMax;
      final comfortCap = step == 0
          ? ((rawComfort * remainingWeekRatio) ~/ 100) * 100
          : rawComfort;

      capacities.add(
        _ProjectedMonthCapacity(
          year: cursor.year,
          month: cursor.month,
          comfortableCents: comfortCap,
          maxCents: maxCap,
        ),
      );

      // Advance cards, installments and other goals to the next month.
      simCards = simCards
          .map(
            (c) => c.advanceOneMonth(
              cycleAlreadyClosed: step == 0 && c.isClosedForDay(today.day),
              currentMonthPaid:
                  step == 0 && c.isPaidFor(cursor.year, cursor.month),
            ),
          )
          .toList(growable: false);
      simBills = simBills
          .map((b) {
            if (!b.isInstallment && !b.isGoal) return b;
            if (b.isGoal && !b.hasGoalStartedFor(cursor.year, cursor.month)) {
              return b;
            }
            if (b.remainingDebtCents <= 0) return b;
            final stepPay = min(b.remainingDebtCents, b.effectiveMonthlyAmountCents);
            return b.copyWith(
              paidInstallmentsCents: b.paidInstallmentsCents + stepPay,
            );
          })
          .toList(growable: false);
    }

    // Evaluate the user's share of the remaining goal.
    final goalShareRemaining = (() {
      if (remaining <= 0) return 0;
      if (assigneeUid.isNotEmpty) return remaining;
      if (family.isCustomSplit) {
        final totalPct = family.memberSplitPercents.values.fold<int>(
          0,
          (s, v) => s + v,
        );
        if (totalPct > 0) {
          final pct = family.memberSplitPercents[subjectUid] ?? 0;
          return (remaining * pct / totalPct).round();
        }
      }
      if (totalIncome > 0) {
        return (remaining * subjectMonthlyIncome / totalIncome).round();
      }
      return (remaining / max(1, incomes.length)).round();
    })();

    final activeCapacities = capacities
        .skip(min(startOffsetMonths, capacities.length))
        .toList(growable: false);
    final slice = activeCapacities.take(effectiveMonths).toList(growable: false);
    final totalComfortInDeadline = slice.fold<int>(
      0,
      (s, c) => s + c.comfortableCents,
    );
    final totalMaxInDeadline = slice.fold<int>(0, (s, c) => s + c.maxCents);
    final minComfort = slice.isEmpty
        ? 0
        : slice.map((c) => c.comfortableCents).reduce(min);
    final avgComfort = slice.isEmpty
        ? 0
        : (totalComfortInDeadline / slice.length).round();
    final minMax = slice.isEmpty ? 0 : slice.map((c) => c.maxCents).reduce(min);
    final avgMax = slice.isEmpty
        ? 0
        : (totalMaxInDeadline / slice.length).round();

    final evenMonthly = goalShareRemaining > 0
        ? _wholeRealCeiling((goalShareRemaining / effectiveMonths).ceil())
        : 0;
    final fullEvenMonthly = remaining > 0
        ? _wholeRealCeiling((remaining / effectiveMonths).ceil())
        : 0;
    final evenWeekly = goalShareRemaining > 0
        ? _wholeRealCeiling((goalShareRemaining / weeksLeft).ceil())
        : 0;

    final GoalFeasibilityStatus status;
    if (startAfterTarget) {
      status = GoalFeasibilityStatus.unfeasible;
    } else if (goalShareRemaining <= 0) {
      status = GoalFeasibilityStatus.comfortable;
    } else if (totalComfortInDeadline >= goalShareRemaining) {
      status = GoalFeasibilityStatus.comfortable;
    } else if (totalMaxInDeadline >= goalShareRemaining) {
      status = GoalFeasibilityStatus.tight;
    } else {
      status = GoalFeasibilityStatus.unfeasible;
    }

    // Build the month-by-month separation schedule.
    final monthlySchedule = _buildSchedule(
      remainingCents: goalShareRemaining,
      months: slice,
      useComfortableCap: status == GoalFeasibilityStatus.comfortable,
    );

    final shortfallMonthly = status == GoalFeasibilityStatus.unfeasible
        ? _wholeRealCeiling(
            ((goalShareRemaining - totalMaxInDeadline) / effectiveMonths).ceil(),
          )
        : 0;

    // Build smart alternative options (always useful when unfeasible or tight).
    final preferredDay =
        mode == GoalDeadlineMode.byDate && rawTargetDate != null
            ? rawTargetDate.day
            : effectiveStartDate.day;
    final alternatives = _buildAlternatives(
      remainingCents: goalShareRemaining,
      currentMonths: effectiveMonths,
      status: status,
      capacities: activeCapacities,
      startDate: effectiveStartDate,
      preferredDay: preferredDay,
    );

    return GoalAnalysis(
      mode: mode,
      targetAmountCents: safeTarget,
      alreadySavedCents: safeSaved,
      remainingCents: goalShareRemaining,
      fullRemainingCents: remaining,
      targetMonths: effectiveMonths,
      startDate: effectiveStartDate,
      targetDate: effectiveTargetDate,
      startOffsetMonths: startOffsetMonths,
      startAfterTarget: startAfterTarget,
      weeksRemaining: weeksLeft,
      requiredMonthlyCents: evenMonthly,
      fullRequiredMonthlyCents: fullEvenMonthly,
      requiredWeeklyCents: evenWeekly,
      status: status,
      minComfortableCapacityCents: minComfort,
      avgComfortableCapacityCents: avgComfort,
      minMaxCapacityCents: minMax,
      avgMaxCapacityCents: avgMax,
      maxAchievableInDeadlineCents: totalMaxInDeadline,
      maxComfortableInDeadlineCents: totalComfortInDeadline,
      monthlyShortfallCents: shortfallMonthly,
      estimatedVariableBillNames: estimatedVarNames.toList()..sort(),
      monthlySchedule: monthlySchedule,
      alternatives: alternatives,
    );
  }

  static List<GoalMonthAllocation> _buildSchedule({
    required int remainingCents,
    required List<_ProjectedMonthCapacity> months,
    required bool useComfortableCap,
  }) {
    if (months.isEmpty) return const <GoalMonthAllocation>[];
    if (remainingCents <= 0) {
      return [
        for (final m in months)
          GoalMonthAllocation(
            year: m.year,
            month: m.month,
            plannedCents: 0,
            comfortableCapacityCents: m.comfortableCents,
            maxCapacityCents: m.maxCents,
            cumulativeSavedCents: 0,
            isTight: false,
          ),
      ];
    }

    final caps = [
      for (final m in months)
        useComfortableCap ? m.comfortableCents : m.maxCents,
    ];
    final alloc = List<int>.filled(months.length, 0);
    var left = remainingCents;

    // Water-fill evenly in whole reais across months that still have capacity.
    while (left > 0) {
      final active = <int>[
        for (var i = 0; i < months.length; i++)
          if (alloc[i] < caps[i]) i,
      ];
      if (active.isEmpty) break;
      final evenShare = max(100, ((left / active.length).ceil() ~/ 100) * 100);
      var progressed = false;
      for (final i in active) {
        if (left <= 0) break;
        final room = caps[i] - alloc[i];
        final take = min(left, min(room, evenShare));
        if (take > 0) {
          alloc[i] += take;
          left -= take;
          progressed = true;
        }
      }
      if (!progressed) {
        // Put any sub-real remainder into the first month with room.
        for (final i in active) {
          final room = caps[i] - alloc[i];
          if (room > 0) {
            final take = min(left, room);
            alloc[i] += take;
            left -= take;
          }
          if (left <= 0) break;
        }
        break;
      }
    }

    // If unfeasible, fill up to max capacity for display so the user sees the
    // realistic cap in each month.
    var cumulative = 0;
    return [
      for (var i = 0; i < months.length; i++)
        () {
          cumulative += alloc[i];
          return GoalMonthAllocation(
            year: months[i].year,
            month: months[i].month,
            plannedCents: alloc[i],
            comfortableCapacityCents: months[i].comfortableCents,
            maxCapacityCents: months[i].maxCents,
            cumulativeSavedCents: cumulative,
            isTight: alloc[i] > months[i].comfortableCents,
          );
        }(),
    ];
  }

  static List<GoalAlternativeOption> _buildAlternatives({
    required int remainingCents,
    required int currentMonths,
    required GoalFeasibilityStatus status,
    required List<_ProjectedMonthCapacity> capacities,
    required DateTime startDate,
    required int preferredDay,
  }) {
    if (remainingCents <= 0 || capacities.isEmpty) {
      return const <GoalAlternativeOption>[];
    }

    int? firstMonthsMeeting(bool comfortable) {
      var sum = 0;
      for (var i = 0; i < capacities.length; i++) {
        sum += comfortable
            ? capacities[i].comfortableCents
            : capacities[i].maxCents;
        if (sum >= remainingCents) {
          return i + 1;
        }
      }
      return null;
    }

    final earliestTight = firstMonthsMeeting(false);
    final earliestComfort = firstMonthsMeeting(true);

    GoalAlternativeOption optionFor(
      int months,
      GoalFeasibilityStatus optStatus,
      String reason,
    ) {
      final date = _addMonthsClamped(startDate, months, day: preferredDay);
      final weeks = max(1, weeksUntilDate(startDate, date));
      return GoalAlternativeOption(
        months: months,
        targetDate: date,
        monthlyCents: _wholeRealCeiling((remainingCents / months).ceil()),
        weeklyCents: _wholeRealCeiling((remainingCents / weeks).ceil()),
        status: optStatus,
        label: '$months ${months == 1 ? 'mês' : 'meses'} • ${formatDateBr(date)}',
        reason: reason,
      );
    }

    final results = <GoalAlternativeOption>[];
    final used = <int>{currentMonths};

    if (status == GoalFeasibilityStatus.unfeasible) {
      if (earliestTight != null && used.add(earliestTight)) {
        results.add(
          optionFor(
            earliestTight,
            GoalFeasibilityStatus.tight,
            'Prazo mais curto possível (folga apertada)',
          ),
        );
      }
      if (earliestComfort != null && used.add(earliestComfort)) {
        results.add(
          optionFor(
            earliestComfort,
            GoalFeasibilityStatus.comfortable,
            'Data mais próxima mantendo sua folga mínima',
          ),
        );
      }
      final base = earliestComfort ?? earliestTight;
      if (base != null) {
        for (final extra in const [3, 6]) {
          final m = base + extra;
          if (m <= capacities.length && used.add(m)) {
            results.add(
              optionFor(
                m,
                GoalFeasibilityStatus.comfortable,
                'Mais tranquilo (+$extra meses)',
              ),
            );
          }
        }
      }
    } else if (status == GoalFeasibilityStatus.tight) {
      if (earliestComfort != null &&
          earliestComfort > currentMonths &&
          used.add(earliestComfort)) {
        results.add(
          optionFor(
            earliestComfort,
            GoalFeasibilityStatus.comfortable,
            'Mantém sua folga mínima mensal',
          ),
        );
      }
      final base = max(currentMonths, earliestComfort ?? currentMonths);
      final relaxed = base + 3;
      if (relaxed <= capacities.length && used.add(relaxed)) {
        results.add(
          optionFor(
            relaxed,
            GoalFeasibilityStatus.comfortable,
            'Parcelas menores (+3 meses)',
          ),
        );
      }
    }

    results.sort((a, b) => a.months.compareTo(b.months));
    return results.take(4).toList(growable: false);
  }
}
