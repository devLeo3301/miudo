import 'package:flutter/material.dart';

import '../theme/miudo_theme.dart';

/// Visual mood states for the MiudoBot assistant avatar.
enum MiudoBotState { idle, thinking, done }

/// Modern minimalist vector avatar for MiudoBot, aligned with the
/// "Grafite & Índigo v2" / "Grão & Equilíbrio" visual system.
class MiudoBotAvatar extends StatefulWidget {
  const MiudoBotAvatar({
    super.key,
    this.size = 40,
    this.state = MiudoBotState.idle,
  });

  final double size;
  final MiudoBotState state;

  @override
  State<MiudoBotAvatar> createState() => _MiudoBotAvatarState();
}

class _MiudoBotAvatarState extends State<MiudoBotAvatar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    if (widget.state == MiudoBotState.thinking) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant MiudoBotAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.state == MiudoBotState.thinking) {
      if (!_pulse.isAnimating) {
        _pulse.repeat(reverse: true);
      }
    } else {
      _pulse.stop();
      _pulse.value = 0;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fgColor = isDark ? MiudoColors.onEmeraldDark : Colors.white;
    final badgeColor = isDark
        ? const Color(0xFF5EEAD4)
        : const Color(0xFF0F766E);
    final badgeIconColor = isDark ? MiudoColors.obsidian : Colors.white;
    final radius = widget.size * 0.30;

    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(radius),
              gradient: isDark
                  ? null
                  : const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color(0xFF4338CA),
                        MiudoColors.emeraldDeep,
                      ],
                    ),
              color: isDark ? MiudoColors.emeraldBright : null,
            ),
            child: AnimatedBuilder(
              animation: _pulse,
              builder: (context, _) {
                return CustomPaint(
                  painter: _MiudoBotFacePainter(
                    color: fgColor,
                    thinkingProgress: widget.state == MiudoBotState.thinking
                        ? _pulse.value
                        : 0,
                  ),
                );
              },
            ),
          ),
          if (widget.state == MiudoBotState.done)
            Positioned(
              right: -2,
              bottom: -2,
              child: Container(
                width: widget.size * 0.38,
                height: widget.size * 0.38,
                decoration: BoxDecoration(
                  color: badgeColor,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isDark
                        ? MiudoColors.cardDark
                        : MiudoColors.cardLight,
                    width: 2,
                  ),
                ),
                child: Icon(
                  Icons.check_rounded,
                  size: widget.size * 0.22,
                  color: badgeIconColor,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MiudoBotFacePainter extends CustomPainter {
  const _MiudoBotFacePainter({
    required this.color,
    required this.thinkingProgress,
  });

  final Color color;
  final double thinkingProgress;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final visorPaint = Paint()
      ..color = color.withValues(alpha: 0.16)
      ..style = PaintingStyle.fill;

    final visorRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(w * 0.50, h * 0.52),
        width: w * 0.68,
        height: h * 0.44,
      ),
      Radius.circular(w * 0.16),
    );
    canvas.drawRRect(visorRect, visorPaint);

    final eyeScaleY = 1.0 - (thinkingProgress * 0.35);
    final eyeHeight = h * 0.17 * eyeScaleY;
    final eyeWidth = w * 0.11;
    final eyePaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    // Left and right capsule eyes
    for (final cx in [w * 0.36, w * 0.64]) {
      final eye = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(cx, h * 0.52),
          width: eyeWidth,
          height: eyeHeight,
        ),
        Radius.circular(eyeWidth / 2),
      );
      canvas.drawRRect(eye, eyePaint);
    }

    // Subtle antenna / listening spark dot at the top center
    final dotOpacity = thinkingProgress > 0
        ? 0.55 + (0.45 * thinkingProgress)
        : 0.9;
    final dotPaint = Paint()
      ..color = color.withValues(alpha: dotOpacity)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(w * 0.50, h * 0.21), w * 0.052, dotPaint);
  }

  @override
  bool shouldRepaint(covariant _MiudoBotFacePainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.thinkingProgress != thinkingProgress;
}
