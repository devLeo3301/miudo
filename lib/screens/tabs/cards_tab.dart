import 'package:flutter/material.dart';

import '../../models/credit_card.dart';
import '../../models/family.dart';
import '../../models/saving_box.dart';
import '../../services/auth_family_service.dart';
import '../../services/planning_service.dart';
import '../../theme/miudo_theme.dart';
import '../../utils/currency_utils.dart';
import '../../utils/week_calendar.dart';
import '../../widgets/common.dart';
import 'shell_data.dart';

class CardsTab extends StatefulWidget {
  const CardsTab({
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
  State<CardsTab> createState() => _CardsTabState();
}

class _CardsTabState extends State<CardsTab> {
  final PageController _pageController = PageController(viewportFraction: 0.92);
  int _activeIndex = 0;
  late int _invoiceYear;
  late int _invoiceMonth;

  @override
  void initState() {
    super.initState();
    final owner = WeekCalendar.ownerMonthOf(DateTime.now());
    _invoiceYear = owner.year;
    _invoiceMonth = owner.month;
  }

  void _shiftInvoiceMonth(int delta) {
    final shifted = DateTime(_invoiceYear, _invoiceMonth + delta, 1);
    setState(() {
      _invoiceYear = shifted.year;
      _invoiceMonth = shifted.month;
    });
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _selectCard(int index) {
    setState(() => _activeIndex = index);
    if (_pageController.hasClients) {
      _pageController.animateToPage(
        index,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Future<void> _openCardForm({CreditCard? card}) {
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
        child: CardFormSheet(
          planning: widget.planning,
          familyId: widget.familyId,
          uid: widget.uid,
          members: widget.data.members,
          card: card,
        ),
      ),
    );
  }

  Future<void> _openIncreaseLimit(CreditCard card) async {
    final fundedBoxes = widget.data.boxes
        .where((b) => b.balanceCents > 0)
        .toList(growable: false);

    var useBox = false; // false = Aumento do banco, true = Usar caixinha
    SavingBox? selectedBox = fundedBoxes.isNotEmpty ? fundedBoxes.first : null;
    final amountCtrl = TextEditingController();
    String? error;
    var saving = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            24,
            22,
            24,
            24 + MediaQuery.viewInsetsOf(sheetCtx).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Aumentar limite de ${card.name}',
                style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                'Limite atual: ${CurrencyUtils.formatCents(card.limitCents)}',
                style: TextStyle(fontSize: 12.8, color: mutedOf(ctx)),
              ),
              const SizedBox(height: 14),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment<bool>(
                    value: false,
                    label: Text('Aumento do banco'),
                    icon: Icon(Icons.account_balance_rounded, size: 17),
                  ),
                  ButtonSegment<bool>(
                    value: true,
                    label: Text('Usar caixinha'),
                    icon: Icon(Icons.savings_rounded, size: 17),
                  ),
                ],
                selected: {useBox},
                onSelectionChanged: saving
                    ? null
                    : (s) {
                        setSheetState(() {
                          useBox = s.first;
                          error = null;
                          if (useBox && selectedBox != null) {
                            amountCtrl.text = CurrencyUtils.formatCents(
                              selectedBox!.balanceCents,
                            );
                          } else {
                            amountCtrl.clear();
                          }
                        });
                      },
              ),
              const SizedBox(height: 14),
              if (error != null) ...[
                FormErrorBox(message: error!),
                const SizedBox(height: 12),
              ],
              if (useBox) ...[
                if (fundedBoxes.isEmpty)
                  Text(
                    'Nenhuma caixinha tem saldo disponível no momento.',
                    style: TextStyle(fontSize: 13, color: mutedOf(ctx)),
                  )
                else ...[
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final b in fundedBoxes)
                        ChoiceChip(
                          label: Text(
                            '${b.name} (${CurrencyUtils.formatCents(b.balanceCents)})',
                          ),
                          selected: selectedBox?.id == b.id,
                          onSelected: saving
                              ? null
                              : (_) {
                                  setSheetState(() {
                                    selectedBox = b;
                                    amountCtrl.text =
                                        CurrencyUtils.formatCents(
                                      b.balanceCents,
                                    );
                                    error = null;
                                  });
                                },
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                ],
              ],
              TextField(
                key: const ValueKey('transfer_box_limit_amount_field'),
                controller: amountCtrl,
                keyboardType: TextInputType.number,
                enabled: !saving && (!useBox || fundedBoxes.isNotEmpty),
                inputFormatters: [BrlCurrencyInputFormatter()],
                style: const TextStyle(fontWeight: FontWeight.w800),
                decoration: InputDecoration(
                  labelText: useBox
                      ? 'Valor da caixinha para o limite'
                      : 'Quanto o banco aumentou',
                  hintText: 'R\$ 500,00',
                  prefixIcon: const Icon(Icons.add_card_rounded),
                ),
              ),
              const SizedBox(height: 18),
              FilledButton(
                key: const ValueKey('confirm_transfer_box_limit_button'),
                onPressed: (saving || (useBox && fundedBoxes.isEmpty))
                    ? null
                    : () async {
                        final cents =
                            CurrencyUtils.parseToCents(amountCtrl.text);
                        if (cents <= 0) {
                          setSheetState(
                            () => error = 'Informe um valor maior que zero.',
                          );
                          return;
                        }
                        if (useBox &&
                            selectedBox != null &&
                            cents > selectedBox!.balanceCents) {
                          setSheetState(
                            () => error =
                                'Máximo disponível na caixinha: ${CurrencyUtils.formatCents(selectedBox!.balanceCents)}.',
                          );
                          return;
                        }
                        setSheetState(() {
                          saving = true;
                          error = null;
                        });
                        try {
                          if (useBox && selectedBox != null) {
                            await widget.planning.transferBoxToCardLimit(
                              familyId: widget.familyId,
                              box: selectedBox!,
                              card: card,
                              amountCents: cents,
                            );
                          } else {
                            await widget.planning.saveCard(
                              familyId: widget.familyId,
                              uid: widget.uid,
                              card: card.copyWith(
                                limitCents: card.limitCents + cents,
                              ),
                            );
                          }
                          if (sheetCtx.mounted) {
                            Navigator.of(sheetCtx).pop();
                          }
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  '+${CurrencyUtils.formatCents(cents)} adicionados ao limite de ${card.name}!',
                                ),
                              ),
                            );
                          }
                        } on AuthFamilyException catch (e) {
                          setSheetState(() {
                            saving = false;
                            error = e.message;
                          });
                        }
                      },
                child: saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Confirmar aumento'),
              ),
            ],
          ),
        ),
      ),
    );
    amountCtrl.dispose();
  }

  Future<void> _openAddSubscription(CreditCard card) async {
    final nameCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    final dayCtrl = TextEditingController(text: '${DateTime.now().day}');
    String? error;
    var saving = false;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          title: Text(
            'Nova assinatura • ${card.name}',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (error != null) ...[
                FormErrorBox(message: error!),
                const SizedBox(height: 12),
              ],
              TextField(
                controller: nameCtrl,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Nome da assinatura',
                  hintText: 'Ex.: Netflix, Spotify, iCloud',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: amountCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [BrlCurrencyInputFormatter()],
                      decoration: const InputDecoration(
                        labelText: 'Valor mensal',
                        hintText: 'R\$ 39,90',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: dayCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Dia cobrança',
                        hintText: '15',
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: saving
                  ? null
                  : () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(110, 44)),
              onPressed: saving
                  ? null
                  : () async {
                      final name = nameCtrl.text.trim();
                      final cents = CurrencyUtils.parseToCents(amountCtrl.text);
                      final day = int.tryParse(dayCtrl.text.trim()) ?? 0;
                      if (name.isEmpty || cents <= 0 || day < 1 || day > 31) {
                        setDialogState(
                          () => error = 'Preencha nome, valor e dia (1 a 31).',
                        );
                        return;
                      }
                      setDialogState(() => saving = true);
                      try {
                        final updated = card.copyWith(
                          subscriptions: [
                            ...card.subscriptions,
                            CardSubscription(
                              name: name,
                              amountCents: cents,
                              billingDay: day,
                            ),
                          ],
                        );
                        await widget.planning.saveCard(
                          familyId: widget.familyId,
                          card: updated,
                          uid: widget.uid,
                        );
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
              child: const Text('Adicionar'),
            ),
          ],
        ),
      ),
    );
    nameCtrl.dispose();
    amountCtrl.dispose();
    dayCtrl.dispose();
  }

  Future<void> _openAddPurchase(CreditCard card) async {
    final nameCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    final installmentsCtrl = TextEditingController(text: '2');
    final dayCtrl = TextEditingController(text: '${DateTime.now().day}');
    var isInstallment = false;
    String? error;
    var saving = false;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          title: Text(
            'Nova compra • ${card.name}',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (error != null) ...[
                  FormErrorBox(message: error!),
                  const SizedBox(height: 12),
                ],
                TextField(
                  controller: nameCtrl,
                  autofocus: true,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Descrição da compra',
                    hintText: 'Ex.: Supermercado, Tênis, Celular',
                  ),
                ),
                const SizedBox(height: 12),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('À vista')),
                    ButtonSegment(value: true, label: Text('Parcelada')),
                  ],
                  selected: {isInstallment},
                  onSelectionChanged: saving
                      ? null
                      : (s) => setDialogState(() => isInstallment = s.first),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: amountCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [BrlCurrencyInputFormatter()],
                        decoration: InputDecoration(
                          labelText: isInstallment
                              ? 'Valor total'
                              : 'Valor da compra',
                          hintText: 'R\$ 250,00',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: isInstallment ? installmentsCtrl : dayCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: isInstallment ? 'Parcelas' : 'Dia',
                          hintText: isInstallment ? '6' : '14',
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving
                  ? null
                  : () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(110, 44)),
              onPressed: saving
                  ? null
                  : () async {
                      final name = nameCtrl.text.trim();
                      final cents = CurrencyUtils.parseToCents(amountCtrl.text);
                      final parcels = isInstallment
                          ? (int.tryParse(installmentsCtrl.text.trim()) ?? 0)
                          : 1;
                      final day =
                          (int.tryParse(dayCtrl.text.trim()) ??
                                  DateTime.now().day)
                              .clamp(1, 31);
                      if (name.isEmpty ||
                          cents <= 0 ||
                          (isInstallment && (parcels < 2 || parcels > 48))) {
                        setDialogState(
                          () => error = 'Preencha descrição, valor e parcelas.',
                        );
                        return;
                      }
                      setDialogState(() => saving = true);
                      try {
                        final updated = card.copyWith(
                          purchases: [
                            ...card.purchases,
                            CardPurchase(
                              name: name,
                              totalAmountCents: cents,
                              installments: parcels,
                              currentInstallment: 1,
                              purchaseDay: day,
                            ),
                          ],
                        );
                        await widget.planning.saveCard(
                          familyId: widget.familyId,
                          card: updated,
                          uid: widget.uid,
                        );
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
              child: const Text('Adicionar'),
            ),
          ],
        ),
      ),
    );
    nameCtrl.dispose();
    amountCtrl.dispose();
    installmentsCtrl.dispose();
    dayCtrl.dispose();
  }

  Future<void> _removeSubscription(CreditCard card, int index) async {
    final next = List<CardSubscription>.of(card.subscriptions)..removeAt(index);
    await widget.planning.saveCard(
      familyId: widget.familyId,
      card: card.copyWith(subscriptions: next),
      uid: widget.uid,
    );
  }

  Future<void> _removePurchase(CreditCard card, int index) async {
    final next = List<CardPurchase>.of(card.purchases)..removeAt(index);
    await widget.planning.saveCard(
      familyId: widget.familyId,
      card: card.copyWith(purchases: next),
      uid: widget.uid,
    );
  }

  Future<void> _togglePaid(
    CreditCard card,
    String monthKey,
    bool currentlyPaid,
  ) async {
    try {
      await widget.planning.setCardPaid(
        familyId: widget.familyId,
        card: card,
        monthKey: monthKey,
        paid: !currentlyPaid,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              !currentlyPaid
                  ? 'Fatura do cartão ${card.name} marcada como paga!'
                  : 'Fatura do cartão ${card.name} marcada como pendente.',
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

  @override
  Widget build(BuildContext context) {
    final cards = widget.data.cards;
    final owner = WeekCalendar.ownerMonthOf(DateTime.now());
    final boxByCardId = <String, SavingBox>{
      for (final b in widget.data.boxes)
        if (b.isBillBox) b.billId: b,
    };
    final safeIndex = cards.isEmpty
        ? 0
        : _activeIndex.clamp(0, cards.length - 1);
    final activeCard = cards.isEmpty ? null : cards[safeIndex];
    final totalOpenInvoicesCents = cards.fold<int>(
      0,
      (sum, c) =>
          sum +
          (c.isPaidFor(owner.year, owner.month)
              ? 0
              : c.dueCentsForMonth(
                  isCurrentMonth: true,
                  todayDay: DateTime.now().day,
                )),
    );

    return TabPage(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Cartões',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.7,
                      ),
                    ),
                    if (cards.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        '${cards.length} ${cards.length == 1 ? 'cartão' : 'cartões'}'
                        '${totalOpenInvoicesCents > 0 ? ' • ${CurrencyUtils.formatCents(totalOpenInvoicesCents)} em aberto' : ' • Faturas quitadas'}',
                        style: TextStyle(
                          fontSize: 12.6,
                          fontWeight: FontWeight.w500,
                          color: mutedOf(context),
                          fontFeatures: kTabularFigures,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              FilledButton.icon(
                key: const ValueKey('add_card_button'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 42),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                ),
                onPressed: () => _openCardForm(),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Novo'),
              ),
            ],
          ),
        ),
        if (cards.isEmpty)
          EmptyStateCard(
            icon: Icons.credit_card_rounded,
            title: 'Nenhum cartão cadastrado',
            message:
                'Crie seu primeiro cartão com nome e limite. Depois você adiciona compras, assinaturas, validade e vencimento.',
            actionLabel: 'Adicionar cartão',
            onAction: () => _openCardForm(),
          )
        else ...[
          if (cards.length > 1) ...[
            // Seletor rápido por cartão
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var i = 0; i < cards.length; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    _CardSelectorPill(
                      label: cards[i].name,
                      dotColor: _VisualCreditCard.accentDotAt(i),
                      selected: i == safeIndex,
                      onTap: () => _selectCard(i),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],

          // Carrossel arrastável de cartões visuais
          SizedBox(
            height: 214,
            child: PageView.builder(
              controller: _pageController,
              itemCount: cards.length,
              onPageChanged: (i) => setState(() => _activeIndex = i),
              itemBuilder: (context, index) {
                final card = cards[index];
                final isSelected = index == safeIndex;
                return AnimatedPadding(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  padding: EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: isSelected ? 0 : 6,
                  ),
                  child: _VisualCreditCard(
                    card: card,
                    colorIndex: index,
                    isPaid: card.isPaidFor(owner.year, owner.month),
                    ownerName: card.isShared
                        ? 'Família'
                        : widget.data.memberName(card.assigneeUid),
                    onTap: () => _openCardForm(card: card),
                  ),
                );
              },
            ),
          ),
          if (cards.length > 1) ...[
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < cards.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == safeIndex ? 22 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: i == safeIndex
                          ? MiudoColors.violetGlow
                          : borderOf(context),
                      borderRadius: BorderRadius.circular(MiudoRadii.pill),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 18),

          if (activeCard != null) ...[
            // Barra de ações rápidas em linha única (estilo fintech)
            Row(
              children: [
                Expanded(
                  child: _QuickCardAction(
                    icon: Icons.shopping_bag_outlined,
                    label: 'Compra',
                    onTap: () => _openAddPurchase(activeCard),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _QuickCardAction(
                    icon: Icons.autorenew_rounded,
                    label: 'Assinatura',
                    onTap: () => _openAddSubscription(activeCard),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _QuickCardAction(
                    key: const ValueKey('add_limit_from_box_button'),
                    icon: Icons.add_card_rounded,
                    label: 'Limite',
                    onTap: () => _openIncreaseLimit(activeCard),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _QuickCardAction(
                    icon: Icons.tune_rounded,
                    label: 'Ajustar',
                    onTap: () => _openCardForm(card: activeCard),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),

            _ActiveCardManagementPanel(
              card: activeCard,
              invoiceYear: _invoiceYear,
              invoiceMonth: _invoiceMonth,
              isCurrentMonth:
                  _invoiceYear == owner.year && _invoiceMonth == owner.month,
              monthOffset: (_invoiceYear - owner.year) * 12 +
                  (_invoiceMonth - owner.month),
              onShiftMonth: _shiftInvoiceMonth,
              savedCents:
                  boxByCardId[activeCard.linkedBoxId]?.balanceCents ?? 0,
              isPaid: activeCard.isPaidFor(_invoiceYear, _invoiceMonth),
              ownerName: activeCard.isShared
                  ? 'Família'
                  : widget.data.memberName(activeCard.assigneeUid),
              onTogglePaid: () => _togglePaid(
                activeCard,
                CreditCard.monthKey(_invoiceYear, _invoiceMonth),
                activeCard.isPaidFor(_invoiceYear, _invoiceMonth),
              ),
              onRemovePurchase: (i) => _removePurchase(activeCard, i),
              onRemoveSubscription: (i) => _removeSubscription(activeCard, i),
            ),
          ],
        ],
      ],
    );
  }
}

class _CardSelectorPill extends StatelessWidget {
  const _CardSelectorPill({
    required this.label,
    required this.dotColor,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final Color dotColor;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = isDarkOf(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(MiudoRadii.pill),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? (isDark
                    ? MiudoColors.violetGlow.withValues(alpha: 0.22)
                    : MiudoColors.emerald.withValues(alpha: 0.12))
              : panelOf(context),
          borderRadius: BorderRadius.circular(MiudoRadii.pill),
          border: Border.all(
            color: selected
                ? (isDark ? const Color(0xFF8B5CF6) : MiudoColors.emerald)
                : borderOf(context),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                color: selected
                    ? (isDark ? Colors.white : MiudoColors.emeraldDeep)
                    : mutedOf(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickCardAction extends StatelessWidget {
  const _QuickCardAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = isDarkOf(context);
    return Material(
      color: isDark ? MiudoColors.cardDark : MiudoColors.cardLight,
      borderRadius: BorderRadius.circular(MiudoRadii.md),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(MiudoRadii.md),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(MiudoRadii.md),
            border: Border.all(color: borderOf(context)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: primarySoftOf(context),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 19, color: accentOf(context)),
              ),
              const SizedBox(height: 7),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.2,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CardBackdropPainter extends CustomPainter {
  const _CardBackdropPainter({required this.glowColor});

  final Color glowColor;

  @override
  void paint(Canvas canvas, Size size) {
    final glowPaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(0.85, -0.7),
        radius: 1.0,
        colors: [
          glowColor.withValues(alpha: 0.42),
          glowColor.withValues(alpha: 0.0),
        ],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, glowPaint);

    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = Colors.white.withValues(alpha: 0.10);
    canvas.drawCircle(
      Offset(size.width * 0.92, size.height * 0.18),
      size.height * 0.56,
      ringPaint,
    );
    canvas.drawCircle(
      Offset(size.width * 0.92, size.height * 0.18),
      size.height * 0.82,
      ringPaint..color = Colors.white.withValues(alpha: 0.05),
    );

    final subtleBottomGlow = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.8, 1.1),
        radius: 0.9,
        colors: [
          Colors.white.withValues(alpha: 0.08),
          Colors.white.withValues(alpha: 0.0),
        ],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, subtleBottomGlow);
  }

  @override
  bool shouldRepaint(covariant _CardBackdropPainter oldDelegate) =>
      oldDelegate.glowColor != glowColor;
}

class _VisualCreditCard extends StatelessWidget {
  const _VisualCreditCard({
    required this.card,
    required this.colorIndex,
    required this.isPaid,
    required this.ownerName,
    required this.onTap,
  });

  final CreditCard card;
  final int colorIndex;
  final bool isPaid;
  final String ownerName;
  final VoidCallback onTap;

  static const _palettes = <({List<Color> bg, Color glow, Color dot})>[
    (
      bg: [Color(0xFF2D1B69), Color(0xFF17102E), Color(0xFF4C1D95)],
      glow: Color(0xFF8B5CF6),
      dot: Color(0xFFA78BFA),
    ),
    (
      bg: [Color(0xFF1E1338), Color(0xFF0E091E), Color(0xFF312E81)],
      glow: Color(0xFF6366F1),
      dot: Color(0xFF818CF8),
    ),
    (
      bg: [Color(0xFF172536), Color(0xFF0D1321), Color(0xFF2E1A5E)],
      glow: Color(0xFF38BDF8),
      dot: Color(0xFF38BDF8),
    ),
    (
      bg: [Color(0xFF2B133D), Color(0xFF140A20), Color(0xFF581C87)],
      glow: Color(0xFFC084FC),
      dot: Color(0xFFD8B4FE),
    ),
  ];

  static Color accentDotAt(int index) =>
      _palettes[index % _palettes.length].dot;

  @override
  Widget build(BuildContext context) {
    final palette = _palettes[colorIndex % _palettes.length];
    final last4 = card.last4.isEmpty ? '••••' : card.last4;
    final hasLimit = card.limitCents > 0;
    final limitRatio = hasLimit ? card.limitUtilization.clamp(0.0, 1.0) : 0.0;
    final isOverLimit = card.isOverLimit;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(MiudoRadii.lg),
          border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: palette.bg,
          ),
          boxShadow: [
            BoxShadow(
              color: palette.glow.withValues(alpha: 0.22),
              blurRadius: 20,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _CardBackdropPainter(glowColor: palette.glow),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      // Minimal metallic chip
                      Container(
                        width: 30,
                        height: 22,
                        margin: const EdgeInsets.only(right: 10),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(5),
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              const Color(0xFFE9D5FF).withValues(alpha: 0.85),
                              const Color(0xFFA78BFA).withValues(alpha: 0.45),
                            ],
                          ),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.35),
                            width: 0.8,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          card.name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 17.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ),
                      if (isPaid)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: MiudoColors.positiveDark.withValues(
                              alpha: 0.22,
                            ),
                            borderRadius: BorderRadius.circular(
                              MiudoRadii.pill,
                            ),
                            border: Border.all(
                              color: MiudoColors.positiveDark.withValues(
                                alpha: 0.45,
                              ),
                            ),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.check_circle_rounded,
                                size: 12.5,
                                color: MiudoColors.positiveDark,
                              ),
                              SizedBox(width: 4),
                              Text(
                                'Paga',
                                style: TextStyle(
                                  color: MiudoColors.positiveDark,
                                  fontSize: 11.2,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        )
                      else if (isOverLimit)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: MiudoColors.dangerDark.withValues(
                              alpha: 0.22,
                            ),
                            borderRadius: BorderRadius.circular(
                              MiudoRadii.pill,
                            ),
                          ),
                          child: const Text(
                            'Excedido',
                            style: TextStyle(
                              color: MiudoColors.dangerDark,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        )
                      else
                        Icon(
                          Icons.contactless_outlined,
                          color: Colors.white.withValues(alpha: 0.72),
                          size: 21,
                        ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'FATURA ATUAL • $ownerName'.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.64),
                          fontSize: 10.2,
                          letterSpacing: 1.0,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          CurrencyUtils.formatCents(card.totalMonthlyDueCents),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.9,
                            fontFeatures: kTabularFigures,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '•••• $last4${card.expiry.isNotEmpty ? '   ${card.expiry}' : ''}',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.84),
                              fontSize: 12.6,
                              letterSpacing: 1.0,
                              fontWeight: FontWeight.w600,
                              fontFeatures: kTabularFigures,
                            ),
                          ),
                          Text(
                            'Fecha ${card.closingDay} • Vence ${card.dueDay}',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.78),
                              fontSize: 11.6,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      if (hasLimit) ...[
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(MiudoRadii.pill),
                          child: LinearProgressIndicator(
                            value: limitRatio,
                            minHeight: 3.5,
                            backgroundColor: Colors.white.withValues(
                              alpha: 0.16,
                            ),
                            valueColor: AlwaysStoppedAnimation<Color>(
                              isOverLimit
                                  ? MiudoColors.dangerDark
                                  : (limitRatio >= 0.8
                                        ? MiudoColors.goldAccent
                                        : MiudoColors.emeraldBright),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActiveCardManagementPanel extends StatelessWidget {
  const _ActiveCardManagementPanel({
    required this.card,
    required this.invoiceYear,
    required this.invoiceMonth,
    required this.isCurrentMonth,
    required this.monthOffset,
    required this.onShiftMonth,
    required this.savedCents,
    required this.isPaid,
    required this.ownerName,
    required this.onTogglePaid,
    required this.onRemovePurchase,
    required this.onRemoveSubscription,
  });

  final CreditCard card;
  final int invoiceYear;
  final int invoiceMonth;
  final bool isCurrentMonth;
  final int monthOffset;
  final ValueChanged<int> onShiftMonth;
  final int savedCents;
  final bool isPaid;
  final String ownerName;
  final VoidCallback onTogglePaid;
  final ValueChanged<int> onRemovePurchase;
  final ValueChanged<int> onRemoveSubscription;

  @override
  Widget build(BuildContext context) {
    final owner = WeekCalendar.ownerMonthOf(DateTime.now());
    final todayDay = DateTime.now().day;
    final displayCard = monthOffset > 0
        ? card.projectForMonthOffset(
            monthOffset,
            todayDay: todayDay,
            currentMonthPaid: card.isPaidFor(owner.year, owner.month),
          )
        : card;
    final invoiceDueCents = displayCard.dueCentsForMonth(
      isCurrentMonth: isCurrentMonth,
      todayDay: todayDay,
    );
    final hasLimit = card.limitCents > 0;
    final limitRatio = hasLimit ? card.limitUtilization : null;
    final isOverLimit = card.isOverLimit;
    final availableCents = card.availableLimitCents;
    final monthLabel = '${kMonthNamesPt[invoiceMonth - 1]} $invoiceYear';
    final boxProgress = invoiceDueCents > 0
        ? (savedCents / invoiceDueCents).clamp(0.0, 1.0)
        : (savedCents > 0 ? 1.0 : 0.0);
    final accent = accentOf(context);
    final muted = mutedOf(context);
    final positive = positiveColorOf(context);
    final warn = warnColorOf(context);
    final danger = dangerColorOf(context);
    final isDark = isDarkOf(context);

    final statusColor = isPaid
        ? positive
        : (monthOffset > 0 ? accent : (isOverLimit ? danger : warn));
    final statusText = isPaid
        ? 'Paga'
        : (monthOffset > 0 ? 'Previsão' : (isOverLimit ? 'Acima do limite' : 'Em aberto'));

    final purchasesSubtotal = displayCard.purchases.fold<int>(
      0,
      (sum, p) => sum + p.monthlyAmountCents,
    );
    final subsSubtotal = card.subscriptions.fold<int>(
      0,
      (sum, s) => sum + s.amountCents,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Seletor de mês em cápsula
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: panelOf(context),
                    borderRadius: BorderRadius.circular(MiudoRadii.pill),
                    border: Border.all(color: borderOf(context)),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: () => onShiftMonth(-1),
                        icon: const Icon(Icons.chevron_left_rounded, size: 20),
                      ),
                      Expanded(
                        child: Text(
                          'Fatura de $monthLabel',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 13.6,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: () => onShiftMonth(1),
                        icon: const Icon(Icons.chevron_right_rounded, size: 20),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                // Valor da fatura + status pill
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          CurrencyUtils.formatCents(invoiceDueCents),
                          style: const TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -1.0,
                            fontFeatures: kTabularFigures,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(
                          alpha: isDark ? 0.16 : 0.12,
                        ),
                        borderRadius: BorderRadius.circular(MiudoRadii.pill),
                      ),
                      child: Text(
                        statusText,
                        style: TextStyle(
                          fontSize: 11.6,
                          fontWeight: FontWeight.w700,
                          color: statusColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Metadados em 3 mini-blocos limpos
                Row(
                  children: [
                    Expanded(
                      child: _CardMetaTile(
                        label: 'Fechamento',
                        value: 'Dia ${card.closingDay}',
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _CardMetaTile(
                        label: 'Vencimento',
                        value: 'Dia ${card.dueDay}',
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _CardMetaTile(
                        label: 'Titular',
                        value: ownerName,
                      ),
                    ),
                  ],
                ),

                if (monthOffset > 0) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: primarySoftOf(context),
                      borderRadius: BorderRadius.circular(MiudoRadii.sm),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.auto_graph_rounded,
                          size: 16,
                          color: accent,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            monthOffset == 1 && card.isClosedForDay(todayDay)
                                ? 'Previsão: compras pós-fechamento, assinaturas e parcelas ativas.'
                                : 'Previsão: apenas assinaturas e parcelas ativas (compras à vista não se repetem).',
                            style: TextStyle(
                              fontSize: 11.6,
                              fontWeight: FontWeight.w500,
                              color: isDark
                                  ? MiudoColors.textPrimaryDark.withValues(
                                      alpha: 0.85,
                                    )
                                  : MiudoColors.emeraldDeep,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 16),
                // Progresso da caixinha do cartão
                _MetricProgressBlock(
                  label: 'Caixinha do cartão',
                  trailing:
                      '${CurrencyUtils.formatCents(savedCents)}'
                      '${invoiceDueCents > 0 ? ' de ${CurrencyUtils.formatCents(invoiceDueCents)}' : ''}',
                  progress: boxProgress,
                  color: boxProgress >= 1.0 && invoiceDueCents > 0
                      ? positive
                      : accent,
                ),

                if (limitRatio != null) ...[
                  const SizedBox(height: 14),
                  _MetricProgressBlock(
                    label: 'Limite usado (${(limitRatio * 100).round()}%)',
                    trailing: isOverLimit
                        ? 'Limite excedido'
                        : 'Disponível: ${CurrencyUtils.formatCents(availableCents)}',
                    progress: limitRatio.toDouble().clamp(0.0, 1.0),
                    color: isOverLimit
                        ? danger
                        : (limitRatio >= 0.8 ? warn : MiudoColors.violetGlow),
                    trailingColor: isOverLimit ? danger : positive,
                  ),
                ],

                const SizedBox(height: 18),
                if (isPaid)
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(46),
                      foregroundColor: positive,
                      side: BorderSide(
                        color: positive.withValues(alpha: 0.45),
                      ),
                    ),
                    onPressed: onTogglePaid,
                    icon: const Icon(Icons.check_circle_rounded, size: 18),
                    label: Text(
                      'Fatura de ${kMonthNamesPt[invoiceMonth - 1]} paga • Desfazer',
                    ),
                  )
                else
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(46),
                    ),
                    onPressed: onTogglePaid,
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: Text(
                      'Marcar fatura de ${kMonthNamesPt[invoiceMonth - 1]} como paga',
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (displayCard.purchases.isNotEmpty) ...[
          const SizedBox(height: 20),
          _CardSectionHeader(
            title: monthOffset > 0
                ? 'Compras nesta fatura'
                : 'Compras no cartão',
            count: displayCard.purchases.length,
            totalCents: purchasesSubtotal,
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Column(
                children: [
                  for (var i = 0; i < displayCard.purchases.length; i++) ...[
                    if (i > 0) Divider(height: 1, color: borderOf(context)),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            margin: const EdgeInsets.only(right: 12),
                            decoration: BoxDecoration(
                              color: displayCard.purchases[i].isInstallment
                                  ? MiudoColors.billBlue.withValues(
                                      alpha: isDark ? 0.16 : 0.10,
                                    )
                                  : primarySoftOf(context),
                              borderRadius: BorderRadius.circular(
                                MiudoRadii.sm,
                              ),
                            ),
                            child: Icon(
                              displayCard.purchases[i].isInstallment
                                  ? Icons.credit_score_rounded
                                  : Icons.shopping_bag_outlined,
                              size: 18,
                              color: displayCard.purchases[i].isInstallment
                                  ? MiudoColors.billBlue
                                  : accent,
                            ),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  displayCard.purchases[i].name,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14.2,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  displayCard.purchases[i].isInstallment
                                      ? 'Parcela ${displayCard.purchases[i].currentInstallment}/${displayCard.purchases[i].installments} • total ${CurrencyUtils.formatCents(displayCard.purchases[i].totalAmountCents)}'
                                      : 'À vista • dia ${displayCard.purchases[i].purchaseDay}',
                                  style: TextStyle(fontSize: 12, color: muted),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            CurrencyUtils.formatCents(
                              displayCard.purchases[i].monthlyAmountCents,
                            ),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14.2,
                              fontFeatures: kTabularFigures,
                            ),
                          ),
                          if (monthOffset <= 0)
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: () => onRemovePurchase(i),
                              icon: Icon(
                                Icons.close_rounded,
                                size: 17,
                                color: muted,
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
        if (card.subscriptions.isNotEmpty) ...[
          const SizedBox(height: 20),
          _CardSectionHeader(
            title: 'Assinaturas recorrentes',
            count: card.subscriptions.length,
            totalCents: subsSubtotal,
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Column(
                children: [
                  for (var i = 0; i < card.subscriptions.length; i++) ...[
                    if (i > 0) Divider(height: 1, color: borderOf(context)),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            margin: const EdgeInsets.only(right: 12),
                            decoration: BoxDecoration(
                              color: primarySoftOf(context),
                              borderRadius: BorderRadius.circular(
                                MiudoRadii.sm,
                              ),
                            ),
                            child: Icon(
                              Icons.autorenew_rounded,
                              size: 18,
                              color: accent,
                            ),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  card.subscriptions[i].name,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14.2,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Cobra todo dia ${card.subscriptions[i].billingDay}',
                                  style: TextStyle(fontSize: 12, color: muted),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            CurrencyUtils.formatCents(
                              card.subscriptions[i].amountCents,
                            ),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14.2,
                              fontFeatures: kTabularFigures,
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            onPressed: () => onRemoveSubscription(i),
                            icon: Icon(
                              Icons.close_rounded,
                              size: 17,
                              color: muted,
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

class _CardMetaTile extends StatelessWidget {
  const _CardMetaTile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: panelOf(context),
        borderRadius: BorderRadius.circular(MiudoRadii.sm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.6,
              fontWeight: FontWeight.w600,
              color: mutedOf(context),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12.8,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricProgressBlock extends StatelessWidget {
  const _MetricProgressBlock({
    required this.label,
    required this.trailing,
    required this.progress,
    required this.color,
    this.trailingColor,
  });

  final String label;
  final String trailing;
  final double progress;
  final Color color;
  final Color? trailingColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.2,
                  fontWeight: FontWeight.w600,
                  color: mutedOf(context),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              trailing,
              style: TextStyle(
                fontSize: 12.2,
                fontWeight: FontWeight.w700,
                color: trailingColor,
                fontFeatures: kTabularFigures,
              ),
            ),
          ],
        ),
        const SizedBox(height: 7),
        ClipRRect(
          borderRadius: BorderRadius.circular(MiudoRadii.pill),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 7,
            backgroundColor: borderOf(context).withValues(alpha: 0.55),
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
      ],
    );
  }
}

class _CardSectionHeader extends StatelessWidget {
  const _CardSectionHeader({
    required this.title,
    required this.count,
    required this.totalCents,
  });

  final String title;
  final int count;
  final int totalCents;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '$title ($count)',
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 15,
                letterSpacing: -0.2,
              ),
            ),
          ),
          Text(
            CurrencyUtils.formatCents(totalCents),
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 13.4,
              color: mutedOf(context),
              fontFeatures: kTabularFigures,
            ),
          ),
        ],
      ),
    );
  }
}

class CardFormSheet extends StatefulWidget {
  const CardFormSheet({
    super.key,
    required this.planning,
    required this.familyId,
    required this.uid,
    required this.members,
    this.card,
  });

  final PlanningRepository planning;
  final String familyId;
  final String uid;
  final List<FamilyMember> members;
  final CreditCard? card;

  @override
  State<CardFormSheet> createState() => _CardFormSheetState();
}

class _CardFormSheetState extends State<CardFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _limitController;
  late final TextEditingController _last4Controller;
  late final TextEditingController _expiryController;
  late final TextEditingController _closingDayController;
  late final TextEditingController _dueDayController;
  late final TextEditingController _invoiceController;

  late String _assignee;
  bool _saving = false;
  String? _error;

  bool get _isEditing => widget.card != null;

  @override
  void initState() {
    super.initState();
    final c = widget.card;
    String money(int cents) =>
        cents > 0 ? CurrencyUtils.formatCents(cents) : '';
    _nameController = TextEditingController(text: c?.name ?? '');
    _limitController = TextEditingController(text: money(c?.limitCents ?? 0));
    _last4Controller = TextEditingController(text: c?.last4 ?? '');
    _expiryController = TextEditingController(text: c?.expiry ?? '');
    _closingDayController = TextEditingController(
      text: '${c?.closingDay ?? 3}',
    );
    _dueDayController = TextEditingController(text: '${c?.dueDay ?? 10}');
    _invoiceController = TextEditingController(
      text: money(c?.currentInvoiceCents ?? 0),
    );
    _assignee = c?.assigneeUid ?? '';
  }

  @override
  void dispose() {
    _nameController.dispose();
    _limitController.dispose();
    _last4Controller.dispose();
    _expiryController.dispose();
    _closingDayController.dispose();
    _dueDayController.dispose();
    _invoiceController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    setState(() => _error = null);
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.planning.saveCard(
        familyId: widget.familyId,
        uid: widget.uid,
        card: CreditCard(
          id: widget.card?.id ?? '',
          name: _nameController.text.trim(),
          last4: _last4Controller.text.trim(),
          expiry: _expiryController.text.trim(),
          limitCents: CurrencyUtils.parseToCents(_limitController.text),
          closingDay: (int.tryParse(_closingDayController.text.trim()) ?? 3)
              .clamp(1, 31),
          dueDay: (int.tryParse(_dueDayController.text.trim()) ?? 10).clamp(
            1,
            31,
          ),
          currentInvoiceCents: CurrencyUtils.parseToCents(
            _invoiceController.text,
          ),
          subscriptions: widget.card?.subscriptions ?? const [],
          purchases: widget.card?.purchases ?? const [],
          assigneeUid: _assignee,
          paidMonths: widget.card?.paidMonths ?? const <String>[],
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
    setState(() => _saving = true);
    try {
      await widget.planning.deleteCard(
        familyId: widget.familyId,
        cardId: widget.card!.id,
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
              _isEditing ? 'Configurar cartão' : 'Novo cartão',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            Text(
              _isEditing
                  ? 'Atualize limite, validade, fechamento, vencimento ou fatura avulsa.'
                  : 'Comece com nome e limite. Depois adicione compras e assinaturas direto no cartão.',
              style: TextStyle(fontSize: 13, color: mutedOf(context)),
            ),
            const SizedBox(height: 16),
            if (_error != null) ...[
              FormErrorBox(message: _error!),
              const SizedBox(height: 14),
            ],
            TextFormField(
              key: const ValueKey('card_name_field'),
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              enabled: !_saving,
              decoration: const InputDecoration(
                labelText: 'Nome do cartão',
                hintText: 'Ex.: Nubank, Inter, Itaú',
              ),
              validator: (v) => (v?.trim().isEmpty ?? true)
                  ? 'Informe o nome do cartão.'
                  : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              key: const ValueKey('card_limit_field'),
              controller: _limitController,
              keyboardType: TextInputType.number,
              enabled: !_saving,
              inputFormatters: [BrlCurrencyInputFormatter()],
              style: const TextStyle(fontWeight: FontWeight.w700),
              decoration: const InputDecoration(
                labelText: 'Limite do cartão',
                hintText: 'R\$ 3.000,00',
              ),
              validator: (v) => CurrencyUtils.parseToCents(v ?? '') <= 0
                  ? 'Informe o limite do cartão.'
                  : null,
            ),
            if (_isEditing) ...[
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _expiryController,
                      maxLength: 5,
                      enabled: !_saving,
                      decoration: const InputDecoration(
                        labelText: 'Validade',
                        hintText: '08/29',
                        counterText: '',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _last4Controller,
                      keyboardType: TextInputType.number,
                      maxLength: 4,
                      enabled: !_saving,
                      decoration: const InputDecoration(
                        labelText: 'Final (4 dígitos)',
                        hintText: '4821',
                        counterText: '',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _closingDayController,
                      keyboardType: TextInputType.number,
                      enabled: !_saving,
                      decoration: const InputDecoration(
                        labelText: 'Fechamento (dia)',
                        hintText: '3',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _dueDayController,
                      keyboardType: TextInputType.number,
                      enabled: !_saving,
                      decoration: const InputDecoration(
                        labelText: 'Vencimento (dia)',
                        hintText: '10',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _invoiceController,
                keyboardType: TextInputType.number,
                enabled: !_saving,
                inputFormatters: [BrlCurrencyInputFormatter()],
                decoration: const InputDecoration(
                  labelText: 'Valor avulso na fatura (opc.)',
                  hintText: 'R\$ 0,00',
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('Família'),
                    selected: _assignee.isEmpty,
                    onSelected: _saving
                        ? null
                        : (_) => setState(() => _assignee = ''),
                  ),
                  for (final m in widget.members)
                    ChoiceChip(
                      label: Text(m.name.trim().split(RegExp(r'\s+')).first),
                      selected: _assignee == m.uid,
                      onSelected: _saving
                          ? null
                          : (_) => setState(() => _assignee = m.uid),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 22),
            FilledButton(
              key: const ValueKey('save_card_button'),
              onPressed: _saving ? null : _save,
              child: Text(_isEditing ? 'Salvar alterações' : 'Criar cartão'),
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
                  'Excluir cartão',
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
