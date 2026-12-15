import 'package:flutter/material.dart';

import '../theme/miudo_theme.dart';

/// A simple leaf mark paired with a clear wordmark.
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

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: isDark ? MiudoColors.emeraldBright : MiudoColors.emerald,
            borderRadius: BorderRadius.circular(size * 0.28),
          ),
          child: CustomPaint(painter: const _MiudoMarkPainter()),
        ),
        if (showWordmark) ...[
          SizedBox(width: size * 0.28),
          Text(
            'Miúdo',
            style: TextStyle(
              color: resolvedTextColor,
              fontSize: size * 0.56,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.55,
            ),
          ),
        ],
      ],
    );
  }
}

class _MiudoMarkPainter extends CustomPainter {
  const _MiudoMarkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.075
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // One continuous, recognizable M built from three calm strokes.
    final mark = Path()
      ..moveTo(w * 0.25, h * 0.70)
      ..lineTo(w * 0.25, h * 0.32)
      ..lineTo(w * 0.50, h * 0.53)
      ..lineTo(w * 0.75, h * 0.32)
      ..lineTo(w * 0.75, h * 0.70);
    canvas.drawPath(mark, paint);
  }

  @override
  bool shouldRepaint(covariant _MiudoMarkPainter oldDelegate) => false;
}
