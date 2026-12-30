import 'dart:math';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/bill.dart';
import '../../models/family.dart';
import '../../models/credit_card.dart';
import '../../models/plan_deposit.dart';
import '../../models/saving_box.dart';
import '../../models/user_profile.dart';
import '../../services/ai_plan_service.dart';
import '../../services/auth_family_service.dart';
import '../../services/planning_service.dart';
import '../../services/plan_snapshot_service.dart';
import '../../theme/miudo_theme.dart';
import '../../utils/currency_utils.dart';
import '../../utils/month_planner.dart';
import '../../utils/week_calendar.dart';
import '../../widgets/common.dart';
import '../../widgets/month_confirmation_sheet.dart';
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

enum _PlanViewMode { preview, weeks }

class _MonthTabState extends State<MonthTab> {
  late int _selectedYear;
  late int _selectedMonth;
  _PlanViewMode _viewMode = _PlanViewMode.preview;
  int? _selectedWeekIndex;
  final Map<String, Set<String>> _depositedKeysByWeek = <String, Set<String>>{};
  final Map<String, List<({String label, int amountCents})>>
  _depositedRecordsByWeek = <String, List<({String label, int amountCents})>>{};
  final Set<String> _reopenedWeeks = <String>{};

  String _weekStorageKey(int year, int month, int week) =>
      '${widget.familyId}_$year-${month.toString().padLeft(2, '0')}-W$week';

  String _monthWeekPrefix(int year, int month) =>
      '${widget.familyId}_$year-${month.toString().padLeft(2, '0')}-W';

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
      if (weekKey != null && itemKey != null) {
        await widget.planning.recordPlanDeposit(
          familyId: widget.familyId,
          boxId: boxId,
          weekKey: weekKey,
          itemKey: itemKey,
          label: label,
          amountCents: amountCents,
        );
      } else {
        await widget.planning.addToBoxBalance(
          familyId: widget.familyId,
          boxId: boxId,
          deltaCents: amountCents,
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
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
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
                            ScaffoldMessenger.of(
                              context,
                            ).showSnackBar(SnackBar(content: Text(e.message)));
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

  Future<void> _toggleBillPaid(
    Bill bill,
    bool currentlyPaid, {
    int? targetYear,
    int? targetMonth,
  }) async {
    final monthKey = Bill.monthKey(
      targetYear ?? _selectedYear,
      targetMonth ?? _selectedMonth,
    );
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
                        ? '"${bill.name}" marcado como concluído!'
                        : '"${bill.name}" paga! Dívida abatida e removida desta semana.')
                  : '"${bill.name}" marcada como pendente.',
            ),
          ),
        );
      }
    } on AuthFamilyException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  bool _isFutureUnconfirmedMonth() {
    final owner = WeekCalendar.ownerMonthOf(DateTime.now());
    final isFuture = _selectedYear > owner.year ||
        (_selectedYear == owner.year && _selectedMonth > owner.month);
    if (!isFuture) return false;
    final monthKey = Bill.monthKey(_selectedYear, _selectedMonth);
    return widget.data.monthlyOverrides[monthKey]?.confirmed != true;
  }

  Future<void> _openConfirmMonthSheet() async {
    final monthKey = Bill.monthKey(_selectedYear, _selectedMonth);
    final existing = widget.data.monthlyOverrides[monthKey];
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => MonthConfirmationSheet(
        year: _selectedYear,
        month: _selectedMonth,
        bills: widget.data.bills,
        existingOverride: existing,
        onConfirm: ({
          required billAmountOverrides,
          required variableAmounts,
        }) => widget.planning.confirmMonthPlan(
          familyId: widget.familyId,
          monthKey: monthKey,
          billAmountOverrides: billAmountOverrides,
          variableAmounts: variableAmounts,
          uid: widget.data.profile.uid,
        ),
      ),
    );
    if (confirmed == true && mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final load = widget.data.loadPlans;
    if (load == null) {
      return const Center(child: Text('Plano compartilhado indisponível.'));
    }
    if (_isFutureUnconfirmedMonth()) {
      final label = monthLabelPt(_selectedYear, _selectedMonth);
      return TabPage(
        children: [
          Row(
            children: [
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: () => _shiftMonth(-1),
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Expanded(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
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
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: isDarkOf(context)
                  ? MiudoColors.cardDark
                  : MiudoColors.cardLight,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: borderOf(context)),
            ),
            child: Column(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: MiudoColors.emerald.withValues(alpha: 0.14),
                  ),
                  child: const Icon(
                    Icons.event_available_rounded,
                    color: MiudoColors.violetGlow,
                    size: 28,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Planejamento de $label pendente',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Para gerar o planejamento mensal e semanal de $label sem erros, confirme primeiro o valor das contas fixas e informe as contas variáveis deste mês.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13.5, color: mutedOf(context)),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: MiudoColors.emerald,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(MiudoRadii.pill),
                      ),
                    ),
                    onPressed: _openConfirmMonthSheet,
                    icon: const Icon(Icons.check_circle_outline_rounded),
                    label: Text('Confirmar contas de $label'),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }
    return FutureBuilder<Map<String, dynamic>>(
      key: ValueKey('$_selectedYear-$_selectedMonth'),
      future: load(_selectedYear, _selectedMonth),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Não foi possível carregar este mês.'),
                TextButton(
                  onPressed: () => setState(() {}),
                  child: const Text('Tentar novamente'),
                ),
                TextButton(
                  onPressed: () => _shiftMonth(-1),
                  child: const Text('Mês anterior'),
                ),
                TextButton(
                  onPressed: () => _shiftMonth(1),
                  child: const Text('Próximo mês'),
                ),
              ],
            ),
          );
        }
        if (snapshot.connectionState != ConnectionState.done ||
            !snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        return _buildMonth(context, snapshot.data!);
      },
    );
  }

  Widget _buildMonth(BuildContext context, Map<String, dynamic> plans) {
    final monthKey = Bill.monthKey(_selectedYear, _selectedMonth);
    final override = widget.data.monthlyOverrides[monthKey];
    MonthPlan decode(String uid) => PlanSnapshotService.decodePlan(
      raw: Map<String, dynamic>.from(plans[uid] as Map),
      year: _selectedYear,
      month: _selectedMonth,
      bills: widget.data.bills,
      boxes: widget.data.boxes,
      cards: widget.data.cards,
      profile: uid == widget.data.profile.uid ? widget.data.profile : null,
    );
    if (plans[widget.data.profile.uid] is! Map) {
      return const Center(child: Text('Perfil ausente no plano familiar.'));
    }
    final plan = decode(widget.data.profile.uid);
    final otherMemberPlans = <({FamilyMember member, MonthPlan plan})>[
      for (final m in widget.data.members)
        if (m.uid != widget.data.profile.uid && plans[m.uid] is Map)
          (member: m, plan: decode(m.uid)),
    ];

    final monthPrefix = _monthWeekPrefix(_selectedYear, _selectedMonth);
    final monthDeposits = widget.data.planDeposits
        .where((d) => d.weekKey.startsWith(monthPrefix))
        .toList(growable: false);

    final activeWeekIdx = (_selectedWeekIndex ?? plan.currentWeekIndex).clamp(
      0,
      plan.weeks.isEmpty ? 0 : plan.weeks.length - 1,
    );

    final hasSegmentedToggle =
        widget.data.profile.incomeFrequency != IncomeFrequency.variable &&
        !plan.hasNothingPlanned;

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
        if (hasSegmentedToggle) ...[
          const SizedBox(height: 10),
          _PlanModeSwitch(
            mode: _viewMode,
            secondLabel: plan.isWeekly ? 'Semanas' : 'Depósitos',
            onChanged: (next) => setState(() => _viewMode = next),
          ),
        ],
        if (override != null) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: accentOf(context).withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.auto_awesome_rounded,
                  size: 16,
                  color: accentOf(context),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Ajuste do Miúdo IA: ${override.summary}',
                    style: TextStyle(
                      fontSize: 12.2,
                      fontWeight: FontWeight.w700,
                      color: accentOf(context),
                    ),
                  ),
                ),
                if (widget.data.profile.isOwner)
                  TextButton(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 30),
                    ),
                    onPressed: () async {
                      try {
                        await AiPlanService.instance.removePlanOverride(
                          familyId: widget.familyId,
                          uid: widget.data.profile.uid,
                          monthKey: monthKey,
                        );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Ajuste da IA removido. Plano padrão restaurado!',
                              ),
                            ),
                          );
                        }
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context)
                              .showSnackBar(SnackBar(content: Text('$e')));
                        }
                      }
                    },
                    child: const Text(
                      'Remover',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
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
            message: 'Adicione contas ou cartões para montar seu planejamento automaticamente.',
            actionLabel: 'Cadastrar contas',
            onAction: () => widget.onNavigate(2),
          )
        else if (_viewMode == _PlanViewMode.preview)
          _MonthPreviewView(
            plan: plan,
            year: _selectedYear,
            month: _selectedMonth,
            familyId: widget.familyId,
            currentUid: widget.data.profile.uid,
            bills: widget.data.bills,
            cards: widget.data.cards,
            boxes: widget.data.boxes,
            monthDeposits: monthDeposits,
            localDepositedKeysByWeek: _depositedKeysByWeek,
            onOpenWeek: (weekIndex) => setState(() {
              _selectedWeekIndex = weekIndex;
              _viewMode = _PlanViewMode.weeks;
            }),
            onTogglePaid: _toggleBillPaid,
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
              final deposits = monthDeposits.where(
                (d) => d.uid == widget.data.profile.uid && d.weekKey == wkKey,
              );
              final depositedKeys = <String>{
                ...?_depositedKeysByWeek[wkKey],
                for (final d in deposits) d.itemKey,
              };
              final depositedRecords = <({String label, int amountCents})>[
                ...?_depositedRecordsByWeek[wkKey],
                for (final d in deposits)
                  (label: d.label, amountCents: d.amountCents),
              ];
              return _CleanWeekView(
                year: _selectedYear,
                month: _selectedMonth,
                weeks: plan.weeks,
                activeWeekIndex: activeWeekIdx,
                minimum: plan.minWeeklyFreeCents,
                boxes: plan.boxes,
                profile: widget.data.profile,
                bills: widget.data.bills,
                cards: widget.data.cards,
                paidBillIds: {
                  for (final b in plan.bills)
                    if (b.isPaidThisMonth) b.bill.id,
                },
                depositedKeys: depositedKeys,
                depositedRecords: depositedRecords,
                isReopened: _reopenedWeeks.contains(wkKey),
                onReopenWeek: () => setState(() => _reopenedWeeks.add(wkKey)),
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
                otherMemberPlans: otherMemberPlans,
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
        .where(
          (b) => b.isGoal && !b.isInstallmentPaidOff && b.totalDebtCents > 0,
        )
        .toList(growable: false);
    if (activeGoals.isEmpty) return const SizedBox.shrink();

    // Pick card with highest available limit.
    CreditCard bestCard = cards.first;
    int bestAvail = max(0, bestCard.limitCents - bestCard.totalMonthlyDueCents);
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
                  Icon(
                    Icons.lightbulb_outline_rounded,
                    size: 19,
                    color: accent,
                  ),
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

String _shortMonthLabel(int year, int month) {
  final names = const [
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
  return '${names[(month - 1).clamp(0, 11)]}/${(year % 100).toString().padLeft(2, '0')}';
}

bool _isPreviousMonthPaidFor({
  required Bill bill,
  required List<Bill> allBills,
  required List<CreditCard> allCards,
  required int year,
  required int month,
}) {
  final prev = DateTime(year, month - 1, 1);
  final liveBill = allBills.where((b) => b.id == bill.id).firstOrNull;
  if (liveBill != null) {
    return liveBill.isPaidFor(prev.year, prev.month);
  }
  final liveCard = allCards.where((c) => c.linkedBoxId == bill.id).firstOrNull;
  if (liveCard != null) {
    return liveCard.isPaidFor(prev.year, prev.month);
  }
  return bill.isPaidFor(prev.year, prev.month);
}

class _PlanModeSwitch extends StatelessWidget {
  const _PlanModeSwitch({
    required this.mode,
    required this.secondLabel,
    required this.onChanged,
  });

  final _PlanViewMode mode;
  final String secondLabel;
  final ValueChanged<_PlanViewMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final accent = accentOf(context);
    final isDark = isDarkOf(context);
    Widget tab({
      required Key key,
      required String label,
      required IconData icon,
      required bool selected,
      required VoidCallback onTap,
    }) {
      return Expanded(
        child: InkWell(
          key: key,
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 10),
            decoration: BoxDecoration(
              color: selected ? accent : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 16,
                  color: selected ? Colors.white : mutedOf(context),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: selected ? Colors.white : mutedOf(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: isDark ? MiudoColors.cardDark : MiudoColors.cardLight,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: borderOf(context)),
      ),
      child: Row(
        children: [
          tab(
            key: const ValueKey('plan_view_preview'),
            label: 'Prévia do mês',
            icon: Icons.dashboard_outlined,
            selected: mode == _PlanViewMode.preview,
            onTap: () => onChanged(_PlanViewMode.preview),
          ),
          const SizedBox(width: 4),
          tab(
            key: const ValueKey('plan_view_weeks'),
            label: secondLabel,
            icon: Icons.view_week_rounded,
            selected: mode == _PlanViewMode.weeks,
            onTap: () => onChanged(_PlanViewMode.weeks),
          ),
        ],
      ),
    );
  }
}

class _MonthPreviewView extends StatelessWidget {
  const _MonthPreviewView({
    required this.plan,
    required this.year,
    required this.month,
    required this.familyId,
    required this.currentUid,
    required this.bills,
    required this.cards,
    required this.boxes,
    required this.monthDeposits,
    required this.localDepositedKeysByWeek,
    required this.onOpenWeek,
    required this.onTogglePaid,
  });

  final MonthPlan plan;
  final int year;
  final int month;
  final String familyId;
  final String currentUid;
  final List<Bill> bills;
  final List<CreditCard> cards;
  final List<SavingBox> boxes;
  final List<PlanDeposit> monthDeposits;
  final Map<String, Set<String>> localDepositedKeysByWeek;
  final ValueChanged<int> onOpenWeek;
  final Future<void> Function(
    Bill bill,
    bool currentlyPaid, {
    int? targetYear,
    int? targetMonth,
  })
  onTogglePaid;

  int _confirmedForBox(String boxId, {bool? isNext}) {
    if (boxId.isEmpty) return 0;
    var total = 0;
    for (final d in monthDeposits) {
      if (isNext == null) {
        if (d.itemKey == 'box_$boxId' ||
            d.itemKey == 'sep_${boxId}_cur' ||
            d.itemKey == 'sep_${boxId}_next') {
          total += d.amountCents;
        }
      } else if (isNext && d.itemKey == 'sep_${boxId}_next') {
        total += d.amountCents;
      } else if (!isNext && d.itemKey == 'sep_${boxId}_cur') {
        total += d.amountCents;
      }
    }
    return total;
  }

  @override
  Widget build(BuildContext context) {
    final accent = accentOf(context);
    final muted = mutedOf(context);
    final positive = positiveColorOf(context);
    final prevDate = DateTime(year, month - 1, 1);
    final nextDate = DateTime(year, month + 1, 1);
    final prevLabel = _shortMonthLabel(prevDate.year, prevDate.month);
    final nextLabel = _shortMonthLabel(nextDate.year, nextDate.month);
    final boxById = <String, SavingBox>{for (final b in boxes) b.id: b};

    final paidIds = <String>{
      for (final b in plan.bills)
        if (b.isPaidThisMonth) b.bill.id,
    };

    // Overall month box progress strictly counting ONLY balances valid for
    // this month (future month ignores previous month's box unless paid).
    var totalBillsTarget = 0;
    var totalBillsCounted = 0;
    var waitingPrevCount = 0;
    for (final item in plan.bills) {
      if (item.autoDeducted) continue;
      final fullTarget = item.fullAmountCents;
      if (fullTarget <= 0) continue;
      totalBillsTarget += fullTarget;
      if (item.isPaidThisMonth) {
        totalBillsCounted += fullTarget;
      } else {
        final rawBox =
            boxById[item.boxId]?.balanceCents ??
            item.effectiveFullBoxBalanceCents;
        final prevPaid = _isPreviousMonthPaidFor(
          bill: item.bill,
          allBills: bills,
          allCards: cards,
          year: year,
          month: month,
        );
        final alloc = BillBoxAllocation.compute(
          rawBoxBalanceCents: rawBox,
          isPaidThisMonth: false,
          isPreviousMonthPaid: prevPaid,
          year: year,
          month: month,
        );
        totalBillsCounted += min(fullTarget, alloc.countedForMonthCents);
        if (alloc.isWaitingPreviousPayment &&
            alloc.heldForPreviousMonthCents > 0) {
          waitingPrevCount++;
        }
      }
    }
    final overallProgress = totalBillsTarget > 0
        ? (totalBillsCounted / totalBillsTarget).clamp(0.0, 1.0)
        : 1.0;

    final free = plan.freeMonthlyCents;
    final totalMonthConfirmed = monthDeposits.fold<int>(
      0,
      (sum, d) => sum + d.amountCents,
    );

    // Weekly confirmation stats strictly from deposits recorded in THIS month.
    final weekStatuses = <
      ({int week, int done, int total, bool isPast, bool isCurrent})
    >[];
    var confirmedWeeks = 0;
    var activeWeeks = 0;
    if (plan.isWeekly) {
      for (final w in plan.weeks) {
        final wkKey =
            '${familyId}_$year-${month.toString().padLeft(2, '0')}-W${w.week}';
        final myKeys = <String>{
          ...?localDepositedKeysByWeek[wkKey],
          for (final d in monthDeposits)
            if (d.uid == currentUid && d.weekKey == wkKey) d.itemKey,
        };
        final requiredKeys = <String>[
          for (final s in w.separations)
            if (s.boxId.isNotEmpty &&
                s.amountCents > 0 &&
                !s.isAlreadyCovered &&
                (s.isNextMonthReserve || !paidIds.contains(s.billId)))
              'sep_${s.boxId}_${s.isNextMonthReserve ? 'next' : 'cur'}',
          for (final b in plan.boxes)
            if (!b.box.id.startsWith('_family_') &&
                (w.boxAmountsById[b.box.id] ?? 0) > 0)
              'box_${b.box.id}',
        ];
        final doneCount = requiredKeys.where(myKeys.contains).length;
        if (!w.isPastWeek && requiredKeys.isNotEmpty) {
          activeWeeks++;
          if (doneCount == requiredKeys.length) {
            confirmedWeeks++;
          }
        }
        weekStatuses.add((
          week: w.week,
          done: doneCount,
          total: requiredKeys.length,
          isPast: w.isPastWeek,
          isCurrent: w.isCurrentWeek,
        ));
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Month Hero Balance
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                free < 0 ? 'Falta no mês (sua parte)' : 'Sobra livre no mês',
                style: TextStyle(fontSize: 13.2, color: muted),
              ),
              const SizedBox(height: 2),
              Text(
                CurrencyUtils.formatCents(free.abs()),
                style: TextStyle(
                  fontSize: 36,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1.3,
                  color: free < 0 ? kWarnColor : null,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 2. Summary Card + Overall Bill Box Progress
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _StatCol(
                        label: 'Sua renda',
                        value: CurrencyUtils.formatCents(
                          plan.monthlyIncomeCents,
                        ),
                      ),
                    ),
                    Expanded(
                      child: _StatCol(
                        label: 'Suas contas',
                        value: CurrencyUtils.formatCents(
                          plan.billsCents + plan.autoDeductedCents,
                        ),
                      ),
                    ),
                    Expanded(
                      child: _StatCol(
                        label: 'Suas caixinhas',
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
                if (totalBillsTarget > 0) ...[
                  const SizedBox(height: 14),
                  Divider(height: 1, color: borderOf(context)),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Caixinhas do mês (valor completo)',
                          style: TextStyle(
                            fontSize: 12.2,
                            fontWeight: FontWeight.w700,
                            color: muted,
                          ),
                        ),
                      ),
                      Text(
                        '${(overallProgress * 100).round()}%',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: overallProgress >= 1.0 ? positive : accent,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: overallProgress,
                      minHeight: 7,
                      backgroundColor: borderOf(context).withValues(alpha: 0.45),
                      valueColor: AlwaysStoppedAnimation<Color>(
                        overallProgress >= 1.0 ? positive : accent,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${CurrencyUtils.formatCents(totalBillsCounted)} de ${CurrencyUtils.formatCents(totalBillsTarget)}'
                    ' • ${plan.paidBillsCount} de ${plan.bills.length} contas pagas',
                    style: TextStyle(fontSize: 11.8, color: muted),
                  ),
                  if (waitingPrevCount > 0) ...[
                    const SizedBox(height: 4),
                    Text(
                      '$waitingPrevCount ${waitingPrevCount == 1 ? 'caixinha ainda aguarda' : 'caixinhas ainda aguardam'} o pagamento de $prevLabel para contar aqui.',
                      style: const TextStyle(
                        fontSize: 11.6,
                        fontWeight: FontWeight.w600,
                        color: kWarnColor,
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),

        // 3. Weekly Confirmations Strip (strictly from this month's deposits)
        if (plan.isWeekly && weekStatuses.isNotEmpty) ...[
          const SizedBox(height: 22),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Confirmação das semanas',
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                    ),
                  ),
                ),
                Text(
                  activeWeeks > 0
                      ? '$confirmedWeeks de $activeWeeks ok'
                      : 'Sem pendências',
                  style: TextStyle(
                    fontSize: 12.2,
                    fontWeight: FontWeight.w700,
                    color: (activeWeeks > 0 && confirmedWeeks == activeWeeks)
                        ? positive
                        : muted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      for (var i = 0; i < weekStatuses.length; i++) ...[
                        if (i > 0) const SizedBox(width: 6),
                        Expanded(
                          child: InkWell(
                            key: ValueKey(
                              'preview_week_pill_${weekStatuses[i].week}',
                            ),
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => onOpenWeek(i),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              decoration: BoxDecoration(
                                color: () {
                                  final st = weekStatuses[i];
                                  final complete =
                                      st.total > 0 && st.done == st.total;
                                  if (complete) {
                                    return positive.withValues(alpha: 0.14);
                                  }
                                  if (st.isCurrent) {
                                    return accent.withValues(alpha: 0.16);
                                  }
                                  return borderOf(context)
                                      .withValues(alpha: 0.25);
                                }(),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: () {
                                    final st = weekStatuses[i];
                                    final complete =
                                        st.total > 0 && st.done == st.total;
                                    if (complete) {
                                      return positive.withValues(alpha: 0.5);
                                    }
                                    if (st.isCurrent) {
                                      return accent.withValues(alpha: 0.5);
                                    }
                                    return Colors.transparent;
                                  }(),
                                ),
                              ),
                              child: Column(
                                children: [
                                  Text(
                                    'S${weekStatuses[i].week}',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      color: weekStatuses[i].isPast
                                          ? muted.withValues(alpha: 0.6)
                                          : null,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Icon(
                                    () {
                                      final st = weekStatuses[i];
                                      if (st.total > 0 &&
                                          st.done == st.total) {
                                        return Icons.check_circle_rounded;
                                      }
                                      if (st.isPast && st.done == 0) {
                                        return Icons
                                            .remove_circle_outline_rounded;
                                      }
                                      return Icons.radio_button_unchecked;
                                    }(),
                                    size: 16,
                                    color: () {
                                      final st = weekStatuses[i];
                                      if (st.total > 0 &&
                                          st.done == st.total) {
                                        return positive;
                                      }
                                      if (st.isPast && st.done == 0) {
                                        return muted.withValues(alpha: 0.5);
                                      }
                                      return accent;
                                    }(),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    weekStatuses[i].total > 0
                                        ? '${weekStatuses[i].done}/${weekStatuses[i].total}'
                                        : (weekStatuses[i].isPast
                                              ? 'Pass.'
                                              : 'Livre'),
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w600,
                                      color: muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    totalMonthConfirmed > 0
                        ? 'Confirmado nas semanas deste mês: ${CurrencyUtils.formatCents(totalMonthConfirmed)} (toque em uma semana para abrir).'
                        : 'Nenhuma separação confirmada nas semanas deste mês ainda. Toque em uma semana para começar.',
                    style: TextStyle(fontSize: 11.8, color: muted),
                  ),
                ],
              ),
            ),
          ),
        ],

        // 4. Bills & Invoices with FULL box progress bars
        const SizedBox(height: 22),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            'Contas por vencimento',
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: plan.bills.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      'Nenhuma conta neste mês.',
                      style: TextStyle(color: muted, fontSize: 13.5),
                    ),
                  )
                : Column(
                    children: [
                      for (var i = 0; i < plan.bills.length; i++) ...[
                        if (i > 0) Divider(height: 1, color: borderOf(context)),
                        Builder(
                          builder: (context) {
                            final item = plan.bills[i];
                            final rawBox =
                                boxById[item.boxId]?.balanceCents ??
                                item.effectiveFullBoxBalanceCents;
                            final prevPaid = _isPreviousMonthPaidFor(
                              bill: item.bill,
                              allBills: bills,
                              allCards: cards,
                              year: year,
                              month: month,
                            );
                            final alloc = BillBoxAllocation.compute(
                              rawBoxBalanceCents: rawBox,
                              isPaidThisMonth: item.isPaidThisMonth,
                              isPreviousMonthPaid: prevPaid,
                              year: year,
                              month: month,
                            );
                            final confirmedCur = _confirmedForBox(
                              item.boxId,
                              isNext: false,
                            );
                            final confirmedNext = _confirmedForBox(
                              item.boxId,
                              isNext: true,
                            );
                            final fullTarget = item.fullAmountCents;
                            final isSharedSplit =
                                item.bill.isShared &&
                                item.shareCents > 0 &&
                                item.shareCents < fullTarget;
                            final double progressValue = item.isPaidThisMonth
                                ? 1.0
                                : (fullTarget > 0
                                      ? (alloc.countedForMonthCents /
                                                fullTarget)
                                            .clamp(0.0, 1.0)
                                      : 0.0);
                            final Color barColor = item.isPaidThisMonth
                                ? positive
                                : (alloc.isWaitingPreviousPayment
                                      ? kWarnColor
                                      : (progressValue >= 1.0
                                            ? positive
                                            : accent));
                            final statusLine = () {
                              if (item.autoDeducted) {
                                return item.isPaidThisMonth
                                    ? 'Abate automático • Paga'
                                    : 'Abate automático da renda';
                              }
                              if (item.isPaidThisMonth) {
                                if (alloc.reservedForNextMonthCents > 0) {
                                  return 'Paga • Guardado p/ $nextLabel: ${CurrencyUtils.formatCents(alloc.reservedForNextMonthCents)}';
                                }
                                return 'Paga neste mês';
                              }
                              if (alloc.isWaitingPreviousPayment) {
                                return alloc.heldForPreviousMonthCents > 0
                                    ? 'Aguardando pagto. de $prevLabel (${CurrencyUtils.formatCents(alloc.heldForPreviousMonthCents)} ainda é de $prevLabel)'
                                    : 'Aguardando pagto. de $prevLabel';
                              }
                              final base =
                                  'Caixinha: ${CurrencyUtils.formatCents(alloc.countedForMonthCents)} de ${CurrencyUtils.formatCents(fullTarget)}';
                              return confirmedCur > 0
                                  ? '$base • Confirmado: ${CurrencyUtils.formatCents(confirmedCur)}'
                                  : base;
                            }();

                            return InkWell(
                              onTap: () => onTogglePaid(
                                item.bill,
                                item.isPaidThisMonth,
                                targetYear: item.dueYear ?? year,
                                targetMonth: item.dueMonth ?? month,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.only(
                                        top: 2,
                                        right: 12,
                                      ),
                                      child: Icon(
                                        item.isPaidThisMonth
                                            ? Icons.check_circle_rounded
                                            : Icons
                                                  .radio_button_unchecked_rounded,
                                        size: 21,
                                        color: item.isPaidThisMonth
                                            ? positive
                                            : borderOf(context),
                                      ),
                                    ),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  item.bill.name,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.w700,
                                                    fontSize: 14.5,
                                                    decoration:
                                                        item.isPaidThisMonth
                                                        ? TextDecoration
                                                              .lineThrough
                                                        : null,
                                                    color: item.isPaidThisMonth
                                                        ? muted
                                                        : null,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Text(
                                                CurrencyUtils.formatCents(
                                                  fullTarget,
                                                ),
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 14.5,
                                                  color: item.isPaidThisMonth
                                                      ? muted
                                                      : null,
                                                  fontFeatures: const [
                                                    FontFeature.tabularFigures(),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            'Venc. ${item.dueDateLabel(month)}'
                                            '${isSharedSplit ? ' • Sua parte: ${CurrencyUtils.formatCents(item.shareCents)}' : ''}'
                                            '${item.bill.isInstallment ? ' • Parcelada' : ''}'
                                            '${item.bill.isGoal ? ' • Objetivo' : ''}',
                                            style: TextStyle(
                                              fontSize: 11.8,
                                              color: muted,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            statusLine,
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color:
                                                  alloc.isWaitingPreviousPayment &&
                                                      !item.isPaidThisMonth
                                                  ? kWarnColor
                                                  : (item.isPaidThisMonth
                                                        ? positive
                                                        : muted),
                                            ),
                                          ),
                                          if (item.isPaidThisMonth &&
                                              confirmedNext > 0) ...[
                                            const SizedBox(height: 2),
                                            Text(
                                              'Confirmado p/ $nextLabel nas semanas deste mês: ${CurrencyUtils.formatCents(confirmedNext)}',
                                              style: TextStyle(
                                                fontSize: 11.4,
                                                color: muted,
                                              ),
                                            ),
                                          ],
                                          if (!item.autoDeducted &&
                                              fullTarget > 0) ...[
                                            const SizedBox(height: 7),
                                            ClipRRect(
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                              child: LinearProgressIndicator(
                                                value: progressValue,
                                                minHeight: 5,
                                                backgroundColor:
                                                    borderOf(context).withValues(
                                                      alpha: 0.45,
                                                    ),
                                                valueColor:
                                                    AlwaysStoppedAnimation<
                                                      Color
                                                    >(barColor),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ],
                  ),
          ),
        ),

        // 5. General Saving Boxes with FULL balance & confirmed deposits
        if (plan.boxes.isNotEmpty) ...[
          const SizedBox(height: 22),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              'Caixinhas do mês',
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.2,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Column(
                children: [
                  for (var i = 0; i < plan.boxes.length; i++) ...[
                    if (i > 0) Divider(height: 1, color: borderOf(context)),
                    Builder(
                      builder: (context) {
                        final b = plan.boxes[i];
                        final liveBox = boxById[b.box.id] ?? b.box;
                        final fullMonthly = CurrencyUtils.toMonthlyCents(
                          liveBox.allocationCents,
                          liveBox.period,
                        );
                        final confirmed = _confirmedForBox(liveBox.id);
                        final isSplit =
                            b.monthlyCents > 0 && b.monthlyCents < fullMonthly;
                        final target = liveBox.goalCents > 0
                            ? liveBox.goalCents
                            : fullMonthly;
                        final progress = target > 0
                            ? (liveBox.balanceCents / target).clamp(0.0, 1.0)
                            : 0.0;
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      liveBox.name,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14.5,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    CurrencyUtils.formatCents(fullMonthly),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14.5,
                                      fontFeatures: [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                'Caixinha completa: ${CurrencyUtils.formatCents(liveBox.balanceCents)}'
                                '${liveBox.goalCents > 0 ? ' / meta ${CurrencyUtils.formatCents(liveBox.goalCents)}' : ''}'
                                '${isSplit ? ' • Sua parte: ${CurrencyUtils.formatCents(b.monthlyCents)}' : ''}',
                                style: TextStyle(fontSize: 12, color: muted),
                              ),
                              if (confirmed > 0) ...[
                                const SizedBox(height: 2),
                                Text(
                                  'Confirmado nas semanas deste mês: ${CurrencyUtils.formatCents(confirmed)}',
                                  style: TextStyle(
                                    fontSize: 11.6,
                                    fontWeight: FontWeight.w600,
                                    color: positive,
                                  ),
                                ),
                              ],
                              if (target > 0) ...[
                                const SizedBox(height: 7),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(999),
                                  child: LinearProgressIndicator(
                                    value: progress,
                                    minHeight: 5,
                                    backgroundColor: borderOf(context)
                                        .withValues(alpha: 0.45),
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                      progress >= 1.0 ? positive : accent,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        );
                      },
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
    required this.year,
    required this.month,
    required this.weeks,
    required this.activeWeekIndex,
    required this.minimum,
    required this.boxes,
    required this.profile,
    required this.bills,
    required this.cards,
    required this.depositedKeys,
    required this.paidBillIds,
    required this.depositedRecords,
    required this.isReopened,
    required this.onReopenWeek,
    required this.onDeposit,
    required this.onTogglePaid,
    required this.onOpenMissedDays,
    this.otherMemberPlans = const <({FamilyMember member, MonthPlan plan})>[],
  });

  final int year;
  final int month;
  final List<WeekPlan> weeks;
  final int activeWeekIndex;
  final int minimum;
  final List<PlannedBox> boxes;
  final UserProfile profile;
  final List<Bill> bills;
  final List<CreditCard> cards;
  final Set<String> depositedKeys;
  final Set<String> paidBillIds;
  final List<({String label, int amountCents})> depositedRecords;
  final bool isReopened;
  final VoidCallback onReopenWeek;
  final Future<void> Function(
    String boxId,
    int amountCents,
    String label,
    String itemKey,
  )
  onDeposit;
  final Future<void> Function(Bill bill, bool currentlyPaid, {int? targetYear, int? targetMonth}) onTogglePaid;
  final VoidCallback onOpenMissedDays;
  final List<({FamilyMember member, MonthPlan plan})> otherMemberPlans;

  @override
  Widget build(BuildContext context) {
    final week = weeks[activeWeekIndex];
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
              if (depositedRecords.isNotEmpty) ...[
                const SizedBox(height: 14),
                Divider(height: 1, color: borderOf(context)),
                const SizedBox(height: 12),
                const Text(
                  'Resumo do que foi guardado nesta semana:',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
                const SizedBox(height: 8),
                for (final r in depositedRecords)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            r.label,
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                        Text(
                          CurrencyUtils.formatCents(r.amountCents),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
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
      );
    }

    final accent = accentOf(context);
    final totalBillsAndReserve =
        week.billsProvisionCents +
        week.nextMonthReserveCents +
        week.autoDeductedCents;
    final isTight = week.freeCents < 0 || week.belowMinimum;

    final readyDueItems = <({PlannedBill item, int missingCents})>[];
    for (final due in week.billsDue) {
      if (due.isPaidThisMonth) {
        readyDueItems.add((item: due, missingCents: 0));
        continue;
      }
      final isTargetNextMonth =
          (due.dueYear != null && due.dueMonth != null) &&
          (due.dueYear != year || due.dueMonth != month);
      var familyAddedInMonthUpToThisWeek = 0;
      for (var w = 0; w <= activeWeekIndex; w++) {
        if (weeks[w].isPastWeek) continue;
        for (final s in weeks[w].separations) {
          if (s.billId == due.bill.id &&
              s.isNextMonthReserve == isTargetNextMonth) {
            familyAddedInMonthUpToThisWeek += s.amountCents;
          }
        }
        for (final om in otherMemberPlans) {
          if (w < om.plan.weeks.length && !om.plan.weeks[w].isPastWeek) {
            for (final s in om.plan.weeks[w].separations) {
              if (s.billId == due.bill.id &&
                  s.isNextMonthReserve == isTargetNextMonth) {
                familyAddedInMonthUpToThisWeek += s.amountCents;
              }
            }
          }
        }
      }
      // Always evaluate using the FULL family box balance (never 50/50)
      // and respect the rule that future months only count previous box
      // savings if the previous month's bill is already paid.
      final prevPaid = _isPreviousMonthPaidFor(
        bill: due.bill,
        allBills: bills,
        allCards: cards,
        year: due.dueYear ?? year,
        month: due.dueMonth ?? month,
      );
      final alloc = BillBoxAllocation.compute(
        rawBoxBalanceCents: due.effectiveFullBoxBalanceCents,
        isPaidThisMonth: false,
        isPreviousMonthPaid: prevPaid,
        year: due.dueYear ?? year,
        month: due.dueMonth ?? month,
      );
      final projectedFullBox =
          alloc.countedForMonthCents + familyAddedInMonthUpToThisWeek;
      if (due.bill.isGoal) {
        final totalReady =
            due.bill.downPaymentCents +
            due.bill.paidInstallmentsCents +
            projectedFullBox;
        if (due.bill.totalDebtCents > 0 &&
            totalReady >= due.bill.totalDebtCents) {
          readyDueItems.add((item: due, missingCents: 0));
        }
        continue;
      }
      // Never hide a pending bill from its scheduled payment week;
      // show clearly whether the box is ready or how much is still missing.
      final missing = (due.fullAmountCents - projectedFullBox)
          .clamp(0, due.fullAmountCents);
      readyDueItems.add((item: due, missingCents: missing));
    }

    final pendingSeparationKeys = <String>[
      for (var i = 0; i < week.separations.length; i++)
        if (week.separations[i].boxId.isNotEmpty &&
            week.separations[i].amountCents > 0 &&
            !week.separations[i].isAlreadyCovered &&
            (week.separations[i].isNextMonthReserve ||
                !paidBillIds.contains(week.separations[i].billId)))
          'sep_${week.separations[i].boxId}_${week.separations[i].isNextMonthReserve ? 'next' : 'cur'}',
      for (var i = 0; i < boxes.length; i++)
        if (!boxes[i].box.id.startsWith('_family_') &&
            (week.boxAmountsById[boxes[i].box.id] ?? 0) > 0)
          'box_${boxes[i].box.id}',
    ];
    final allWeekItemsGuarded =
        pendingSeparationKeys.isNotEmpty &&
        pendingSeparationKeys.every(depositedKeys.contains);
    final isWeekClosed =
        !isReopened &&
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
                      item: readyDueItems[i].item,
                      missingCents: readyDueItems[i].missingCents,
                      onTogglePaid: () => onTogglePaid(
                        readyDueItems[i].item.bill,
                        readyDueItems[i].item.isPaidThisMonth,
                        targetYear: readyDueItems[i].item.dueYear,
                        targetMonth: readyDueItems[i].item.dueMonth,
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
                            final paid =
                                !sep.isNextMonthReserve &&
                                paidBillIds.contains(sep.billId);
                            final alreadyTapped =
                                paid || depositedKeys.contains(sepKey);
                            var displaySep = sep;
                            if (otherMemberPlans.isNotEmpty &&
                                sep.billId.isNotEmpty) {
                              // Compute EXACT real family accumulated balance
                              // (initial box balance + actual separations of ALL
                              // family members up to this week) — zero estimation!
                              var initialFamilyBal = sep.currentBoxBalanceCents;
                              for (var w = 0; w < activeWeekIndex; w++) {
                                if (weeks[w].isPastWeek) continue;
                                for (final s in weeks[w].separations) {
                                  if (s.billId == sep.billId &&
                                      s.isNextMonthReserve ==
                                          sep.isNextMonthReserve) {
                                    initialFamilyBal = s.currentBoxBalanceCents;
                                    break;
                                  }
                                }
                                if (initialFamilyBal !=
                                    sep.currentBoxBalanceCents) {
                                  break;
                                }
                              }
                              if (!sep.isNextMonthReserve) {
                                final liveBill = bills
                                    .where((b) => b.id == sep.billId)
                                    .firstOrNull;
                                final liveCard = cards
                                    .where((c) => c.linkedBoxId == sep.billId)
                                    .firstOrNull;
                                final prev = DateTime(year, month - 1, 1);
                                final prevPaid =
                                    liveBill?.isPaidFor(prev.year, prev.month) ??
                                    liveCard?.isPaidFor(prev.year, prev.month) ??
                                    true;
                                final alloc = BillBoxAllocation.compute(
                                  rawBoxBalanceCents: initialFamilyBal,
                                  isPaidThisMonth: false,
                                  isPreviousMonthPaid: prevPaid,
                                  year: year,
                                  month: month,
                                );
                                initialFamilyBal = alloc.countedForMonthCents;
                              }
                              var prevFamilyAdded = 0;
                              var thisWeekFamilyAdded = sep.amountCents;
                              for (var w = 0; w < activeWeekIndex; w++) {
                                if (weeks[w].isPastWeek) continue;
                                for (final s in weeks[w].separations) {
                                  if (s.billId == sep.billId &&
                                      s.isNextMonthReserve ==
                                          sep.isNextMonthReserve) {
                                    prevFamilyAdded += s.amountCents;
                                  }
                                }
                                for (final om in otherMemberPlans) {
                                  if (w < om.plan.weeks.length &&
                                      !om.plan.weeks[w].isPastWeek) {
                                    for (final s
                                        in om.plan.weeks[w].separations) {
                                      if (s.billId == sep.billId &&
                                          s.isNextMonthReserve ==
                                              sep.isNextMonthReserve) {
                                        prevFamilyAdded += s.amountCents;
                                      }
                                    }
                                  }
                                }
                              }
                              for (final om in otherMemberPlans) {
                                if (activeWeekIndex < om.plan.weeks.length &&
                                    !om
                                        .plan
                                        .weeks[activeWeekIndex]
                                        .isPastWeek) {
                                  for (final s
                                      in om
                                          .plan
                                          .weeks[activeWeekIndex]
                                          .separations) {
                                    if (s.billId == sep.billId &&
                                        s.isNextMonthReserve ==
                                            sep.isNextMonthReserve) {
                                      thisWeekFamilyAdded += s.amountCents;
                                    }
                                  }
                                }
                              }
                              final realBefore =
                                  initialFamilyBal + prevFamilyAdded;
                              final realAfter =
                                  realBefore + thisWeekFamilyAdded;
                              final delta =
                                  realAfter - sep.expectedBoxBalanceCents;
                              displaySep = WeekSeparationItem(
                                label: sep.label,
                                amountCents: sep.amountCents,
                                dueDay: sep.dueDay,
                                partIndex: sep.partIndex,
                                partTotal: sep.partTotal,
                                isNextMonthReserve: sep.isNextMonthReserve,
                                isVariable: sep.isVariable,
                                boxId: sep.boxId,
                                billId: sep.billId,
                                currentBoxBalanceCents: realBefore,
                                expectedBoxBalanceCents: realAfter,
                                isAlreadyCovered: sep.isAlreadyCovered,
                                isGoal: sep.isGoal,
                                isInstallment: sep.isInstallment,
                                totalTargetCents: sep.totalTargetCents,
                                totalProgressAfterCents:
                                    sep.totalTargetCents > 0
                                    ? (sep.totalProgressAfterCents + delta)
                                          .clamp(0, sep.totalTargetCents)
                                    : 0,
                              );
                            }
                            return _CleanSeparationItemRow(
                              item: displaySep,
                              nextMonthLabel: _shortMonthLabel(
                                month == 12 ? year + 1 : year,
                                month == 12 ? 1 : month + 1,
                              ),
                              isDone: alreadyTapped,
                              onDeposit:
                                  !alreadyTapped &&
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
                      for (final b in boxes.where(
                        (b) => (week.boxAmountsById[b.box.id] ?? 0) > 0,
                      )) ...[
                        if (week.separations.isNotEmpty ||
                            boxes
                                    .where(
                                      (x) =>
                                          (week.boxAmountsById[x.box.id] ?? 0) >
                                          0,
                                    )
                                    .first
                                    .box
                                    .id !=
                                b.box.id)
                          Divider(height: 1, color: borderOf(context)),
                        Builder(
                          builder: (context) {
                            final boxKey = 'box_${b.box.id}';
                            final alreadyTapped = depositedKeys.contains(
                              boxKey,
                            );
                            final targetForWeek =
                                week.boxAmountsById[b.box.id] ?? 0;
                            return _CleanBoxItemRow(
                              box: b,
                              isDone: alreadyTapped,
                              weeklyTarget: targetForWeek,
                              onDeposit:
                                  !alreadyTapped &&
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
        if (otherMemberPlans.isNotEmpty) ...[
          const SizedBox(height: 24),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              'Separações dos outros membros (visualização)',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: mutedOf(context),
                letterSpacing: -0.2,
              ),
            ),
          ),
          const SizedBox(height: 10),
          for (final entry in otherMemberPlans) ...[
            _OtherMemberWeekCard(
              member: entry.member,
              memberPlan: entry.plan,
              weekIndex: activeWeekIndex,
            ),
            const SizedBox(height: 12),
          ],
        ],
      ],
    );
  }
}

class _OtherMemberWeekCard extends StatelessWidget {
  const _OtherMemberWeekCard({
    required this.member,
    required this.memberPlan,
    required this.weekIndex,
  });

  final FamilyMember member;
  final MonthPlan memberPlan;
  final int weekIndex;

  @override
  Widget build(BuildContext context) {
    final firstName = member.name.trim().split(RegExp(r'\s+')).first;
    final muted = mutedOf(context);
    final hasWeek = memberPlan.isWeekly && weekIndex < memberPlan.weeks.length;
    final mWeek = hasWeek ? memberPlan.weeks[weekIndex] : null;

    final items = <({String label, String sub, int cents})>[];
    if (mWeek != null) {
      if (mWeek.autoDeductedCents > 0) {
        items.add((
          label: 'Abatido automaticamente',
          sub: 'Conta individual nesta semana',
          cents: mWeek.autoDeductedCents,
        ));
      }
      for (final sep in mWeek.separations) {
        if (sep.amountCents <= 0) continue;
        items.add((
          label: sep.label,
          sub: sep.isNextMonthReserve ? 'Próx. mês' : 'Dia ${sep.dueDay}',
          cents: sep.amountCents,
        ));
      }
      for (final b in memberPlan.boxes) {
        final amt = mWeek.boxAmountsById[b.box.id] ?? 0;
        if (amt <= 0) continue;
        items.add((label: b.box.name, sub: 'Caixinha', cents: amt));
      }
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    firstName,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
                ),
                if (mWeek != null)
                  Text(
                    'Livre: ${CurrencyUtils.formatCents(mWeek.freeCents)}',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: mWeek.freeCents < 0 ? kWarnColor : muted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (items.isEmpty)
              Text(
                mWeek == null
                    ? 'Recebimento mensal (${CurrencyUtils.formatCents(member.monthlyIncomeCents)}/mês).'
                    : 'Nada para separar nesta semana.',
                style: TextStyle(fontSize: 13, color: muted),
              )
            else ...[
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0) Divider(height: 1, color: borderOf(context)),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              items[i].label,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 13.8,
                              ),
                            ),
                            Text(
                              items[i].sub,
                              style: TextStyle(fontSize: 11.8, color: muted),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        CurrencyUtils.formatCents(items[i].cents),
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13.8,
                          color: muted,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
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
        Text(label, style: TextStyle(fontSize: 11.5, color: mutedOf(context))),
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
    this.nextMonthLabel,
    this.isDone = false,
    this.onDeposit,
  });

  final WeekSeparationItem item;
  final String? nextMonthLabel;
  final bool isDone;
  final VoidCallback? onDeposit;

  @override
  Widget build(BuildContext context) {
    final accent = accentOf(context);
    final nextTag = nextMonthLabel != null && nextMonthLabel!.isNotEmpty
        ? 'Próx. mês ($nextMonthLabel) • '
        : 'Próx. mês • ';
    final baseSubtitle = item.isAlreadyCovered
        ? 'Caixinha completa • Já guardado ${CurrencyUtils.formatCents(item.currentBoxBalanceCents)}'
        : '${item.isNextMonthReserve ? nextTag : 'Dia ${item.dueDay} • '}'
              'Caixinha ${CurrencyUtils.formatCents(item.currentBoxBalanceCents)} → '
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
                      color:
                          item.totalProgressAfterCents >= item.totalTargetCents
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
    this.missingCents = 0,
  });

  final PlannedBill item;
  final VoidCallback onTogglePaid;
  final int missingCents;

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
        : (missingCents > 0
            ? 'Falta ${CurrencyUtils.formatCents(missingCents)} na caixinha'
            : 'Pronto na caixinha');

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
                    item.dueMonth != null
                        ? '$actionVerb • Venc. ${item.dueDateLabel(item.dueMonth!)} • $statusText'
                        : '$actionVerb • Dia ${bill.dueDay} • $statusText',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Text(
              CurrencyUtils.formatCents(bill.effectiveMonthlyAmountCents),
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
                  'Caixinha completa • Tem ${CurrencyUtils.formatCents(box.box.balanceCents)}'
                  '${(weeklyTarget > 0 && box.box.assigneeUid.isEmpty) ? ' • Sua parte' : ''}',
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
  const _CleanMonthlyView({required this.plan, required this.onDeposit});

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
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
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
