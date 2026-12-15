import 'dart:math';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/bill.dart';
import '../../models/credit_card.dart';
import '../../models/user_profile.dart';
import '../../services/auth_family_service.dart';
import '../../services/planning_service.dart';
import '../../utils/currency_utils.dart';
import '../../utils/month_planner.dart';
import '../../utils/week_calendar.dart';
import '../../widgets/common.dart';
import 'shell_data.dart';
import 'variable_income_view.dart';

class MonthTab extends StatefulWidget {
  const MonthTab({
    super.key,
    required this.data,
    required this.planning,
    required this.repository,
    required this.familyId,
    required this.onNavigate,
  });

  final ShellData data;
  final PlanningRepository planning;
  final AuthFamilyRepository repository;
  final String familyId;
  final ValueChanged<int> onNavigate;

  @override
  State<MonthTab> createState() => _MonthTabState();
}

class _MonthTabState extends State<MonthTab> {
  late int _selectedYear;
  late int _selectedMonth;
  int? _selectedWeekIndex;
  final Map<String, Set<String>> _depositedKeysByWeek = <String, Set<String>>{};
  final Map<String, List<({String label, int amountCents})>>
      _depositedRecordsByWeek =
      <String, List<({String label, int amountCents})>>{};
  final Set<String> _reopenedWeeks = <String>{};

  String _weekStorageKey(int year, int month, int week) =>
      '${widget.familyId}_$year-${month.toString().padLeft(2, '0')}-W$week';

  @override
  void initState() {
    super.initState();
    final owner = WeekCalendar.ownerMonthOf(DateTime.now());
    _selectedYear = owner.year;
    _selectedMonth = owner.month;
    _loadClosedWeeksState();
  }

  Future<void> _loadClosedWeeksState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final prefix = 'miudo_wkeys_${widget.familyId}_';
      final recPrefix = 'miudo_wrecs_${widget.familyId}_';
      final loadedKeys = <String, Set<String>>{};
      final loadedRecs = <String, List<({String label, int amountCents})>>{};
      for (final k in prefs.getKeys()) {
        if (k.startsWith(prefix)) {
          final wk = k.substring('miudo_wkeys_'.length);
          loadedKeys[wk] = (prefs.getStringList(k) ?? const <String>[]).toSet();
        } else if (k.startsWith(recPrefix)) {
          final wk = k.substring('miudo_wrecs_'.length);
          final raw = prefs.getStringList(k) ?? const <String>[];
          loadedRecs[wk] = raw.map((entry) {
            final idx = entry.lastIndexOf('|');
            if (idx <= 0) return (label: entry, amountCents: 0);
            return (
              label: entry.substring(0, idx),
              amountCents: int.tryParse(entry.substring(idx + 1)) ?? 0,
            );
          }).toList();
        }
      }
      if (mounted && (loadedKeys.isNotEmpty || loadedRecs.isNotEmpty)) {
        setState(() {
          _depositedKeysByWeek.addAll(loadedKeys);
          _depositedRecordsByWeek.addAll(loadedRecs);
        });
      }
    } catch (_) {}
  }

  Future<void> _recordWeekDeposit({
    required String weekKey,
    required String itemKey,
    required String label,
    required int amountCents,
  }) async {
    setState(() {
      _depositedKeysByWeek.putIfAbsent(weekKey, () => <String>{}).add(itemKey);
      _depositedRecordsByWeek
          .putIfAbsent(weekKey, () => <({String label, int amountCents})>[])
          .add((label: label, amountCents: amountCents));
      _reopenedWeeks.remove(weekKey);
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        'miudo_wkeys_$weekKey',
        _depositedKeysByWeek[weekKey]!.toList(growable: false),
      );
      await prefs.setStringList(
        'miudo_wrecs_$weekKey',
        _depositedRecordsByWeek[weekKey]!
            .map((r) => '${r.label}|${r.amountCents}')
            .toList(growable: false),
      );
    } catch (_) {}
  }

  void _shiftMonth(int delta) {
    final shifted = DateTime(_selectedYear, _selectedMonth + delta, 1);
    setState(() {
      _selectedYear = shifted.year;
      _selectedMonth = shifted.month;
      _selectedWeekIndex = null;
    });
  }

  Future<void> _depositToBox(
    String boxId,
    int amountCents,
    String label, {
    String? weekKey,
    String? itemKey,
  }) async {
    if (boxId.isEmpty || amountCents <= 0) {
      return;
    }
    try {
      await widget.planning.addToBoxBalance(
        familyId: widget.familyId,
        boxId: boxId,
        deltaCents: amountCents,
      );
      if (weekKey != null && itemKey != null) {
        await _recordWeekDeposit(
          weekKey: weekKey,
          itemKey: itemKey,
          label: label,
          amountCents: amountCents,
        );
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '+${CurrencyUtils.formatCents(amountCents)} guardado em $label',
            ),
          ),
        );
      }
    } on AuthFamilyException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    }
  }

  Future<void> _openMissedWorkSheet(WeekPlan week) async {
    final profile = widget.data.profile;
    if (profile.workDaysPerPeriod <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Configure "Dias trabalhados" em Editar Meu Perfil para descontar dias de falta automaticamente.',
          ),
        ),
      );
      return;
    }

    const dayNames = ['Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom'];
    final days = List<DateTime>.generate(
      7,
      (i) => week.calendarWeek.start.add(Duration(days: i)),
    );

    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Dias não trabalhados • Semana ${week.week}',
                style: const TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Cada dia marcado desconta ${CurrencyUtils.formatCents(profile.dailyIncomeCents)} da renda desta semana.',
                style: TextStyle(fontSize: 12.6, color: mutedOf(context)),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var i = 0; i < days.length; i++)
                    FilterChip(
                      label: Text(
                        '${dayNames[i]} ${days[i].day.toString().padLeft(2, '0')}/${days[i].month.toString().padLeft(2, '0')}',
                      ),
                      selected: profile.isMissedWorkDate(days[i]),
                      onSelected: (_) async {
                        Navigator.of(sheetCtx).pop();
                        try {
                          await widget.repository.toggleMissedWorkDate(
                            currentProfile: profile,
                            date: days[i],
                          );
                        } on AuthFamilyException catch (e) {
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(e.message)),
                            );
                          }
                        }
                      },
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _toggleBillPaid(Bill bill, bool currentlyPaid) async {
    final monthKey = Bill.monthKey(_selectedYear, _selectedMonth);
    try {
      await widget.planning.setBillPaid(
        familyId: widget.familyId,
        bill: bill,
        monthKey: monthKey,
        paid: !currentlyPaid,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              !currentlyPaid
                  ? (bill.isGoal
                      ? '"${bill.name}" marcado como guardado/concluído!'
                      : '"${bill.name}" marcada como paga!')
                  : '"${bill.name}" marcada como pendente.',
            ),
          ),
        );
      }
    } on AuthFamilyException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = MonthPlanner.build(
      profile: widget.data.profile,
      family: widget.data.family,
      members: widget.data.members,
      bills: widget.data.bills,
      boxes: widget.data.boxes,
      cards: widget.data.cards,
      targetYear: _selectedYear,
      targetMonth: _selectedMonth,
    );

    final activeWeekIdx = (_selectedWeekIndex ?? plan.currentWeekIndex)
        .clamp(0, plan.weeks.isEmpty ? 0 : plan.weeks.length - 1);

    return TabPage(
      children: [
        // 1. Compact Month Selector (no bulky card!)
        Row(
          children: [
            IconButton(
              visualDensity: VisualDensity.compact,
              onPressed: () => _shiftMonth(-1),
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            Expanded(
              child: Text(
                '${kMonthNamesPt[_selectedMonth - 1]} $_selectedYear',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                ),
              ),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              onPressed: () => _shiftMonth(1),
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
        const SizedBox(height: 12),

        if (widget.data.profile.incomeFrequency == IncomeFrequency.variable)
          VariableIncomeView(
            data: widget.data,
            plan: plan,
            planning: widget.planning,
            familyId: widget.familyId,
            onDeposit: _depositToBox,
          )
        else if (plan.hasNothingPlanned)
          EmptyStateCard(
            icon: Icons.calendar_today_rounded,
            title: 'Sem contas neste mês',
            message:
                'Adicione contas ou cartões para montar seu planejamento automaticamente.',
            actionLabel: 'Cadastrar contas',
            onAction: () => widget.onNavigate(2),
          )
        else if (plan.isWeekly && plan.weeks.isNotEmpty) ...[
          // 2. Minimalist Week Selector Strip
          _CleanWeekStrip(
            weeks: plan.weeks,
            selectedIndex: activeWeekIdx,
            onSelect: (idx) => setState(() => _selectedWeekIndex = idx),
          ),
          const SizedBox(height: 20),

          // 3. Clean Weekly Detail
          Builder(
            builder: (context) {
              final activeWeek = plan.weeks[activeWeekIdx];
              final wkKey = _weekStorageKey(
                _selectedYear,
                _selectedMonth,
                activeWeek.week,
              );
              return _CleanWeekView(
                weeks: plan.weeks,
                activeWeekIndex: activeWeekIdx,
                minimum: plan.minWeeklyFreeCents,
                boxes: plan.boxes,
                profile: widget.data.profile,
                depositedKeys: _depositedKeysByWeek[wkKey] ?? const <String>{},
                depositedRecords: _depositedRecordsByWeek[wkKey] ??
                    const <({String label, int amountCents})>[],
                isReopened: _reopenedWeeks.contains(wkKey),
                onReopenWeek: () =>
                    setState(() => _reopenedWeeks.add(wkKey)),
                onDeposit: (boxId, amountCents, label, itemKey) =>
                    _depositToBox(
                  boxId,
                  amountCents,
                  label,
                  weekKey: wkKey,
                  itemKey: itemKey,
                ),
                onTogglePaid: _toggleBillPaid,
                onOpenMissedDays: () =>
                    _openMissedWorkSheet(plan.weeks[activeWeekIdx]),
              );
            },
          ),
        ] else ...[
          _CleanMonthlyView(
            plan: plan,
            onDeposit: (boxId, amountCents, label) =>
                _depositToBox(boxId, amountCents, label),
          ),
        ],
        if (widget.data.profile.incomeFrequency != IncomeFrequency.variable)
          _GoalCardStrategyBanner(
            bills: widget.data.bills,
            cards: widget.data.cards,
            onGoCards: () => widget.onNavigate(3),
          ),
      ],
    );
  }
}

class _GoalCardStrategyBanner extends StatelessWidget {
  const _GoalCardStrategyBanner({
    required this.bills,
    required this.cards,
    required this.onGoCards,
  });

  final List<Bill> bills;
  final List<CreditCard> cards;
  final VoidCallback onGoCards;

  @override
  Widget build(BuildContext context) {
    if (cards.isEmpty) return const SizedBox.shrink();
    final activeGoals = bills
        .where((b) => b.isGoal && !b.isInstallmentPaidOff && b.totalDebtCents > 0)
        .toList(growable: false);
    if (activeGoals.isEmpty) return const SizedBox.shrink();

    // Pick card with highest available limit.
    CreditCard bestCard = cards.first;
    int bestAvail =
        max(0, bestCard.limitCents - bestCard.totalMonthlyDueCents);
    for (final c in cards.skip(1)) {
      final avail = max(0, c.limitCents - c.totalMonthlyDueCents);
      if (avail > bestAvail) {
        bestCard = c;
        bestAvail = avail;
      }
    }

    // Pick first goal where 10x sem juros is meaningfully lighter than current monthly saving.
    Bill? targetGoal;
    for (final g in activeGoals) {
      final parcel10x = (g.totalDebtCents / 10).ceil();
      if (parcel10x < g.effectiveMonthlyAmountCents) {
        targetGoal = g;
        break;
      }
    }
    if (targetGoal == null) return const SizedBox.shrink();

    final parcel10x = (targetGoal.totalDebtCents / 10).ceil();
    final monthlyRelief = targetGoal.effectiveMonthlyAmountCents - parcel10x;
    final hasEnoughLimit = bestAvail >= targetGoal.totalDebtCents;
    final missingLimit = max(0, targetGoal.totalDebtCents - bestAvail);
    final accent = accentOf(context);

    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.lightbulb_outline_rounded, size: 19, color: accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      hasEnoughLimit
                          ? 'Dica inteligente • ${targetGoal.name}'
                          : 'Estratégia Limite Garantido • ${targetGoal.name}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                hasEnoughLimit
                    ? 'Seu cartão ${bestCard.name} já tem limite disponível (${CurrencyUtils.formatCents(bestAvail)}). Comprar em 10x sem juros (~${CurrencyUtils.formatCents(parcel10x)}/mês) alivia ${CurrencyUtils.formatCents(monthlyRelief)}/mês no seu planejamento.'
                    : 'Faltam ${CurrencyUtils.formatCents(missingLimit)} de limite no ${bestCard.name}. Ao juntar o valor na caixinha ${targetGoal.name}, você pode transferir para o limite do cartão e parcelar em 10x sem juros (~${CurrencyUtils.formatCents(parcel10x)}/mês), liberando ${CurrencyUtils.formatCents(monthlyRelief)}/mês.',
                style: TextStyle(
                  fontSize: 12.6,
                  color: mutedOf(context),
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: onGoCards,
                  child: const Text('Ir para Cartões'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CleanWeekStrip extends StatelessWidget {
  const _CleanWeekStrip({
    required this.weeks,
    required this.selectedIndex,
    required this.onSelect,
  });

  final List<WeekPlan> weeks;
  final int selectedIndex;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final accent = accentOf(context);
    return Row(
      children: [
        for (var i = 0; i < weeks.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: GestureDetector(
              key: ValueKey('week_pill_${weeks[i].week}'),
              onTap: () => onSelect(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: i == selectedIndex
                      ? accent
                      : Theme.of(context).cardTheme.color,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    Text(
                      'S${weeks[i].week}',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: i == selectedIndex
                            ? Colors.white
                            : (weeks[i].isPastWeek
                                ? mutedOf(context).withValues(alpha: 0.55)
                                : null),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: weeks[i].isCurrentWeek
                            ? (i == selectedIndex ? Colors.white : accent)
                            : Colors.transparent,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _CleanWeekView extends StatelessWidget {
  const _CleanWeekView({
    required this.weeks,
    required this.activeWeekIndex,
    required this.minimum,
    required this.boxes,
    required this.profile,
    required this.depositedKeys,
    required this.depositedRecords,
    required this.isReopened,
    required this.onReopenWeek,
    required this.onDeposit,
    required this.onTogglePaid,
    required this.onOpenMissedDays,
  });

  final List<WeekPlan> weeks;
  final int activeWeekIndex;
  final int minimum;
  final List<PlannedBox> boxes;
  final UserProfile profile;
  final Set<String> depositedKeys;
  final List<({String label, int amountCents})> depositedRecords;
  final bool isReopened;
  final VoidCallback onReopenWeek;
  final Future<void> Function(
    String boxId,
    int amountCents,
    String label,
    String itemKey,
  ) onDeposit;
  final Future<void> Function(Bill bill, bool currentlyPaid) onTogglePaid;
  final VoidCallback onOpenMissedDays;

  @override
  Widget build(BuildContext context) {
    final week = weeks[activeWeekIndex];
    final weekCount = weeks.length;
    if (week.isPastWeek) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Semana ${week.week} • ${week.rangeLabel}',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Semana encerrada. O planejamento considera apenas da semana atual em diante.',
                style: TextStyle(fontSize: 13, color: mutedOf(context)),
              ),
            ],
          ),
        ),
      );
    }

    final accent = accentOf(context);
    final totalBillsAndReserve =
        week.billsProvisionCents + week.nextMonthReserveCents + week.autoDeductedCents;
    final isTight = week.freeCents < 0 || week.belowMinimum;

    final readyDueItems = week.billsDue.where((due) {
      if (due.isPaidThisMonth) return true;
      var addedInMonthUpToThisWeek = 0;
      for (var w = 0; w <= activeWeekIndex; w++) {
        if (weeks[w].isPastWeek) continue;
        for (final s in weeks[w].separations) {
          if (s.billId == due.bill.id && !s.isNextMonthReserve) {
            addedInMonthUpToThisWeek += s.amountCents;
          }
        }
      }
      final projectedBox = due.boxBalanceCents + addedInMonthUpToThisWeek;
      if (due.bill.isGoal) {
        final totalReady = due.bill.downPaymentCents +
            due.bill.paidInstallmentsCents +
            projectedBox;
        return due.bill.totalDebtCents > 0 &&
            totalReady >= due.bill.totalDebtCents;
      }
      return projectedBox >= due.shareCents;
    }).toList(growable: false);

    final pendingSeparationKeys = <String>[
      for (var i = 0; i < week.separations.length; i++)
        if (week.separations[i].boxId.isNotEmpty &&
            week.separations[i].amountCents > 0 &&
            !week.separations[i].isAlreadyCovered)
          'sep_${week.separations[i].boxId}_${week.separations[i].isNextMonthReserve ? 'next' : 'cur'}',
      for (var i = 0; i < boxes.length; i++)
        if (!boxes[i].box.id.startsWith('_family_') &&
            (boxes[i].box.period == IncomeFrequency.weekly
                    ? boxes[i].shareCents
                    : (boxes[i].shareCents / weekCount).round()) >
                0)
          'box_${boxes[i].box.id}',
    ];
    final allWeekItemsGuarded = pendingSeparationKeys.isNotEmpty &&
        pendingSeparationKeys.every(depositedKeys.contains);
    final isWeekClosed = !isReopened &&
        (allWeekItemsGuarded ||
            (depositedRecords.isNotEmpty &&
                pendingSeparationKeys.every(depositedKeys.contains)));

    if (isWeekClosed) {
      final totalSaved = depositedRecords.fold<int>(
        0,
        (sum, r) => sum + r.amountCents,
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.check_circle_rounded,
                          color: accent,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Semana ${week.week} concluída',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 16,
                              ),
                            ),
                            Text(
                              '${week.rangeLabel} • tudo guardado!',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: mutedOf(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        CurrencyUtils.formatCents(totalSaved),
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                          color: accent,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  if (depositedRecords.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Divider(height: 1, color: borderOf(context)),
                    const SizedBox(height: 10),
                    for (final rec in depositedRecords)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Row(
                          children: [
                            Icon(Icons.check_rounded, size: 16, color: accent),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                rec.label,
                                style: const TextStyle(
                                  fontSize: 13.8,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Text(
                              CurrencyUtils.formatCents(rec.amountCents),
                              style: const TextStyle(
                                fontSize: 13.8,
                                fontWeight: FontWeight.w700,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: onReopenWeek,
                      child: const Text('Ver detalhes / reabrir'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Open-canvas Hero Balance for this Week
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Semana ${week.week} • ${week.rangeLabel}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: mutedOf(context),
                      ),
                    ),
                  ),
                  TextButton.icon(
                    key: const ValueKey('missed_work_days_button'),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    onPressed: onOpenMissedDays,
                    icon: const Icon(Icons.event_busy_rounded, size: 16),
                    label: Text(
                      profile.missedDaysInRange(
                                week.calendarWeek.start,
                                week.calendarWeek.end,
                              ) >
                              0
                          ? '${profile.missedDaysInRange(week.calendarWeek.start, week.calendarWeek.end)} falta(s)'
                          : 'Não trabalhei',
                      style: const TextStyle(
                        fontSize: 12.2,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                week.freeCents < 0 ? 'Falta nesta semana' : 'Livre na semana',
                style: TextStyle(fontSize: 13.5, color: mutedOf(context)),
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  CurrencyUtils.formatCents(week.freeCents.abs()),
                  style: TextStyle(
                    fontSize: 38,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1.4,
                    color: isTight ? kWarnColor : null,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              if (week.belowMinimum && week.freeCents >= 0) ...[
                const SizedBox(height: 6),
                Text(
                  'Abaixo do mínimo semanal (${CurrencyUtils.formatCents(minimum)})',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: kWarnColor,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 18),

        // Compact 3-column Summary
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _StatCol(
                        label: 'Renda',
                        value: CurrencyUtils.formatCents(week.incomeCents),
                      ),
                    ),
                    Expanded(
                      child: _StatCol(
                        label: 'Contas',
                        value: CurrencyUtils.formatCents(totalBillsAndReserve),
                      ),
                    ),
                    Expanded(
                      child: _StatCol(
                        label: 'Caixinhas',
                        value: CurrencyUtils.formatCents(week.boxesCents),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                StackedBar(
                  height: 6,
                  segments: [
                    BarSegment(week.autoDeductedCents, kAutoColor, 'Abatido'),
                    BarSegment(
                      week.billsProvisionCents + week.nextMonthReserveCents,
                      kBillColor,
                      'Contas',
                    ),
                    BarSegment(week.boxesCents, accent, 'Caixinhas'),
                    BarSegment(week.freeCents, borderOf(context), 'Livre'),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 22),

        if (readyDueItems.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              'Pagar / Comprar nesta semana',
              style: const TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.2,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
              child: Column(
                children: [
                  for (var i = 0; i < readyDueItems.length; i++) ...[
                    if (i > 0) Divider(height: 1, color: borderOf(context)),
                    _WeekDueActionRow(
                      item: readyDueItems[i],
                      onTogglePaid: () => onTogglePaid(
                        readyDueItems[i].bill,
                        readyDueItems[i].isPaidThisMonth,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 22),
        ],

        // Clean Grouped Checklist
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            'O que separar nesta semana',
            style: const TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            child: (week.separations.isEmpty && boxes.isEmpty)
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      'Nada para separar nesta semana.',
                      style: TextStyle(color: mutedOf(context), fontSize: 13.5),
                    ),
                  )
                : Column(
                    children: [
                      for (var i = 0; i < week.separations.length; i++) ...[
                        if (i > 0) Divider(height: 1, color: borderOf(context)),
                        Builder(
                          builder: (context) {
                            final sep = week.separations[i];
                            final sepKey =
                                'sep_${sep.boxId}_${sep.isNextMonthReserve ? 'next' : 'cur'}';
                            final alreadyTapped =
                                depositedKeys.contains(sepKey);
                            return _CleanSeparationItemRow(
                              item: sep,
                              isDone: alreadyTapped,
                              onDeposit: !alreadyTapped &&
                                      sep.boxId.isNotEmpty &&
                                      sep.amountCents > 0 &&
                                      !sep.isAlreadyCovered
                                  ? () => onDeposit(
                                        sep.boxId,
                                        sep.amountCents,
                                        sep.label,
                                        sepKey,
                                      )
                                  : null,
                            );
                          },
                        ),
                      ],
                      for (var i = 0; i < boxes.length; i++) ...[
                        if (week.separations.isNotEmpty || i > 0)
                          Divider(height: 1, color: borderOf(context)),
                        Builder(
                          builder: (context) {
                            final b = boxes[i];
                            final boxKey = 'box_${b.box.id}';
                            final alreadyTapped =
                                depositedKeys.contains(boxKey);
                            return _CleanBoxItemRow(
                              box: b,
                              isDone: alreadyTapped,
                              weeklyTarget:
                                  b.box.period == IncomeFrequency.weekly
                                      ? b.shareCents
                                      : (b.shareCents / weekCount).round(),
                              onDeposit: !alreadyTapped &&
                                      !b.box.id.startsWith('_family_')
                                  ? (amount) => onDeposit(
                                        b.box.id,
                                        amount,
                                        b.box.name,
                                        boxKey,
                                      )
                                  : null,
                            );
                          },
                        ),
                      ],
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}

class _StatCol extends StatelessWidget {
  const _StatCol({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 11.5, color: mutedOf(context)),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

class _CleanSeparationItemRow extends StatelessWidget {
  const _CleanSeparationItemRow({
    required this.item,
    this.isDone = false,
    this.onDeposit,
  });

  final WeekSeparationItem item;
  final bool isDone;
  final VoidCallback? onDeposit;

  @override
  Widget build(BuildContext context) {
    final accent = accentOf(context);
    final baseSubtitle = item.isAlreadyCovered
        ? 'Já guardado • ${CurrencyUtils.formatCents(item.currentBoxBalanceCents)}'
        : '${item.isNextMonthReserve ? 'Próx. mês • ' : 'Dia ${item.dueDay} • '}'
            'Acumulado ${CurrencyUtils.formatCents(item.currentBoxBalanceCents)} → '
            '${CurrencyUtils.formatCents(item.expectedBoxBalanceCents)}';
    String? progressNote;
    if (item.totalTargetCents > 0) {
      if (item.totalProgressAfterCents >= item.totalTargetCents) {
        progressNote = item.isGoal
            ? 'Meta atingida! Já pode comprar.'
            : 'Última parcela • quita nesta semana!';
      } else {
        final left = item.totalTargetCents - item.totalProgressAfterCents;
        progressNote =
            'Total ${CurrencyUtils.formatCents(item.totalProgressAfterCents)} de ${CurrencyUtils.formatCents(item.totalTargetCents)} • falta ${CurrencyUtils.formatCents(left)}';
      }
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.label,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  baseSubtitle,
                  style: TextStyle(fontSize: 12.2, color: mutedOf(context)),
                ),
                if (progressNote != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    progressNote,
                    style: TextStyle(
                      fontSize: 11.8,
                      fontWeight: FontWeight.w600,
                      color: item.totalProgressAfterCents >= item.totalTargetCents
                          ? accent
                          : mutedOf(context),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          if (item.isAlreadyCovered || isDone)
            Icon(Icons.check_circle_rounded, size: 20, color: accent)
          else if (onDeposit != null)
            FilledButton.tonal(
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 34),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: onDeposit,
              child: Text(
                '+${CurrencyUtils.formatCents(item.amountCents)}',
                style: const TextStyle(
                  fontSize: 12.2,
                  fontWeight: FontWeight.w700,
                ),
              ),
            )
          else
            Text(
              CurrencyUtils.formatCents(item.amountCents),
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14.5,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
        ],
      ),
    );
  }
}

class _WeekDueActionRow extends StatelessWidget {
  const _WeekDueActionRow({
    required this.item,
    required this.onTogglePaid,
  });

  final PlannedBill item;
  final VoidCallback onTogglePaid;

  @override
  Widget build(BuildContext context) {
    final accent = accentOf(context);
    final muted = mutedOf(context);
    final bill = item.bill;
    final actionVerb = bill.isGoal
        ? (bill.remainingDebtCents <= item.boxBalanceCents
            ? 'Comprar'
            : 'Guardar objetivo')
        : (bill.isInstallment ? 'Pagar parcela' : 'Pagar');
    final statusText = item.isPaidThisMonth
        ? 'Concluído'
        : (item.isCoveredByBox
            ? 'Pronto na caixinha'
            : 'Falta ${CurrencyUtils.formatCents(item.remainingCents)} na caixinha');

    return InkWell(
      onTap: onTogglePaid,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          children: [
            Icon(
              item.isPaidThisMonth
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              size: 21,
              color: item.isPaidThisMonth ? accent : borderOf(context),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    bill.name,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14.5,
                      decoration: item.isPaidThisMonth
                          ? TextDecoration.lineThrough
                          : null,
                      color: item.isPaidThisMonth ? muted : null,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$actionVerb • Dia ${bill.dueDay} • $statusText',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Text(
              CurrencyUtils.formatCents(item.shareCents),
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14.5,
                color: item.isPaidThisMonth ? muted : null,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CleanBoxItemRow extends StatelessWidget {
  const _CleanBoxItemRow({
    required this.box,
    required this.weeklyTarget,
    this.isDone = false,
    this.onDeposit,
  });

  final PlannedBox box;
  final int weeklyTarget;
  final bool isDone;
  final ValueChanged<int>? onDeposit;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  box.box.name,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Caixinha • Tem ${CurrencyUtils.formatCents(box.box.balanceCents)}',
                  style: TextStyle(fontSize: 12.2, color: mutedOf(context)),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          if (onDeposit != null && weeklyTarget > 0)
            FilledButton.tonal(
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 34),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () => onDeposit!(weeklyTarget),
              child: Text(
                '+${CurrencyUtils.formatCents(weeklyTarget)}',
                style: const TextStyle(
                  fontSize: 12.2,
                  fontWeight: FontWeight.w700,
                ),
              ),
            )
          else
            Text(
              CurrencyUtils.formatCents(weeklyTarget),
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14.5,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
        ],
      ),
    );
  }
}

class _CleanMonthlyView extends StatelessWidget {
  const _CleanMonthlyView({
    required this.plan,
    required this.onDeposit,
  });

  final MonthPlan plan;
  final Future<void> Function(String boxId, int amountCents, String label)
      onDeposit;

  @override
  Widget build(BuildContext context) {
    final free = plan.freeMonthlyCents;
    final accent = accentOf(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                free < 0 ? 'Falta no mês' : 'Sobra livre no mês',
                style: TextStyle(fontSize: 13.5, color: mutedOf(context)),
              ),
              const SizedBox(height: 2),
              Text(
                CurrencyUtils.formatCents(free.abs()),
                style: TextStyle(
                  fontSize: 38,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1.4,
                  color: free < 0 ? kWarnColor : null,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _StatCol(
                        label: 'Renda',
                        value: CurrencyUtils.formatCents(plan.incomeCents),
                      ),
                    ),
                    Expanded(
                      child: _StatCol(
                        label: 'Contas',
                        value: CurrencyUtils.formatCents(
                          plan.billsCents + plan.autoDeductedCents,
                        ),
                      ),
                    ),
                    Expanded(
                      child: _StatCol(
                        label: 'Caixinhas',
                        value: CurrencyUtils.formatCents(plan.boxesCents),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                StackedBar(
                  height: 6,
                  segments: [
                    BarSegment(plan.autoDeductedCents, kAutoColor, 'Abatido'),
                    BarSegment(plan.billsCents, kBillColor, 'Contas'),
                    BarSegment(plan.boxesCents, accent, 'Caixinhas'),
                    BarSegment(free, borderOf(context), 'Livre'),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 22),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            'Contas por vencimento',
            style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            child: plan.bills.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      'Nenhuma conta neste mês.',
                      style: TextStyle(color: mutedOf(context), fontSize: 13.5),
                    ),
                  )
                : Column(
                    children: [
                      for (var i = 0; i < plan.bills.length; i++) ...[
                        if (i > 0) Divider(height: 1, color: borderOf(context)),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      plan.bills[i].bill.name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 14.5,
                                      ),
                                    ),
                                    Text(
                                      'Dia ${plan.bills[i].bill.dueDay}'
                                      '${plan.bills[i].isPaidThisMonth ? ' • Paga' : ''}',
                                      style: TextStyle(
                                        fontSize: 12.2,
                                        color: mutedOf(context),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                CurrencyUtils.formatCents(
                                  plan.bills[i].shareCents,
                                ),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14.5,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
          ),
        ),
        if (plan.boxes.isNotEmpty) ...[
          const SizedBox(height: 22),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              'Caixinhas do mês (Mercado, Imprevistos, Reposições)',
              style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
              child: Column(
                children: [
                  for (var i = 0; i < plan.boxes.length; i++) ...[
                    if (i > 0) Divider(height: 1, color: borderOf(context)),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  plan.boxes[i].box.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14.5,
                                  ),
                                ),
                                Text(
                                  'Saldo atual ${CurrencyUtils.formatCents(plan.boxes[i].box.balanceCents)}',
                                  style: TextStyle(
                                    fontSize: 12.2,
                                    color: mutedOf(context),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          if (!plan.boxes[i].box.id.startsWith('_family_') &&
                              plan.boxes[i].monthlyCents > 0)
                            FilledButton.tonal(
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(0, 34),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 12),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              onPressed: () => onDeposit(
                                plan.boxes[i].box.id,
                                plan.boxes[i].monthlyCents,
                                plan.boxes[i].box.name,
                              ),
                              child: Text(
                                '+${CurrencyUtils.formatCents(plan.boxes[i].monthlyCents)}',
                                style: const TextStyle(
                                  fontSize: 12.2,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            )
                          else
                            Text(
                              CurrencyUtils.formatCents(
                                plan.boxes[i].monthlyCents,
                              ),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 14.5,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
