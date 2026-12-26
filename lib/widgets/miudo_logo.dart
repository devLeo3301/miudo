import 'package:flutter/material.dart';

import '../theme/miudo_theme.dart';

/// "Grão & Equilíbrio" mark in the "Noite Violeta" palette:
/// lavender squircle in dark mode, deep violet squircle in light mode.
class MiudoLogo extends StatelessWidget {
  const MiudoLogo({
    super.key,
    this.size = 36,
    this.showWordmark = true,
    this.wordmarkColor,
  });

  final double size;
  final bool showWordmark;
  final Color? wordmarkColor;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final resolvedTextColor =
        wordmarkColor ??
        (isDark ? MiudoColors.textPrimaryDark : MiudoColors.textPrimaryLight);
    final bgColor = isDark ? MiudoColors.emeraldBright : MiudoColors.emerald;
    final fgColor = isDark ? MiudoColors.onEmeraldDark : Colors.white;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(size * 0.30),
          ),
          child: CustomPaint(
            painter: _MiudoMarkPainter(color: fgColor),
          ),
        ),
        if (showWordmark) ...[
          SizedBox(width: size * 0.28),
          Text(
            'Miúdo',
            style: TextStyle(
              color: resolvedTextColor,
              fontSize: size * 0.54,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.7,
            ),
          ),
        ],
      ],
    );
  }
}

class _MiudoMarkPainter extends CustomPainter {
  const _MiudoMarkPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    // Two stepped vertical capsules representing growth and stability.
    final shortBar = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.24, h * 0.44, w * 0.16, h * 0.32),
      Radius.circular(w * 0.08),
    );
    final tallBar = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.47, h * 0.28, w * 0.16, h * 0.48),
      Radius.circular(w * 0.08),
    );
    canvas.drawRRect(shortBar, paint);
    canvas.drawRRect(tallBar, paint);

    // Small balance dot representing precision ("miúdo").
    canvas.drawCircle(Offset(w * 0.72, h * 0.35), w * 0.075, paint);
  }

  @override
  bool shouldRepaint(covariant _MiudoMarkPainter oldDelegate) =>
      oldDelegate.color != color;
}
