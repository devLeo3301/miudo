import 'package:flutter/material.dart';

import '../../models/family_activity.dart';
import '../../services/ai_chat_service.dart';
import '../../utils/currency_utils.dart';
import '../../utils/month_planner.dart';
import '../../widgets/common.dart';
import '../../widgets/miudobot_home_widget.dart';
import '../ai_chat/ai_chat_screen.dart';
import '../ai_chat/ai_tickets_screen.dart';
import 'shell_data.dart';

class HomeTab extends StatelessWidget {
  const HomeTab({
    super.key,
    required this.data,
    required this.onNavigate,
    required this.onEditProfile,
  });

  final ShellData data;
  final ValueChanged<int> onNavigate;
  final VoidCallback onEditProfile;

  @override
  Widget build(BuildContext context) {
    final plan = data.plan;
    final isWeekly = plan.isWeekly;
    final currentWeek = (isWeekly && plan.weeks.isNotEmpty)
        ? plan.weeks[plan.currentWeekIndex]
        : null;
    final freeValue =
        currentWeek != null ? currentWeek.freeCents : plan.freeMonthlyCents;
    final dailyFree =
        currentWeek != null ? currentWeek.dailyFreeCents : plan.dailyFreeCents;
    final health = plan.healthStatus;
    final statusColor = switch (health) {
      PlanHealthStatus.healthy => positiveColorOf(context),
      PlanHealthStatus.attention => warnColorOf(context),
      PlanHealthStatus.critical => dangerColorOf(context),
    };
    final statusLabel = switch (health) {
      PlanHealthStatus.healthy => 'Saúde financeira: boa',
      PlanHealthStatus.attention => freeValue < 0
          ? 'Orçamento acima da renda'
          : (plan.belowMinimum
              ? 'Sobra abaixo da meta semanal'
              : 'Comprometimento elevado'),
      PlanHealthStatus.critical => 'Atenção: orçamento no vermelho',
    };
    final accent = accentOf(context);

    return TabPage(
      children: [
        // 1. Violet Hero Balance Card with glowing sparkline curve
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: isDarkOf(context)
                  ? const Color(0xFF3E2D73)
                  : const Color(0xFFD9D0FA),
            ),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: isDarkOf(context)
                  ? const [
                      Color(0xFF211748),
                      Color(0xFF141028),
                      Color(0xFF3B1A80),
                    ]
                  : const [
                      Color(0xFFEDE9FE),
                      Color(0xFFF5F3FF),
                      Color(0xFFDDD6FE),
                    ],
            ),
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _HeroWavePainter(isDark: isDarkOf(context)),
                ),
              ),
              Positioned(
                right: -6,
                bottom: -8,
                top: 4,
                child: IgnorePointer(
                  child: Image.asset(
                    'assets/hero_wallet.png',
                    width: 132,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 128, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isWeekly
                          ? 'Seu saldo nesta semana'
                          : 'Seu saldo neste mês',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                        color: isDarkOf(context)
                            ? const Color(0xFFD4CEF0)
                            : const Color(0xFF4C1D95),
                      ),
                    ),
                    const SizedBox(height: 6),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        CurrencyUtils.formatCents(freeValue),
                        style: TextStyle(
                          fontSize: 40,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -1.4,
                          color: freeValue < 0
                              ? dangerColorOf(context)
                              : (isDarkOf(context)
                                    ? Colors.white
                                    : const Color(0xFF141126)),
                          fontFeatures: kTabularFigures,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: isDarkOf(context)
                            ? const Color(0xFF0E2E2B)
                            : const Color(0xFFD1FAE5),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            health == PlanHealthStatus.critical
                                ? Icons.keyboard_arrow_down_rounded
                                : Icons.keyboard_arrow_up_rounded,
                            size: 16,
                            color: statusColor,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            dailyFree > 0
                                ? '${CurrencyUtils.formatCents(dailyFree)} / dia livre'
                                : statusLabel,
                            style: TextStyle(
                              fontSize: 12.2,
                              fontWeight: FontWeight.w700,
                              color: statusColor,
                              fontFeatures: kTabularFigures,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),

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
              icon: Icons.account_balance_wallet_outlined,
              label: 'Carteira',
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
                        label: isWeekly ? 'Renda semanal' : 'Renda mensal',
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
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: panelOf(context),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        'Comprometido: ${(plan.commitmentRatio * 100).round()}%',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: plan.commitmentRatio > 0.85
                              ? warnColorOf(context)
                              : mutedOf(context),
                          fontFeatures: kTabularFigures,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: panelOf(context),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        'Poupança: ${(plan.savingsRate * 100).round()}%',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: plan.savingsRate > 0
                              ? positiveColorOf(context)
                              : mutedOf(context),
                          fontFeatures: kTabularFigures,
                        ),
                      ),
                    ),
                  ],
                ),
                if (data.familyMonthlyIncomeCents > 0) ...[
                  const SizedBox(height: 14),
                  Divider(height: 1, color: borderOf(context)),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Icon(
                        Icons.people_alt_outlined,
                        size: 16,
                        color: mutedOf(context),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Renda total da família (${data.members.length})',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: mutedOf(context),
                          ),
                        ),
                      ),
                      Text(
                        isWeekly
                            ? '${CurrencyUtils.formatCents(data.familyWeeklyIncomeCents)}/sem'
                            : '${CurrencyUtils.formatCents(data.familyMonthlyIncomeCents)}/mês',
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),

        // 4. MiúdoBot in-app assistant widget
        MiudoBotHomeWidget(
          onOpenTickets: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => AiTicketsScreen(
                  familyId: data.family.id,
                  ownerUid: data.profile.uid,
                  plan: data.plan,
                ),
              ),
            );
          },
          onSubmit: (message) async {
            try {
              final ticket = await defaultAiChatRepository.createTicket(
                familyId: data.family.id,
                ownerUid: data.profile.uid,
                firstMessage: message,
                plan: data.plan,
              );
              if (!context.mounted) return;
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => AiChatScreen(
                    familyId: data.family.id,
                    ticket: ticket,
                    plan: data.plan,
                  ),
                ),
              );
            } catch (_) {
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Não foi possível iniciar o atendimento agora. Tente novamente.',
                  ),
                ),
              );
            }
          },
        ),
        const SizedBox(height: 24),

        // 5. Upcoming Bills & Card Invoices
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
              title: 'Carteira',
              actionLabel: 'Abrir',
              onAction: () => onNavigate(4),
            ),
            const SizedBox(height: 10),
            _BoxesGroupedList(data: data),
          ],
          if (data.activities.isNotEmpty) ...[
            const SizedBox(height: 24),
            const _SectionRowHeader(
              title: 'Últimas movimentações',
              actionLabel: '',
              onAction: null,
            ),
            const SizedBox(height: 10),
            _FamilyActivitiesCard(activities: data.activities),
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
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                color: isDarkOf(context)
                    ? const Color(0xFF131024)
                    : Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: isDarkOf(context)
                      ? const Color(0xFF2E2552)
                      : borderOf(context),
                ),
              ),
              child: Icon(icon, size: 24, color: accent),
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

class _HeroWavePainter extends CustomPainter {
  const _HeroWavePainter({required this.isDark});

  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(w * 0.44, h)
      ..cubicTo(w * 0.56, h * 0.62, w * 0.62, h * 0.78, w * 0.70, h * 0.58)
      ..cubicTo(w * 0.78, h * 0.38, w * 0.84, h * 0.56, w * 0.94, h * 0.22)
      ..lineTo(w, h * 0.14);

    final fillPath = Path.from(path)
      ..lineTo(w, h)
      ..lineTo(w * 0.44, h)
      ..close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          const Color(0xFF8B5CF6).withValues(alpha: isDark ? 0.32 : 0.18),
          const Color(0xFF8B5CF6).withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromLTWH(w * 0.44, 0, w * 0.56, h));
    canvas.drawPath(fillPath, fillPaint);

    final strokePaint = Paint()
      ..color = const Color(0xFFA78BFA).withValues(alpha: isDark ? 0.78 : 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(path, strokePaint);

    // Subtle peak glow dot.
    final dotCenter = Offset(w * 0.94, h * 0.22);
    canvas.drawCircle(
      dotCenter,
      6,
      Paint()..color = const Color(0xFFC4B5FD).withValues(alpha: 0.32),
    );
    canvas.drawCircle(
      dotCenter,
      2.6,
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant _HeroWavePainter oldDelegate) =>
      oldDelegate.isDark != isDark;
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
    this.actionLabel = '',
    this.onAction,
  });

  final String title;
  final String actionLabel;
  final VoidCallback? onAction;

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
          if (onAction != null && actionLabel.isNotEmpty)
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

class _FamilyActivitiesCard extends StatelessWidget {
  const _FamilyActivitiesCard({required this.activities});

  final List<FamilyActivity> activities;

  static String _relativeTime(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'agora';
    if (diff.inMinutes < 60) return 'há ${diff.inMinutes} min';
    if (diff.inHours < 24) return 'há ${diff.inHours}h';
    if (diff.inDays == 1) return 'ontem';
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}';
  }

  static IconData _iconFor(String type) {
    switch (type) {
      case 'box_deposit':
        return Icons.savings_outlined;
      case 'bill_paid':
        return Icons.check_circle_outline_rounded;
      case 'limit_transfer':
        return Icons.credit_card_rounded;
      default:
        return Icons.swap_horiz_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = activities.take(5).toList();
    final accent = accentOf(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
        child: Column(
          children: [
            for (var i = 0; i < visible.length; i++) ...[
              if (i > 0) Divider(height: 1, color: borderOf(context)),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        _iconFor(visible[i].type),
                        size: 17,
                        color: accent,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${visible[i].firstName} • ${visible[i].title}',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.8,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${visible[i].subtitle} • ${_relativeTime(visible[i].createdAt)}',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: mutedOf(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      CurrencyUtils.formatCents(visible[i].amountCents),
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13.8,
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
