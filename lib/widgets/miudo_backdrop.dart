import 'package:flutter/material.dart';

import '../theme/miudo_theme.dart';

/// Full-page ambient backdrop for the "Noite Violeta" identity:
/// deep black-violet base with soft organic purple waves matching the hero card.
class MiudoAmbientBackground extends StatelessWidget {
  const MiudoAmbientBackground({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ColoredBox(
      color: isDark ? MiudoColors.obsidian : MiudoColors.slateSurface,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _AmbientWavesPainter(isDark: isDark),
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _AmbientWavesPainter extends CustomPainter {
  const _AmbientWavesPainter({required this.isDark});

  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    if (isDark) {
      // 1. Top-left sweeping organic wave behind the logo/header
      final topWave = Path()
        ..moveTo(0, 0)
        ..lineTo(w * 0.56, 0)
        ..cubicTo(
          w * 0.44,
          h * 0.10,
          w * 0.28,
          h * 0.16,
          0,
          h * 0.23,
        )
        ..close();

      final topPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFF331B6B).withValues(alpha: 0.42),
            const Color(0xFF1A0F38).withValues(alpha: 0.18),
            Colors.transparent,
          ],
          stops: const [0.0, 0.62, 1.0],
        ).createShader(Rect.fromLTWH(0, 0, w * 0.65, h * 0.28));
      canvas.drawPath(topWave, topPaint);

      // Subtle hairline ridge along the top wave edge
      final topEdge = Path()
        ..moveTo(w * 0.56, 0)
        ..cubicTo(
          w * 0.44,
          h * 0.10,
          w * 0.28,
          h * 0.16,
          0,
          h * 0.23,
        );
      final topEdgePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..shader = LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            MiudoColors.violetGlow.withValues(alpha: 0.22),
            MiudoColors.violetGlow.withValues(alpha: 0.04),
          ],
        ).createShader(Rect.fromLTWH(0, 0, w * 0.56, h * 0.23));
      canvas.drawPath(topEdge, topEdgePaint);

      // 2. Soft mid-right atmospheric curve
      final midGlow = Paint()
        ..shader = RadialGradient(
          center: const Alignment(0.95, -0.05),
          radius: 0.75,
          colors: [
            const Color(0xFF4C1D95).withValues(alpha: 0.16),
            Colors.transparent,
          ],
        ).createShader(Rect.fromLTWH(0, 0, w, h));
      canvas.drawRect(Rect.fromLTWH(0, 0, w, h), midGlow);

      // 3. Bottom-right sweeping wave behind the floating navigation bar
      final bottomWave = Path()
        ..moveTo(w, h)
        ..lineTo(w * 0.24, h)
        ..cubicTo(
          w * 0.48,
          h * 0.91,
          w * 0.78,
          h * 0.87,
          w,
          h * 0.74,
        )
        ..close();

      final bottomPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.bottomRight,
          end: Alignment.topLeft,
          colors: [
            const Color(0xFF3B1D7A).withValues(alpha: 0.40),
            const Color(0xFF1A0F38).withValues(alpha: 0.16),
            Colors.transparent,
          ],
          stops: const [0.0, 0.58, 1.0],
        ).createShader(Rect.fromLTWH(w * 0.2, h * 0.72, w * 0.8, h * 0.28));
      canvas.drawPath(bottomWave, bottomPaint);

      final bottomEdge = Path()
        ..moveTo(w * 0.24, h)
        ..cubicTo(
          w * 0.48,
          h * 0.91,
          w * 0.78,
          h * 0.87,
          w,
          h * 0.74,
        );
      final bottomEdgePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..shader = LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: [
            MiudoColors.violetGlow.withValues(alpha: 0.04),
            MiudoColors.violetGlow.withValues(alpha: 0.20),
          ],
        ).createShader(Rect.fromLTWH(w * 0.24, h * 0.74, w * 0.76, h * 0.26));
      canvas.drawPath(bottomEdge, bottomEdgePaint);
    } else {
      // Soft lavender-tinted waves for light mode consistency
      final topWave = Path()
        ..moveTo(0, 0)
        ..lineTo(w * 0.58, 0)
        ..cubicTo(w * 0.44, h * 0.10, w * 0.26, h * 0.15, 0, h * 0.22)
        ..close();

      final topPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            MiudoColors.emerald.withValues(alpha: 0.08),
            MiudoColors.violetGlow.withValues(alpha: 0.02),
            Colors.transparent,
          ],
        ).createShader(Rect.fromLTWH(0, 0, w * 0.6, h * 0.24));
      canvas.drawPath(topWave, topPaint);

      final bottomWave = Path()
        ..moveTo(w, h)
        ..lineTo(w * 0.30, h)
        ..cubicTo(w * 0.56, h * 0.92, w * 0.80, h * 0.88, w, h * 0.76)
        ..close();

      final bottomPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.bottomRight,
          end: Alignment.topLeft,
          colors: [
            MiudoColors.emerald.withValues(alpha: 0.07),
            Colors.transparent,
          ],
        ).createShader(Rect.fromLTWH(w * 0.3, h * 0.75, w * 0.7, h * 0.25));
      canvas.drawPath(bottomWave, bottomPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _AmbientWavesPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}
