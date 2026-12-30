import 'dart:math';

import '../models/bill.dart';
import '../models/credit_card.dart';
import '../models/family.dart';
import '../models/saving_box.dart';
import '../models/user_profile.dart';
import 'currency_utils.dart';
import 'week_calendar.dart';

/// Status of a bill's (or card's) FULL family saving box for a given month.
///
/// Enforces the rule that the current box balance ONLY counts toward the next
/// month (or toward a future month's progress bar) once the current/previous
/// month's bill is paid.
class BillBoxAllocation {
  const BillBoxAllocation({
    required this.rawBoxBalanceCents,
    required this.countedForMonthCents,
    required this.reservedForNextMonthCents,
    required this.heldForPreviousMonthCents,
    required this.isPaidThisMonth,
    required this.isPreviousMonthPaid,
    required this.isWaitingPreviousPayment,
  });

  /// Actual full balance currently sitting in the family's linked box.
  final int rawBoxBalanceCents;

  /// Full balance that counts toward the selected month's progress bar.
  final int countedForMonthCents;

  /// When [isPaidThisMonth] is true, balance already saved for the next month.
  final int reservedForNextMonthCents;

  /// When viewing a future month whose previous month is still unpaid, balance
  /// that is still reserved for that previous month (not counted here).
  final int heldForPreviousMonthCents;

  final bool isPaidThisMonth;
  final bool isPreviousMonthPaid;
  final bool isWaitingPreviousPayment;

  /// Computes the box allocation for `(year, month)` relative to `referenceDate`.
  static BillBoxAllocation compute({
    required int rawBoxBalanceCents,
    required bool isPaidThisMonth,
    required bool isPreviousMonthPaid,
    required int year,
    required int month,
    DateTime? referenceDate,
  }) {
    final safeBalance = max(0, rawBoxBalanceCents);
    final owner = WeekCalendar.ownerMonthOf(referenceDate ?? DateTime.now());
    final isFutureMonth =
        year > owner.year || (year == owner.year && month > owner.month);

    if (isPaidThisMonth) {
      return BillBoxAllocation(
        rawBoxBalanceCents: safeBalance,
        countedForMonthCents: 0,
        reservedForNextMonthCents: safeBalance,
        heldForPreviousMonthCents: 0,
        isPaidThisMonth: true,
        isPreviousMonthPaid: isPreviousMonthPaid,
        isWaitingPreviousPayment: false,
      );
    }

    if (isFutureMonth && !isPreviousMonthPaid) {
      return BillBoxAllocation(
        rawBoxBalanceCents: safeBalance,
        countedForMonthCents: 0,
        reservedForNextMonthCents: 0,
        heldForPreviousMonthCents: safeBalance,
        isPaidThisMonth: false,
        isPreviousMonthPaid: false,
        isWaitingPreviousPayment: true,
      );
    }

    return BillBoxAllocation(
      rawBoxBalanceCents: safeBalance,
      countedForMonthCents: safeBalance,
      reservedForNextMonthCents: 0,
      heldForPreviousMonthCents: 0,
      isPaidThisMonth: false,
      isPreviousMonthPaid: isPreviousMonthPaid,
      isWaitingPreviousPayment: false,
    );
  }
}

class PlannedBill {
  const PlannedBill({
    required this.bill,
    required this.shareCents,
    required this.autoDeducted,
    required this.isPaidThisMonth,
    required this.boxId,
    required this.boxBalanceCents,
    this.fullBoxBalanceCents,
    this.nextMonthShareCents,
    this.nextMonthFullCents,
    this.dueYear,
    this.dueMonth,
  });

  final Bill bill;
  final int shareCents;
  final bool autoDeducted;
  final bool isPaidThisMonth;
  final String boxId;

  /// Member's internal share of the box balance (used to compute [remainingCents]
  /// without double-counting across family members).
  final int boxBalanceCents;

  /// Full family balance of the linked saving box (always 100%, never split).
  final int? fullBoxBalanceCents;

  /// Optional override for the next-month reserve target (used by credit cards
  /// so one-time purchases are NOT reserved again for next month).
  final int? nextMonthShareCents;

  /// Optional override for the FULL family next-month reserve target (avoids
  /// rounding drift and keeps shared credit card reserves accurate).
  final int? nextMonthFullCents;

  /// Real year/month of the due invoice (important when a next-month bill like
  /// 01/01 appears inside December's planning weeks).
  final int? dueYear;
  final int? dueMonth;

  /// Full family box balance (falls back to [boxBalanceCents] if unset).
  int get effectiveFullBoxBalanceCents => fullBoxBalanceCents ?? boxBalanceCents;

  /// Full family amount due for this bill/card in the month.
  int get fullAmountCents => bill.effectiveMonthlyAmountCents;

  int get effectiveNextMonthShareCents => nextMonthShareCents ?? shareCents;

  int get effectiveNextMonthFullCents =>
      nextMonthFullCents ?? bill.effectiveMonthlyAmountCents;

  String dueDateLabel(int fallbackMonth) {
    final m = (dueMonth ?? fallbackMonth).toString().padLeft(2, '0');
    final d = bill.dueDay.toString().padLeft(2, '0');
    return '$d/$m';
  }

  int get week => bill.effectiveWeek;
  int get remainingCents =>
      isPaidThisMonth ? 0 : max(0, shareCents - boxBalanceCents);
  bool get isCoveredByBox =>
      !isPaidThisMonth && effectiveFullBoxBalanceCents >= fullAmountCents;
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

enum PlanHealthStatus { healthy, attention, critical }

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
    this.boxAmountsById = const <String, int>{},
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
  final Map<String, int> boxAmountsById;

  String get rangeLabel => calendarWeek.shortRangeLabel;

  /// Total still needed to separate in this week (excludes already-covered items).
  int get remainingSeparationsCents => separations
      .where((s) => !s.isAlreadyCovered)
      .fold<int>(0, (sum, s) => sum + s.amountCents);

  /// Safe-to-spend average per day during this week (0 when negative/zero).
  int get dailyFreeCents => freeCents <= 0 ? 0 : freeCents ~/ 7;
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

  /// Total committed in the month (auto-deducted bills + bills to pay + boxes).
  int get committedCents => autoDeductedCents + billsCents + boxesCents;

  /// Ratio of monthly income already committed (`0.0` when income <= 0).
  double get commitmentRatio =>
      CurrencyUtils.ratioOf(committedCents, monthlyIncomeCents);

  /// Ratio of monthly income directed to savings boxes and next-month reserves.
  double get savingsRate => CurrencyUtils.ratioOf(
        boxesCents + nextMonthReserveTotalCents,
        monthlyIncomeCents,
      );

  int get paidBillsCount => bills.where((b) => b.isPaidThisMonth).length;
  int get pendingBillsCount => bills.where((b) => !b.isPaidThisMonth).length;

  /// Non-auto pending bills ordered by due day.
  List<PlannedBill> get upcomingPendingBills {
    final list = bills
        .where((b) => !b.isPaidThisMonth && !b.autoDeducted)
        .toList();
    list.sort((a, b) => a.bill.dueDay.compareTo(b.bill.dueDay));
    return list;
  }

  /// Safe-to-spend average per day (weekly/7 for weekly income, monthly/daysInMonth otherwise).
  int get dailyFreeCents {
    if (isWeekly) {
      return freeWeeklyCents <= 0 ? 0 : freeWeeklyCents ~/ 7;
    }
    final daysInMonth = DateTime(year, month + 1, 0).day;
    return freeMonthlyCents <= 0 ? 0 : freeMonthlyCents ~/ daysInMonth;
  }

  /// Overall financial health indicator for the current plan.
  PlanHealthStatus get healthStatus {
    final hasNegativeActiveWeek =
        isWeekly && weeks.any((w) => !w.isPastWeek && w.freeCents < 0);
    if (freeMonthlyCents < 0 || hasNegativeActiveWeek) {
      return PlanHealthStatus.critical;
    }
    if (belowMinimum || commitmentRatio > 0.85) {
      return PlanHealthStatus.attention;
    }
    return PlanHealthStatus.healthy;
  }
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
    final allocation = <int, int>{for (final i in indices) i: 0};
    var remaining = totalCents;

    // Treat each week's available room as a hard ceiling. Repeatedly split
    // the remaining amount by the room in each week, saturate full weeks,
    // and redistribute only into weeks that still have capacity.
    while (remaining > 0) {
      final available = <int, int>{
        for (final i in indices)
          if (max(0, capacities[i] - allocation[i]!) > 0)
            i: max(0, capacities[i] - allocation[i]!),
      };
      if (available.isEmpty) break;

      final totalRoom = available.values.fold<int>(0, (sum, v) => sum + v);
      final roundTarget = min(remaining, totalRoom);
      var assignedThisRound = 0;
      final ordered = available.keys.toList()..sort();
      for (var pos = 0; pos < ordered.length; pos++) {
        final i = ordered[pos];
        final proposed = pos == ordered.length - 1
            ? roundTarget - assignedThisRound
            : (roundTarget * available[i]! / totalRoom).floor();
        final amount = min(available[i]!, proposed);
        allocation[i] = allocation[i]! + amount;
        assignedThisRound += amount;
      }
      remaining -= assignedThisRound;

      // Distribute rounding cents in a stable order, without crossing a cap.
      if (remaining > 0) {
        for (final i in ordered) {
          if (remaining == 0) break;
          if (allocation[i]! < capacities[i]) {
            allocation[i] = allocation[i]! + 1;
            remaining--;
          }
        }
      }
      if (assignedThisRound == 0 && remaining > 0) break;
    }
    return <int, int>{
      for (final entry in allocation.entries)
        if (entry.value > 0) entry.key: entry.value,
    };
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
    bool spreadEvenly = false,
    Map<String, int> billMaxWeeks = const <String, int>{},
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
        spreadEvenly: spreadEvenly,
        billMaxWeeks: billMaxWeeks,
      );
    }

    // Carry forward projected savings and goal/installment progress month by month
    // from the current month up to the requested future month (capped at 12 months).
    final steps = min(monthsAhead, 12);
    var projectedBills = List<Bill>.from(bills);
    var projectedBoxes = List<SavingBox>.from(boxes);
    var projectedCards = List<CreditCard>.from(cards);

    for (var step = 0; step < steps; step++) {
      final cursor = DateTime(owner.year, owner.month + step, 1);
      final stepPlan = _buildSingleMonth(
        profile: profile,
        family: family,
        members: members,
        bills: projectedBills,
        boxes: projectedBoxes,
        cards: projectedCards,
        now: now,
        owner: owner,
        year: cursor.year,
        month: cursor.month,
      );
      projectedCards = projectedCards
          .map(
            (c) => c.advanceOneMonth(
              cycleAlreadyClosed: step == 0 && c.isClosedForDay(now.day),
              currentMonthPaid:
                  step == 0 && c.isPaidFor(cursor.year, cursor.month),
            ),
          )
          .toList(growable: false);

      final nextReserveByBox = <String, int>{};
      if (stepPlan.isWeekly) {
        for (final w in stepPlan.weeks) {
          if (w.isPastWeek) continue;
          for (final sep in w.separations) {
            if (sep.isNextMonthReserve && sep.boxId.isNotEmpty) {
              nextReserveByBox[sep.boxId] =
                  (nextReserveByBox[sep.boxId] ?? 0) + sep.amountCents;
            }
          }
        }
      }

      final billById = <String, Bill>{for (final b in projectedBills) b.id: b};
      final plannedByBillId = <String, PlannedBill>{
        for (final pb in stepPlan.bills) pb.bill.id: pb,
      };

      projectedBills = projectedBills
          .map((bill) {
            if (!bill.isGoal && !bill.isInstallment) {
              return bill;
            }
            if (bill.isGoal && !bill.hasGoalStartedFor(cursor.year, cursor.month)) {
              return bill;
            }
            if (bill.isPaidFor(cursor.year, cursor.month) ||
                bill.remainingDebtCents <= 0) {
              return bill;
            }
            // Advance by the FULL family monthly installment/goal amount (not just
            // one member's share) so future months accurately subtract the full
            // paid installment (e.g. R$ 1.000 for PS5) from remaining debt.
            final contribution = min(
              bill.remainingDebtCents,
              bill.effectiveMonthlyAmountCents,
            );
            if (contribution <= 0) {
              return bill;
            }
            return bill.copyWith(
              paidInstallmentsCents: bill.paidInstallmentsCents + contribution,
            );
          })
          .toList(growable: false);

      projectedBoxes = projectedBoxes
          .map((box) {
            if (box.isBillBox) {
              // Next month starts with ONLY the next-month reserve saved after the
              // due date (0 for installments/bills without next-month reserve like PS5).
              // Scale shared bill reserves back up to the full family total so the
              // next month's proportional share doesn't double-discount it.
              final myReserve = nextReserveByBox[box.id] ?? 0;
              var familyReserve = myReserve;
              final linkedBill = billById[box.billId];
              final linkedPlanned = plannedByBillId[box.billId];
              final alreadyPaid =
                  linkedBill?.isPaidFor(cursor.year, cursor.month) ??
                  linkedPlanned?.isPaidThisMonth ??
                  false;
              final isSharedLinked =
                  linkedBill != null
                      ? linkedBill.assigneeUid.isEmpty
                      : (linkedPlanned?.bill.isShared ?? false);
              if (myReserve > 0 && isSharedLinked) {
                final myNextShare =
                    linkedPlanned?.effectiveNextMonthShareCents ?? 0;
                final fullNextTarget =
                    linkedPlanned?.effectiveNextMonthFullCents ??
                    linkedBill?.effectiveMonthlyAmountCents ??
                    0;
                if (myNextShare > 0 && fullNextTarget > myNextShare) {
                  familyReserve = min(
                    fullNextTarget,
                    (myReserve * fullNextTarget / myNextShare).round(),
                  );
                }
              }
              final nextBalance = alreadyPaid
                  ? max(box.balanceCents, familyReserve)
                  : familyReserve;
              return box.copyWith(balanceCents: nextBalance);
            }
            final monthlyAdd = box.period == IncomeFrequency.weekly
                ? box.allocationCents *
                      stepPlan.weeks.where((w) => !w.isPastWeek).length
                : box.allocationCents;
            return box.copyWith(balanceCents: box.balanceCents + monthlyAdd);
          })
          .toList(growable: false);
    }

    return _buildSingleMonth(
      profile: profile,
      family: family,
      members: members,
      bills: projectedBills,
      boxes: projectedBoxes,
      cards: projectedCards,
      now: now,
      owner: owner,
      year: year,
      month: month,
      spreadEvenly: spreadEvenly,
      billMaxWeeks: billMaxWeeks,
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
    bool spreadEvenly = false,
    Map<String, int> billMaxWeeks = const <String, int>{},
  }) {
    final calendarWeeks = WeekCalendar.weeksOfMonth(year, month);
    final weekCount = calendarWeeks.length;
    final rawCurrentIdx = WeekCalendar.weekIndexForDate(calendarWeeks, now);
    final currentWeekIdx = rawCurrentIdx >= 0 ? rawCurrentIdx : 0;

    final incomes = <String, int>{
      for (final m in members) m.uid: m.monthlyIncomeCents,
    };
    incomes[profile.uid] = profile.monthlyIncomeCents;
    final myMonthly = profile.monthlyIncomeCents;

    // Subtract each member's exclusive/auto-deducted bills (e.g. Rent paid solo
    // by one member) before computing proportional shares of shared family bills,
    // so both members end every week balanced and positive!
    final exclusiveBillsByUid = <String, int>{};
    for (final bill in bills) {
      if (bill.isInstallmentPaidOff || bill.assigneeUid.isEmpty) continue;
      final amt = bill.effectiveMonthlyAmountCents;
      if (amt <= 0) continue;
      exclusiveBillsByUid[bill.assigneeUid] =
          (exclusiveBillsByUid[bill.assigneeUid] ?? 0) + amt;
    }
    final netIncomes = <String, int>{
      for (final entry in incomes.entries)
        entry.key: max(0, entry.value - (exclusiveBillsByUid[entry.key] ?? 0)),
    };
    final totalNetIncome = netIncomes.values.fold<int>(0, (sum, v) => sum + v);
    final myNetMonthly = netIncomes[profile.uid] ?? myMonthly;
    final totalIncome = incomes.values.fold<int>(0, (sum, v) => sum + v);

    int share(int amount, String assigneeUid) {
      if (assigneeUid.isNotEmpty) {
        return assigneeUid == profile.uid ? amount : 0;
      }
      if (family.isCustomSplit) {
        final totalPct = family.memberSplitPercents.values.fold<int>(
          0,
          (sum, v) => sum + v,
        );
        if (totalPct > 0) {
          final myPct = family.memberSplitPercents[profile.uid] ?? 0;
          return (amount * myPct / totalPct).round();
        }
      }
      if (totalNetIncome > 0) {
        return (amount * myNetMonthly / totalNetIncome).round();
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
      if (bill.isGoal && !bill.hasGoalStartedFor(year, month)) {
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
              fullBoxBalanceCents: linkedBox?.balanceCents ?? 0,
            ),
          );
        }
        continue;
      }
      final mine = share(monthlyAmount, bill.assigneeUid);
      if (mine > 0) {
        final rawBoxBal = linkedBox?.balanceCents ?? 0;
        // For shared bills, each member gets credit only for their proportional
        // share of the shared caixinha balance internally so the family never
        // double-counts existing savings when splitting what each member must
        // separate. Display always uses [fullBoxBalanceCents] (100% of the box).
        final myBoxBal = bill.isShared ? share(rawBoxBal, '') : rawBoxBal;
        plannedBills.add(
          PlannedBill(
            bill: bill,
            shareCents: mine,
            autoDeducted: false,
            isPaidThisMonth: paid,
            boxId: linkedBox?.id ?? bill.linkedBoxId,
            boxBalanceCents: myBoxBal,
            fullBoxBalanceCents: rawBoxBal,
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
      final rawCardBoxBal = linkedBox?.balanceCents ?? 0;
      final myCardBoxBal = card.isShared
          ? share(rawCardBoxBal, '')
          : rawCardBoxBal;
      final nextCard = card.advanceOneMonth(
        cycleAlreadyClosed:
            isViewingCurrentMonthForCards && card.isClosedForDay(now.day),
        currentMonthPaid: isViewingCurrentMonthForCards && paid,
      );
      final nextRecurringTotal = nextCard.totalMonthlyDueCents;
      final nextMine = nextRecurringTotal > 0
          ? share(nextRecurringTotal, card.assigneeUid)
          : 0;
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
          boxBalanceCents: myCardBoxBal,
          fullBoxBalanceCents: rawCardBoxBal,
          nextMonthShareCents: nextMine,
          nextMonthFullCents: nextRecurringTotal,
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
    final boxesMonthly = plannedBoxes.fold<int>(
      0,
      (sum, b) => sum + b.monthlyCents,
    );

    final net = myMonthly - autoDeducted;
    final freeMonthly = net - billsToPay - boxesMonthly;
    final freeWeekly = CurrencyUtils.toWeeklyCents(
      freeMonthly,
      IncomeFrequency.monthly,
    );
    final minWeekly = share(family.minWeeklyFreeCents, '');

    /// Returns the LAST week index whose Sunday (`end`) is strictly BEFORE
    /// `dueDate`, so the user always separates the money BEFORE the due date
    /// and never pays late/interest (e.g., due 01/01 -> must be ready by Week 4
    /// ending 27/12, NOT Week 5 ending 03/01!).
    DateTime paydayDateForWeek(int weekIdx) {
      if (profile.paydayOfWeek >= 1 && profile.paydayOfWeek <= 7) {
        return calendarWeeks[weekIdx].start.add(
          Duration(days: profile.paydayOfWeek - 1),
        );
      }
      return calendarWeeks[weekIdx].end;
    }

    int safeSeparationWeekIndexFor(Bill bill) {
      final lastDay = DateTime(year, month + 1, 0).day;
      final dueDate = DateTime(year, month, min(bill.dueDay, lastDay));
      if (billMaxWeeks.isNotEmpty) {
        final lower = bill.name.trim().toLowerCase();
        for (final entry in billMaxWeeks.entries) {
          if (lower == entry.key || lower.contains(entry.key)) {
            final requestedIdx = (entry.value - 1).clamp(0, weekCount - 1);
            for (var i = requestedIdx; i >= 0; i--) {
              if (paydayDateForWeek(i).isBefore(dueDate)) {
                return i;
              }
            }
            return 0;
          }
        }
      }
      for (var i = weekCount - 1; i >= 0; i--) {
        if (profile.paydayOfWeek >= 1 && profile.paydayOfWeek <= 7) {
          if (paydayDateForWeek(i).isBefore(dueDate)) {
            return i;
          }
        } else {
          if (spreadEvenly &&
              (bill.isGoal || bill.isInstallment) &&
              calendarWeeks[i].start.isBefore(dueDate)) {
            return i;
          }
          if (calendarWeeks[i].end.isBefore(dueDate)) {
            return i;
          }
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

    /// Returns the LAST week index that starts AND ends inside [month].
    /// A week that spills into the next month (e.g. 28/12–03/01) is NOT
    /// treated as the last week of the month for auto-deducted bills.
    int lastFullWeekIndexOfMonth() {
      for (var i = weekCount - 1; i >= 0; i--) {
        if (calendarWeeks[i].start.month == month &&
            calendarWeeks[i].end.month == month) {
          return i;
        }
      }
      return weekCount - 1;
    }

    int autoDeductWeekIndexFor(Bill bill) {
      if (bill.paidWeek >= 4) {
        return lastFullWeekIndexOfMonth();
      }
      if (bill.paidWeek >= 1) {
        return min(bill.paidWeek - 1, weekCount - 1);
      }
      final dueIdx = dueWeekIndexFor(bill);
      if (calendarWeeks[dueIdx].end.month != month) {
        return lastFullWeekIndexOfMonth();
      }
      return dueIdx;
    }

    final isWeekly = profile.incomeFrequency == IncomeFrequency.weekly;
    final weeks = <WeekPlan>[];
    var nextMonthReserveTotal = 0;

    if (isWeekly) {
      // Only plan from the current week forward when viewing the current month.
      // Past weeks (w < activeStartWeek) receive zero new separations.
      final isViewingCurrentMonth = year == owner.year && month == owner.month;
      final isViewingPastMonth =
          year < owner.year || (year == owner.year && month < owner.month);
      final activeStartWeek = isViewingPastMonth
          ? weekCount
          : (isViewingCurrentMonth ? currentWeekIdx : 0);

      final autoPerWeek = List<int>.filled(weekCount, 0);
      for (final line in plannedBills.where(
        (b) => b.autoDeducted && !b.isPaidThisMonth,
      )) {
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

      // Determine each family member's net weekly income per week so that if
      // one member has R$ 0 net in a week (e.g. paying Rent via autoDeduct in
      // Week 4), they separate R$ 0 in boxes and the remaining funded member(s)
      // cover 100% of the shared family boxes for that week!
      final memberAutoByWeek = <String, List<int>>{
        for (final uid in incomes.keys) uid: List<int>.filled(weekCount, 0),
      };
      for (final bill in bills) {
        if (bill.isInstallmentPaidOff ||
            !bill.autoDeduct ||
            bill.assigneeUid.isEmpty ||
            bill.isPaidFor(year, month)) {
          continue;
        }
        final targetList = memberAutoByWeek[bill.assigneeUid];
        if (targetList == null) continue;
        final wIdx = autoDeductWeekIndexFor(bill);
        if (wIdx >= activeStartWeek && wIdx < weekCount) {
          targetList[wIdx] += bill.effectiveMonthlyAmountCents;
        }
      }
      final memberWeeklyGross = <String, int>{
        for (final m in members)
          m.uid: m.incomeFrequency == IncomeFrequency.weekly
              ? m.incomeCents
              : (m.monthlyIncomeCents / max(1, weekCount)).round(),
      };
      memberWeeklyGross[profile.uid] = profile.incomeCents;

      final boxesPerWeek = List<int>.filled(weekCount, 0);
      final boxAmountsPerWeek = List<Map<String, int>>.generate(
        weekCount,
        (_) => <String, int>{},
      );

      for (var w = activeStartWeek; w < weekCount; w++) {
        // If THIS user has R$ 0 net income in week w (e.g. paying Rent),
        // do NOT assign any caixinha separations in this week.
        if (netPerWeek[w] <= 0) continue;

        final fundedUidsInWeek = <String>[];
        for (final uid in incomes.keys) {
          final gross = uid == profile.uid
              ? weekIncomePerWeek[w]
              : (memberWeeklyGross[uid] ?? 0);
          final auto = memberAutoByWeek[uid]?[w] ?? 0;
          if (gross - auto > 0) {
            fundedUidsInWeek.add(uid);
          }
        }
        final allFunded = fundedUidsInWeek.length >= incomes.length;
        final fundedNetSum = fundedUidsInWeek.fold<int>(
          0,
          (sum, uid) => sum + (netIncomes[uid] ?? incomes[uid] ?? 0),
        );

        for (final b in plannedBoxes) {
          int perWeek;
          if (b.box.assigneeUid.isNotEmpty) {
            perWeek = b.box.period == IncomeFrequency.weekly
                ? b.shareCents
                : (b.shareCents / weekCount).round();
          } else {
            final fullFamilyWeekly = b.box.period == IncomeFrequency.weekly
                ? b.box.allocationCents
                : (b.box.allocationCents / weekCount).round();
            if (allFunded) {
              perWeek = b.box.period == IncomeFrequency.weekly
                  ? b.shareCents
                  : (b.shareCents / weekCount).round();
            } else if (fundedUidsInWeek.length <= 1) {
              // Only this member has income in week w -> cover 100% of shared boxes
              perWeek = fullFamilyWeekly;
            } else if (fundedNetSum > 0) {
              perWeek = (fullFamilyWeekly * myNetMonthly / fundedNetSum)
                  .round();
            } else {
              perWeek = (fullFamilyWeekly / fundedUidsInWeek.length).round();
            }
          }
          if (perWeek > 0) {
            boxAmountsPerWeek[w][b.box.id] = perWeek;
            boxesPerWeek[w] += perWeek;
          }
        }
      }

      final freeTracker = List<int>.generate(
        weekCount,
        (w) => w < activeStartWeek
            ? 0
            : weekIncomePerWeek[w] - autoPerWeek[w] - boxesPerWeek[w],
      );

      final separationsPerWeek = List<List<WeekSeparationItem>>.generate(
        weekCount,
        (_) => [],
      );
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
        final dueDateThisMonth = DateTime(
          year,
          month,
          min(line.bill.dueDay, lastDayThisMonth),
        );
        // If dueDate falls before Week 1 of this month (e.g. 01/01 when Jan
        // Week 1 starts on 04/01), that due date actually belonged to the last
        // week of the previous month (Dec Week 5: 28/12–03/01), not Jan Week 1!
        final dueBelongsToPrevMonth = dueDateThisMonth.isBefore(
          calendarWeeks.first.start,
        );

        bool isInvoiceOpenByWeek(int wIdx) {
          final openDay = line.bill.invoiceOpenDay;
          if (openDay <= 0 || openDay > line.bill.dueDay) {
            // No open-day restriction, or opens in the previous month.
            return true;
          }
          final openDate = DateTime(
            year,
            month,
            min(openDay, lastDayThisMonth),
          );
          return !calendarWeeks[wIdx].end.isBefore(openDate);
        }

        int firstOpenWeekFrom(int startIdx, int preferredMaxIdx) {
          final clampedStart = startIdx.clamp(0, weekCount - 1);
          final clampedMax =
              max(clampedStart, preferredMaxIdx).clamp(0, weekCount - 1);
          for (var w = clampedStart; w <= clampedMax; w++) {
            if (isInvoiceOpenByWeek(w)) {
              return w;
            }
          }
          for (var w = clampedMax + 1; w < weekCount; w++) {
            if (isInvoiceOpenByWeek(w)) {
              return w;
            }
          }
          return clampedStart;
        }

        var payWeekIdx = (!line.isPaidThisMonth && isInvoiceOpenByWeek(safeIdx))
            ? max(safeIdx, activeStartWeek < weekCount ? activeStartWeek : safeIdx)
            : dueIdx;

        // 1. Current month's bill (only if NOT paid this month and on/after
        //    activeStartWeek). Even if dueDate fell in the previous month's
        //    trailing week (e.g. 01/01 while Jan Week 1 starts 04/01), keep it
        //    visible and actionable in Week 1 if it is still unpaid.
        //    Always target `safeIdx` (week ending strictly BEFORE dueDate) so money
        //    is ready before the due date with zero risk of interest!
        if (!line.isPaidThisMonth && activeStartWeek < weekCount) {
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
              // Box is already 100% funded: pay on the earliest open week
              // starting from activeStartWeek, then begin next-month reserve.
              payWeekIdx = firstOpenWeekFrom(
                activeStartWeek,
                max(safeIdx, dueIdx),
              );
              separationsPerWeek[payWeekIdx].add(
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
                  currentBoxBalanceCents: line.effectiveFullBoxBalanceCents,
                  expectedBoxBalanceCents: line.fullAmountCents,
                  isAlreadyCovered: true,
                ),
              );
            }
          } else {
            final forceSpread =
                spreadEvenly &&
                (line.bill.isGoal || line.bill.isInstallment) &&
                candidates.length > 1;
            final canPayWholeInDueWeek =
                !forceSpread &&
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
              final balanced = Map<int, int>.from(
                _distributeBalanced(remaining, candidates, capacities),
              );
              // Mandatory bills (!isGoal) must never vanish just because
              // minWeekly left zero surplus: assign any uncovered remainder to
              // the due week so the planner flags belowMinimum instead of
              // silently hiding the bill.
              if (!line.bill.isGoal) {
                final allocated = balanced.values.fold<int>(0, (s, v) => s + v);
                final shortfall = remaining - allocated;
                if (shortfall > 0) {
                  balanced[effectiveDueIdx] =
                      (balanced[effectiveDueIdx] ?? 0) + shortfall;
                }
              }
              currentAlloc = balanced;
            }

            final nonZeroWeeks =
                currentAlloc.entries.where((e) => e.value > 0).toList()
                  ..sort((a, b) => a.key.compareTo(b.key));

            var runningExpected = line.boxBalanceCents;
            int? completionWeekIdx;
            final fullBillAmount = line.bill.effectiveMonthlyAmountCents;
            final rawFamilyBoxBal =
                billBoxByBillId[line.bill.id]?.balanceCents ?? 0;
            final isSharedBill =
                line.bill.assigneeUid.isEmpty &&
                line.shareCents > 0 &&
                fullBillAmount > line.shareCents;
            var familyRunning = isSharedBill
                ? rawFamilyBoxBal
                : runningExpected;
            final baseProgress = (line.bill.isGoal || line.bill.isInstallment)
                ? line.bill.downPaymentCents + line.bill.paidInstallmentsCents
                : 0;
            final targetCents = (line.bill.isGoal || line.bill.isInstallment)
                ? line.bill.totalDebtCents
                : 0;
            for (var pos = 0; pos < nonZeroWeeks.length; pos++) {
              final entry = nonZeroWeeks[pos];
              final beforeThisWeek = familyRunning;
              runningExpected += entry.value;
              if (isSharedBill) {
                if (pos == nonZeroWeeks.length - 1) {
                  familyRunning = max(familyRunning, fullBillAmount);
                } else {
                  final familyStep =
                      (entry.value * fullBillAmount / line.shareCents).round();
                  familyRunning = min(
                    fullBillAmount,
                    familyRunning + familyStep,
                  );
                }
              } else {
                familyRunning = runningExpected;
              }
              freeTracker[entry.key] -= entry.value;
              if (completionWeekIdx == null &&
                  runningExpected >= line.shareCents) {
                completionWeekIdx = entry.key;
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
                  expectedBoxBalanceCents: familyRunning,
                  isAlreadyCovered: false,
                  isGoal: line.bill.isGoal,
                  isInstallment: line.bill.isInstallment,
                  totalTargetCents: targetCents,
                  totalProgressAfterCents: targetCents > 0
                      ? min(targetCents, baseProgress + familyRunning)
                      : 0,
                ),
              );
            }
            if (completionWeekIdx != null) {
              // Schedule the payment in the week the caixinha reaches 100%
              // (or the first open week right after it if invoiceOpenDay is set).
              payWeekIdx = firstOpenWeekFrom(
                completionWeekIdx,
                max(safeIdx, dueIdx),
              );
            }
          }
        }
        if (!dueBelongsToPrevMonth || !line.isPaidThisMonth) {
          duePerWeek[payWeekIdx].add(
            PlannedBill(
              bill: line.bill,
              shareCents: line.shareCents,
              autoDeducted: line.autoDeducted,
              isPaidThisMonth: line.isPaidThisMonth,
              boxId: line.boxId,
              boxBalanceCents: line.boxBalanceCents,
              fullBoxBalanceCents: line.effectiveFullBoxBalanceCents,
              nextMonthShareCents: line.nextMonthShareCents,
              nextMonthFullCents: line.nextMonthFullCents,
              dueYear: year,
              dueMonth: month,
            ),
          );
        }

        // 2. Next-month reserve (only in funded weeks >= activeStartWeek whose
        //    Sunday ends strictly BEFORE next month's due date!)
        final nextMonthDate = DateTime(year, month + 1, 1);
        final nextLastDay = DateTime(
          nextMonthDate.year,
          nextMonthDate.month + 1,
          0,
        ).day;
        final nextDueDate = DateTime(
          nextMonthDate.year,
          nextMonthDate.month,
          min(line.bill.dueDay, nextLastDay),
        );
        // Start reserving for the next month right after the scheduled payment
        // week (the week where the caixinha reaches 100% and the bill is paid).
        // If already paid this month, reserving can start immediately.
        final startReserveWeek = max(
          activeStartWeek,
          line.isPaidThisMonth ? activeStartWeek : payWeekIdx + 1,
        );
        final nextDueInThisMonthIdx = WeekCalendar.weekIndexForDate(
          calendarWeeks,
          nextDueDate,
        );
        final isNextMonthPaid = line.bill.isPaidFor(
          nextMonthDate.year,
          nextMonthDate.month,
        );
        final dueInsideCurrentCalendar =
            nextDueInThisMonthIdx >= 0 &&
            !isNextMonthPaid &&
            line.bill.hasNextMonthInstallment;
        final reservePct =
            (line.bill.nextMonthReservePercent ??
                    family.nextMonthReservePercent)
                .clamp(0, 100);
        final effectiveReservePct = dueInsideCurrentCalendar
            ? 100
            : reservePct;
        final nextMonthShare = line.effectiveNextMonthShareCents;
        final postDueFunded =
            (effectiveReservePct > 0 &&
                nextMonthShare > 0 &&
                !isNextMonthPaid &&
                line.bill.hasNextMonthInstallment)
            ? <int>[
                for (var w = startReserveWeek; w < weekCount; w++)
                  if (netPerWeek[w] > 0 &&
                      calendarWeeks[w].end.isBefore(nextDueDate))
                    w,
              ]
            : const <int>[];
        final existingForNext = line.isPaidThisMonth ? line.boxBalanceCents : 0;
        final existingFamilyForNext = line.isPaidThisMonth
            ? line.effectiveFullBoxBalanceCents
            : 0;
        final fullNextRecurring = line.effectiveNextMonthFullCents;
        final isSharedNext =
            line.bill.isShared &&
            nextMonthShare > 0 &&
            fullNextRecurring > nextMonthShare;
        var runningNext = existingForNext;
        var runningFamilyNext = existingFamilyForNext;
        if (postDueFunded.isNotEmpty) {
          final targetNextTotal = (nextMonthShare * effectiveReservePct / 100)
              .round();
          final targetFamilyNextTotal =
              (fullNextRecurring * effectiveReservePct / 100).round();
          final remainingForNext = max(0, targetNextTotal - existingForNext);
          if (remainingForNext > 0) {
            final reserveSlice = _wholeRealCeiling(
              (remainingForNext / postDueFunded.length).round(),
            );
            if (reserveSlice > 0) {
              for (var pos = 0; pos < postDueFunded.length; pos++) {
                final w = postDueFunded[pos];
                // REALISTIC INCOME GUARD: prefer surplus above minWeekly so we
                // don't squeeze the user's weekly budget unnecessarily.
                final realSurplus = max(0, freeTracker[w] - minWeekly);
                final capped = min(reserveSlice, (realSurplus ~/ 100) * 100);
                final slice = min(
                  capped,
                  max(0, targetNextTotal - runningNext),
                );
                if (slice <= 0) {
                  continue;
                }
                final beforeFamilyNext = runningFamilyNext;
                runningNext += slice;
                if (isSharedNext) {
                  if (runningNext >= targetNextTotal) {
                    runningFamilyNext = max(
                      runningFamilyNext,
                      targetFamilyNextTotal,
                    );
                  } else {
                    final familyStep =
                        (slice * fullNextRecurring / nextMonthShare).round();
                    runningFamilyNext = min(
                      targetFamilyNextTotal,
                      runningFamilyNext + familyStep,
                    );
                  }
                } else {
                  runningFamilyNext = runningNext;
                }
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
                    currentBoxBalanceCents: beforeFamilyNext,
                    expectedBoxBalanceCents: runningFamilyNext,
                    isAlreadyCovered: beforeFamilyNext >= runningFamilyNext,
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
                        fullBoxBalanceCents: runningFamilyNext,
                        dueYear: nextMonthDate.year,
                        dueMonth: nextMonthDate.month,
                      ),
                    );
                  }
                }
              }
            }
          }
          // If the bill is literally due inside THIS month's calendar (e.g.
          // 01/01 inside Dec Week 5: 28/12–03/01) and the minWeekly guard left
          // it uncovered, still request the missing amount in the last funded
          // week strictly before nextDueDate so the bill is never forgotten.
          if (dueInsideCurrentCalendar && runningNext < targetNextTotal) {
            final gap = targetNextTotal - runningNext;
            final targetWeek = postDueFunded.last;
            final beforeFamilyNext = runningFamilyNext;
            runningNext += gap;
            runningFamilyNext = max(runningFamilyNext, targetFamilyNextTotal);
            nextMonthReserveTotal += gap;
            freeTracker[targetWeek] -= gap;
            separationsPerWeek[targetWeek].add(
              WeekSeparationItem(
                label: line.bill.name,
                amountCents: gap,
                dueDay: line.bill.dueDay,
                partIndex: 1,
                partTotal: 1,
                isNextMonthReserve: true,
                isVariable: line.bill.isVariable,
                boxId: line.boxId,
                billId: line.bill.id,
                currentBoxBalanceCents: beforeFamilyNext,
                expectedBoxBalanceCents: runningFamilyNext,
                isAlreadyCovered: beforeFamilyNext >= runningFamilyNext,
              ),
            );
          }
        }
        // Always show a pending next-month bill whose due date actually falls
        // inside a week of THIS month (e.g. 01/01 in Dec Week 5: 28/12–03/01),
        // even if the box isn't 100% funded yet!
        if (dueInsideCurrentCalendar &&
            !duePerWeek.any(
              (list) => list.any(
                (d) => d.bill.id == line.bill.id && !d.isPaidThisMonth,
              ),
            )) {
          final targetPayWeek = postDueFunded.isNotEmpty
              ? postDueFunded.last
              : (nextDueInThisMonthIdx > activeStartWeek
                  ? nextDueInThisMonthIdx - 1
                  : nextDueInThisMonthIdx);
          duePerWeek[targetPayWeek].add(
            PlannedBill(
              bill: line.bill,
              shareCents: line.shareCents,
              autoDeducted: false,
              isPaidThisMonth: false,
              boxId: line.boxId,
              boxBalanceCents: runningNext,
              fullBoxBalanceCents: runningFamilyNext,
              dueYear: nextMonthDate.year,
              dueMonth: nextMonthDate.month,
            ),
          );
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
            boxAmountsById: boxAmountsPerWeek[w],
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
