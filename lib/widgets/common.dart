import 'dart:math';

import 'package:flutter/material.dart';

import '../theme/miudo_theme.dart';
import '../utils/currency_utils.dart';

const List<String> kMonthNamesPt = <String>[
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

String monthName(DateTime date) => kMonthNamesPt[date.month - 1];

bool isDarkOf(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark;

Color accentOf(BuildContext context) =>
    isDarkOf(context) ? MiudoColors.emeraldBright : MiudoColors.emerald;

Color mutedOf(BuildContext context) => isDarkOf(context)
    ? MiudoColors.textSecondaryDark
    : MiudoColors.textSecondaryLight;

Color panelOf(BuildContext context) =>
    isDarkOf(context) ? MiudoColors.inputDark : MiudoColors.inputLight;

Color borderOf(BuildContext context) =>
    isDarkOf(context) ? MiudoColors.borderDark : MiudoColors.borderLight;

Color autoColorOf(BuildContext context) =>
    isDarkOf(context) ? MiudoColors.goldAccent : MiudoColors.goldAccentLight;

Color warnColorOf(BuildContext context) =>
    isDarkOf(context) ? MiudoColors.warnDark : MiudoColors.warnLight;

Color positiveColorOf(BuildContext context) =>
    isDarkOf(context) ? MiudoColors.positiveDark : MiudoColors.positiveLight;

Color dangerColorOf(BuildContext context) =>
    isDarkOf(context) ? MiudoColors.dangerDark : MiudoColors.dangerLight;

Color primarySoftOf(BuildContext context) => isDarkOf(context)
    ? MiudoColors.primarySoftDark
    : MiudoColors.primarySoftLight;

const List<FontFeature> kTabularFigures = <FontFeature>[
  FontFeature.tabularFigures(),
];

const Color kBillColor = MiudoColors.billBlue;
const Color kAutoColor = MiudoColors.goldAccent;
const Color kWarnColor = MiudoColors.warnDark;

/// Scrollable, centered page used by every bottom-navigation tab.
class TabPage extends StatelessWidget {
  const TabPage({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 980),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    );
  }
}

class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16, top: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.4,
                      ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    subtitle!,
                    style: TextStyle(
                      fontSize: 13.4,
                      height: 1.4,
                      color: mutedOf(context),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 12), trailing!],
        ],
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle({super.key, required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 20, color: accentOf(context)),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
        ),
      ],
    );
  }
}

class EmptyStateCard extends StatelessWidget {
  const EmptyStateCard({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final accent = accentOf(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 28, color: accent),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13.4, height: 1.45, color: mutedOf(context)),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 16),
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 46),
                  padding: const EdgeInsets.symmetric(horizontal: 22),
                ),
                onPressed: onAction,
                child: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class BarSegment {
  const BarSegment(this.cents, this.color, this.label);

  final int cents;
  final Color color;
  final String label;
}

class StackedBar extends StatelessWidget {
  const StackedBar({super.key, required this.segments, this.height = 8});

  final List<BarSegment> segments;
  final double height;

  @override
  Widget build(BuildContext context) {
    final visible = segments.where((s) => s.cents > 0).toList();
    final total = visible.fold<int>(0, (sum, s) => sum + s.cents);
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: SizedBox(
        height: height,
        child: total <= 0
            ? ColoredBox(color: borderOf(context))
            : Row(
                children: [
                  for (final s in visible)
                    Expanded(
                      flex: max(1, (s.cents * 1000 / total).round()),
                      child: ColoredBox(color: s.color),
                    ),
                ],
              ),
      ),
    );
  }
}

class LegendItem extends StatelessWidget {
  const LegendItem({
    super.key,
    required this.color,
    required this.label,
    required this.cents,
  });

  final Color color;
  final String label;
  final int cents;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          '$label ${CurrencyUtils.formatCents(cents)}',
          style: TextStyle(
            fontSize: 12.4,
            color: mutedOf(context),
            fontFeatures: kTabularFigures,
          ),
        ),
      ],
    );
  }
}

class AmountRow extends StatelessWidget {
  const AmountRow({
    super.key,
    required this.label,
    required this.cents,
    this.prefix = '',
    this.bold = false,
    this.color,
    this.hint,
  });

  final String label;
  final int cents;
  final String prefix;
  final bool bold;
  final Color? color;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: bold ? 15 : 14,
                    fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
                  ),
                ),
                if (hint != null)
                  Text(
                    hint!,
                    style: TextStyle(fontSize: 11.8, color: mutedOf(context)),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(
            '$prefix${CurrencyUtils.formatCents(cents)}',
            style: TextStyle(
              fontSize: bold ? 16.5 : 14.5,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
              color: color,
              fontFeatures: kTabularFigures,
            ),
          ),
        ],
      ),
    );
  }
}

class MiniBadge extends StatelessWidget {
  const MiniBadge({
    super.key,
    required this.text,
    this.icon,
    this.color,
  });

  final String text;
  final IconData? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tone = color ?? mutedOf(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12.5, color: tone),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              text,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.6,
                fontWeight: FontWeight.w700,
                color: tone,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class IconBubble extends StatelessWidget {
  const IconBubble({super.key, required this.icon, this.color, this.size = 42});

  final IconData icon;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final tone = color ?? accentOf(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: tone.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: Icon(icon, size: size * 0.5, color: tone),
    );
  }
}

class FormErrorBox extends StatelessWidget {
  const FormErrorBox({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final error = Theme.of(context).colorScheme.error;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: error.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(MiudoRadii.md),
        border: Border.all(color: error.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded, color: error, size: 19),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: error,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
