import 'dart:math';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/bill.dart';
import '../../models/family.dart';
import '../../models/credit_card.dart';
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

class _MonthTabState extends State<MonthTab> {
  late int _selectedYear;
  late int _selectedMonth;
  int? _selectedWeekIndex;
  final Map<String, Set<String>> _depositedKeysByWeek = <String, Set<String>>{};
  final Map<String, List<({String label, int amountCents})>>
  _depositedRecordsByWeek = <String, List<({String label, int amountCents})>>{};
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

  Future<void> _openAiPlansSheet({
    required String monthKey,
    required String monthLabel,
    required int availableWeeks,
  }) async {
    final now = DateTime.now();
    final isCurrentMonth =
        _selectedYear == now.year && _selectedMonth == now.month;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => _AiThreePlansSheet(
        familyId: widget.familyId,
        uid: widget.data.profile.uid,
        monthKey: monthKey,
        monthLabel: monthLabel,
        availableWeeks: availableWeeks,
        isCurrentMonth: isCurrentMonth,
        onApplied: (planTitle) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Plano "$planTitle" aplicado para $monthLabel em toda a família!',
                ),
              ),
            );
          }
        },
      ),
    );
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

    final activeWeekIdx = (_selectedWeekIndex ?? plan.currentWeekIndex).clamp(
      0,
      plan.weeks.isEmpty ? 0 : plan.weeks.length - 1,
    );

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
        if (widget.data.profile.isOwner && !plan.hasNothingPlanned) ...[
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.center,
            child: FilledButton.tonalIcon(
              key: const ValueKey('plan_with_ai_button'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 38),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              onPressed: () {
                final avail = plan.isWeekly
                    ? plan.weeks.where((w) => !w.isPastWeek).length
                    : 4;
                _openAiPlansSheet(
                  monthKey: monthKey,
                  monthLabel:
                      '${kMonthNamesPt[_selectedMonth - 1]}/$_selectedYear',
                  availableWeeks: avail > 0 ? avail : 4,
                );
              },
              icon: const Icon(Icons.auto_awesome_rounded, size: 17),
              label: const Text(
                'Planejar com IA (3 opções)',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
            ),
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
              final deposits = widget.data.planDeposits.where(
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
                weeks: plan.weeks,
                activeWeekIndex: activeWeekIdx,
                minimum: plan.minWeeklyFreeCents,
                boxes: plan.boxes,
                profile: widget.data.profile,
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
    required this.paidBillIds,
    required this.depositedRecords,
    required this.isReopened,
    required this.onReopenWeek,
    required this.onDeposit,
    required this.onTogglePaid,
    required this.onOpenMissedDays,
    this.otherMemberPlans = const <({FamilyMember member, MonthPlan plan})>[],
  });

  final List<WeekPlan> weeks;
  final int activeWeekIndex;
  final int minimum;
  final List<PlannedBox> boxes;
  final UserProfile profile;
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
  final Future<void> Function(Bill bill, bool currentlyPaid) onTogglePaid;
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

    final readyDueItems = week.billsDue
        .where((due) {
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
            final totalReady =
                due.bill.downPaymentCents +
                due.bill.paidInstallmentsCents +
                projectedBox;
            return due.bill.totalDebtCents > 0 &&
                totalReady >= due.bill.totalDebtCents;
          }
          return projectedBox >= due.shareCents;
        })
        .toList(growable: false);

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
                            final paid =
                                !sep.isNextMonthReserve &&
                                paidBillIds.contains(sep.billId);
                            final alreadyTapped =
                                paid || depositedKeys.contains(sepKey);
                            var displaySep = sep;
                            if (otherMemberPlans.isNotEmpty &&
                                sep.billId.isNotEmpty &&
                                !sep.isNextMonthReserve) {
                              // Compute EXACT real family accumulated balance
                              // (initial box balance + actual separations of ALL
                              // family members up to this week) — zero estimation!
                              var initialFamilyBal = sep.currentBoxBalanceCents;
                              for (var w = 0; w < activeWeekIndex; w++) {
                                if (weeks[w].isPastWeek) continue;
                                for (final s in weeks[w].separations) {
                                  if (s.billId == sep.billId &&
                                      !s.isNextMonthReserve) {
                                    initialFamilyBal = s.currentBoxBalanceCents;
                                    break;
                                  }
                                }
                                if (initialFamilyBal !=
                                    sep.currentBoxBalanceCents) {
                                  break;
                                }
                              }
                              var prevFamilyAdded = 0;
                              var thisWeekFamilyAdded = sep.amountCents;
                              for (var w = 0; w < activeWeekIndex; w++) {
                                if (weeks[w].isPastWeek) continue;
                                for (final s in weeks[w].separations) {
                                  if (s.billId == sep.billId &&
                                      !s.isNextMonthReserve) {
                                    prevFamilyAdded += s.amountCents;
                                  }
                                }
                                for (final om in otherMemberPlans) {
                                  if (w < om.plan.weeks.length &&
                                      !om.plan.weeks[w].isPastWeek) {
                                    for (final s
                                        in om.plan.weeks[w].separations) {
                                      if (s.billId == sep.billId &&
                                          !s.isNextMonthReserve) {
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
                                        !s.isNextMonthReserve) {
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
  const _WeekDueActionRow({required this.item, required this.onTogglePaid});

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

class _AiThreePlansSheet extends StatefulWidget {
  const _AiThreePlansSheet({
    required this.familyId,
    required this.uid,
    required this.monthKey,
    required this.monthLabel,
    required this.availableWeeks,
    required this.isCurrentMonth,
    required this.onApplied,
  });

  final String familyId;
  final String uid;
  final String monthKey;
  final String monthLabel;
  final int availableWeeks;
  final bool isCurrentMonth;
  final ValueChanged<String> onApplied;

  @override
  State<_AiThreePlansSheet> createState() => _AiThreePlansSheetState();
}

class _AiThreePlansSheetState extends State<_AiThreePlansSheet> {
  List<AiPlanOption>? _plans;
  String? _error;
  String? _applyingId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _plans = null;
      _error = null;
    });
    try {
      final result = await AiPlanService.instance.fetchThreePlans(
        familyId: widget.familyId,
        uid: widget.uid,
        monthKey: widget.monthKey,
        monthLabel: widget.monthLabel,
        availableWeeks: widget.availableWeeks,
      );
      if (mounted) {
        setState(() => _plans = result);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      }
    }
  }

  Future<void> _apply(AiPlanOption option) async {
    setState(() => _applyingId = option.id);
    try {
      await AiPlanService.instance.applyPlan(
        familyId: widget.familyId,
        uid: widget.uid,
        monthKey: widget.monthKey,
        monthLabel: widget.monthLabel,
        isCurrentMonth: widget.isCurrentMonth,
        plan: option,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      widget.onApplied(option.title);
    } catch (e) {
      if (mounted) {
        setState(() => _applyingId = null);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? MiudoColors.cardDark : Colors.white;
    final accent = accentOf(context);
    final muted = mutedOf(context);

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.86,
      ),
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: borderOf(context),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Icon(Icons.auto_awesome_rounded, color: accent, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Planejar ${widget.monthLabel} com IA',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          Text(
            'Escolha 1 dos 3 planos criados pelo Miúdo IA para aplicar em toda a família.',
            style: TextStyle(fontSize: 13, color: muted),
          ),
          const SizedBox(height: 16),
          if (_error != null) ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: kWarnColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Não consegui gerar os planos agora',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      color: kWarnColor,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(_error!, style: TextStyle(fontSize: 12.5, color: muted)),
                  const SizedBox(height: 10),
                  FilledButton.tonal(
                    onPressed: _load,
                    child: const Text('Tentar novamente'),
                  ),
                ],
              ),
            ),
          ] else if (_plans == null) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 40),
              child: Column(
                children: [
                  CircularProgressIndicator(color: accent),
                  const SizedBox(height: 16),
                  Text(
                    'Analisando contas, parcelas e renda da família...',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13.5, color: muted),
                  ),
                ],
              ),
            ),
          ] else ...[
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: _plans!.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, idx) {
                  final p = _plans![idx];
                  final isApplying = _applyingId == p.id;
                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: isDark
                          ? MiudoColors.inputDark
                          : MiudoColors.inputLight,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: idx == 0
                            ? accent.withValues(alpha: 0.5)
                            : borderOf(context),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                p.title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15.5,
                                ),
                              ),
                            ),
                            if (p.badge.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: accent.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  p.badge,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: accent,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          p.description,
                          style: TextStyle(
                            fontSize: 13,
                            color: muted,
                            height: 1.35,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            if (p.estimatedWeeklyFreeText.isNotEmpty)
                              MiniBadge(
                                text: p.estimatedWeeklyFreeText,
                                color: accent,
                              ),
                            MiniBadge(
                              text:
                                  'Mercado: ${CurrencyUtils.formatCents(p.groceryBudgetMonthlyCents)}',
                            ),
                            MiniBadge(
                              text:
                                  'Imprev.: ${CurrencyUtils.formatCents(p.emergencyReserveMonthlyCents)}',
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: _applyingId != null
                                ? null
                                : () => _apply(p),
                            child: isApplying
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text('Aplicar este plano'),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}
