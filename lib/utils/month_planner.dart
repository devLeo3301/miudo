import 'dart:math';

import '../models/bill.dart';
import '../models/credit_card.dart';
import '../models/family.dart';
import '../models/saving_box.dart';
import '../models/user_profile.dart';
import 'currency_utils.dart';
import 'week_calendar.dart';

class PlannedBill {
  const PlannedBill({
    required this.bill,
    required this.shareCents,
    required this.autoDeducted,
    required this.isPaidThisMonth,
    required this.boxId,
    required this.boxBalanceCents,
  });

  final Bill bill;
  final int shareCents;
  final bool autoDeducted;
  final bool isPaidThisMonth;
  final String boxId;
  final int boxBalanceCents;

  int get week => bill.effectiveWeek;
  int get remainingCents =>
      isPaidThisMonth ? 0 : max(0, shareCents - boxBalanceCents);
  bool get isCoveredByBox => !isPaidThisMonth && boxBalanceCents >= shareCents;
}

class PlannedBox {
  const PlannedBox({
    required this.box,
    required this.shareCents,
    required this.monthlyCents,
    required this.weeklyCents,
  });

  final SavingBox box;
  final int shareCents;
  final int monthlyCents;
  final int weeklyCents;
}

/// A single caixinha deposit/target shown in the weekly planning checklist.
class WeekSeparationItem {
  const WeekSeparationItem({
    required this.label,
    required this.amountCents,
    required this.dueDay,
    required this.partIndex,
    required this.partTotal,
    required this.isNextMonthReserve,
    required this.isVariable,
    this.boxId = '',
    this.billId = '',
    this.currentBoxBalanceCents = 0,
    this.expectedBoxBalanceCents = 0,
    this.isAlreadyCovered = false,
    this.isGoal = false,
    this.isInstallment = false,
    this.totalTargetCents = 0,
    this.totalProgressAfterCents = 0,
  });

  final String label;
  final int amountCents;
  final int dueDay;
  final int partIndex;
  final int partTotal;
  final bool isNextMonthReserve;
  final bool isVariable;
  final String boxId;
  final String billId;
  final int currentBoxBalanceCents;
  final int expectedBoxBalanceCents;
  final bool isAlreadyCovered;
  final bool isGoal;
  final bool isInstallment;
  final int totalTargetCents;
  final int totalProgressAfterCents;
}

class WeekPlan {
  const WeekPlan({
    required this.week,
    required this.calendarWeek,
    required this.isCurrentWeek,
    this.isPastWeek = false,
    required this.incomeCents,
    required this.autoDeductedCents,
    required this.billsProvisionCents,
    required this.nextMonthReserveCents,
    required this.boxesCents,
    required this.freeCents,
    required this.separations,
    required this.billsDue,
    required this.belowMinimum,
  });

  final int week;
  final CalendarWeek calendarWeek;
  final bool isCurrentWeek;
  final bool isPastWeek;
  final int incomeCents;
  final int autoDeductedCents;
  final int billsProvisionCents;
  final int nextMonthReserveCents;
  final int boxesCents;
  final int freeCents;
  final List<WeekSeparationItem> separations;
  final List<PlannedBill> billsDue;
  final bool belowMinimum;

  String get rangeLabel => calendarWeek.shortRangeLabel;
}

class MonthPlan {
  const MonthPlan({
    required this.year,
    required this.month,
    required this.frequency,
    required this.incomeCents,
    required this.monthlyIncomeCents,
    required this.autoDeductedCents,
    required this.netIncomeCents,
    required this.billsCents,
    required this.nextMonthReserveTotalCents,
    required this.boxesCents,
    required this.freeMonthlyCents,
    required this.freeWeeklyCents,
    required this.minWeeklyFreeCents,
    required this.belowMinimum,
    required this.bills,
    required this.boxes,
    required this.weeks,
    required this.currentWeekIndex,
  });

  final int year;
  final int month;
  final IncomeFrequency frequency;
  final int incomeCents;
  final int monthlyIncomeCents;
  final int autoDeductedCents;
  final int netIncomeCents;
  final int billsCents;
  final int nextMonthReserveTotalCents;
  final int boxesCents;
  final int freeMonthlyCents;
  final int freeWeeklyCents;
  final int minWeeklyFreeCents;
  final bool belowMinimum;
  final List<PlannedBill> bills;
  final List<PlannedBox> boxes;
  final List<WeekPlan> weeks;
  final int currentWeekIndex;

  bool get isWeekly => frequency == IncomeFrequency.weekly;
  bool get hasNothingPlanned => bills.isEmpty && boxes.isEmpty;
}

class MonthPlanner {
  const MonthPlanner._();

  static int _wholeRealCeiling(int cents) =>
      cents <= 0 ? 0 : ((cents + 99) ~/ 100) * 100;

  static Map<int, int> _distributeBalanced(
    int totalCents,
    List<int> indices,
    List<int> capacities,
  ) {
    if (indices.isEmpty || totalCents <= 0) {
      return const <int, int>{};
    }
    if (indices.length == 1) {
      return <int, int>{indices.first: totalCents};
    }

    final weights = <int, int>{
      for (final i in indices) i: max(0, capacities[i]),
    };
    final totalWeight = weights.values.fold<int>(0, (s, v) => s + v);

    final raw = <int, int>{};
    if (totalWeight > 0) {
      var assigned = 0;
      for (var pos = 0; pos < indices.length; pos++) {
        final idx = indices[pos];
        final part = pos == indices.length - 1
            ? totalCents - assigned
            : (totalCents * weights[idx]! / totalWeight).round();
        raw[idx] = max(0, part);
        assigned += raw[idx]!;
      }
    } else {
      final base = totalCents ~/ indices.length;
      final rem = totalCents - (base * indices.length);
      for (var pos = 0; pos < indices.length; pos++) {
        raw[indices[pos]] = base + (pos == indices.length - 1 ? rem : 0);
      }
    }

    final rounded = <int, int>{};
    var remaining = totalCents;
    for (var pos = 0; pos < indices.length; pos++) {
      final idx = indices[pos];
      if (pos == indices.length - 1) {
        rounded[idx] = max(0, remaining);
      } else {
        final desired = raw[idx]!;
        final whole = min(remaining, _wholeRealCeiling(desired));
        rounded[idx] = whole;
        remaining -= whole;
      }
    }
    return rounded;
  }

  static MonthPlan build({
    required UserProfile profile,
    required Family family,
    required List<FamilyMember> members,
    required List<Bill> bills,
    required List<SavingBox> boxes,
    List<CreditCard> cards = const <CreditCard>[],
    DateTime? referenceDate,
    int? targetYear,
    int? targetMonth,
  }) {
    final now = referenceDate ?? DateTime.now();
    final owner = WeekCalendar.ownerMonthOf(now);
    final year = targetYear ?? owner.year;
    final month = targetMonth ?? owner.month;

    final monthsAhead = (year - owner.year) * 12 + (month - owner.month);
    if (monthsAhead <= 0) {
      return _buildSingleMonth(
        profile: profile,
        family: family,
        members: members,
        bills: bills,
        boxes: boxes,
        cards: cards,
        now: now,
        owner: owner,
        year: year,
        month: month,
      );
    }

    // Carry forward projected savings and goal/installment progress month by month
    // from the current month up to the requested future month (capped at 12 months).
    final steps = min(monthsAhead, 12);
    var projectedBills = List<Bill>.from(bills);
    var projectedBoxes = List<SavingBox>.from(boxes);

    for (var step = 0; step < steps; step++) {
      final cursor = DateTime(owner.year, owner.month + step, 1);
      final stepPlan = _buildSingleMonth(
        profile: profile,
        family: family,
        members: members,
        bills: projectedBills,
        boxes: projectedBoxes,
        cards: cards,
        now: now,
        owner: owner,
        year: cursor.year,
        month: cursor.month,
      );

      final currentAddedByBill = <String, int>{};
      final nextReserveByBox = <String, int>{};
      if (stepPlan.isWeekly) {
        for (final w in stepPlan.weeks) {
          if (w.isPastWeek) continue;
          for (final sep in w.separations) {
            if (sep.isNextMonthReserve) {
              if (sep.boxId.isNotEmpty) {
                nextReserveByBox[sep.boxId] =
                    (nextReserveByBox[sep.boxId] ?? 0) + sep.amountCents;
              }
            } else if (sep.billId.isNotEmpty) {
              currentAddedByBill[sep.billId] =
                  (currentAddedByBill[sep.billId] ?? 0) + sep.amountCents;
            }
          }
        }
      }

      final boxBalanceById = <String, int>{
        for (final b in projectedBoxes) b.id: b.balanceCents,
      };

      projectedBills = projectedBills.map((bill) {
        if (!bill.isGoal && !bill.isInstallment) {
          return bill;
        }
        if (bill.isPaidFor(cursor.year, cursor.month) ||
            bill.remainingDebtCents <= 0) {
          return bill;
        }
        final plannedAdded = stepPlan.isWeekly
            ? (currentAddedByBill[bill.id] ?? 0) +
                (boxBalanceById[bill.linkedBoxId] ?? 0)
            : bill.effectiveMonthlyAmountCents;
        final contribution = min(bill.remainingDebtCents, plannedAdded);
        if (contribution <= 0) {
          return bill;
        }
        return Bill(
          id: bill.id,
          name: bill.name,
          category: bill.category,
          amountCents: bill.amountCents,
          dueDay: bill.dueDay,
          assigneeUid: bill.assigneeUid,
          autoDeduct: bill.autoDeduct,
          paidWeek: bill.paidWeek,
          isVariable: bill.isVariable,
          amountInputDay: bill.amountInputDay,
          isInstallment: bill.isInstallment,
          isGoal: bill.isGoal,
          goalMonths: bill.goalMonths,
          totalDebtCents: bill.totalDebtCents,
          downPaymentCents: bill.downPaymentCents,
          paidInstallmentsCents: bill.paidInstallmentsCents + contribution,
          paidMonths: bill.paidMonths,
          createdBy: bill.createdBy,
        );
      }).toList(growable: false);

      projectedBoxes = projectedBoxes.map((box) {
        if (box.isBillBox) {
          return SavingBox(
            id: box.id,
            name: box.name,
            icon: box.icon,
            allocationCents: box.allocationCents,
            period: box.period,
            balanceCents: nextReserveByBox[box.id] ?? 0,
            goalCents: box.goalCents,
            assigneeUid: box.assigneeUid,
            billId: box.billId,
            createdBy: box.createdBy,
          );
        }
        final monthlyAdd = box.period == IncomeFrequency.weekly
            ? box.allocationCents * stepPlan.weeks.where((w) => !w.isPastWeek).length
            : box.allocationCents;
        return SavingBox(
          id: box.id,
          name: box.name,
          icon: box.icon,
          allocationCents: box.allocationCents,
          period: box.period,
          balanceCents: box.balanceCents + monthlyAdd,
          goalCents: box.goalCents,
          assigneeUid: box.assigneeUid,
          billId: box.billId,
          createdBy: box.createdBy,
        );
      }).toList(growable: false);
    }

    return _buildSingleMonth(
      profile: profile,
      family: family,
      members: members,
      bills: projectedBills,
      boxes: projectedBoxes,
      cards: cards,
      now: now,
      owner: owner,
      year: year,
      month: month,
    );
  }

  static MonthPlan _buildSingleMonth({
    required UserProfile profile,
    required Family family,
    required List<FamilyMember> members,
    required List<Bill> bills,
    required List<SavingBox> boxes,
    required List<CreditCard> cards,
    required DateTime now,
    required ({int year, int month}) owner,
    required int year,
    required int month,
  }) {
    final calendarWeeks = WeekCalendar.weeksOfMonth(year, month);
    final weekCount = calendarWeeks.length;
    final rawCurrentIdx = WeekCalendar.weekIndexForDate(calendarWeeks, now);
    final currentWeekIdx = rawCurrentIdx >= 0 ? rawCurrentIdx : 0;

    final incomes = <String, int>{
      for (final m in members) m.uid: m.monthlyIncomeCents,
    };
    incomes[profile.uid] = profile.monthlyIncomeCents;
    final totalIncome = incomes.values.fold<int>(0, (sum, v) => sum + v);
    final myMonthly = profile.monthlyIncomeCents;

    int share(int amount, String assigneeUid) {
      if (assigneeUid.isNotEmpty) {
        return assigneeUid == profile.uid ? amount : 0;
      }
      if (totalIncome > 0) {
        return (amount * myMonthly / totalIncome).round();
      }
      return (amount / max(1, incomes.length)).round();
    }

    // Index bill-linked boxes by billId so we know exact saved balance per bill
    // and avoid double-counting them as general savings boxes.
    final billBoxByBillId = <String, SavingBox>{};
    final generalBoxes = <SavingBox>[];
    for (final box in boxes) {
      if (box.isBillBox) {
        billBoxByBillId[box.billId] = box;
      } else {
        generalBoxes.add(box);
      }
    }

    final plannedBills = <PlannedBill>[];
    for (final bill in bills) {
      if (bill.isInstallmentPaidOff) {
        continue;
      }
      final monthlyAmount = bill.effectiveMonthlyAmountCents;
      final linkedBox = billBoxByBillId[bill.id];
      final paid = bill.isPaidFor(year, month);
      if (bill.autoDeduct && bill.assigneeUid.isNotEmpty) {
        if (bill.assigneeUid == profile.uid) {
          plannedBills.add(
            PlannedBill(
              bill: bill,
              shareCents: monthlyAmount,
              autoDeducted: true,
              isPaidThisMonth: paid,
              boxId: linkedBox?.id ?? bill.linkedBoxId,
              boxBalanceCents: linkedBox?.balanceCents ?? 0,
            ),
          );
        }
        continue;
      }
      final mine = share(monthlyAmount, bill.assigneeUid);
      if (mine > 0) {
        plannedBills.add(
          PlannedBill(
            bill: bill,
            shareCents: mine,
            autoDeducted: false,
            isPaidThisMonth: paid,
            boxId: linkedBox?.id ?? bill.linkedBoxId,
            boxBalanceCents: linkedBox?.balanceCents ?? 0,
          ),
        );
      }
    }
    // Include credit cards (invoice + recurring subscriptions + purchases) as bills due on card.dueDay.
    // Respects card.closingDay: charges after closingDay fall into next month's invoice!
    final isViewingCurrentMonthForCards =
        year == owner.year && month == owner.month;
    for (final card in cards) {
      final cardDueCents = card.dueCentsForMonth(
        isCurrentMonth: isViewingCurrentMonthForCards,
        todayDay: now.day,
      );
      if (cardDueCents <= 0) {
        continue;
      }
      final mine = share(cardDueCents, card.assigneeUid);
      if (mine <= 0) {
        continue;
      }
      final linkedBox = billBoxByBillId[card.linkedBoxId];
      final paid = card.isPaidFor(year, month);
      plannedBills.add(
        PlannedBill(
          bill: Bill(
            id: card.linkedBoxId,
            name: 'Cartão ${card.name}',
            category: BillCategory.other,
            amountCents: cardDueCents,
            dueDay: card.dueDay,
            invoiceOpenDay: card.closingDay,
            assigneeUid: card.assigneeUid,
            paidMonths: card.paidMonths,
          ),
          shareCents: mine,
          autoDeducted: false,
          isPaidThisMonth: paid,
          boxId: linkedBox?.id ?? card.linkedBoxId,
          boxBalanceCents: linkedBox?.balanceCents ?? 0,
        ),
      );
    }

    plannedBills.sort((a, b) => a.bill.dueDay.compareTo(b.bill.dueDay));

    // Include general boxes PLUS protect family Mercado & Imprevistos if missing.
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

    final plannedBoxes = <PlannedBox>[];
    for (final box in effectiveBoxes) {
      final mine = share(box.allocationCents, box.assigneeUid);
      if (mine <= 0) {
        continue;
      }
      final isMonthly = box.period == IncomeFrequency.monthly;
      plannedBoxes.add(
        PlannedBox(
          box: box,
          shareCents: mine,
          monthlyCents: isMonthly
              ? mine
              : CurrencyUtils.toMonthlyCents(mine, IncomeFrequency.weekly),
          weeklyCents: isMonthly
              ? CurrencyUtils.toWeeklyCents(mine, IncomeFrequency.monthly)
              : mine,
        ),
      );
    }

    final autoDeducted = plannedBills
        .where((b) => b.autoDeducted && !b.isPaidThisMonth)
        .fold<int>(0, (sum, b) => sum + b.shareCents);
    final billsToPay = plannedBills
        .where((b) => !b.autoDeducted && !b.isPaidThisMonth)
        .fold<int>(0, (sum, b) => sum + b.remainingCents);
    final boxesMonthly =
        plannedBoxes.fold<int>(0, (sum, b) => sum + b.monthlyCents);

    final net = myMonthly - autoDeducted;
    final freeMonthly = net - billsToPay - boxesMonthly;
    final freeWeekly =
        CurrencyUtils.toWeeklyCents(freeMonthly, IncomeFrequency.monthly);
    final minWeekly = family.minWeeklyFreeCents;

    /// Returns the LAST week index whose Sunday (`end`) is strictly BEFORE
    /// `dueDate`, so the user always separates the money BEFORE the due date
    /// and never pays late/interest (e.g., due 01/01 -> must be ready by Week 4
    /// ending 27/12, NOT Week 5 ending 03/01!).
    int safeSeparationWeekIndexFor(Bill bill) {
      final lastDay = DateTime(year, month + 1, 0).day;
      final dueDate = DateTime(year, month, min(bill.dueDay, lastDay));
      for (var i = weekCount - 1; i >= 0; i--) {
        if (calendarWeeks[i].end.isBefore(dueDate)) {
          return i;
        }
      }
      return 0;
    }

    int dueWeekIndexFor(Bill bill) {
      final lastDay = DateTime(year, month + 1, 0).day;
      final dueDate = DateTime(year, month, min(bill.dueDay, lastDay));
      final idx = WeekCalendar.weekIndexForDate(calendarWeeks, dueDate);
      if (idx >= 0) {
        return idx;
      }
      if (dueDate.isBefore(calendarWeeks.first.start)) {
        return 0;
      }
      return weekCount - 1;
    }

    int autoDeductWeekIndexFor(Bill bill) {
      if (bill.paidWeek >= 4) {
        return weekCount - 1;
      }
      if (bill.paidWeek >= 1) {
        return min(bill.paidWeek - 1, weekCount - 1);
      }
      return dueWeekIndexFor(bill);
    }

    final isWeekly = profile.incomeFrequency == IncomeFrequency.weekly;
    final weeks = <WeekPlan>[];
    var nextMonthReserveTotal = 0;

    if (isWeekly) {
      // Only plan from the current week forward when viewing the current month.
      // Past weeks (w < activeStartWeek) receive zero new separations.
      final isViewingCurrentMonth =
          year == owner.year && month == owner.month;
      final isViewingPastMonth =
          year < owner.year || (year == owner.year && month < owner.month);
      final activeStartWeek = isViewingPastMonth
          ? weekCount
          : (isViewingCurrentMonth ? currentWeekIdx : 0);

      final autoPerWeek = List<int>.filled(weekCount, 0);
      for (final line
          in plannedBills.where((b) => b.autoDeducted && !b.isPaidThisMonth)) {
        final wIdx = autoDeductWeekIndexFor(line.bill);
        if (wIdx >= activeStartWeek) {
          autoPerWeek[wIdx] += line.shareCents;
        }
      }

      final weekIncomePerWeek = List<int>.generate(
        weekCount,
        (w) => w < activeStartWeek
            ? 0
            : max(
                0,
                profile.incomeCents -
                    profile.missedDeductionCentsForRange(
                      calendarWeeks[w].start,
                      calendarWeeks[w].end,
                    ),
              ),
      );

      final netPerWeek = List<int>.generate(
        weekCount,
        (w) => w < activeStartWeek
            ? 0
            : max(0, weekIncomePerWeek[w] - autoPerWeek[w]),
      );
      final fundedWeeks = <int>[
        for (var w = activeStartWeek; w < weekCount; w++)
          if (netPerWeek[w] > 0) w,
      ];
      final activeWeeks = fundedWeeks.isEmpty
          ? <int>[for (var w = activeStartWeek; w < weekCount; w++) w]
          : fundedWeeks;

      final boxesPerWeek = List<int>.filled(weekCount, 0);
      for (final b in plannedBoxes) {
        if (b.box.period == IncomeFrequency.weekly) {
          for (final w in activeWeeks) {
            boxesPerWeek[w] += b.shareCents;
          }
        } else {
          final dist = _distributeBalanced(
            b.shareCents,
            activeWeeks,
            netPerWeek,
          );
          for (final entry in dist.entries) {
            boxesPerWeek[entry.key] += entry.value;
          }
        }
      }

      final freeTracker = List<int>.generate(
        weekCount,
        (w) => w < activeStartWeek
            ? 0
            : weekIncomePerWeek[w] - autoPerWeek[w] - boxesPerWeek[w],
      );

      final separationsPerWeek =
          List<List<WeekSeparationItem>>.generate(weekCount, (_) => []);
      final duePerWeek = List<List<PlannedBill>>.generate(weekCount, (_) => []);

      final orderedBills = plannedBills.where((b) => !b.autoDeducted).toList()
        ..sort((a, b) {
          if (a.bill.isGoal != b.bill.isGoal) {
            return a.bill.isGoal ? 1 : -1;
          }
          return 0;
        });

      for (final line in orderedBills) {
        final dueIdx = dueWeekIndexFor(line.bill);
        final safeIdx = safeSeparationWeekIndexFor(line.bill);
        final lastDayThisMonth = DateTime(year, month + 1, 0).day;
        final dueDateThisMonth =
            DateTime(year, month, min(line.bill.dueDay, lastDayThisMonth));
        // If dueDate falls before Week 1 of this month (e.g. 01/01 when Jan
        // Week 1 starts on 04/01), that due date actually belonged to the last
        // week of the previous month (Dec Week 5: 28/12–03/01), not Jan Week 1!
        final dueBelongsToPrevMonth =
            dueDateThisMonth.isBefore(calendarWeeks.first.start);

        var payWeekIdx = dueIdx;
        bool isInvoiceOpenByWeek(int wIdx) {
          final openDay = line.bill.invoiceOpenDay;
          if (openDay <= 0 || openDay > line.bill.dueDay) {
            // No open-day restriction, or opens in the previous month.
            return true;
          }
          final openDate = DateTime(year, month, min(openDay, lastDayThisMonth));
          return !calendarWeeks[wIdx].end.isBefore(openDate);
        }

        // 1. Current month's bill (only if NOT paid this month, NOT belonging
        //    to the previous month's final week, and on/after activeStartWeek).
        //    Always target `safeIdx` (week ending strictly BEFORE dueDate) so money
        //    is ready before the due date with zero risk of interest!
        if (!dueBelongsToPrevMonth &&
            !line.isPaidThisMonth &&
            activeStartWeek < weekCount) {
          final rawRemaining = line.remainingCents;
          final effectiveDueIdx = max(safeIdx, activeStartWeek);
          final preDueFunded = <int>[
            for (var w = activeStartWeek; w <= effectiveDueIdx; w++)
              if (netPerWeek[w] > 0) w,
          ];
          final candidates = preDueFunded.isEmpty
              ? <int>[effectiveDueIdx]
              : preDueFunded;

          // Goals can NEVER push any week into negative free balance.
          final totalPositiveRoom = candidates.fold<int>(
            0,
            (s, w) => s + max(0, freeTracker[w]),
          );
          final remaining = line.bill.isGoal
              ? min(rawRemaining, totalPositiveRoom)
              : rawRemaining;

          if (remaining == 0) {
            if (rawRemaining == 0) {
              if (isInvoiceOpenByWeek(activeStartWeek)) {
                payWeekIdx = activeStartWeek;
              }
              separationsPerWeek[effectiveDueIdx].add(
                WeekSeparationItem(
                  label: line.bill.name,
                  amountCents: 0,
                  dueDay: line.bill.dueDay,
                  partIndex: 1,
                  partTotal: 1,
                  isNextMonthReserve: false,
                  isVariable: line.bill.isVariable,
                  boxId: line.boxId,
                  billId: line.bill.id,
                  currentBoxBalanceCents: line.boxBalanceCents,
                  expectedBoxBalanceCents: line.shareCents,
                  isAlreadyCovered: true,
                ),
              );
            }
          } else {
            final canPayWholeInDueWeek =
                candidates.contains(effectiveDueIdx) &&
                    (freeTracker[effectiveDueIdx] - remaining) >= minWeekly;

            final Map<int, int> currentAlloc;
            if (canPayWholeInDueWeek) {
              currentAlloc = <int, int>{effectiveDueIdx: remaining};
            } else {
              final capacities = List<int>.generate(
                weekCount,
                (w) => line.bill.isGoal
                    ? max(0, freeTracker[w])
                    : max(0, freeTracker[w] - minWeekly),
              );
              currentAlloc = _distributeBalanced(
                remaining,
                candidates,
                capacities,
              );
            }

            final nonZeroWeeks = currentAlloc.entries
                .where((e) => e.value > 0)
                .toList()
              ..sort((a, b) => a.key.compareTo(b.key));

            var runningExpected = line.boxBalanceCents;
            final baseProgress = (line.bill.isGoal || line.bill.isInstallment)
                ? line.bill.downPaymentCents + line.bill.paidInstallmentsCents
                : 0;
            final targetCents = (line.bill.isGoal || line.bill.isInstallment)
                ? line.bill.totalDebtCents
                : 0;
            for (var pos = 0; pos < nonZeroWeeks.length; pos++) {
              final entry = nonZeroWeeks[pos];
              final beforeThisWeek = runningExpected;
              runningExpected += entry.value;
              freeTracker[entry.key] -= entry.value;
              if (runningExpected >= line.shareCents &&
                  isInvoiceOpenByWeek(entry.key) &&
                  entry.key < payWeekIdx) {
                payWeekIdx = entry.key;
              }
              separationsPerWeek[entry.key].add(
                WeekSeparationItem(
                  label: line.bill.name,
                  amountCents: entry.value,
                  dueDay: line.bill.dueDay,
                  partIndex: pos + 1,
                  partTotal: nonZeroWeeks.length,
                  isNextMonthReserve: false,
                  isVariable: line.bill.isVariable,
                  boxId: line.boxId,
                  billId: line.bill.id,
                  currentBoxBalanceCents: beforeThisWeek,
                  expectedBoxBalanceCents: runningExpected,
                  isAlreadyCovered: false,
                  isGoal: line.bill.isGoal,
                  isInstallment: line.bill.isInstallment,
                  totalTargetCents: targetCents,
                  totalProgressAfterCents: baseProgress + runningExpected,
                ),
              );
            }
          }
        }
        if (!dueBelongsToPrevMonth) {
          duePerWeek[payWeekIdx].add(line);
        }

        // 2. Next-month reserve (only in funded weeks >= activeStartWeek whose
        //    Sunday ends strictly BEFORE next month's due date!)
        final nextMonthDate = DateTime(year, month + 1, 1);
        final nextLastDay =
            DateTime(nextMonthDate.year, nextMonthDate.month + 1, 0).day;
        final nextDueDate = DateTime(
          nextMonthDate.year,
          nextMonthDate.month,
          min(line.bill.dueDay, nextLastDay),
        );
        final startReserveWeek = max(
          activeStartWeek,
          (line.isPaidThisMonth || dueBelongsToPrevMonth)
              ? activeStartWeek
              : dueIdx + 1,
        );
        final postDueFunded = line.bill.hasNextMonthInstallment
            ? <int>[
                for (var w = startReserveWeek; w < weekCount; w++)
                  if (netPerWeek[w] > 0 &&
                      calendarWeeks[w].end.isBefore(nextDueDate))
                    w,
              ]
            : const <int>[];
        if (postDueFunded.isNotEmpty) {
          final existingForNext = line.isPaidThisMonth ? line.boxBalanceCents : 0;
          final remainingForNext = max(0, line.shareCents - existingForNext);
          if (remainingForNext > 0) {
            final reserveSlice = line.isPaidThisMonth
                ? _wholeRealCeiling(
                    (remainingForNext / postDueFunded.length).round(),
                  )
                : _wholeRealCeiling((line.shareCents / weekCount).round());
            if (reserveSlice > 0) {
              var runningNext = existingForNext;
              for (var pos = 0; pos < postDueFunded.length; pos++) {
                final w = postDueFunded[pos];
                // REALISTIC INCOME GUARD: only reserve for next month from REAL
                // surplus above minWeekly so we never break the user's actual budget!
                final realSurplus = max(0, freeTracker[w] - minWeekly);
                final capped = min(reserveSlice, (realSurplus ~/ 100) * 100);
                final slice = min(
                  capped,
                  max(0, line.shareCents - runningNext),
                );
                if (slice <= 0) {
                  continue;
                }
                final beforeNext = runningNext;
                runningNext += slice;
                nextMonthReserveTotal += slice;
                freeTracker[w] -= slice;
                separationsPerWeek[w].add(
                  WeekSeparationItem(
                    label: line.bill.name,
                    amountCents: slice,
                    dueDay: line.bill.dueDay,
                    partIndex: pos + 1,
                    partTotal: postDueFunded.length,
                    isNextMonthReserve: true,
                    isVariable: line.bill.isVariable,
                    boxId: line.boxId,
                    billId: line.bill.id,
                    currentBoxBalanceCents: beforeNext,
                    expectedBoxBalanceCents: runningNext,
                    isAlreadyCovered: beforeNext >= runningNext,
                  ),
                );
                // If the next month's invoice already opens in THIS month
                // (e.g. Internet due day 1, invoice opens day 20) and we have
                // the full amount ready in this week, schedule it to be paid now!
                if (line.bill.invoiceOpenDay > 0 &&
                    line.bill.invoiceOpenDay > line.bill.dueDay &&
                    runningNext >= line.shareCents) {
                  final openDate = DateTime(
                    year,
                    month,
                    min(line.bill.invoiceOpenDay, lastDayThisMonth),
                  );
                  if (!calendarWeeks[w].end.isBefore(openDate) &&
                      !duePerWeek[w].any((d) => d.bill.id == line.bill.id)) {
                    duePerWeek[w].add(
                      PlannedBill(
                        bill: line.bill,
                        shareCents: line.shareCents,
                        autoDeducted: false,
                        isPaidThisMonth: false,
                        boxId: line.boxId,
                        boxBalanceCents: runningNext,
                      ),
                    );
                  }
                }
              }
              // If nextDueDate (e.g. 01/01) actually falls inside a week of THIS
              // month (e.g. Dec Week 5: 28/12–03/01) and we didn't already schedule
              // it earlier via invoiceOpenDay, place it in that exact week!
              final nextDueInThisMonthIdx =
                  WeekCalendar.weekIndexForDate(calendarWeeks, nextDueDate);
              if (nextDueInThisMonthIdx >= 0 &&
                  runningNext >= line.shareCents &&
                  !duePerWeek.any(
                    (list) => list.any(
                      (d) =>
                          d.bill.id == line.bill.id && !d.isPaidThisMonth,
                    ),
                  )) {
                duePerWeek[nextDueInThisMonthIdx].add(
                  PlannedBill(
                    bill: line.bill,
                    shareCents: line.shareCents,
                    autoDeducted: false,
                    isPaidThisMonth: false,
                    boxId: line.boxId,
                    boxBalanceCents: runningNext,
                  ),
                );
              }
            }
          }
        }
      }

      for (var w = 0; w < weekCount; w++) {
        final isPast = w < activeStartWeek;
        final seps = separationsPerWeek[w];
        final currentBills = seps
            .where((s) => !s.isNextMonthReserve)
            .fold<int>(0, (sum, s) => sum + s.amountCents);
        final nextReserve = seps
            .where((s) => s.isNextMonthReserve)
            .fold<int>(0, (sum, s) => sum + s.amountCents);
        final free = freeTracker[w];

        weeks.add(
          WeekPlan(
            week: w + 1,
            calendarWeek: calendarWeeks[w],
            isCurrentWeek: w == rawCurrentIdx,
            isPastWeek: isPast,
            incomeCents: isPast ? 0 : weekIncomePerWeek[w],
            autoDeductedCents: autoPerWeek[w],
            billsProvisionCents: currentBills,
            nextMonthReserveCents: nextReserve,
            boxesCents: boxesPerWeek[w],
            freeCents: free,
            separations: seps,
            billsDue: duePerWeek[w],
            belowMinimum: !isPast && family.setupCompleted && free < minWeekly,
          ),
        );
      }
    }

    final below = isWeekly
        ? weeks.any((w) => w.belowMinimum)
        : family.setupCompleted && freeWeekly < minWeekly;

    return MonthPlan(
      year: year,
      month: month,
      frequency: profile.incomeFrequency,
      incomeCents: profile.incomeCents,
      monthlyIncomeCents: myMonthly,
      autoDeductedCents: autoDeducted,
      netIncomeCents: net,
      billsCents: billsToPay,
      nextMonthReserveTotalCents: nextMonthReserveTotal,
      boxesCents: boxesMonthly,
      freeMonthlyCents: freeMonthly,
      freeWeeklyCents: freeWeekly,
      minWeeklyFreeCents: minWeekly,
      belowMinimum: below,
      bills: plannedBills,
      boxes: plannedBoxes,
      weeks: weeks,
      currentWeekIndex: currentWeekIdx,
    );
  }
}
