import 'dart:math';

import 'package:flutter/material.dart';

import '../../models/income_entry.dart';
import '../../models/user_profile.dart';
import '../../services/auth_family_service.dart';
import '../../services/planning_service.dart';
import '../../utils/currency_utils.dart';
import '../../utils/month_planner.dart';
import '../../widgets/common.dart';
import 'shell_data.dart';

class VariableIncomeView extends StatelessWidget {
  const VariableIncomeView({
    super.key,
    required this.data,
    required this.plan,
    required this.planning,
    required this.familyId,
    required this.onDeposit,
  });

  final ShellData data;
  final MonthPlan plan;
  final PlanningRepository planning;
  final String familyId;
  final Future<void> Function(String boxId, int amountCents, String label)
      onDeposit;

  Future<void> _openAddIncomeSheet(BuildContext context) async {
    final titleCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    var selectedDate = DateTime.now();
    var saving = false;
    String? error;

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
                'Novo recebimento',
                style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                'Informe o serviço e a data prevista. Quando confirmar que recebeu, o app planeja a separação na hora.',
                style: TextStyle(fontSize: 12.6, color: mutedOf(ctx)),
              ),
              const SizedBox(height: 14),
              if (error != null) ...[
                FormErrorBox(message: error!),
                const SizedBox(height: 12),
              ],
              TextField(
                key: const ValueKey('income_title_field'),
                controller: titleCtrl,
                textCapitalization: TextCapitalization.sentences,
                enabled: !saving,
                decoration: const InputDecoration(
                  labelText: 'Descrição do serviço',
                  hintText: 'Ex.: Projeto site, Freela, Comissão',
                  prefixIcon: Icon(Icons.work_outline_rounded),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('income_amount_field'),
                controller: amountCtrl,
                keyboardType: TextInputType.number,
                enabled: !saving,
                inputFormatters: [BrlCurrencyInputFormatter()],
                style: const TextStyle(fontWeight: FontWeight.w800),
                decoration: const InputDecoration(
                  labelText: 'Valor a receber',
                  hintText: 'R\$ 5.000,00',
                  prefixIcon: Icon(Icons.attach_money_rounded),
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: saving
                    ? null
                    : () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: selectedDate,
                          firstDate: DateTime(2024),
                          lastDate: DateTime(2030),
                        );
                        if (picked != null) {
                          setSheetState(() => selectedDate = picked);
                        }
                      },
                icon: const Icon(Icons.calendar_today_rounded, size: 17),
                label: Text(
                  'Data prevista: ${selectedDate.day.toString().padLeft(2, '0')}/${selectedDate.month.toString().padLeft(2, '0')}/${selectedDate.year}',
                ),
              ),
              const SizedBox(height: 18),
              FilledButton(
                key: const ValueKey('save_income_button'),
                onPressed: saving
                    ? null
                    : () async {
                        final title = titleCtrl.text.trim();
                        final cents =
                            CurrencyUtils.parseToCents(amountCtrl.text);
                        if (title.isEmpty || cents <= 0) {
                          setSheetState(
                            () => error = 'Informe descrição e valor.',
                          );
                          return;
                        }
                        setSheetState(() {
                          saving = true;
                          error = null;
                        });
                        try {
                          await planning.saveIncome(
                            familyId: familyId,
                            uid: data.profile.uid,
                            entry: IncomeEntry(
                              id: '',
                              uid: data.profile.uid,
                              title: title,
                              amountCents: cents,
                              expectedDate: UserProfile.dateKey(selectedDate),
                              received: false,
                            ),
                          );
                          if (sheetCtx.mounted) {
                            Navigator.of(sheetCtx).pop();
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
                    : const Text('Salvar recebimento'),
              ),
            ],
          ),
        ),
      ),
    );
    titleCtrl.dispose();
    amountCtrl.dispose();
  }

  Future<void> _confirmReceived(
    BuildContext context,
    IncomeEntry entry,
  ) async {
    try {
      await planning.setIncomeReceived(
        familyId: familyId,
        incomeId: entry.id,
        received: !entry.received,
      );
    } on AuthFamilyException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    }
  }

  Future<void> _deleteIncome(BuildContext context, IncomeEntry entry) async {
    try {
      await planning.deleteIncome(familyId: familyId, incomeId: entry.id);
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
    final myIncomes = data.incomes
        .where((i) => i.uid == data.profile.uid)
        .toList(growable: false);
    final pending = myIncomes.where((i) => !i.received).toList(growable: false);
    final received = myIncomes.where((i) => i.received).toList(growable: false);

    final totalReceived =
        received.fold<int>(0, (sum, i) => sum + i.amountCents);
    final totalPending = pending.fold<int>(0, (sum, i) => sum + i.amountCents);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Open-canvas Header
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 2, 4, 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'RECEBIMENTOS (VARIÁVEL)',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.0,
                        color: mutedOf(context),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      CurrencyUtils.formatCents(totalReceived),
                      style: const TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -1.2,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (totalPending > 0) ...[
                      const SizedBox(height: 2),
                      Text(
                        '+ ${CurrencyUtils.formatCents(totalPending)} previsto para receber',
                        style: TextStyle(fontSize: 12.6, color: mutedOf(context)),
                      ),
                    ],
                  ],
                ),
              ),
              FilledButton.icon(
                key: const ValueKey('add_variable_income_button'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 42),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                onPressed: () => _openAddIncomeSheet(context),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Receber'),
              ),
            ],
          ),
        ),

        if (myIncomes.isEmpty)
          EmptyStateCard(
            icon: Icons.bolt_rounded,
            title: 'Nenhum recebimento cadastrado',
            message:
                'Cadastre o valor e o dia que vai receber por um serviço. Assim que confirmar o recebimento, o app planeja automaticamente a separação das suas contas e caixinhas.',
            actionLabel: 'Informar recebimento',
            onAction: () => _openAddIncomeSheet(context),
          )
        else ...[
          if (pending.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                'PREVISTOS PARA RECEBER',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.9,
                  color: mutedOf(context),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: Column(
                  children: [
                    for (var i = 0; i < pending.length; i++) ...[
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
                                    pending[i].title,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14.5,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Previsto ${pending[i].shortDateLabel} • ${CurrencyUtils.formatCents(pending[i].amountCents)}',
                                    style: TextStyle(
                                      fontSize: 12.2,
                                      color: mutedOf(context),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            FilledButton.tonal(
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(0, 36),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 12),
                              ),
                              onPressed: () =>
                                  _confirmReceived(context, pending[i]),
                              child: const Text(
                                'Recebi',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: () =>
                                  _deleteIncome(context, pending[i]),
                              icon: Icon(
                                Icons.delete_outline_rounded,
                                size: 19,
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
            const SizedBox(height: 20),
          ],

          if (received.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                'PLANO DE SEPARAÇÃO DO RECEBIDO',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.9,
                  color: mutedOf(context),
                ),
              ),
            ),
            const SizedBox(height: 8),
            for (final entry in received) ...[
              _ReceivedSplitCard(
                entry: entry,
                plan: plan,
                onDeposit: onDeposit,
                onDelete: () => _deleteIncome(context, entry),
              ),
              const SizedBox(height: 14),
            ],
          ],
        ],
      ],
    );
  }
}

class _ReceivedSplitCard extends StatelessWidget {
  const _ReceivedSplitCard({
    required this.entry,
    required this.plan,
    required this.onDeposit,
    required this.onDelete,
  });

  final IncomeEntry entry;
  final MonthPlan plan;
  final Future<void> Function(String boxId, int amountCents, String label)
      onDeposit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final accent = accentOf(context);
    final muted = mutedOf(context);
    var pool = entry.amountCents;

    // 1. Allocate unpaid bills/installments/goals ordered by dueDay
    final pendingBills = plan.bills
        .where((b) => !b.isPaidThisMonth && b.remainingCents > 0)
        .toList()
      ..sort((a, b) => a.bill.dueDay.compareTo(b.bill.dueDay));

    final items = <({String label, String sub, int amount, String boxId})>[];
    for (final b in pendingBills) {
      if (pool <= 0) break;
      final alloc = min(pool, b.remainingCents);
      pool -= alloc;
      items.add((
        label: b.bill.name,
        sub: 'Vence dia ${b.bill.dueDay} • falta ${CurrencyUtils.formatCents(b.remainingCents)}',
        amount: alloc,
        boxId: b.boxId,
      ));
    }

    // 2. Allocate general caixinhas (Imprevistos, Mercado, Reposições)
    for (final box in plan.boxes) {
      if (pool <= 0) break;
      if (box.monthlyCents <= 0) continue;
      final alloc = min(pool, box.monthlyCents);
      pool -= alloc;
      items.add((
        label: box.box.name,
        sub: 'Caixinha',
        amount: alloc,
        boxId: box.box.id.startsWith('_family_') ? '' : box.box.id,
      ));
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.check_circle_rounded, size: 19, color: accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${entry.title} • ${CurrencyUtils.formatCents(entry.amountCents)}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14.8,
                    ),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: onDelete,
                  icon: Icon(Icons.delete_outline_rounded, size: 18, color: muted),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (items.isEmpty)
              Text(
                'Todas as contas e caixinhas já estão cobertas! Todo o valor fica livre.',
                style: TextStyle(fontSize: 12.6, color: muted),
              )
            else ...[
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0) Divider(height: 1, color: borderOf(context)),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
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
                                fontSize: 14,
                              ),
                            ),
                            Text(
                              items[i].sub,
                              style: TextStyle(fontSize: 11.8, color: muted),
                            ),
                          ],
                        ),
                      ),
                      if (items[i].boxId.isNotEmpty)
                        FilledButton.tonal(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 32),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          onPressed: () => onDeposit(
                            items[i].boxId,
                            items[i].amount,
                            items[i].label,
                          ),
                          child: Text(
                            '+${CurrencyUtils.formatCents(items[i].amount)}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        )
                      else
                        Text(
                          CurrencyUtils.formatCents(items[i].amount),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.8,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ],
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Livre após separações',
                      style: TextStyle(
                        fontSize: 12.6,
                        fontWeight: FontWeight.w700,
                        color: accent,
                      ),
                    ),
                  ),
                  Text(
                    CurrencyUtils.formatCents(pool),
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: accent,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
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
