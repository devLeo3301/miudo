import 'dart:math';

import 'package:flutter/material.dart';

import '../../models/bill.dart';
import '../../models/family.dart';
import '../../models/saving_box.dart';
import '../../services/auth_family_service.dart';
import '../../services/planning_service.dart';
import '../../theme/miudo_theme.dart';
import '../../utils/currency_utils.dart';
import '../../utils/goal_planner.dart';
import '../../utils/month_planner.dart';
import '../../utils/week_calendar.dart';
import '../../widgets/common.dart';
import '../../widgets/month_confirmation_sheet.dart';
import 'shell_data.dart';

enum _BillsSection { bills, installments, goals }

class BillsTab extends StatefulWidget {
  const BillsTab({
    super.key,
    required this.data,
    required this.planning,
    required this.familyId,
    required this.uid,
  });

  final ShellData data;
  final PlanningRepository planning;
  final String familyId;
  final String uid;

  @override
  State<BillsTab> createState() => _BillsTabState();
}

class _BillsTabState extends State<BillsTab> {
  _BillsSection _section = _BillsSection.bills;
  late int _selectedYear;
  late int _selectedMonth;

  @override
  void initState() {
    super.initState();
    final owner = WeekCalendar.ownerMonthOf(DateTime.now());
    _selectedYear = owner.year;
    _selectedMonth = owner.month;
  }

  void _shiftMonth(int delta) {
    final shifted = DateTime(_selectedYear, _selectedMonth + delta, 1);
    setState(() {
      _selectedYear = shifted.year;
      _selectedMonth = shifted.month;
    });
  }

  Future<void> _openConfirmMonthSheet() async {
    final monthKey = Bill.monthKey(_selectedYear, _selectedMonth);
    final existing = widget.data.monthlyOverrides[monthKey];
    await showModalBottomSheet<bool>(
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
          uid: widget.uid,
        ),
      ),
    );
  }

  Future<void> _openForm(
    BuildContext context, {
    Bill? bill,
    BillFormKind? initialKind,
  }) {
    final defaultKind = initialKind ??
        switch (_section) {
          _BillsSection.bills => BillFormKind.fixed,
          _BillsSection.installments => BillFormKind.installment,
          _BillsSection.goals => BillFormKind.goal,
        };
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 620),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
        ),
        child: BillFormSheet(
          planning: widget.planning,
          familyId: widget.familyId,
          uid: widget.uid,
          members: widget.data.members,
          plan: widget.data.plan,
          data: widget.data,
          defaultNextMonthReservePercent:
              widget.data.family.nextMonthReservePercent,
          bill: bill,
          initialKind: defaultKind,
        ),
      ),
    );
  }

  Future<void> _togglePaid(
    BuildContext context,
    Bill bill,
    String monthKey,
    bool currentlyPaid,
  ) async {
    DateTime? paidDate;
    if (!currentlyPaid) {
      final now = DateTime.now();
      paidDate = await showDatePicker(
        context: context,
        initialDate: now,
        firstDate: DateTime(now.year - 1, 1, 1),
        lastDate: DateTime(now.year + 1, 12, 31),
        helpText: 'Em qual dia "${bill.name}" foi pago?',
        confirmText: 'Confirmar pagamento',
        cancelText: 'Cancelar',
      );
      if (paidDate == null || !context.mounted) return;
    }
    try {
      await widget.planning.setBillPaid(
        familyId: widget.familyId,
        bill: bill,
        monthKey: monthKey,
        paid: !currentlyPaid,
        replan: true,
      );
      if (context.mounted) {
        final dateStr = paidDate == null
            ? ''
            : ' em ${paidDate.day.toString().padLeft(2, '0')}/${paidDate.month.toString().padLeft(2, '0')}';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              !currentlyPaid
                  ? '"${bill.name}" paga$dateStr! O planejamento desta semana e das próximas foi reorganizado.'
                  : '"${bill.name}" marcada como pendente.',
            ),
          ),
        );
      }
    } on AuthFamilyException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final currentMonthKey = Bill.monthKey(_selectedYear, _selectedMonth);
    final override = data.monthlyOverrides[currentMonthKey];
    final isConfirmed = override?.confirmed == true;
    final allBills = override?.applyToBills(data.bills) ?? data.bills;
    final regularBills =
        allBills.where((b) => !b.isInstallment && !b.isGoal).toList();
    final installmentBills = allBills.where((b) => b.isInstallment).toList();
    final goalBills = allBills.where((b) => b.isGoal).toList();

    final visibleBills = switch (_section) {
      _BillsSection.bills => regularBills,
      _BillsSection.installments => installmentBills,
      _BillsSection.goals => goalBills,
    };

    final boxByBillId = <String, SavingBox>{
      for (final box in data.boxes)
        if (box.isBillBox) box.billId: box,
    };
    final sectionTotal = visibleBills.fold<int>(
      0,
      (sum, b) => sum + b.effectiveMonthlyAmountCents,
    );
    final paidCount = visibleBills
        .where((b) => b.isPaidFor(_selectedYear, _selectedMonth))
        .length;

    final headerLabel = switch (_section) {
      _BillsSection.bills => 'CONTAS DO MÊS',
      _BillsSection.installments => 'COMPRAS PARCELADAS',
      _BillsSection.goals => 'OBJETIVOS (POR MÊS)',
    };
    final addLabel = _section == _BillsSection.goals ? 'Novo' : 'Nova';

    final prevDate = DateTime(_selectedYear, _selectedMonth - 1, 1);
    final nextDate = DateTime(_selectedYear, _selectedMonth + 1, 1);
    final prevMonthLabel = _shortMonthLabel(prevDate.year, prevDate.month);
    final curMonthLabel = _shortMonthLabel(_selectedYear, _selectedMonth);
    final nextMonthLabel = _shortMonthLabel(nextDate.year, nextDate.month);

    final allocations = <String, BillBoxAllocation>{
      for (final b in visibleBills)
        b.id: BillBoxAllocation.compute(
          rawBoxBalanceCents: boxByBillId[b.id]?.balanceCents ?? 0,
          isPaidThisMonth: b.isPaidFor(_selectedYear, _selectedMonth),
          isPreviousMonthPaid: b.isPaidFor(prevDate.year, prevDate.month),
          year: _selectedYear,
          month: _selectedMonth,
        ),
    };
    final savedForThisMonthCents = visibleBills
        .where((b) => !b.autoDeduct)
        .fold<int>(
          0,
          (sum, b) => sum + (allocations[b.id]?.countedForMonthCents ?? 0),
        );
    final savedForNextMonthCents = visibleBills
        .where((b) => !b.autoDeduct)
        .fold<int>(
          0,
          (sum, b) => sum + (allocations[b.id]?.reservedForNextMonthCents ?? 0),
        );
    final heldForPrevMonthCents = visibleBills
        .where((b) => !b.autoDeduct)
        .fold<int>(
          0,
          (sum, b) => sum + (allocations[b.id]?.heldForPreviousMonthCents ?? 0),
        );

    final pendingVisible = visibleBills
        .where((b) => !b.isPaidFor(_selectedYear, _selectedMonth))
        .toList(growable: false);
    final paidVisible = visibleBills
        .where((b) => b.isPaidFor(_selectedYear, _selectedMonth))
        .toList(growable: false);

    Widget buildBillsCard(List<Bill> items) => Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Column(
          children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) Divider(height: 1, color: borderOf(context)),
              _BillTile(
                bill: items[i],
                payerName: items[i].isShared
                    ? null
                    : data.memberName(items[i].assigneeUid),
                allocation: allocations[items[i].id]!,
                prevMonthLabel: prevMonthLabel,
                currentMonthLabel: curMonthLabel,
                nextMonthLabel: nextMonthLabel,
                onTap: () => _openForm(context, bill: items[i]),
                onTogglePaid: () => _togglePaid(
                  context,
                  items[i],
                  currentMonthKey,
                  items[i].isPaidFor(_selectedYear, _selectedMonth),
                ),
              ),
            ],
          ],
        ),
      ),
    );

    return TabPage(
      children: [
        // Month selector + confirmation status
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          decoration: BoxDecoration(
            color: isDarkOf(context)
                ? MiudoColors.cardDark
                : MiudoColors.cardLight,
            borderRadius: BorderRadius.circular(MiudoRadii.pill),
            border: Border.all(color: borderOf(context)),
          ),
          child: Row(
            children: [
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: () => _shiftMonth(-1),
                icon: const Icon(Icons.chevron_left_rounded, size: 20),
              ),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      monthLabelPt(_selectedYear, _selectedMonth),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      isConfirmed ? 'Valores confirmados' : 'Pendente confirmação',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: isConfirmed
                            ? positiveColorOf(context)
                            : MiudoColors.goldAccent,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                onPressed: _openConfirmMonthSheet,
                child: Text(
                  isConfirmed ? 'Revisar' : 'Confirmar',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: () => _shiftMonth(1),
                icon: const Icon(Icons.chevron_right_rounded, size: 20),
              ),
            ],
          ),
        ),
        // 1. Open-canvas Header
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 6, 4, 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      headerLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.0,
                        color: mutedOf(context),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      CurrencyUtils.formatCents(sectionTotal),
                      style: const TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -1.2,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (visibleBills.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        '${visibleBills.length} ${visibleBills.length == 1 ? 'item' : 'itens'} • $paidCount ${paidCount == 1 ? 'pago' : 'pagos'} no mês',
                        style: TextStyle(fontSize: 12.8, color: mutedOf(context)),
                      ),
                    ],
                  ],
                ),
              ),
              FilledButton.icon(
                key: const ValueKey('add_bill_button'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 42),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                onPressed: () => _openForm(context),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(addLabel),
              ),
            ],
          ),
        ),

        // 2. Clean 3-section switcher: Contas | Parceladas | Objetivos
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              ChoiceChip(
                key: const ValueKey('section_bills_chip'),
                label: Text('Contas (${regularBills.length})'),
                selected: _section == _BillsSection.bills,
                onSelected: (_) =>
                    setState(() => _section = _BillsSection.bills),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                key: const ValueKey('section_installments_chip'),
                label: Text('Parceladas (${installmentBills.length})'),
                selected: _section == _BillsSection.installments,
                onSelected: (_) =>
                    setState(() => _section = _BillsSection.installments),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                key: const ValueKey('section_goals_chip'),
                label: Text('Objetivos (${goalBills.length})'),
                selected: _section == _BillsSection.goals,
                onSelected: (_) =>
                    setState(() => _section = _BillsSection.goals),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 3. List or tailored empty state
        if (visibleBills.isEmpty)
          EmptyStateCard(
            icon: switch (_section) {
              _BillsSection.bills => Icons.receipt_long_rounded,
              _BillsSection.installments => Icons.credit_score_rounded,
              _BillsSection.goals => Icons.flag_rounded,
            },
            title: switch (_section) {
              _BillsSection.bills => 'Nenhuma conta cadastrada',
              _BillsSection.installments => 'Nenhuma compra parcelada',
              _BillsSection.goals => 'Nenhum objetivo ainda',
            },
            message: switch (_section) {
              _BillsSection.bills =>
                'Adicione contas fixas ou variáveis. Cada conta ganha automaticamente sua própria caixinha.',
              _BillsSection.installments =>
                'Cadastre compras parceladas para o app separar automaticamente a parcela do mês.',
              _BillsSection.goals =>
                'Planeje compras futuras! O app analisa sua renda real e simula planos de 1 a 10 meses para você escolher.',
            },
            actionLabel: switch (_section) {
              _BillsSection.bills => 'Adicionar conta',
              _BillsSection.installments => 'Adicionar parcelada',
              _BillsSection.goals => 'Simular objetivo',
            },
            onAction: () => _openForm(context),
          )
        else ...[
          if (visibleBills.any((b) => !b.autoDeduct)) ...[
            _BillsBoxSummaryCard(
              currentMonthLabel: curMonthLabel,
              nextMonthLabel: nextMonthLabel,
              prevMonthLabel: prevMonthLabel,
              savedForThisMonthCents: savedForThisMonthCents,
              savedForNextMonthCents: savedForNextMonthCents,
              heldForPrevMonthCents: heldForPrevMonthCents,
            ),
            const SizedBox(height: 16),
          ],
          if (pendingVisible.isNotEmpty) ...[
            if (paidVisible.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                child: Text(
                  'Pendentes em $curMonthLabel (${pendingVisible.length})',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: mutedOf(context),
                  ),
                ),
              ),
            ],
            buildBillsCard(pendingVisible),
          ],
          if (paidVisible.isNotEmpty) ...[
            if (pendingVisible.isNotEmpty) const SizedBox(height: 18),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
              child: Text(
                savedForNextMonthCents > 0
                    ? 'Pagas • Guardado para $nextMonthLabel (${paidVisible.length})'
                    : 'Pagas em $curMonthLabel (${paidVisible.length})',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: positiveColorOf(context),
                ),
              ),
            ),
            buildBillsCard(paidVisible),
          ],
        ],
      ],
    );
  }
}

String _shortMonthLabel(int year, int month) {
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
  return '${names[(month - 1).clamp(0, 11)]}/${(year % 100).toString().padLeft(2, '0')}';
}

class _BillsBoxSummaryCard extends StatelessWidget {
  const _BillsBoxSummaryCard({
    required this.currentMonthLabel,
    required this.nextMonthLabel,
    required this.prevMonthLabel,
    required this.savedForThisMonthCents,
    required this.savedForNextMonthCents,
    required this.heldForPrevMonthCents,
  });

  final String currentMonthLabel;
  final String nextMonthLabel;
  final String prevMonthLabel;
  final int savedForThisMonthCents;
  final int savedForNextMonthCents;
  final int heldForPrevMonthCents;

  @override
  Widget build(BuildContext context) {
    final muted = mutedOf(context);
    final positive = positiveColorOf(context);
    Widget col(String label, int cents, Color? color) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11, color: muted),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              CurrencyUtils.formatCents(cents),
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: color,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Situação das caixinhas (valor completo)',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: muted,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                col('Para $currentMonthLabel', savedForThisMonthCents, null),
                const SizedBox(width: 10),
                col(
                  'Para $nextMonthLabel',
                  savedForNextMonthCents,
                  savedForNextMonthCents > 0 ? positive : null,
                ),
                if (heldForPrevMonthCents > 0) ...[
                  const SizedBox(width: 10),
                  col('Preso $prevMonthLabel', heldForPrevMonthCents, kWarnColor),
                ],
              ],
            ),
            if (heldForPrevMonthCents > 0) ...[
              const SizedBox(height: 8),
              Text(
                'Valores de $prevMonthLabel só entram em $currentMonthLabel depois que a conta de $prevMonthLabel for paga.',
                style: const TextStyle(
                  fontSize: 11.4,
                  fontWeight: FontWeight.w600,
                  color: kWarnColor,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _BillTile extends StatelessWidget {
  const _BillTile({
    required this.bill,
    required this.payerName,
    required this.allocation,
    required this.prevMonthLabel,
    required this.currentMonthLabel,
    required this.nextMonthLabel,
    required this.onTap,
    required this.onTogglePaid,
  });

  final Bill bill;
  final String? payerName;
  final BillBoxAllocation allocation;
  final String prevMonthLabel;
  final String currentMonthLabel;
  final String nextMonthLabel;
  final VoidCallback onTap;
  final VoidCallback onTogglePaid;

  bool get isPaidThisMonth => allocation.isPaidThisMonth;

  String _subtitle() {
    if (bill.isGoal) {
      final startDate = bill.parsedGoalStartDate;
      final targetDate = bill.parsedGoalTargetDate;
      final parts = <String>[
        if (startDate != null)
          'Início: ${GoalPlanner.formatDateBr(startDate)}',
        if (targetDate != null)
          'Meta: ${GoalPlanner.formatDateBr(targetDate)}',
        if (bill.goalMonths > 0)
          'Plano de ${bill.goalMonths} ${bill.goalMonths == 1 ? 'mês' : 'meses'}',
        bill.isInstallmentPaidOff
            ? 'Meta atingida!'
            : 'Falta ${CurrencyUtils.formatCents(bill.remainingDebtCents)}',
      ];
      if (bill.isShared) {
        parts.add('Dividida');
      }
      return parts.join(' • ');
    }
    final parts = <String>['Dia ${bill.dueDay}'];
    if (bill.invoiceOpenDay > 0) {
      parts.add('Abre dia ${bill.invoiceOpenDay}');
    }
    if (bill.isInstallment && bill.isInstallmentPaidOff) {
      parts.add('Quitada');
    } else if (bill.isVariable) {
      parts.add(
        bill.amountInputDay > 0
            ? 'Variável • dia ${bill.amountInputDay}'
            : 'Variável',
      );
    }
    if (bill.autoDeduct) {
      parts.add('Abate auto');
    } else if (payerName != null) {
      parts.add(payerName!);
    } else {
      parts.add('Dividida');
    }
    if (!bill.isGoal && (bill.nextMonthReservePercent ?? 0) > 0) {
      parts.add('Próx. mês ${bill.nextMonthReservePercent}%');
    }
    return parts.join(' • ');
  }

  ({String text, Color color, double progress, bool showBar}) _boxStatus(
    BuildContext context,
  ) {
    final accent = accentOf(context);
    final positive = positiveColorOf(context);
    final muted = mutedOf(context);
    final fullAmount = bill.effectiveMonthlyAmountCents;

    if (isPaidThisMonth) {
      if (allocation.reservedForNextMonthCents > 0) {
        final reservePct = bill.nextMonthReservePercent ?? 100;
        final reserveTarget = reservePct > 0
            ? (fullAmount * reservePct / 100).round()
            : fullAmount;
        final progress = reserveTarget > 0
            ? (allocation.reservedForNextMonthCents / reserveTarget)
                  .clamp(0.0, 1.0)
            : 1.0;
        return (
          text:
              'Próx. mês ($nextMonthLabel): ${CurrencyUtils.formatCents(allocation.reservedForNextMonthCents)} guardados',
          color: positive,
          progress: progress,
          showBar: reserveTarget > 0,
        );
      }
      return (
        text: 'Paga • Nada guardado para $nextMonthLabel',
        color: muted,
        progress: 0.0,
        showBar: false,
      );
    }

    if (allocation.isWaitingPreviousPayment) {
      return (
        text: allocation.heldForPreviousMonthCents > 0
            ? 'Aguardando $prevMonthLabel • ${CurrencyUtils.formatCents(allocation.heldForPreviousMonthCents)} na caixinha ainda é de $prevMonthLabel'
            : 'Aguardando pagamento de $prevMonthLabel',
        color: kWarnColor,
        progress: 0.0,
        showBar: fullAmount > 0,
      );
    }

    final progress = fullAmount > 0
        ? (allocation.countedForMonthCents / fullAmount).clamp(0.0, 1.0)
        : 0.0;
    return (
      text:
          'Para $currentMonthLabel • Guardado ${CurrencyUtils.formatCents(allocation.countedForMonthCents)} de ${CurrencyUtils.formatCents(fullAmount)}',
      color: progress >= 1.0 ? positive : accent,
      progress: progress,
      showBar: fullAmount > 0,
    );
  }

  @override
  Widget build(BuildContext context) {
    final accent = accentOf(context);
    final status = _boxStatus(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          children: [
            GestureDetector(
              key: ValueKey('toggle_paid_${bill.id}'),
              onTap: onTogglePaid,
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Icon(
                  isPaidThisMonth
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 22,
                  color: isPaidThisMonth ? accent : borderOf(context),
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    bill.name,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14.8,
                      decoration:
                          isPaidThisMonth ? TextDecoration.lineThrough : null,
                      color: isPaidThisMonth ? mutedOf(context) : null,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _subtitle(),
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.0, color: mutedOf(context)),
                  ),
                  if (!bill.autoDeduct) ...[
                    const SizedBox(height: 4),
                    Text(
                      status.text,
                      style: TextStyle(
                        fontSize: 11.8,
                        fontWeight: FontWeight.w600,
                        color: status.color,
                      ),
                    ),
                    if (status.showBar) ...[
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: status.progress,
                          minHeight: 5,
                          backgroundColor:
                              borderOf(context).withValues(alpha: 0.45),
                          valueColor:
                              AlwaysStoppedAnimation<Color>(status.color),
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            Text(
              CurrencyUtils.formatCents(bill.effectiveMonthlyAmountCents),
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14.8,
                color: isPaidThisMonth ? mutedOf(context) : null,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class BillFormSheet extends StatefulWidget {
  const BillFormSheet({
    super.key,
    required this.planning,
    required this.familyId,
    required this.uid,
    required this.members,
    required this.plan,
    this.data,
    this.defaultNextMonthReservePercent = 0,
    this.bill,
    this.initialKind,
  });

  final PlanningRepository planning;
  final String familyId;
  final String uid;
  final List<FamilyMember> members;
  final MonthPlan plan;
  final ShellData? data;
  final int defaultNextMonthReservePercent;
  final Bill? bill;
  final BillFormKind? initialKind;

  @override
  State<BillFormSheet> createState() => _BillFormSheetState();
}

enum BillFormKind { fixed, variable, installment, goal }

class _BillFormSheetState extends State<BillFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _amountController;
  late final TextEditingController _dueDayController;
  late final TextEditingController _invoiceOpenDayController;
  late final TextEditingController _inputDayController;
  late final TextEditingController _totalDebtController;
  late final TextEditingController _downPaymentController;

  late BillCategory _category;
  late String _assignee;
  late bool _autoDeduct;
  late int _paidWeek;
  late int _nextMonthReservePercent;
  late BillFormKind _billKind;
  late int _goalMonths;
  late GoalDeadlineMode _goalDeadlineMode;
  DateTime? _goalStartDate;
  late DateTime _goalTargetDate;
  bool _saving = false;
  String? _error;

  bool get _isEditing => widget.bill != null;

  DateTime _effectiveGoalStartBase() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final chosen = _goalStartDate;
    if (chosen != null && chosen.isAfter(today)) {
      return DateTime(chosen.year, chosen.month, chosen.day);
    }
    return today;
  }

  GoalAnalysis? _buildGoalAnalysis() {
    final data = widget.data;
    if (data == null) return null;
    final total = CurrencyUtils.parseToCents(_totalDebtController.text);
    final saved =
        CurrencyUtils.parseToCents(_downPaymentController.text) +
        (widget.bill?.paidInstallmentsCents ?? 0);
    return GoalPlanner.analyze(
      targetAmountCents: total,
      alreadySavedCents: saved,
      mode: _goalDeadlineMode,
      selectedMonths: _goalMonths,
      startDate: _goalStartDate,
      targetDate: _goalDeadlineMode == GoalDeadlineMode.byDate
          ? _goalTargetDate
          : null,
      profile: data.profile,
      family: data.family,
      members: widget.members,
      bills: data.bills,
      boxes: data.boxes,
      cards: data.cards,
      monthlyOverrides: data.monthlyOverrides,
      editingBillId: widget.bill?.id ?? '',
      assigneeUid: _assignee,
    );
  }

  Future<void> _pickGoalStartDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final initial = _goalStartDate != null && _goalStartDate!.isAfter(today)
        ? _goalStartDate!
        : DateTime(now.year, now.month + 1, 1);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: today,
      lastDate: DateTime(now.year + 5, 12, 31),
      helpText: 'Quando você quer começar a juntar?',
      confirmText: 'Usar início',
      cancelText: 'Cancelar',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _goalStartDate = DateTime(picked.year, picked.month, picked.day);
      if (_goalDeadlineMode == GoalDeadlineMode.byDate &&
          _goalTargetDate.isAfter(_goalStartDate!)) {
        _goalMonths =
            GoalPlanner.monthsUntilDate(_goalStartDate!, _goalTargetDate);
      } else if (_goalDeadlineMode == GoalDeadlineMode.byMonths) {
        final base = DateTime(
          _goalStartDate!.year,
          _goalStartDate!.month + _goalMonths,
          1,
        );
        final lastDay = DateTime(base.year, base.month + 1, 0).day;
        _goalTargetDate = DateTime(
          base.year,
          base.month,
          min(_goalStartDate!.day, lastDay),
        );
      }
    });
  }

  Future<void> _pickGoalTargetDate() async {
    final startBase = _effectiveGoalStartBase();
    final minDate = DateTime(startBase.year, startBase.month, startBase.day + 1);
    final initial = _goalTargetDate.isAfter(minDate) ? _goalTargetDate : minDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: minDate,
      lastDate: DateTime(startBase.year + 10, 12, 31),
      helpText: 'Quando você quer realizar esse objetivo?',
      confirmText: 'Usar data',
      cancelText: 'Cancelar',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _goalDeadlineMode = GoalDeadlineMode.byDate;
      _goalTargetDate = picked;
      _goalMonths = GoalPlanner.monthsUntilDate(startBase, picked);
    });
  }

  /// Real monthly capacity available for a new goal (preserving min weekly free
  /// and never exceeding the remaining active weeks' actual positive surplus).
  int get _safeMonthlyCapacityCents {
    final existingAddBack =
        (widget.bill?.isGoal ?? false) ? widget.bill!.effectiveMonthlyAmountCents : 0;
    final free = widget.plan.freeMonthlyCents + existingAddBack;
    final minMonthlyFloor = widget.plan.minWeeklyFreeCents * 4;
    final monthlySafe = max(0, free - minMonthlyFloor);
    if (widget.plan.frequency == IncomeFrequency.weekly &&
        widget.plan.weeks.isNotEmpty) {
      final activeWeeksSafe = widget.plan.weeks
              .where((w) => !w.isPastWeek)
              .fold<int>(
                0,
                (sum, w) =>
                    sum + max(0, w.freeCents - widget.plan.minWeeklyFreeCents),
              ) +
          existingAddBack;
      return min(monthlySafe, activeWeeksSafe);
    }
    return monthlySafe;
  }

  /// Absolute maximum free surplus before any week goes negative.
  int get _maxMonthlyCapacityCents {
    final existingAddBack =
        (widget.bill?.isGoal ?? false) ? widget.bill!.effectiveMonthlyAmountCents : 0;
    final monthlyMax = max(0, widget.plan.freeMonthlyCents + existingAddBack);
    if (widget.plan.frequency == IncomeFrequency.weekly &&
        widget.plan.weeks.isNotEmpty) {
      final activeWeeksFree = widget.plan.weeks
              .where((w) => !w.isPastWeek)
              .fold<int>(0, (sum, w) => sum + max(0, w.freeCents)) +
          existingAddBack;
      return min(monthlyMax, activeWeeksFree);
    }
    return monthlyMax;
  }

  int _goalRemainingCents() {
    final total = CurrencyUtils.parseToCents(_totalDebtController.text);
    final saved = CurrencyUtils.parseToCents(_downPaymentController.text);
    final alreadyPaid = widget.bill?.paidInstallmentsCents ?? 0;
    return max(0, total - saved - alreadyPaid);
  }

  int _goalMonthlyFor(int months) {
    final remaining = _goalRemainingCents();
    if (remaining <= 0 || months <= 0) {
      return 0;
    }
    // Round up to whole reais for clean monthly separation.
    final raw = (remaining / months).ceil();
    return ((raw + 99) ~/ 100) * 100;
  }

  @override
  void initState() {
    super.initState();
    final bill = widget.bill;
    _nameController = TextEditingController(text: bill?.name ?? '');
    _amountController = TextEditingController(
      text: bill == null ? '' : CurrencyUtils.formatCents(bill.amountCents),
    );
    _dueDayController = TextEditingController(
      text: bill == null ? '' : '${bill.dueDay}',
    );
    _invoiceOpenDayController = TextEditingController(
      text: (bill != null && bill.invoiceOpenDay > 0)
          ? '${bill.invoiceOpenDay}'
          : '',
    );
    _inputDayController = TextEditingController(
      text: (bill != null && bill.amountInputDay > 0)
          ? '${bill.amountInputDay}'
          : '',
    );
    _totalDebtController = TextEditingController(
      text: (bill != null && bill.totalDebtCents > 0)
          ? CurrencyUtils.formatCents(bill.totalDebtCents)
          : '',
    );
    _downPaymentController = TextEditingController(
      text: (bill != null && bill.downPaymentCents > 0)
          ? CurrencyUtils.formatCents(bill.downPaymentCents)
          : '',
    );
    _category = bill?.category ?? BillCategory.electricity;
    _assignee = bill?.assigneeUid ?? '';
    _autoDeduct = bill?.autoDeduct ?? false;
    _paidWeek = bill?.paidWeek ?? 0;
    _nextMonthReservePercent =
        (bill?.nextMonthReservePercent ?? widget.defaultNextMonthReservePercent)
            .clamp(0, 100);
    if (bill?.isGoal ?? false) {
      _billKind = BillFormKind.goal;
    } else if (bill?.isInstallment ?? false) {
      _billKind = BillFormKind.installment;
    } else if (bill?.isVariable ?? false) {
      _billKind = BillFormKind.variable;
    } else {
      _billKind = widget.initialKind ?? BillFormKind.fixed;
    }
    _goalMonths =
        (bill != null && bill.goalMonths >= 1 && bill.goalMonths <= 120)
            ? bill.goalMonths
            : 6;
    final savedStartDate = bill?.parsedGoalStartDate;
    final savedTargetDate = bill?.parsedGoalTargetDate;
    final now = DateTime.now();
    _goalStartDate = savedStartDate;
    _goalDeadlineMode = savedTargetDate != null
        ? GoalDeadlineMode.byDate
        : GoalDeadlineMode.byMonths;
    final startBase = savedStartDate ?? DateTime(now.year, now.month, now.day);
    if (savedTargetDate != null) {
      _goalTargetDate = savedTargetDate;
      _goalMonths = GoalPlanner.monthsUntilDate(startBase, savedTargetDate);
    } else {
      final base = DateTime(startBase.year, startBase.month + _goalMonths, 1);
      final lastDay = DateTime(base.year, base.month + 1, 0).day;
      _goalTargetDate =
          DateTime(base.year, base.month, min(startBase.day, lastDay));
    }

    void refresh() {
      if (mounted) {
        setState(() {});
      }
    }

    _totalDebtController.addListener(refresh);
    _downPaymentController.addListener(refresh);
    _amountController.addListener(refresh);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    _dueDayController.dispose();
    _invoiceOpenDayController.dispose();
    _inputDayController.dispose();
    _totalDebtController.dispose();
    _downPaymentController.dispose();
    super.dispose();
  }

  void _pickCategory(BillCategory category) {
    final currentName = _nameController.text.trim();
    setState(() {
      if (currentName.isEmpty || currentName == _category.label) {
        _nameController.text = category.label;
      }
      _category = category;
    });
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    setState(() => _error = null);
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    if (_autoDeduct && _assignee.isEmpty) {
      setState(() => _error = 'Escolha quem paga a conta para usar o abate automático.');
      return;
    }

    final isGoal = _billKind == BillFormKind.goal;
    final goalAnalysis = isGoal ? _buildGoalAnalysis() : null;
    if (isGoal && goalAnalysis != null && !goalAnalysis.isFeasible) {
      setState(() {
        _error = goalAnalysis.startAfterTarget
            ? 'A data de início precisa ser anterior à data alvo do objetivo.'
            : 'Esse prazo não cabe nas suas contas atuais. Escolha uma das opções ou datas sugeridas acima.';
      });
      return;
    }
    final amountCents = isGoal
        ? (goalAnalysis != null
            ? goalAnalysis.fullRequiredMonthlyCents
            : _goalMonthlyFor(_goalMonths))
        : CurrencyUtils.parseToCents(_amountController.text);
    if (isGoal && goalAnalysis == null && amountCents > _maxMonthlyCapacityCents) {
      setState(() {
        _error =
            'Este prazo deixaria suas semanas negativas. Escolha um prazo maior ou ajuste o valor do objetivo.';
      });
      return;
    }
    final savedGoalMonths = isGoal
        ? (goalAnalysis?.targetMonths ?? _goalMonths)
        : 0;
    final savedGoalStartDate = (isGoal && _goalStartDate != null)
        ? Bill.formatIsoDate(_goalStartDate!)
        : '';
    final savedGoalTargetDate =
        (isGoal && _goalDeadlineMode == GoalDeadlineMode.byDate)
            ? Bill.formatIsoDate(goalAnalysis?.targetDate ?? _goalTargetDate)
            : '';
    final dueDay = isGoal
        ? (widget.bill?.dueDay ??
            (_goalDeadlineMode == GoalDeadlineMode.byDate
                ? _goalTargetDate.day
                : 28))
        : int.parse(_dueDayController.text.trim());
    final invoiceOpenDay = isGoal
        ? 0
        : (int.tryParse(_invoiceOpenDayController.text.trim()) ?? 0);

    setState(() => _saving = true);
    try {
      await widget.planning.saveBill(
        familyId: widget.familyId,
        uid: widget.uid,
        bill: Bill(
          id: widget.bill?.id ?? '',
          name: _nameController.text.trim(),
          category: isGoal ? BillCategory.other : _category,
          amountCents: amountCents,
          dueDay: dueDay,
          invoiceOpenDay: invoiceOpenDay,
          assigneeUid: _assignee,
          autoDeduct: isGoal ? false : _autoDeduct,
          paidWeek: isGoal ? 0 : _paidWeek,
          isVariable: _billKind == BillFormKind.variable,
          amountInputDay: _billKind == BillFormKind.variable
              ? int.parse(_inputDayController.text.trim())
              : 0,
          isInstallment: _billKind == BillFormKind.installment,
          isGoal: isGoal,
          goalMonths: savedGoalMonths,
          goalStartDate: savedGoalStartDate,
          goalTargetDate: savedGoalTargetDate,
          totalDebtCents: (_billKind == BillFormKind.installment || isGoal)
              ? CurrencyUtils.parseToCents(_totalDebtController.text)
              : 0,
          downPaymentCents: (_billKind == BillFormKind.installment || isGoal)
              ? CurrencyUtils.parseToCents(_downPaymentController.text)
              : 0,
          paidInstallmentsCents: widget.bill?.paidInstallmentsCents ?? 0,
          paidMonths: widget.bill?.paidMonths ?? const <String>[],
          monthlyAmounts: widget.bill?.monthlyAmounts ?? const <String, int>{},
          nextMonthReservePercent: isGoal ? 0 : _nextMonthReservePercent,
          replanVersion: widget.bill?.replanVersion ?? 0,
        ),
      );
      if (mounted) {
        Navigator.of(context).pop();
      }
    } on AuthFamilyException catch (e) {
      if (mounted) {
        setState(() => _error = e.message);
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('Excluir conta?'),
        content: Text('"${widget.bill!.name}" será removida da família.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size(100, 44),
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.planning.deleteBill(
        familyId: widget.familyId,
        billId: widget.bill!.id,
      );
      if (mounted) {
        Navigator.of(context).pop();
      }
    } on AuthFamilyException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final payerName = _assignee.isEmpty
        ? null
        : widget.members
            .where((m) => m.uid == _assignee)
            .map((m) => m.name.trim().split(RegExp(r'\s+')).first)
            .firstOrNull;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 22, 24, 24),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _billKind == BillFormKind.goal
                  ? (_isEditing ? 'Editar objetivo' : 'Novo objetivo')
                  : (_isEditing ? 'Editar conta' : 'Nova conta'),
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 16),
            if (_error != null) ...[
              FormErrorBox(message: _error!),
              const SizedBox(height: 14),
            ],
            if (_billKind != BillFormKind.goal) ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in BillCategory.values)
                    ChoiceChip(
                      avatar: Icon(c.icon, size: 17),
                      label: Text(c.label),
                      selected: _category == c,
                      onSelected: _saving ? null : (_) => _pickCategory(c),
                    ),
                ],
              ),
              const SizedBox(height: 16),
            ],
            TextFormField(
              key: const ValueKey('bill_name_field'),
              controller: _nameController,
              textCapitalization: TextCapitalization.sentences,
              enabled: !_saving,
              decoration: InputDecoration(
                labelText: _billKind == BillFormKind.goal
                    ? 'O que você quer comprar?'
                    : 'Nome da conta',
                hintText: _billKind == BillFormKind.goal
                    ? 'Ex.: Geladeira, Notebook, Viagem'
                    : null,
                prefixIcon: Icon(
                  _billKind == BillFormKind.goal
                      ? Icons.flag_outlined
                      : Icons.label_outline_rounded,
                ),
              ),
              validator: (v) =>
                  (v?.trim().isEmpty ?? true) ? 'Informe um nome.' : null,
            ),
            if (_billKind != BillFormKind.goal) ...[
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: TextFormField(
                      key: const ValueKey('bill_amount_field'),
                      controller: _amountController,
                      keyboardType: TextInputType.number,
                      enabled: !_saving,
                      inputFormatters: [BrlCurrencyInputFormatter()],
                      style: const TextStyle(fontWeight: FontWeight.w800),
                      decoration: InputDecoration(
                        labelText: _billKind == BillFormKind.installment
                            ? 'Parcela mensal'
                            : (_billKind == BillFormKind.variable
                                ? 'Valor estimado / mês atual'
                                : 'Valor mensal'),
                        hintText: _billKind == BillFormKind.installment
                            ? 'R\$ 1.000,00'
                            : 'R\$ 180,00',
                        prefixIcon: const Icon(Icons.attach_money_rounded),
                      ),
                      validator: (v) => CurrencyUtils.parseToCents(v ?? '') <= 0
                          ? 'Informe o valor.'
                          : null,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      key: const ValueKey('bill_due_day_field'),
                      controller: _dueDayController,
                      keyboardType: TextInputType.number,
                      enabled: !_saving,
                      decoration: const InputDecoration(
                        labelText: 'Vence dia',
                        hintText: '10',
                      ),
                      validator: (v) {
                        final day = int.tryParse((v ?? '').trim());
                        if (day == null || day < 1 || day > 31) {
                          return 'Dia 1 a 31';
                        }
                        return null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const ValueKey('bill_invoice_open_day_field'),
                controller: _invoiceOpenDayController,
                keyboardType: TextInputType.number,
                enabled: !_saving,
                decoration: const InputDecoration(
                  labelText: 'Fatura abre dia (opcional)',
                  hintText: 'Ex.: 20 (para já pagar assim que juntar)',
                  prefixIcon: Icon(Icons.lock_open_rounded),
                ),
                validator: (v) {
                  final raw = (v ?? '').trim();
                  if (raw.isEmpty) {
                    return null;
                  }
                  final day = int.tryParse(raw);
                  if (day == null || day < 1 || day > 31) {
                    return 'Informe um dia entre 1 e 31.';
                  }
                  return null;
                },
              ),
            ],
            const SizedBox(height: 18),
            Text(
              'Tipo',
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  avatar: const Icon(Icons.lock_outline_rounded, size: 16),
                  label: const Text('Fixa'),
                  selected: _billKind == BillFormKind.fixed,
                  onSelected: _saving
                      ? null
                      : (_) => setState(() => _billKind = BillFormKind.fixed),
                ),
                ChoiceChip(
                  avatar: const Icon(Icons.tune_rounded, size: 16),
                  label: const Text('Variável'),
                  selected: _billKind == BillFormKind.variable,
                  onSelected: _saving
                      ? null
                      : (_) => setState(() => _billKind = BillFormKind.variable),
                ),
                ChoiceChip(
                  avatar: const Icon(Icons.credit_score_rounded, size: 16),
                  label: const Text('Parcelada'),
                  selected: _billKind == BillFormKind.installment,
                  onSelected: _saving
                      ? null
                      : (_) =>
                          setState(() => _billKind = BillFormKind.installment),
                ),
                ChoiceChip(
                  key: const ValueKey('bill_kind_goal_chip'),
                  avatar: const Icon(Icons.flag_rounded, size: 16),
                  label: const Text('Objetivo'),
                  selected: _billKind == BillFormKind.goal,
                  onSelected: _saving
                      ? null
                      : (_) => setState(() => _billKind = BillFormKind.goal),
                ),
              ],
            ),
            if (_billKind == BillFormKind.variable) ...[
              const SizedBox(height: 12),
              TextFormField(
                key: const ValueKey('bill_input_day_field'),
                controller: _inputDayController,
                keyboardType: TextInputType.number,
                enabled: !_saving,
                decoration: const InputDecoration(
                  labelText: 'Dia para informar o valor do mês',
                  hintText: 'Ex.: 5 (lembrete mensal)',
                  prefixIcon: Icon(Icons.notifications_active_outlined),
                ),
                validator: (v) {
                  if (_billKind != BillFormKind.variable) {
                    return null;
                  }
                  final day = int.tryParse((v ?? '').trim());
                  if (day == null || day < 1 || day > 31) {
                    return 'Informe um dia entre 1 e 31.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 6),
              Text(
                'Nesse dia você receberá uma notificação no celular para informar o valor do mês e preparar o próximo planejamento.',
                style: TextStyle(fontSize: 12.2, color: mutedOf(context)),
              ),
            ],
            if (_billKind == BillFormKind.installment) ...[
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextFormField(
                      key: const ValueKey('bill_total_debt_field'),
                      controller: _totalDebtController,
                      keyboardType: TextInputType.number,
                      enabled: !_saving,
                      inputFormatters: [BrlCurrencyInputFormatter()],
                      style: const TextStyle(fontWeight: FontWeight.w800),
                      decoration: const InputDecoration(
                        labelText: 'Valor total da compra',
                        hintText: 'R\$ 4.400,00',
                      ),
                      validator: (v) {
                        if (_billKind != BillFormKind.installment) {
                          return null;
                        }
                        if (CurrencyUtils.parseToCents(v ?? '') <= 0) {
                          return 'Informe o total.';
                        }
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      key: const ValueKey('bill_down_payment_field'),
                      controller: _downPaymentController,
                      keyboardType: TextInputType.number,
                      enabled: !_saving,
                      inputFormatters: [BrlCurrencyInputFormatter()],
                      decoration: const InputDecoration(
                        labelText: 'Entrada paga (opc.)',
                        hintText: 'R\$ 1.000,00',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Builder(
                builder: (context) {
                  final total =
                      CurrencyUtils.parseToCents(_totalDebtController.text);
                  final down =
                      CurrencyUtils.parseToCents(_downPaymentController.text);
                  final parcel =
                      CurrencyUtils.parseToCents(_amountController.text);
                  final paid = widget.bill?.paidInstallmentsCents ?? 0;
                  final remaining = total - down - paid;
                  final count = (remaining > 0 && parcel > 0)
                      ? (remaining / parcel).ceil()
                      : 0;
                  if (total <= 0) {
                    return const SizedBox.shrink();
                  }
                  return Text(
                    remaining <= 0
                        ? 'Dívida já quitada.'
                        : 'Restam ${CurrencyUtils.formatCents(remaining)}'
                            '${count > 0 ? ' (~$count ${count == 1 ? 'parcela' : 'parcelas'})' : ''}. Uma caixinha será criada automaticamente para esta dívida.',
                    style: TextStyle(
                      fontSize: 12.4,
                      fontWeight: FontWeight.w600,
                      color: accentOf(context),
                    ),
                  );
                },
              ),
            ],
            if (_billKind == BillFormKind.goal) ...[
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextFormField(
                      key: const ValueKey('goal_total_price_field'),
                      controller: _totalDebtController,
                      keyboardType: TextInputType.number,
                      enabled: !_saving,
                      inputFormatters: [BrlCurrencyInputFormatter()],
                      style: const TextStyle(fontWeight: FontWeight.w800),
                      decoration: const InputDecoration(
                        labelText: 'Valor da compra',
                        hintText: 'R\$ 3.000,00',
                      ),
                      validator: (v) {
                        if (_billKind != BillFormKind.goal) {
                          return null;
                        }
                        if (CurrencyUtils.parseToCents(v ?? '') <= 0) {
                          return 'Informe o valor.';
                        }
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      key: const ValueKey('goal_saved_field'),
                      controller: _downPaymentController,
                      keyboardType: TextInputType.number,
                      enabled: !_saving,
                      inputFormatters: [BrlCurrencyInputFormatter()],
                      decoration: const InputDecoration(
                        labelText: 'Já tenho (opc.)',
                        hintText: 'R\$ 0,00',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _GoalPlannerPreview(
                remainingCents: _goalRemainingCents(),
                safeCapacityCents: _safeMonthlyCapacityCents,
                maxCapacityCents: _maxMonthlyCapacityCents,
                mode: _goalDeadlineMode,
                startDate: _goalStartDate,
                selectedMonths: _goalMonths,
                targetDate: _goalTargetDate,
                analysis: _buildGoalAnalysis(),
                isShared: _assignee.isEmpty,
                monthlyFor: _goalMonthlyFor,
                onModeChanged: _saving
                    ? null
                    : (mode) => setState(() => _goalDeadlineMode = mode),
                onStartDateChanged: _saving
                    ? null
                    : (date) => setState(() {
                          _goalStartDate = date;
                          final startBase = _effectiveGoalStartBase();
                          if (_goalDeadlineMode == GoalDeadlineMode.byDate &&
                              _goalTargetDate.isAfter(startBase)) {
                            _goalMonths = GoalPlanner.monthsUntilDate(
                              startBase,
                              _goalTargetDate,
                            );
                          } else if (_goalDeadlineMode ==
                              GoalDeadlineMode.byMonths) {
                            final base = DateTime(
                              startBase.year,
                              startBase.month + _goalMonths,
                              1,
                            );
                            final lastDay =
                                DateTime(base.year, base.month + 1, 0).day;
                            _goalTargetDate = DateTime(
                              base.year,
                              base.month,
                              min(startBase.day, lastDay),
                            );
                          }
                        }),
                onPickStartDate: _saving ? null : _pickGoalStartDate,
                onPickDate: _saving ? null : _pickGoalTargetDate,
                onSelectMonths: _saving
                    ? null
                    : (m) => setState(() {
                          final clamped =
                              m.clamp(1, GoalPlanner.maxHorizonMonths);
                          _goalDeadlineMode = GoalDeadlineMode.byMonths;
                          _goalMonths = clamped;
                          final startBase = _effectiveGoalStartBase();
                          final base = DateTime(
                            startBase.year,
                            startBase.month + clamped,
                            1,
                          );
                          final lastDay =
                              DateTime(base.year, base.month + 1, 0).day;
                          _goalTargetDate = DateTime(
                            base.year,
                            base.month,
                            min(startBase.day, lastDay),
                          );
                        }),
                onApplyAlternative: _saving
                    ? null
                    : (opt) => setState(() {
                          _goalMonths = opt.months;
                          _goalTargetDate = opt.targetDate;
                        }),
              ),
            ],
            const SizedBox(height: 18),
            Text(
              'Quem paga?',
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  avatar: const Icon(Icons.groups_rounded, size: 17),
                  label: const Text('Dividida pela família'),
                  selected: _assignee.isEmpty,
                  onSelected: _saving
                      ? null
                      : (_) => setState(() {
                            _assignee = '';
                            _autoDeduct = false;
                          }),
                ),
                for (final m in widget.members)
                  ChoiceChip(
                    avatar: const Icon(Icons.person_rounded, size: 17),
                    label: Text(m.name.trim().split(RegExp(r'\s+')).first),
                    selected: _assignee == m.uid,
                    onSelected:
                        _saving ? null : (_) => setState(() => _assignee = m.uid),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              decoration: BoxDecoration(
                color: kAutoColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: kAutoColor.withValues(alpha: _autoDeduct ? 0.6 : 0.25),
                ),
              ),
              child: SwitchListTile(
                key: const ValueKey('bill_auto_deduct_switch'),
                value: _autoDeduct,
                onChanged: _saving || _assignee.isEmpty
                    ? null
                    : (v) => setState(() => _autoDeduct = v),
                title: const Text(
                  'Abate automático',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: Text(
                  _assignee.isEmpty
                      ? 'Escolha quem paga para ativar.'
                      : (_autoDeduct
                          ? '${payerName ?? 'Essa pessoa'} paga direto: o valor é abatido da renda dela no plano, pois ela nem chega a receber esse dinheiro.'
                          : 'Ative se ${payerName ?? 'essa pessoa'} paga direto e não recebe esse dinheiro.'),
                  style: const TextStyle(fontSize: 12.4),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Em qual semana do mês é paga?',
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final entry in const <int, String>{
                  0: 'Pelo vencimento',
                  1: '1ª semana',
                  2: '2ª semana',
                  3: '3ª semana',
                  4: 'Última semana',
                }.entries)
                  ChoiceChip(
                    label: Text(entry.value),
                    selected: _paidWeek == entry.key,
                    onSelected:
                        _saving ? null : (_) => setState(() => _paidWeek = entry.key),
                  ),
              ],
            ),
            if (_billKind != BillFormKind.goal) ...[
              const SizedBox(height: 18),
              Text(
                'Guardar para o próximo mês',
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                _nextMonthReservePercent == 0
                    ? 'Desativado — pagar esta conta não adianta valores do mês seguinte.'
                    : 'Adiantar $_nextMonthReservePercent% desta conta após o vencimento/pagamento.',
                style: TextStyle(fontSize: 12.2, color: mutedOf(context)),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final pct in const <int>[0, 25, 50, 100])
                    ChoiceChip(
                      key: ValueKey('bill_reserve_pct_$pct'),
                      label: Text(pct == 0 ? 'Não adiantar (0%)' : '$pct%'),
                      selected: _nextMonthReservePercent == pct,
                      onSelected: _saving
                          ? null
                          : (_) => setState(
                                () => _nextMonthReservePercent = pct,
                              ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 24),
            FilledButton(
              key: const ValueKey('save_bill_button'),
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      _isEditing
                          ? 'Salvar alterações'
                          : (_billKind == BillFormKind.goal
                              ? 'Criar objetivo'
                              : 'Adicionar conta'),
                    ),
            ),
            if (_isEditing) ...[
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: _saving ? null : _delete,
                icon: Icon(
                  Icons.delete_outline_rounded,
                  color: Theme.of(context).colorScheme.error,
                ),
                label: Text(
                  _billKind == BillFormKind.goal
                      ? 'Excluir objetivo'
                      : 'Excluir conta',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _GoalPlannerPreview extends StatefulWidget {
  const _GoalPlannerPreview({
    required this.remainingCents,
    required this.safeCapacityCents,
    required this.maxCapacityCents,
    required this.mode,
    required this.startDate,
    required this.selectedMonths,
    required this.targetDate,
    required this.analysis,
    required this.isShared,
    required this.monthlyFor,
    required this.onModeChanged,
    required this.onStartDateChanged,
    required this.onPickStartDate,
    required this.onPickDate,
    required this.onSelectMonths,
    required this.onApplyAlternative,
  });

  final int remainingCents;
  final int safeCapacityCents;
  final int maxCapacityCents;
  final GoalDeadlineMode mode;
  final DateTime? startDate;
  final int selectedMonths;
  final DateTime targetDate;
  final GoalAnalysis? analysis;
  final bool isShared;
  final int Function(int months) monthlyFor;
  final ValueChanged<GoalDeadlineMode>? onModeChanged;
  final ValueChanged<DateTime?>? onStartDateChanged;
  final VoidCallback? onPickStartDate;
  final VoidCallback? onPickDate;
  final ValueChanged<int>? onSelectMonths;
  final ValueChanged<GoalAlternativeOption>? onApplyAlternative;

  @override
  State<_GoalPlannerPreview> createState() => _GoalPlannerPreviewState();
}

class _GoalPlannerPreviewState extends State<_GoalPlannerPreview> {
  bool _showAllMonths = false;

  @override
  Widget build(BuildContext context) {
    final accent = accentOf(context);
    final muted = mutedOf(context);
    final border = borderOf(context);
    final positive = positiveColorOf(context);
    final errorColor = Theme.of(context).colorScheme.error;

    if (widget.remainingCents <= 0) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: border),
        ),
        child: Text(
          'Informe o valor da compra para simular por quantidade de meses ou por uma data específica (ex.: casamento em 14/12/2027).',
          style: TextStyle(fontSize: 12.6, color: muted),
        ),
      );
    }

    final analysis = widget.analysis;
    final status = analysis?.status ??
        (() {
          final monthly = widget.monthlyFor(widget.selectedMonths);
          if (widget.safeCapacityCents > 0 &&
              monthly <= widget.safeCapacityCents) {
            return GoalFeasibilityStatus.comfortable;
          }
          if (widget.maxCapacityCents > 0 &&
              monthly <= widget.maxCapacityCents) {
            return GoalFeasibilityStatus.tight;
          }
          return GoalFeasibilityStatus.unfeasible;
        })();

    final Color statusColor = switch (status) {
      GoalFeasibilityStatus.comfortable => positive,
      GoalFeasibilityStatus.tight => kWarnColor,
      GoalFeasibilityStatus.unfeasible => errorColor,
    };
    final IconData statusIcon = switch (status) {
      GoalFeasibilityStatus.comfortable => Icons.check_circle_rounded,
      GoalFeasibilityStatus.tight => Icons.warning_amber_rounded,
      GoalFeasibilityStatus.unfeasible => Icons.event_busy_rounded,
    };
    final String statusTitle = switch (status) {
      GoalFeasibilityStatus.comfortable => 'Dá para realizar no prazo!',
      GoalFeasibilityStatus.tight => 'É possível, mas aperta sua folga',
      GoalFeasibilityStatus.unfeasible => (analysis?.startAfterTarget ?? false)
          ? 'Início precisa ser antes da data alvo'
          : 'Não cabe nesse prazo com suas contas',
    };

    final now = DateTime.now();
    final nextMonthStart = DateTime(now.year, now.month + 1, 1);
    final isStartNow = widget.startDate == null;
    final isStartNextMonth = widget.startDate != null &&
        widget.startDate!.year == nextMonthStart.year &&
        widget.startDate!.month == nextMonthStart.month &&
        widget.startDate!.day == 1;
    final isCustomStart = !isStartNow && !isStartNextMonth;

    final displayMonthly =
        analysis?.requiredMonthlyCents ?? widget.monthlyFor(widget.selectedMonths);
    final displayFullMonthly =
        analysis?.fullRequiredMonthlyCents ?? widget.monthlyFor(widget.selectedMonths);
    final displayWeekly = analysis?.requiredWeeklyCents ??
        ((displayMonthly + 3) ~/ 4);
    final displayMonths = analysis?.targetMonths ?? widget.selectedMonths;
    final displayTargetDate = analysis?.targetDate ?? widget.targetDate;
    final weeksRemaining = analysis?.weeksRemaining ?? (displayMonths * 4);
    final schedule = analysis?.monthlySchedule ?? const <GoalMonthAllocation>[];
    final visibleSchedule =
        _showAllMonths || schedule.length <= 6
            ? schedule
            : schedule.take(6).toList(growable: false);
    final alternatives =
        analysis?.alternatives ?? const <GoalAlternativeOption>[];
    final estimatedVars =
        analysis?.estimatedVariableBillNames ?? const <String>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 0. When to start saving
        Text(
          'Quando começar a juntar?',
          style: Theme.of(context)
              .textTheme
              .titleSmall
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(
              key: const ValueKey('goal_start_now'),
              avatar: const Icon(Icons.play_arrow_rounded, size: 16),
              label: const Text('Agora'),
              selected: isStartNow,
              onSelected: widget.onStartDateChanged == null
                  ? null
                  : (_) => widget.onStartDateChanged!(null),
            ),
            ChoiceChip(
              key: const ValueKey('goal_start_next_month'),
              avatar: const Icon(Icons.skip_next_rounded, size: 16),
              label: Text(
                'Próximo mês (${GoalPlanner.formatDateBr(nextMonthStart).substring(0, 5)})',
              ),
              selected: isStartNextMonth,
              onSelected: widget.onStartDateChanged == null
                  ? null
                  : (_) => widget.onStartDateChanged!(nextMonthStart),
            ),
            ChoiceChip(
              key: const ValueKey('goal_start_custom'),
              avatar: const Icon(Icons.calendar_today_rounded, size: 15),
              label: Text(
                isCustomStart
                    ? GoalPlanner.formatDateBr(widget.startDate!)
                    : 'Escolher data',
              ),
              selected: isCustomStart,
              onSelected: widget.onPickStartDate == null
                  ? null
                  : (_) => widget.onPickStartDate!(),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // 1. Deadline mode selector: By months | By target date
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: border),
          ),
          child: Row(
            children: [
              Expanded(
                child: _GoalModePill(
                  key: const ValueKey('goal_mode_months'),
                  label: 'Por meses',
                  icon: Icons.timelapse_rounded,
                  selected: widget.mode == GoalDeadlineMode.byMonths,
                  onTap: widget.onModeChanged == null
                      ? null
                      : () => widget.onModeChanged!(GoalDeadlineMode.byMonths),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: _GoalModePill(
                  key: const ValueKey('goal_mode_date'),
                  label: 'Por data alvo',
                  icon: Icons.calendar_month_rounded,
                  selected: widget.mode == GoalDeadlineMode.byDate,
                  onTap: widget.onModeChanged == null
                      ? null
                      : () => widget.onModeChanged!(GoalDeadlineMode.byDate),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 2. Mode input
        if (widget.mode == GoalDeadlineMode.byMonths) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final m in const [3, 6, 10, 12, 18, 24, 36])
                ChoiceChip(
                  key: ValueKey('goal_months_chip_$m'),
                  label: Text('$m meses'),
                  selected: widget.selectedMonths == m,
                  onSelected: widget.onSelectMonths == null
                      ? null
                      : (_) => widget.onSelectMonths!(m),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: border),
            ),
            child: Row(
              children: [
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: widget.onSelectMonths == null ||
                          widget.selectedMonths <= 1
                      ? null
                      : () => widget.onSelectMonths!(widget.selectedMonths - 1),
                  icon: const Icon(Icons.remove_circle_outline_rounded),
                ),
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        '${widget.selectedMonths} ${widget.selectedMonths == 1 ? 'mês' : 'meses'}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14.5,
                        ),
                      ),
                      Text(
                        'Meta estimada: ${GoalPlanner.formatDateBr(displayTargetDate)}',
                        style: TextStyle(fontSize: 11.4, color: muted),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: widget.onSelectMonths == null ||
                          widget.selectedMonths >= GoalPlanner.maxHorizonMonths
                      ? null
                      : () => widget.onSelectMonths!(widget.selectedMonths + 1),
                  icon: const Icon(Icons.add_circle_outline_rounded),
                ),
              ],
            ),
          ),
        ] else ...[
          InkWell(
            key: const ValueKey('goal_pick_date_button'),
            onTap: widget.onPickDate,
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: accent.withValues(alpha: 0.45)),
              ),
              child: Row(
                children: [
                  Icon(Icons.event_rounded, color: accent, size: 22),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          GoalPlanner.formatDateBr(widget.targetDate),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                        Text(
                          '$displayMonths ${displayMonths == 1 ? 'mês' : 'meses'} • ~$weeksRemaining semanas até lá',
                          style: TextStyle(fontSize: 12, color: muted),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    'Alterar',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: accent,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],

        // 3. Historical-average notice for unconfirmed variable bills
        if (estimatedVars.isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.analytics_outlined, size: 16, color: accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Usando a média dos últimos meses para contas ainda não confirmadas: ${estimatedVars.join(', ')}.',
                    style: TextStyle(fontSize: 11.8, color: muted),
                  ),
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 12),

        // 4. Feasibility Verdict Card
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: statusColor.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: statusColor.withValues(alpha: 0.38)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(statusIcon, size: 20, color: statusColor),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      statusTitle,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: statusColor,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (status != GoalFeasibilityStatus.unfeasible) ...[
                Text(
                  'Separe ${CurrencyUtils.formatCents(displayMonthly)}/mês (~${CurrencyUtils.formatCents(displayWeekly)}/semana)',
                  style: const TextStyle(
                    fontSize: 13.8,
                    fontWeight: FontWeight.w800,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                if (widget.isShared && displayFullMonthly > displayMonthly) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Total da família: ${CurrencyUtils.formatCents(displayFullMonthly)}/mês (sua parte: ${CurrencyUtils.formatCents(displayMonthly)}/mês)',
                    style: TextStyle(fontSize: 12, color: muted),
                  ),
                ],
                if (analysis != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    status == GoalFeasibilityStatus.comfortable
                        ? 'Sobra média confortável estimada: ${CurrencyUtils.formatCents(analysis.avgComfortableCapacityCents)}/mês.'
                        : 'Usa parte da sua folga mínima (capacidade máx. média: ${CurrencyUtils.formatCents(analysis.avgMaxCapacityCents)}/mês).',
                    style: TextStyle(fontSize: 12, color: muted),
                  ),
                ],
              ] else if (analysis?.startAfterTarget ?? false) ...[
                Text(
                  'Escolha uma data alvo depois de ${GoalPlanner.formatDateBr(analysis!.startDate)} ou antecipe o início da economia.',
                  style: const TextStyle(
                    fontSize: 12.8,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ] else ...[
                Text(
                  'Você precisaria de ${CurrencyUtils.formatCents(displayMonthly)}/mês, mas a previsão até ${GoalPlanner.formatDateBr(displayTargetDate)} permite juntar até ${CurrencyUtils.formatCents(analysis?.maxAchievableInDeadlineCents ?? 0)}.',
                  style: const TextStyle(
                    fontSize: 12.8,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if ((analysis?.monthlyShortfallCents ?? 0) > 0) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Faltam cerca de ${CurrencyUtils.formatCents(analysis!.monthlyShortfallCents)}/mês para fechar nesse prazo.',
                    style: TextStyle(fontSize: 12, color: statusColor),
                  ),
                ],
              ],
            ],
          ),
        ),

        // 5. Separation schedule when feasible
        if (status != GoalFeasibilityStatus.unfeasible &&
            schedule.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Plano de separação (${schedule.length} ${schedule.length == 1 ? 'mês' : 'meses'})',
                  style: const TextStyle(
                    fontSize: 12.6,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                for (final row in visibleSchedule)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 60,
                          child: Text(
                            row.shortLabel,
                            style: TextStyle(
                              fontSize: 12.2,
                              fontWeight: FontWeight.w700,
                              color: muted,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            CurrencyUtils.formatCents(row.plannedCents),
                            style: TextStyle(
                              fontSize: 12.8,
                              fontWeight: FontWeight.w800,
                              color: row.isTight ? kWarnColor : null,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                        Text(
                          'Acum. ${CurrencyUtils.formatCents(row.cumulativeSavedCents)}',
                          style: TextStyle(
                            fontSize: 11.6,
                            color: muted,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                if (schedule.length > 6)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: () =>
                          setState(() => _showAllMonths = !_showAllMonths),
                      child: Text(
                        _showAllMonths
                            ? 'Mostrar menos'
                            : 'Ver todos os ${schedule.length} meses',
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],

        // 6. Alternative feasible options & dates
        if (alternatives.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            status == GoalFeasibilityStatus.unfeasible
                ? 'Outras opções e datas viáveis'
                : 'Opções mais tranquilas',
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < alternatives.length; i++) ...[
            _GoalAlternativeTile(
              option: alternatives[i],
              onTap: widget.onApplyAlternative == null
                  ? null
                  : () => widget.onApplyAlternative!(alternatives[i]),
            ),
            if (i < alternatives.length - 1) const SizedBox(height: 6),
          ],
        ] else if (status == GoalFeasibilityStatus.unfeasible &&
            !(analysis?.startAfterTarget ?? false)) ...[
          const SizedBox(height: 10),
          Text(
            'Com a sobra atual, mesmo em 60 meses não foi possível cobrir esse valor. Tente reduzir o valor da compra, informar uma entrada maior ou revisar suas contas/caixinhas.',
            style: TextStyle(fontSize: 12.2, color: muted),
          ),
        ],
      ],
    );
  }
}

class _GoalModePill extends StatelessWidget {
  const _GoalModePill({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final accent = accentOf(context);
    final muted = mutedOf(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(11),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
        decoration: BoxDecoration(
          color: selected ? accent : Colors.transparent,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: selected ? Colors.white : muted,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.6,
                  fontWeight: FontWeight.w800,
                  color: selected ? Colors.white : muted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GoalAlternativeTile extends StatelessWidget {
  const _GoalAlternativeTile({
    required this.option,
    required this.onTap,
  });

  final GoalAlternativeOption option;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final positive = positiveColorOf(context);
    final border = borderOf(context);
    final muted = mutedOf(context);
    final isComfortable = option.status == GoalFeasibilityStatus.comfortable;
    final badgeColor = isComfortable ? positive : kWarnColor;

    return InkWell(
      key: ValueKey('goal_alt_${option.months}m'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: border),
        ),
        child: Row(
          children: [
            Icon(
              Icons.event_available_rounded,
              size: 19,
              color: badgeColor,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    option.label,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13.4,
                    ),
                  ),
                  Text(
                    option.reason,
                    style: TextStyle(fontSize: 11.4, color: muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${CurrencyUtils.formatCents(option.monthlyCents)}/mês',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13.2,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                Text(
                  isComfortable ? 'Confortável' : 'Apertado',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: badgeColor,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
