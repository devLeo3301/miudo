import 'package:flutter/material.dart';

import '../../models/box_expense.dart';
import '../../models/family.dart';
import '../../models/saving_box.dart';
import '../../services/auth_family_service.dart';
import '../../services/planning_service.dart';
import '../../utils/currency_utils.dart';
import '../../widgets/common.dart';
import 'shell_data.dart';

class BoxesTab extends StatefulWidget {
  const BoxesTab({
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
  State<BoxesTab> createState() => _BoxesTabState();
}

class _BoxesTabState extends State<BoxesTab> {
  bool _creating = false;
  int _sectionIndex = 0; // 0 = Caixinhas, 1 = Gastos
  late DateTime _selectedExpenseMonth = DateTime(
    DateTime.now().year,
    DateTime.now().month,
  );

  static const _monthNames = <String>[
    'Janeiro',
    'Fevereiro',
    'Março',
    'Abril',
    'Maio',
    'Junho',
    'Julho',
    'Agosto',
    'Setembro',
    'Outubro',
    'Novembro',
    'Dezembro',
  ];

  String get _selectedMonthKey =>
      '${_selectedExpenseMonth.year}-${_selectedExpenseMonth.month.toString().padLeft(2, '0')}';

  String get _selectedMonthLabel =>
      '${_monthNames[_selectedExpenseMonth.month - 1]} de ${_selectedExpenseMonth.year}';

  void _shiftExpenseMonth(int delta) {
    setState(() {
      _selectedExpenseMonth = DateTime(
        _selectedExpenseMonth.year,
        _selectedExpenseMonth.month + delta,
      );
    });
  }

  Future<void> _openForm({SavingBox? box}) {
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
        child: BoxFormSheet(
          planning: widget.planning,
          familyId: widget.familyId,
          uid: widget.uid,
          members: widget.data.members,
          box: box,
        ),
      ),
    );
  }

  Future<void> _createSuggested() async {
    setState(() => _creating = true);
    try {
      await widget.planning.createSuggestedBoxes(
        family: widget.data.family,
        uid: widget.uid,
      );
    } on AuthFamilyException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _creating = false);
      }
    }
  }

  Future<void> _openExpenseAction([SavingBox? initialBox]) async {
    final boxes = widget.data.boxes;
    if (boxes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Crie uma caixinha antes de registrar um gasto.'),
        ),
      );
      return;
    }

    var selectedBox = initialBox ?? boxes.first;
    var selectedCategory = selectedBox.icon == BoxIconKind.health
        ? ExpenseCategory.saude
        : selectedBox.icon == BoxIconKind.cart
            ? ExpenseCategory.mercado
            : selectedBox.icon == BoxIconKind.shield
                ? ExpenseCategory.imprevisto
                : ExpenseCategory.outros;
    final amountController = TextEditingController();
    final descController = TextEditingController();
    String? error;
    var saving = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 620),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => Padding(
          padding: EdgeInsets.only(
            left: 24,
            right: 24,
            top: 22,
            bottom: MediaQuery.viewInsetsOf(sheetContext).bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Registrar gasto',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  'O valor sai da caixinha e entra no resumo mensal da Carteira.',
                  style: TextStyle(fontSize: 13, color: mutedOf(context)),
                ),
                const SizedBox(height: 16),
                TextField(
                  key: const ValueKey('expense_amount_field'),
                  controller: amountController,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: [BrlCurrencyInputFormatter()],
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 20,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Valor gasto',
                    prefixText: 'R\$ ',
                    errorText: error,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'De qual caixinha saiu?',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  key: ValueKey('expense_box_dropdown_${selectedBox.id}'),
                  initialValue: selectedBox.id,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.savings_outlined),
                  ),
                  items: [
                    for (final b in boxes)
                      DropdownMenuItem<String>(
                        value: b.id,
                        child: Text(
                          '${b.name} (${CurrencyUtils.formatCents(b.balanceCents)})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: saving
                      ? null
                      : (id) {
                          if (id == null) return;
                          final found = boxes.where((b) => b.id == id);
                          if (found.isNotEmpty) {
                            setSheetState(() => selectedBox = found.first);
                          }
                        },
                ),
                const SizedBox(height: 16),
                Text(
                  'Categoria do gasto',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final cat in ExpenseCategory.values)
                      ChoiceChip(
                        avatar: Icon(cat.icon, size: 16),
                        label: Text(cat.shortLabel),
                        selected: selectedCategory == cat,
                        onSelected: saving
                            ? null
                            : (_) =>
                                setSheetState(() => selectedCategory = cat),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                TextField(
                  key: const ValueKey('expense_description_field'),
                  controller: descController,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Com o que foi gasto? (opcional)',
                    hintText: 'Ex.: remédio na farmácia, mercado, conserto...',
                    prefixIcon: Icon(Icons.notes_rounded),
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  key: const ValueKey('confirm_expense_button'),
                  onPressed: saving
                      ? null
                      : () async {
                          final cents =
                              CurrencyUtils.parseToCents(amountController.text);
                          if (cents <= 0) {
                            setSheetState(
                              () => error = 'Informe um valor maior que zero.',
                            );
                            return;
                          }
                          setSheetState(() {
                            saving = true;
                            error = null;
                          });
                          final encoded = ExpenseCategory.encodeDescription(
                            selectedCategory,
                            descController.text,
                          );
                          try {
                            await widget.planning.recordBoxExpense(
                              familyId: widget.familyId,
                              box: selectedBox,
                              amountCents: cents,
                              description: encoded,
                              uid: widget.uid,
                            );
                            if (sheetContext.mounted) {
                              Navigator.of(sheetContext).pop();
                            }
                          } on AuthFamilyException catch (e) {
                            setSheetState(() {
                              saving = false;
                              error = e.message;
                            });
                          }
                        },
                  icon: saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.check_rounded, size: 18),
                  label: const Text('Registrar gasto'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    amountController.dispose();
    descController.dispose();
  }

  Future<void> _openBalanceAction({
    required SavingBox box,
    required bool isAdd,
  }) async {
    final controller = TextEditingController(
      text: isAdd
          ? ''
          : (box.balanceCents > 0
              ? CurrencyUtils.formatCents(box.balanceCents)
              : ''),
    );
    String? error;
    var saving = false;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: Text(
            isAdd ? 'Adicionar em ${box.name}' : 'Atualizar saldo',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isAdd
                    ? 'Soma ao saldo atual (${CurrencyUtils.formatCents(box.balanceCents)}).'
                    : 'Define o valor exato guardado hoje em "${box.name}".',
                style: TextStyle(fontSize: 13, color: mutedOf(context)),
              ),
              const SizedBox(height: 14),
              TextField(
                key: ValueKey(
                  isAdd ? 'add_box_amount_field' : 'set_box_balance_field',
                ),
                controller: controller,
                autofocus: true,
                keyboardType: TextInputType.number,
                inputFormatters: [BrlCurrencyInputFormatter()],
                style: const TextStyle(fontWeight: FontWeight.w800),
                decoration: InputDecoration(
                  labelText:
                      isAdd ? 'Valor a adicionar' : 'Saldo atual no banco',
                  hintText: 'R\$ 0,00',
                  prefixIcon: Icon(
                    isAdd ? Icons.add_rounded : Icons.sync_rounded,
                  ),
                  errorText: error,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              key: ValueKey(
                isAdd ? 'confirm_add_box_button' : 'confirm_set_box_button',
              ),
              style: FilledButton.styleFrom(minimumSize: const Size(116, 42)),
              onPressed: saving
                  ? null
                  : () async {
                      final cents =
                          CurrencyUtils.parseToCents(controller.text);
                      if (isAdd && cents <= 0) {
                        setDialogState(
                          () => error = 'Informe um valor maior que zero.',
                        );
                        return;
                      }
                      setDialogState(() {
                        saving = true;
                        error = null;
                      });
                      try {
                        if (isAdd) {
                          await widget.planning.addToBoxBalance(
                            familyId: widget.familyId,
                            boxId: box.id,
                            deltaCents: cents,
                          );
                        } else {
                          await widget.planning.setBoxBalance(
                            familyId: widget.familyId,
                            boxId: box.id,
                            newBalanceCents: cents,
                          );
                        }
                        if (dialogContext.mounted) {
                          Navigator.of(dialogContext).pop();
                        }
                      } on AuthFamilyException catch (e) {
                        setDialogState(() {
                          saving = false;
                          error = e.message;
                        });
                      }
                    },
              child: Text(isAdd ? 'Adicionar' : 'Atualizar'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final boxes = data.boxes;
    final generalBoxes =
        boxes.where((b) => !b.isBillBox && !b.isReplacement).toList();
    final replacementBoxes =
        boxes.where((b) => !b.isBillBox && b.isReplacement).toList();
    final billBoxes = boxes.where((b) => b.isBillBox).toList();
    final totalBalance = boxes.fold<int>(0, (sum, b) => sum + b.balanceCents);
    final monthlyAllocation = data.plan.boxesCents;

    final monthExpenses = data.boxExpenses
        .where((e) => e.monthKey == _selectedMonthKey)
        .toList();
    final monthSpentCents =
        monthExpenses.fold<int>(0, (sum, e) => sum + e.amountCents);

    return TabPage(
      children: [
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
                      'SALDO NA CARTEIRA',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.0,
                        color: mutedOf(context),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      CurrencyUtils.formatCents(totalBalance),
                      style: const TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -1.2,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (boxes.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        '${boxes.length} ${boxes.length == 1 ? 'caixinha' : 'caixinhas'} • separa ${CurrencyUtils.formatCents(monthlyAllocation)}/mês',
                        style: TextStyle(fontSize: 12.8, color: mutedOf(context)),
                      ),
                    ],
                  ],
                ),
              ),
              FilledButton.icon(
                key: const ValueKey('add_box_button'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 42),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                onPressed: () => _openForm(),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Nova'),
              ),
            ],
          ),
        ),

        // 2. View selector: Caixinhas | Gastos
        SegmentedButton<int>(
          segments: [
            const ButtonSegment<int>(
              value: 0,
              icon: Icon(Icons.savings_outlined, size: 17),
              label: Text('Caixinhas'),
            ),
            ButtonSegment<int>(
              value: 1,
              icon: const Icon(Icons.receipt_long_outlined, size: 17),
              label: Text(
                monthExpenses.isEmpty
                    ? 'Gastos'
                    : 'Gastos (${monthExpenses.length})',
              ),
            ),
          ],
          selected: {_sectionIndex},
          onSelectionChanged: (s) => setState(() => _sectionIndex = s.first),
        ),
        const SizedBox(height: 12),

        if (boxes.isNotEmpty) ...[
          OutlinedButton.icon(
            key: const ValueKey('wallet_record_expense_button'),
            onPressed: () => _openExpenseAction(),
            icon: const Icon(Icons.remove_circle_outline_rounded, size: 18),
            label: Text(
              monthSpentCents > 0
                  ? 'Registrar gasto • ${CurrencyUtils.formatCents(monthSpentCents)} em ${_monthNames[_selectedExpenseMonth.month - 1]}'
                  : 'Registrar gasto',
            ),
          ),
          const SizedBox(height: 18),
        ],

        // 3. Section body
        if (_sectionIndex == 1)
          _ExpensesMonthlyView(
            monthLabel: _selectedMonthLabel,
            expenses: monthExpenses,
            data: data,
            onPrevMonth: () => _shiftExpenseMonth(-1),
            onNextMonth: () => _shiftExpenseMonth(1),
            onRecordExpense: () => _openExpenseAction(),
          )
        else if (boxes.isEmpty)
          EmptyStateCard(
            icon: Icons.savings_rounded,
            title: 'Nenhuma caixinha ainda',
            message: data.family.setupCompleted
                ? 'Gere caixinhas automáticas com os valores da família (imprevistos, mercado e mínimo livre) ou crie a sua.'
                : 'Crie sua primeira caixinha para separar dinheiro por objetivo.',
            actionLabel: data.family.setupCompleted
                ? (_creating ? 'Criando...' : 'Gerar caixinhas sugeridas')
                : 'Criar caixinha',
            onAction: _creating
                ? null
                : (data.family.setupCompleted
                    ? _createSuggested
                    : () => _openForm()),
          )
        else ...[
          if (generalBoxes.isNotEmpty) ...[
            _SectionLabel(
              title: 'RESERVAS E OBJETIVOS',
              count: generalBoxes.length,
            ),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Column(
                  children: [
                    for (var i = 0; i < generalBoxes.length; i++) ...[
                      if (i > 0) Divider(height: 1, color: borderOf(context)),
                      _BoxRow(
                        box: generalBoxes[i],
                        ownerName: generalBoxes[i].assigneeUid.isEmpty
                            ? null
                            : data.memberName(generalBoxes[i].assigneeUid),
                        onTap: () => _openForm(box: generalBoxes[i]),
                        onAddAmount: () => _openBalanceAction(
                          box: generalBoxes[i],
                          isAdd: true,
                        ),
                        onSetBalance: () => _openBalanceAction(
                          box: generalBoxes[i],
                          isAdd: false,
                        ),
                        onRecordExpense: () => _openExpenseAction(
                          generalBoxes[i],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (replacementBoxes.isNotEmpty || billBoxes.isNotEmpty)
              const SizedBox(height: 20),
          ],
          if (replacementBoxes.isNotEmpty) ...[
            _SectionLabel(
              title: 'REPOSIÇÕES',
              count: replacementBoxes.length,
            ),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Column(
                  children: [
                    for (var i = 0; i < replacementBoxes.length; i++) ...[
                      if (i > 0) Divider(height: 1, color: borderOf(context)),
                      _BoxRow(
                        box: replacementBoxes[i],
                        ownerName: replacementBoxes[i].assigneeUid.isEmpty
                            ? null
                            : data.memberName(replacementBoxes[i].assigneeUid),
                        onTap: () => _openForm(box: replacementBoxes[i]),
                        onAddAmount: () => _openBalanceAction(
                          box: replacementBoxes[i],
                          isAdd: true,
                        ),
                        onSetBalance: () => _openBalanceAction(
                          box: replacementBoxes[i],
                          isAdd: false,
                        ),
                        onRecordExpense: () => _openExpenseAction(
                          replacementBoxes[i],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (billBoxes.isNotEmpty) const SizedBox(height: 20),
          ],
          if (billBoxes.isNotEmpty) ...[
            _SectionLabel(
              title: 'CAIXINHAS DAS CONTAS',
              count: billBoxes.length,
            ),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Column(
                  children: [
                    for (var i = 0; i < billBoxes.length; i++) ...[
                      if (i > 0) Divider(height: 1, color: borderOf(context)),
                      _BoxRow(
                        box: billBoxes[i],
                        ownerName: billBoxes[i].assigneeUid.isEmpty
                            ? null
                            : data.memberName(billBoxes[i].assigneeUid),
                        onTap: () => _openForm(box: billBoxes[i]),
                        onAddAmount: () => _openBalanceAction(
                          box: billBoxes[i],
                          isAdd: true,
                        ),
                        onSetBalance: () => _openBalanceAction(
                          box: billBoxes[i],
                          isAdd: false,
                        ),
                        onRecordExpense: () => _openExpenseAction(
                          billBoxes[i],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ],
      ],
    );
  }
}

class _ExpensesMonthlyView extends StatelessWidget {
  const _ExpensesMonthlyView({
    required this.monthLabel,
    required this.expenses,
    required this.data,
    required this.onPrevMonth,
    required this.onNextMonth,
    required this.onRecordExpense,
  });

  final String monthLabel;
  final List<BoxExpense> expenses;
  final ShellData data;
  final VoidCallback onPrevMonth;
  final VoidCallback onNextMonth;
  final VoidCallback onRecordExpense;

  @override
  Widget build(BuildContext context) {
    final totalCents = expenses.fold<int>(0, (sum, e) => sum + e.amountCents);
    final byCategory = <ExpenseCategory, int>{};
    final byBox = <String, int>{};
    for (final e in expenses) {
      byCategory[e.category] = (byCategory[e.category] ?? 0) + e.amountCents;
      byBox[e.boxName] = (byBox[e.boxName] ?? 0) + e.amountCents;
    }
    final sortedCategories = byCategory.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final sortedBoxes = byBox.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final accent = accentOf(context);
    final muted = mutedOf(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Month switcher
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Mês anterior',
                  onPressed: onPrevMonth,
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                Expanded(
                  child: Text(
                    monthLabel,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Próximo mês',
                  onPressed: onNextMonth,
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        if (expenses.isEmpty)
          EmptyStateCard(
            icon: Icons.receipt_long_rounded,
            title: 'Nenhum gasto registrado',
            message:
                'Quando usar dinheiro de uma caixinha (como remédios ou imprevistos), registre aqui para acompanhar tudo no fim do mês.',
            actionLabel: 'Registrar gasto',
            onAction: onRecordExpense,
          )
        else ...[
          // Monthly summary card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'TOTAL GASTO NO MÊS',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.9,
                      color: muted,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    CurrencyUtils.formatCents(totalCents),
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.8,
                      fontFeatures: kTabularFigures,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${expenses.length} ${expenses.length == 1 ? 'registro' : 'registros'} • maior gasto: ${sortedCategories.first.key.label}',
                    style: TextStyle(fontSize: 12.5, color: muted),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),

          // Breakdown by category
          _SectionLabel(
            title: 'POR CATEGORIA',
            count: sortedCategories.length,
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Column(
                children: [
                  for (var i = 0; i < sortedCategories.length; i++) ...[
                    if (i > 0) Divider(height: 18, color: borderOf(context)),
                    Builder(
                      builder: (context) {
                        final entry = sortedCategories[i];
                        final ratio = totalCents > 0
                            ? (entry.value / totalCents).clamp(0.0, 1.0)
                            : 0.0;
                        final pct = (ratio * 100).round();
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(entry.key.icon, size: 18, color: accent),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    entry.key.label,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14,
                                    ),
                                  ),
                                ),
                                Text(
                                  '${CurrencyUtils.formatCents(entry.value)} · $pct%',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13.5,
                                    fontFeatures: kTabularFigures,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(99),
                              child: LinearProgressIndicator(
                                value: ratio,
                                minHeight: 5,
                                backgroundColor: borderOf(context),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),

          // Breakdown by box
          _SectionLabel(
            title: 'DE ONDE SAIU (POR CAIXINHA)',
            count: sortedBoxes.length,
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Column(
                children: [
                  for (var i = 0; i < sortedBoxes.length; i++) ...[
                    if (i > 0) Divider(height: 14, color: borderOf(context)),
                    Row(
                      children: [
                        Icon(
                          Icons.savings_outlined,
                          size: 17,
                          color: muted,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            sortedBoxes[i].key,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13.8,
                            ),
                          ),
                        ),
                        Text(
                          CurrencyUtils.formatCents(sortedBoxes[i].value),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                            fontFeatures: kTabularFigures,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),

          // Expense log for the month
          _SectionLabel(
            title: 'HISTÓRICO DO MÊS',
            count: expenses.length,
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Column(
                children: [
                  for (var i = 0; i < expenses.length; i++) ...[
                    if (i > 0) Divider(height: 1, color: borderOf(context)),
                    _ExpenseRow(
                      expense: expenses[i],
                      memberName: data.memberName(expenses[i].uid),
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

class _ExpenseRow extends StatelessWidget {
  const _ExpenseRow({
    required this.expense,
    required this.memberName,
  });

  final BoxExpense expense;
  final String memberName;

  @override
  Widget build(BuildContext context) {
    final accent = accentOf(context);
    final muted = mutedOf(context);
    final day = expense.createdAt.day.toString().padLeft(2, '0');
    final month = expense.createdAt.month.toString().padLeft(2, '0');

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(expense.category.icon, size: 18, color: accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  expense.displayTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${expense.category.shortLabel} • ${expense.boxName} • $memberName • $day/$month',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.8, color: muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(
            '-${CurrencyUtils.formatCents(expense.amountCents)}',
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 14,
              fontFeatures: kTabularFigures,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.title, required this.count});

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.9,
              color: mutedOf(context),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            '· $count',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: mutedOf(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _BoxRow extends StatelessWidget {
  const _BoxRow({
    required this.box,
    required this.ownerName,
    required this.onTap,
    required this.onAddAmount,
    required this.onSetBalance,
    this.onRecordExpense,
  });

  final SavingBox box;
  final String? ownerName;
  final VoidCallback onTap;
  final VoidCallback onAddAmount;
  final VoidCallback onSetBalance;
  final VoidCallback? onRecordExpense;

  @override
  Widget build(BuildContext context) {
    final progress = box.progress;
    final accent = accentOf(context);
    final muted = mutedOf(context);

    final metaParts = <String>[
      if (box.isReplacement) box.replacementCycleLabel,
      if (box.allocationCents > 0)
        '${CurrencyUtils.formatCents(box.allocationCents)}${box.period.shortSuffix}',
      ownerName == null ? 'Família' : ownerName!.split(' ').first,
    ];

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(box.icon.icon, size: 19, color: accent),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        box.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14.5,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        metaParts.join(' • '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      CurrencyUtils.formatCents(box.balanceCents),
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (progress != null)
                      Text(
                        '${(progress * 100).round()}% de ${CurrencyUtils.formatCents(box.goalCents)}',
                        style: TextStyle(fontSize: 11, color: muted),
                      ),
                  ],
                ),
                const SizedBox(width: 6),
                _CompactIconAction(
                  icon: Icons.add_rounded,
                  tooltip: 'Adicionar valor',
                  highlighted: true,
                  onTap: onAddAmount,
                ),
                const SizedBox(width: 4),
                _CompactIconAction(
                  icon: Icons.sync_rounded,
                  tooltip: 'Atualizar saldo',
                  highlighted: false,
                  onTap: onSetBalance,
                ),
                if (onRecordExpense != null) ...[
                  const SizedBox(width: 4),
                  _CompactIconAction(
                    icon: Icons.remove_rounded,
                    tooltip: 'Informar gasto',
                    highlighted: false,
                    onTap: onRecordExpense!,
                  ),
                ],
              ],
            ),
            if (progress != null) ...[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 5,
                  backgroundColor: borderOf(context),
                ),
              ),
              if (box.estimatedPeriodsToGoal != null) ...[
                const SizedBox(height: 6),
                Text(
                  box.estimatedPeriodsToGoal == 0
                      ? 'Meta atingida!'
                      : 'Previsão: ~${box.estimatedPeriodsToGoal} ${box.period == IncomeFrequency.weekly ? (box.estimatedPeriodsToGoal == 1 ? 'semana' : 'semanas') : (box.estimatedPeriodsToGoal == 1 ? 'mês' : 'meses')}',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: box.estimatedPeriodsToGoal == 0
                        ? positiveColorOf(context)
                        : muted,
                    fontFeatures: kTabularFigures,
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

class _CompactIconAction extends StatelessWidget {
  const _CompactIconAction({
    required this.icon,
    required this.tooltip,
    required this.highlighted,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final bool highlighted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = accentOf(context);
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: highlighted
                ? accent.withValues(alpha: 0.12)
                : Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            icon,
            size: 17,
            color: highlighted ? accent : mutedOf(context),
          ),
        ),
      ),
    );
  }
}

class BoxFormSheet extends StatefulWidget {
  const BoxFormSheet({
    super.key,
    required this.planning,
    required this.familyId,
    required this.uid,
    required this.members,
    this.box,
  });

  final PlanningRepository planning;
  final String familyId;
  final String uid;
  final List<FamilyMember> members;
  final SavingBox? box;

  @override
  State<BoxFormSheet> createState() => _BoxFormSheetState();
}

class _BoxFormSheetState extends State<BoxFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _allocationController;
  late final TextEditingController _balanceController;
  late final TextEditingController _goalController;
  late final TextEditingController _intervalController;

  late BoxIconKind _icon;
  late IncomeFrequency _period;
  late String _assignee;
  late bool _isReplacement;
  bool _saving = false;
  String? _error;

  bool get _isEditing => widget.box != null;

  int _computedReplacementAllocationCents() {
    final target = CurrencyUtils.parseToCents(_goalController.text);
    final interval = int.tryParse(_intervalController.text.trim()) ?? 1;
    if (target <= 0 || interval <= 0) {
      return 0;
    }
    final raw = (target / interval).ceil();
    return ((raw + 99) ~/ 100) * 100;
  }

  @override
  void initState() {
    super.initState();
    final box = widget.box;
    String money(int cents) => cents > 0 ? CurrencyUtils.formatCents(cents) : '';
    _nameController = TextEditingController(text: box?.name ?? '');
    _allocationController =
        TextEditingController(text: money(box?.allocationCents ?? 0));
    _balanceController =
        TextEditingController(text: money(box?.balanceCents ?? 0));
    _goalController = TextEditingController(text: money(box?.goalCents ?? 0));
    _intervalController = TextEditingController(
      text: '${(box?.intervalCount ?? 1) < 1 ? 1 : (box?.intervalCount ?? 1)}',
    );
    _icon = box?.icon ?? BoxIconKind.savings;
    _period = box?.period ?? IncomeFrequency.monthly;
    _assignee = box?.assigneeUid ?? '';
    _isReplacement = box?.isReplacement ?? false;

    void refresh() {
      if (mounted) {
        setState(() {});
      }
    }

    _goalController.addListener(refresh);
    _intervalController.addListener(refresh);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _allocationController.dispose();
    _balanceController.dispose();
    _goalController.dispose();
    _intervalController.dispose();
    super.dispose();
  }

  void _pickIcon(BoxIconKind icon) {
    final currentName = _nameController.text.trim();
    setState(() {
      if (currentName.isEmpty || currentName == _icon.label) {
        _nameController.text = icon.label;
      }
      _icon = icon;
    });
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    setState(() => _error = null);
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    final intervalCount = _isReplacement
        ? (int.tryParse(_intervalController.text.trim()) ?? 1).clamp(1, 24)
        : 1;
    final allocationCents = _isReplacement
        ? _computedReplacementAllocationCents()
        : CurrencyUtils.parseToCents(_allocationController.text);

    setState(() => _saving = true);
    try {
      await widget.planning.saveBox(
        familyId: widget.familyId,
        uid: widget.uid,
        box: SavingBox(
          id: widget.box?.id ?? '',
          name: _nameController.text.trim(),
          icon: _icon,
          allocationCents: allocationCents,
          period: _period,
          balanceCents: CurrencyUtils.parseToCents(_balanceController.text),
          goalCents: CurrencyUtils.parseToCents(_goalController.text),
          assigneeUid: _assignee,
          billId: widget.box?.billId ?? '',
          isReplacement: _isReplacement,
          intervalCount: intervalCount,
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
        title: const Text('Excluir caixinha?'),
        content: Text('"${widget.box!.name}" será removida.'),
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
      await widget.planning.deleteBox(
        familyId: widget.familyId,
        boxId: widget.box!.id,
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
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 22, 24, 24),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _isEditing ? 'Editar caixinha' : 'Nova caixinha',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 14),
            if (_error != null) ...[
              FormErrorBox(message: _error!),
              const SizedBox(height: 14),
            ],
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment<bool>(
                  value: false,
                  label: Text('Reserva / Meta'),
                  icon: Icon(Icons.savings_rounded, size: 17),
                ),
                ButtonSegment<bool>(
                  value: true,
                  label: Text('Reposição'),
                  icon: Icon(Icons.autorenew_rounded, size: 17),
                ),
              ],
              selected: {_isReplacement},
              onSelectionChanged: _saving
                  ? null
                  : (s) => setState(() => _isReplacement = s.first),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final k in BoxIconKind.values)
                  ChoiceChip(
                    avatar: Icon(k.icon, size: 17),
                    label: Text(k.label),
                    selected: _icon == k,
                    onSelected: _saving ? null : (_) => _pickIcon(k),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            TextFormField(
              key: const ValueKey('box_name_field'),
              controller: _nameController,
              textCapitalization: TextCapitalization.sentences,
              enabled: !_saving,
              decoration: InputDecoration(
                labelText: _isReplacement
                    ? 'Nome da reposição (ex.: Gás, Ração)'
                    : 'Nome da caixinha',
                prefixIcon: const Icon(Icons.label_outline_rounded),
              ),
              validator: (v) => (v?.trim().isEmpty ?? true)
                  ? 'Dê um nome para a caixinha.'
                  : null,
            ),
            const SizedBox(height: 16),
            if (_isReplacement) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: TextFormField(
                      key: const ValueKey('replacement_cost_field'),
                      controller: _goalController,
                      keyboardType: TextInputType.number,
                      enabled: !_saving,
                      inputFormatters: [BrlCurrencyInputFormatter()],
                      style: const TextStyle(fontWeight: FontWeight.w800),
                      decoration: const InputDecoration(
                        labelText: 'Valor da reposição',
                        hintText: 'R\$ 120,00',
                        prefixIcon: Icon(Icons.attach_money_rounded),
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
                      key: const ValueKey('replacement_interval_field'),
                      controller: _intervalController,
                      keyboardType: TextInputType.number,
                      enabled: !_saving,
                      decoration: const InputDecoration(
                        labelText: 'A cada',
                        hintText: '3',
                      ),
                      validator: (v) {
                        final n = int.tryParse((v ?? '').trim());
                        if (n == null || n < 1 || n > 24) {
                          return '1 a 24';
                        }
                        return null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SegmentedButton<IncomeFrequency>(
                segments: const [
                  ButtonSegment(
                    value: IncomeFrequency.monthly,
                    label: Text('Meses'),
                    icon: Icon(Icons.calendar_month_rounded),
                  ),
                  ButtonSegment(
                    value: IncomeFrequency.weekly,
                    label: Text('Semanas'),
                    icon: Icon(Icons.date_range_rounded),
                  ),
                ],
                selected: {_period},
                onSelectionChanged:
                    _saving ? null : (s) => setState(() => _period = s.first),
              ),
              if (_computedReplacementAllocationCents() > 0) ...[
                const SizedBox(height: 10),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: accentOf(context).withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'O planejamento vai separar ${CurrencyUtils.formatCents(_computedReplacementAllocationCents())}${_period.shortSuffix} para ter ${_goalController.text} pronto.',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: accentOf(context),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              TextFormField(
                controller: _balanceController,
                keyboardType: TextInputType.number,
                enabled: !_saving,
                inputFormatters: [BrlCurrencyInputFormatter()],
                decoration: const InputDecoration(
                  labelText: 'Saldo já guardado (opcional)',
                  hintText: 'R\$ 0,00',
                ),
              ),
            ] else ...[
              SegmentedButton<IncomeFrequency>(
                segments: const [
                  ButtonSegment(
                    value: IncomeFrequency.monthly,
                    label: Text('Por mês'),
                    icon: Icon(Icons.calendar_month_rounded),
                  ),
                  ButtonSegment(
                    value: IncomeFrequency.weekly,
                    label: Text('Por semana'),
                    icon: Icon(Icons.date_range_rounded),
                  ),
                ],
                selected: {_period},
                onSelectionChanged:
                    _saving ? null : (s) => setState(() => _period = s.first),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const ValueKey('box_allocation_field'),
                controller: _allocationController,
                keyboardType: TextInputType.number,
                enabled: !_saving,
                inputFormatters: [BrlCurrencyInputFormatter()],
                style: const TextStyle(fontWeight: FontWeight.w800),
                decoration: InputDecoration(
                  labelText: _period == IncomeFrequency.monthly
                      ? 'Valor separado por mês'
                      : 'Valor separado por semana',
                  prefixIcon: const Icon(Icons.south_west_rounded),
                ),
                validator: (v) => CurrencyUtils.parseToCents(v ?? '') <= 0
                    ? 'Informe quanto será separado.'
                    : null,
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _balanceController,
                      keyboardType: TextInputType.number,
                      enabled: !_saving,
                      inputFormatters: [BrlCurrencyInputFormatter()],
                      decoration: const InputDecoration(
                        labelText: 'Saldo atual',
                        hintText: 'R\$ 0,00',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _goalController,
                      keyboardType: TextInputType.number,
                      enabled: !_saving,
                      inputFormatters: [BrlCurrencyInputFormatter()],
                      decoration: const InputDecoration(
                        labelText: 'Meta (opcional)',
                        hintText: 'R\$ 0,00',
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 18),
            Text(
              'De quem é?',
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
                  onSelected: _saving ? null : (_) => setState(() => _assignee = ''),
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
            const SizedBox(height: 24),
            FilledButton(
              key: const ValueKey('save_box_button'),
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
                  : Text(_isEditing ? 'Salvar alterações' : 'Criar caixinha'),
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
                  'Excluir caixinha',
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
