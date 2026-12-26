import 'package:flutter/material.dart';

import '../models/bill.dart';
import '../models/monthly_override.dart';
import '../theme/miudo_theme.dart';
import '../utils/currency_utils.dart';
import '../widgets/common.dart';

const List<String> _ptMonths = <String>[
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

String monthLabelPt(int year, int month) {
  final idx = (month - 1).clamp(0, 11);
  return '${_ptMonths[idx]} de $year';
}

/// Modal sheet where the user confirms fixed bills and informs variable bills
/// before unlocking the monthly/weekly plan for a future month.
class MonthConfirmationSheet extends StatefulWidget {
  const MonthConfirmationSheet({
    super.key,
    required this.year,
    required this.month,
    required this.bills,
    this.existingOverride,
    required this.onConfirm,
  });

  final int year;
  final int month;
  final List<Bill> bills;
  final MonthlyOverride? existingOverride;
  final Future<void> Function({
    required Map<String, int> billAmountOverrides,
    required Map<String, int> variableAmounts,
  }) onConfirm;

  @override
  State<MonthConfirmationSheet> createState() => _MonthConfirmationSheetState();
}

class _MonthConfirmationSheetState extends State<MonthConfirmationSheet> {
  final Map<String, TextEditingController> _controllers =
      <String, TextEditingController>{};
  bool _saving = false;

  List<Bill> get _activeBills => widget.bills
      .where((b) => !b.isInstallmentPaidOff)
      .toList(growable: false);

  @override
  void initState() {
    super.initState();
    final overrides = widget.existingOverride?.billAmountOverrides ?? const {};
    for (final bill in _activeBills) {
      final initialCents = overrides[bill.id] ??
          (bill.isVariable
              ? bill.averageVariableAmountCents()
              : bill.effectiveMonthlyAmountCents);
      _controllers[bill.id] = TextEditingController(
        text: (initialCents / 100).toStringAsFixed(2).replaceAll('.', ','),
      );
    }
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  int _parseCents(String raw) {
    final normalized = raw.trim().replaceAll('.', '').replaceAll(',', '.');
    final value = double.tryParse(normalized);
    if (value == null || value < 0) return 0;
    return (value * 100).round();
  }

  Future<void> _submit() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final overrides = <String, int>{};
      final variableAmounts = <String, int>{};
      for (final bill in _activeBills) {
        final ctrl = _controllers[bill.id];
        final cents = ctrl == null
            ? bill.effectiveMonthlyAmountCents
            : _parseCents(ctrl.text);
        overrides[bill.id] = cents;
        if (bill.isVariable && cents > 0) {
          variableAmounts[bill.id] = cents;
        }
      }
      await widget.onConfirm(
        billAmountOverrides: overrides,
        variableAmounts: variableAmounts,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Não foi possível confirmar os valores agora. Tente novamente.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = isDarkOf(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final label = monthLabelPt(widget.year, widget.month);

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + bottomInset),
      decoration: BoxDecoration(
        color: isDark ? MiudoColors.cardDark : MiudoColors.cardLight,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: borderOf(context)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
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
          Text(
            'Confirmar contas de $label',
            style: const TextStyle(fontSize: 17.5, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            'Confira suas contas fixas e informe as variáveis (já pré-preenchidas pela média) para liberar o planejamento.',
            style: TextStyle(fontSize: 13, color: mutedOf(context)),
          ),
          const SizedBox(height: 14),
          if (_activeBills.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                'Nenhuma conta cadastrada ainda. Você pode confirmar para liberar o planejamento deste mês.',
                style: TextStyle(fontSize: 13, color: mutedOf(context)),
              ),
            )
          else
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: _activeBills.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final bill = _activeBills[index];
                  final ctrl = _controllers[bill.id]!;
                  final avg = bill.averageVariableAmountCents();
                  return Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark
                          ? MiudoColors.inputDark
                          : MiudoColors.inputLight,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: borderOf(context)),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          bill.category.icon,
                          size: 20,
                          color: bill.isVariable
                              ? MiudoColors.goldAccent
                              : MiudoColors.violetGlow,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                bill.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                bill.isVariable
                                    ? 'Variável • média ${CurrencyUtils.formatCents(avg)}'
                                    : 'Fixa • dia ${bill.dueDay}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: mutedOf(context),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        SizedBox(
                          width: 108,
                          child: TextField(
                            controller: ctrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            textAlign: TextAlign.right,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              fontFeatures: kTabularFigures,
                            ),
                            decoration: const InputDecoration(
                              prefixText: 'R\$ ',
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: MiudoColors.emerald,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(MiudoRadii.pill),
                ),
              ),
              onPressed: _saving ? null : _submit,
              child: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      'Confirmar e liberar $label',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
