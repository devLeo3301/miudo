import 'package:flutter/material.dart';

import '../../utils/currency_utils.dart';
import '../../utils/month_planner.dart';
import '../../widgets/common.dart';
import 'shell_data.dart';

class HomeTab extends StatelessWidget {
  const HomeTab({
    super.key,
    required this.data,
    required this.onNavigate,
    required this.onEditProfile,
    this.onOpenWhatsAppBot,
  });

  final ShellData data;
  final ValueChanged<int> onNavigate;
  final VoidCallback onEditProfile;
  final VoidCallback? onOpenWhatsAppBot;

  @override
  Widget build(BuildContext context) {
    final plan = data.plan;
    final now = DateTime.now();
    final isWeekly = plan.isWeekly;
    final currentWeek = (isWeekly && plan.weeks.isNotEmpty)
        ? plan.weeks[plan.currentWeekIndex]
        : null;
    final freeValue =
        currentWeek != null ? currentWeek.freeCents : plan.freeMonthlyCents;
    final isTight = freeValue < 0 || plan.belowMinimum;
    final accent = accentOf(context);

    return TabPage(
      children: [
        // 1. Open-canvas Balance Header (no heavy box!)
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 10, 4, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${monthName(now)} • ${data.family.name}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: mutedOf(context),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                isWeekly ? 'Livre nesta semana' : 'Livre neste mês',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: mutedOf(context),
                ),
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  CurrencyUtils.formatCents(freeValue),
                  style: TextStyle(
                    fontSize: 42,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1.6,
                    color: freeValue < 0 ? kWarnColor : null,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isTight ? kWarnColor : accent,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    freeValue < 0
                        ? 'Orçamento acima da renda'
                        : (plan.belowMinimum
                            ? 'Abaixo do mínimo livre semanal'
                            : 'Dentro do planejado'),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: isTight ? kWarnColor : mutedOf(context),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // 2. Circular Quick Actions (Revolut / Nubank style)
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _CircleAction(
              icon: Icons.calendar_today_rounded,
              label: 'Plano',
              onTap: () => onNavigate(1),
            ),
            _CircleAction(
              icon: Icons.receipt_long_rounded,
              label: 'Contas',
              onTap: () => onNavigate(2),
            ),
            _CircleAction(
              icon: Icons.credit_card_rounded,
              label: 'Cartões',
              onTap: () => onNavigate(3),
            ),
            _CircleAction(
              icon: Icons.savings_outlined,
              label: 'Caixinhas',
              onTap: () => onNavigate(4),
            ),
          ],
        ),
        const SizedBox(height: 26),

        // 3. Clean 3-column Summary Strip
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _SummaryStat(
                        label: isWeekly ? 'Renda/sem' : 'Renda/mês',
                        value: CurrencyUtils.formatCents(plan.incomeCents),
                      ),
                    ),
                    Container(
                      width: 1,
                      height: 30,
                      color: borderOf(context),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(left: 14),
                        child: _SummaryStat(
                          label: 'Contas',
                          value: CurrencyUtils.formatCents(
                            plan.billsCents + plan.autoDeductedCents,
                          ),
                        ),
                      ),
                    ),
                    Container(
                      width: 1,
                      height: 30,
                      color: borderOf(context),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(left: 14),
                        child: _SummaryStat(
                          label: 'Guardado',
                          value: CurrencyUtils.formatCents(
                            data.boxes.fold<int>(
                              0,
                              (sum, b) => sum + b.balanceCents,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                StackedBar(
                  height: 6,
                  segments: [
                    BarSegment(plan.autoDeductedCents, kAutoColor, 'Abatido'),
                    BarSegment(plan.billsCents, kBillColor, 'Contas'),
                    BarSegment(plan.boxesCents, accent, 'Caixinhas'),
                    BarSegment(plan.freeMonthlyCents, borderOf(context), 'Livre'),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),

        // 4. Upcoming Bills & Card Invoices
        if (plan.hasNothingPlanned)
          EmptyStateCard(
            icon: Icons.tune_rounded,
            title: 'Comece cadastrando suas contas',
            message:
                'Adicione contas ou cartões para o Miúdo organizar quanto separar antes de cada vencimento.',
            actionLabel: 'Cadastrar contas',
            onAction: () => onNavigate(2),
          )
        else ...[
          _SectionRowHeader(
            title: 'Próximos vencimentos',
            actionLabel: 'Ver todos',
            onAction: () => onNavigate(2),
          ),
          const SizedBox(height: 10),
          _UpcomingGroupedList(plan: plan),
          if (data.boxes.isNotEmpty) ...[
            const SizedBox(height: 24),
            _SectionRowHeader(
              title: 'Caixinhas',
              actionLabel: 'Abrir',
              onAction: () => onNavigate(4),
            ),
            const SizedBox(height: 10),
            _BoxesGroupedList(data: data),
          ],
          if (onOpenWhatsAppBot != null) ...[
            const SizedBox(height: 24),
            Card(
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: const ValueKey('home_whatsapp_bot_card'),
                onTap: onOpenWhatsAppBot,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: accentOf(context).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: Icon(
                          Icons.chat_rounded,
                          color: accentOf(context),
                          size: 21,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Falar com Miúdo IA no WhatsApp',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14.5,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Tire dúvidas sobre compras e planejamento por texto ou áudio.',
                              style: TextStyle(
                                fontSize: 12.2,
                                color: mutedOf(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Icons.open_in_new_rounded,
                        size: 18,
                        color: mutedOf(context),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ],
    );
  }
}

class _CircleAction extends StatelessWidget {
  const _CircleAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = accentOf(context);
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Column(
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: Theme.of(context).cardTheme.color,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 22, color: accent),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: const TextStyle(
                fontSize: 12.2,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryStat extends StatelessWidget {
  const _SummaryStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 11.5, color: mutedOf(context)),
        ),
        const SizedBox(height: 3),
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

class _SectionRowHeader extends StatelessWidget {
  const _SectionRowHeader({
    required this.title,
    required this.actionLabel,
    required this.onAction,
  });

  final String title;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.2,
              ),
            ),
          ),
          GestureDetector(
            onTap: onAction,
            child: Text(
              actionLabel,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: accentOf(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _UpcomingGroupedList extends StatelessWidget {
  const _UpcomingGroupedList({required this.plan});

  final MonthPlan plan;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final lines = plan.bills.where((b) => !b.isPaidThisMonth).toList()
      ..sort(
        (a, b) => a.bill.nextDueDate(now).compareTo(b.bill.nextDueDate(now)),
      );
    final next = lines.take(4).toList();

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
        child: next.isEmpty
            ? Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'Tudo em dia neste mês.',
                  style: TextStyle(color: mutedOf(context), fontSize: 13.5),
                ),
              )
            : Column(
                children: [
                  for (var i = 0; i < next.length; i++) ...[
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
                                  next[i].bill.name,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14.5,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _dueLabel(
                                    next[i]
                                        .bill
                                        .nextDueDate(now)
                                        .difference(today)
                                        .inDays,
                                    next[i].bill.dueDay,
                                  ),
                                  style: TextStyle(
                                    fontSize: 12.2,
                                    color: mutedOf(context),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            CurrencyUtils.formatCents(next[i].shareCents),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14.8,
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

  static String _dueLabel(int days, int dueDay) {
    if (days <= 0) {
      return 'Vence hoje • dia $dueDay';
    }
    if (days == 1) {
      return 'Vence amanhã • dia $dueDay';
    }
    return 'Em $days dias • dia $dueDay';
  }
}

class _BoxesGroupedList extends StatelessWidget {
  const _BoxesGroupedList({required this.data});

  final ShellData data;

  @override
  Widget build(BuildContext context) {
    final boxes = data.boxes.take(4).toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
        child: Column(
          children: [
            for (var i = 0; i < boxes.length; i++) ...[
              if (i > 0) Divider(height: 1, color: borderOf(context)),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        boxes[i].name,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14.5,
                        ),
                      ),
                    ),
                    Text(
                      CurrencyUtils.formatCents(boxes[i].balanceCents),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14.8,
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
}
