import 'package:flutter/material.dart';

import '../../models/credit_card.dart';
import '../../models/family.dart';
import '../../models/saving_box.dart';
import '../../services/auth_family_service.dart';
import '../../services/planning_service.dart';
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

    return TabPage(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 14),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Cartões',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                  ),
                ),
              ),
              FilledButton.icon(
                key: const ValueKey('add_card_button'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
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
            message: 'Crie seu primeiro cartão com nome e limite. Depois você adiciona compras, assinaturas, validade e vencimento.',
            actionLabel: 'Adicionar cartão',
            onAction: () => _openCardForm(),
          )
        else ...[
          // Tabs por cartão
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var i = 0; i < cards.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  ChoiceChip(
                    label: Text(cards[i].name),
                    selected: i == safeIndex,
                    onSelected: (_) => _selectCard(i),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Carrossel arrastável de cartões visuais
          SizedBox(
            height: 204,
            child: PageView.builder(
              controller: _pageController,
              itemCount: cards.length,
              onPageChanged: (i) => setState(() => _activeIndex = i),
              itemBuilder: (context, index) {
                final card = cards[index];
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: _VisualCreditCard(
                    card: card,
                    colorIndex: index,
                    isPaid: card.isPaidFor(owner.year, owner.month),
                    onTap: () => _openCardForm(card: card),
                  ),
                );
              },
            ),
          ),
          if (cards.length > 1) ...[
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < cards.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == safeIndex ? 18 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: i == safeIndex
                          ? accentOf(context)
                          : borderOf(context),
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 18),

          if (activeCard != null) ...[
            // Ações rápidas do cartão selecionado
            Row(
              children: [
                Expanded(
                  child: FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 42),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    onPressed: () => _openAddPurchase(activeCard),
                    icon: const Icon(Icons.shopping_bag_outlined, size: 17),
                    label: const Text('Compra', style: TextStyle(fontSize: 13)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 42),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    onPressed: () => _openAddSubscription(activeCard),
                    icon: const Icon(Icons.autorenew_rounded, size: 17),
                    label: const Text(
                      'Assinatura',
                      style: TextStyle(fontSize: 13),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 42),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    onPressed: () => _openCardForm(card: activeCard),
                    icon: const Icon(Icons.tune_rounded, size: 17),
                    label: const Text(
                      'Ajustar',
                      style: TextStyle(fontSize: 13),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const ValueKey('add_limit_from_box_button'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(double.infinity, 40),
              ),
              onPressed: () => _openIncreaseLimit(activeCard),
              icon: const Icon(Icons.add_card_rounded, size: 17),
              label: const Text(
                'Aumentar limite (banco ou caixinha)',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(height: 16),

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

class _VisualCreditCard extends StatelessWidget {
  const _VisualCreditCard({
    required this.card,
    required this.colorIndex,
    required this.isPaid,
    required this.onTap,
  });

  final CreditCard card;
  final int colorIndex;
  final bool isPaid;
  final VoidCallback onTap;

  static const _palettes = <List<Color>>[
    [Color(0xFF141821), Color(0xFF141821)],
    [Color(0xFF3730A3), Color(0xFF3730A3)],
    [Color(0xFF334155), Color(0xFF334155)],
    [Color(0xFF1E293B), Color(0xFF1E293B)],
  ];

  @override
  Widget build(BuildContext context) {
    final colors = _palettes[colorIndex % _palettes.length];
    final last4 = card.last4.isEmpty ? '••••' : card.last4;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: colors.first,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    card.name,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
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
                      color: const Color(0xFFA5B4FC).withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: const Text(
                      'Paga',
                      style: TextStyle(
                        color: Color(0xFFC7D2FE),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  )
                else
                  Icon(
                    Icons.contactless_outlined,
                    color: Colors.white.withValues(alpha: 0.7),
                    size: 22,
                  ),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'FATURA DO MÊS',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.6),
                    fontSize: 10.5,
                    letterSpacing: 1.1,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  CurrencyUtils.formatCents(card.totalMonthlyDueCents),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.8,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '•••• $last4${card.expiry.isNotEmpty ? '   VAL ${card.expiry}' : ''}',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.8),
                    fontSize: 12.8,
                    letterSpacing: 1.0,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  'Vence dia ${card.dueDay}',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.78),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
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
    final invoiceDueCents = card.dueCentsForMonth(
      isCurrentMonth: isCurrentMonth,
      todayDay: DateTime.now().day,
    );
    final hasLimit = card.limitCents > 0;
    final limitRatio = hasLimit ? card.limitUtilization : null;
    final isOverLimit = card.isOverLimit;
    final availableCents = card.availableLimitCents;
    final monthLabel = '${kMonthNamesPt[invoiceMonth - 1]} $invoiceYear';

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
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => onShiftMonth(-1),
                      icon: const Icon(Icons.chevron_left_rounded),
                    ),
                    Expanded(
                      child: Column(
                        children: [
                          Text(
                            'Fatura de $monthLabel',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            CurrencyUtils.formatCents(invoiceDueCents),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: accentOf(context),
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => onShiftMonth(1),
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'Fecha dia ${card.closingDay} • Vence dia ${card.dueDay} • $ownerName',
                  style: TextStyle(fontSize: 12.4, color: mutedOf(context)),
                ),
                const SizedBox(height: 6),
                Text(
                  'Caixinha do cartão: ${CurrencyUtils.formatCents(savedCents)} guardado',
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (limitRatio != null) ...[
                  const SizedBox(height: 14),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: limitRatio.toDouble(),
                      minHeight: 6,
                      backgroundColor: borderOf(context),
                      color: isOverLimit
                          ? dangerColorOf(context)
                          : (limitRatio >= 0.8 ? warnColorOf(context) : null),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${(limitRatio * 100).round()}% do limite usado',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: isOverLimit ? FontWeight.w700 : null,
                          color: isOverLimit
                              ? dangerColorOf(context)
                              : mutedOf(context),
                          fontFeatures: kTabularFigures,
                        ),
                      ),
                      Text(
                        isOverLimit
                            ? 'Limite excedido'
                            : 'Disponível: ${CurrencyUtils.formatCents(availableCents)}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: isOverLimit
                              ? dangerColorOf(context)
                              : positiveColorOf(context),
                          fontFeatures: kTabularFigures,
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 14),
                FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                  ),
                  onPressed: onTogglePaid,
                  icon: Icon(
                    isPaid ? Icons.check_circle_rounded : Icons.check_rounded,
                    size: 18,
                  ),
                  label: Text(
                    isPaid
                        ? 'Fatura de ${kMonthNamesPt[invoiceMonth - 1]} paga (desfazer)'
                        : 'Marcar fatura de ${kMonthNamesPt[invoiceMonth - 1]} como paga',
                  ),
                ),
              ],
            ),
          ),
        ),
        if (card.purchases.isNotEmpty) ...[
          const SizedBox(height: 16),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              'Compras no cartão',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
              child: Column(
                children: [
                  for (var i = 0; i < card.purchases.length; i++) ...[
                    if (i > 0) Divider(height: 1, color: borderOf(context)),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  card.purchases[i].name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14.2,
                                  ),
                                ),
                                Text(
                                  card.purchases[i].isInstallment
                                      ? 'Parcelada ${card.purchases[i].currentInstallment}/${card.purchases[i].installments} • total ${CurrencyUtils.formatCents(card.purchases[i].totalAmountCents)}'
                                      : 'À vista • dia ${card.purchases[i].purchaseDay}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: mutedOf(context),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            CurrencyUtils.formatCents(
                              card.purchases[i].monthlyAmountCents,
                            ),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14.2,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            onPressed: () => onRemovePurchase(i),
                            icon: Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: mutedOf(context),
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
          const SizedBox(height: 16),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              'Assinaturas',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
              child: Column(
                children: [
                  for (var i = 0; i < card.subscriptions.length; i++) ...[
                    if (i > 0) Divider(height: 1, color: borderOf(context)),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  card.subscriptions[i].name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14.2,
                                  ),
                                ),
                                Text(
                                  'Cobra todo dia ${card.subscriptions[i].billingDay}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: mutedOf(context),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            CurrencyUtils.formatCents(
                              card.subscriptions[i].amountCents,
                            ),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14.2,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            onPressed: () => onRemoveSubscription(i),
                            icon: Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: mutedOf(context),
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
