import 'dart:math';

import 'package:flutter/material.dart';

import '../../models/bill.dart';
import '../../models/family.dart';
import '../../models/saving_box.dart';
import '../../services/auth_family_service.dart';
import '../../services/planning_service.dart';
import '../../theme/miudo_theme.dart';
import '../../utils/currency_utils.dart';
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
      );
      if (context.mounted) {
        final dateStr = paidDate == null
            ? ''
            : ' em ${paidDate.day.toString().padLeft(2, '0')}/${paidDate.month.toString().padLeft(2, '0')}';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              !currentlyPaid
                  ? '"${bill.name}" paga$dateStr! Removida do planejamento deste mês.'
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
        else
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Column(
                children: [
                  for (var i = 0; i < visibleBills.length; i++) ...[
                    if (i > 0) Divider(height: 1, color: borderOf(context)),
                    _BillTile(
                      bill: visibleBills[i],
                      payerName: visibleBills[i].isShared
                          ? null
                          : data.memberName(visibleBills[i].assigneeUid),
                      linkedBoxBalanceCents:
                          boxByBillId[visibleBills[i].id]?.balanceCents ?? 0,
                      isPaidThisMonth:
                          visibleBills[i].isPaidFor(_selectedYear, _selectedMonth),
                      onTap: () => _openForm(context, bill: visibleBills[i]),
                      onTogglePaid: () => _togglePaid(
                        context,
                        visibleBills[i],
                        currentMonthKey,
                        visibleBills[i].isPaidFor(_selectedYear, _selectedMonth),
                      ),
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

class _BillTile extends StatelessWidget {
  const _BillTile({
    required this.bill,
    required this.payerName,
    required this.linkedBoxBalanceCents,
    required this.isPaidThisMonth,
    required this.onTap,
    required this.onTogglePaid,
  });

  final Bill bill;
  final String? payerName;
  final int linkedBoxBalanceCents;
  final bool isPaidThisMonth;
  final VoidCallback onTap;
  final VoidCallback onTogglePaid;

  String _subtitle() {
    if (bill.isGoal) {
      final parts = <String>[
        if (bill.goalMonths > 0)
          'Plano de ${bill.goalMonths} ${bill.goalMonths == 1 ? 'mês' : 'meses'}',
        bill.isInstallmentPaidOff
            ? 'Meta atingida!'
            : 'Falta ${CurrencyUtils.formatCents(bill.remainingDebtCents)}',
      ];
      if (linkedBoxBalanceCents > 0) {
        parts.add('Guardado ${CurrencyUtils.formatCents(linkedBoxBalanceCents)}');
      }
      return parts.join(' • ');
    }
    final parts = <String>['Dia ${bill.dueDay}'];
    if (bill.invoiceOpenDay > 0) {
      parts.add('Abre dia ${bill.invoiceOpenDay}');
    }
    if (bill.isInstallment) {
      parts.add(
        bill.isInstallmentPaidOff
            ? 'Quitada'
            : 'Falta ${CurrencyUtils.formatCents(bill.remainingDebtCents)} (${bill.remainingInstallmentsCount}x)',
      );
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
    }
    if (linkedBoxBalanceCents > 0) {
      parts.add('Guardado ${CurrencyUtils.formatCents(linkedBoxBalanceCents)}');
    }
    return parts.join(' • ');
  }

  @override
  Widget build(BuildContext context) {
    final accent = accentOf(context);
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
                    style: TextStyle(fontSize: 12.2, color: mutedOf(context)),
                  ),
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
    this.bill,
    this.initialKind,
  });

  final PlanningRepository planning;
  final String familyId;
  final String uid;
  final List<FamilyMember> members;
  final MonthPlan plan;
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
  late BillFormKind _billKind;
  late int _goalMonths;
  bool _saving = false;
  String? _error;

  bool get _isEditing => widget.bill != null;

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

  int? _bestValidGoalMonths() {
    for (var m = 1; m <= 10; m++) {
      final monthly = _goalMonthlyFor(m);
      if (monthly > 0 && monthly <= _safeMonthlyCapacityCents) {
        return m;
      }
    }
    for (var m = 1; m <= 10; m++) {
      final monthly = _goalMonthlyFor(m);
      if (monthly > 0 && monthly <= _maxMonthlyCapacityCents) {
        return m;
      }
    }
    return null;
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
        (bill != null && bill.goalMonths >= 1 && bill.goalMonths <= 10)
            ? bill.goalMonths
            : 6;

    void refresh() {
      if (mounted) {
        setState(() {
          if (_billKind == BillFormKind.goal) {
            final currentMonthly = _goalMonthlyFor(_goalMonths);
            if (currentMonthly > _maxMonthlyCapacityCents) {
              final best = _bestValidGoalMonths();
              if (best != null) {
                _goalMonths = best;
              }
            }
          }
        });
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
    final amountCents = isGoal
        ? _goalMonthlyFor(_goalMonths)
        : CurrencyUtils.parseToCents(_amountController.text);
    if (isGoal && amountCents > _maxMonthlyCapacityCents) {
      setState(() {
        _error =
            'Este prazo deixaria suas semanas negativas. Escolha um prazo maior ou ajuste o valor do objetivo.';
      });
      return;
    }
    final dueDay = isGoal
        ? (widget.bill?.dueDay ?? 28)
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
          goalMonths: isGoal ? _goalMonths : 0,
          totalDebtCents: (_billKind == BillFormKind.installment || isGoal)
              ? CurrencyUtils.parseToCents(_totalDebtController.text)
              : 0,
          downPaymentCents: (_billKind == BillFormKind.installment || isGoal)
              ? CurrencyUtils.parseToCents(_downPaymentController.text)
              : 0,
          paidInstallmentsCents: widget.bill?.paidInstallmentsCents ?? 0,
          paidMonths: widget.bill?.paidMonths ?? const <String>[],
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
                selectedMonths: _goalMonths,
                monthlyFor: _goalMonthlyFor,
                onSelectMonths: _saving
                    ? null
                    : (m) => setState(() => _goalMonths = m),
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

class _GoalPlannerPreview extends StatelessWidget {
  const _GoalPlannerPreview({
    required this.remainingCents,
    required this.safeCapacityCents,
    required this.maxCapacityCents,
    required this.selectedMonths,
    required this.monthlyFor,
    required this.onSelectMonths,
  });

  final int remainingCents;
  final int safeCapacityCents;
  final int maxCapacityCents;
  final int selectedMonths;
  final int Function(int months) monthlyFor;
  final ValueChanged<int>? onSelectMonths;

  @override
  Widget build(BuildContext context) {
    final accent = accentOf(context);
    final muted = mutedOf(context);
    final border = borderOf(context);

    if (remainingCents <= 0) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: border),
        ),
        child: Text(
          'Informe o valor da compra para ver planos reais de 1 a 10 meses com base na sua renda.',
          style: TextStyle(fontSize: 12.6, color: muted),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Realidade da sua renda hoje',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: accent,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                safeCapacityCents > 0
                    ? 'Folga confortável: até ${CurrencyUtils.formatCents(safeCapacityCents)}/mês (máx. ${CurrencyUtils.formatCents(maxCapacityCents)}/mês).'
                    : (maxCapacityCents > 0
                        ? 'Folga apertada: até ${CurrencyUtils.formatCents(maxCapacityCents)}/mês sem sobra acima do mínimo semanal.'
                        : 'Sua renda atual está totalmente comprometida no mês.'),
                style: TextStyle(fontSize: 12.2, color: muted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Escolha em quantos meses juntar (1 a 10)',
          style: Theme.of(context)
              .textTheme
              .titleSmall
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Column(
          children: [
            for (var m = 1; m <= 10; m++) ...[
              _GoalPlanOptionTile(
                months: m,
                monthlyCents: monthlyFor(m),
                safeCapacityCents: safeCapacityCents,
                maxCapacityCents: maxCapacityCents,
                selected: selectedMonths == m,
                onTap: onSelectMonths == null ? null : () => onSelectMonths!(m),
              ),
              if (m < 10) const SizedBox(height: 6),
            ],
          ],
        ),
      ],
    );
  }
}

class _GoalPlanOptionTile extends StatelessWidget {
  const _GoalPlanOptionTile({
    required this.months,
    required this.monthlyCents,
    required this.safeCapacityCents,
    required this.maxCapacityCents,
    required this.selected,
    required this.onTap,
  });

  final int months;
  final int monthlyCents;
  final int safeCapacityCents;
  final int maxCapacityCents;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final accent = accentOf(context);
    final border = borderOf(context);
    final isComfortable =
        safeCapacityCents > 0 && monthlyCents <= safeCapacityCents;
    final isTight = !isComfortable &&
        maxCapacityCents > 0 &&
        monthlyCents <= maxCapacityCents;
    final isAvailable = isComfortable || isTight;

    final statusLabel = isComfortable
        ? 'Confortável'
        : (isTight ? 'Apertado' : 'Indisponível (semana negativa)');
    final statusColor = isComfortable
        ? const Color(0xFF15803D)
        : (isTight
            ? const Color(0xFFB45309)
            : Theme.of(context).colorScheme.error);

    return Opacity(
      opacity: isAvailable ? 1.0 : 0.48,
      child: InkWell(
        key: ValueKey('goal_plan_${months}m'),
        onTap: isAvailable ? onTap : null,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: selected && isAvailable
                ? accent.withValues(alpha: 0.10)
                : Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected && isAvailable ? accent : border,
              width: selected && isAvailable ? 1.6 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                !isAvailable
                    ? Icons.block_rounded
                    : (selected
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_off_rounded),
                size: 19,
                color: !isAvailable
                    ? Theme.of(context).colorScheme.error
                    : (selected ? accent : mutedOf(context)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  months == 1 ? 'Em 1 mês' : 'Em $months meses',
                  style: TextStyle(
                    fontWeight: selected && isAvailable
                        ? FontWeight.w800
                        : FontWeight.w600,
                    fontSize: 13.8,
                  ),
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${CurrencyUtils.formatCents(monthlyCents)}/mês',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13.8,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  Text(
                    statusLabel,
                    style: TextStyle(
                      fontSize: 11.2,
                      fontWeight: FontWeight.w700,
                      color: statusColor,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
