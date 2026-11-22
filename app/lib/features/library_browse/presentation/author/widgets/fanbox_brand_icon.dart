import 'package:flutter/material.dart';

/// First-party FANBOX glyph (Simple Icons has no FANBOX entry).
///
/// Solid F letterform sized for chip leading, matching Icon theme color.
class FanboxBrandIcon extends StatelessWidget {
  const FanboxBrandIcon({super.key, this.size = 16, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final Color resolved = color ??
        IconTheme.of(context).color ??
        DefaultTextStyle.of(context).style.color ??
        Colors.black;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _FanboxBrandPainter(color: resolved),
      ),
    );
  }
}

class _FanboxBrandPainter extends CustomPainter {
  const _FanboxBrandPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    final double s = size.shortestSide;
    // Blocky F mark: stem + top bar + mid bar.
    final Path f = Path()
      ..addRect(Rect.fromLTWH(s * 0.28, s * 0.18, s * 0.18, s * 0.64))
      ..addRect(Rect.fromLTWH(s * 0.28, s * 0.18, s * 0.46, s * 0.16))
      ..addRect(Rect.fromLTWH(s * 0.28, s * 0.42, s * 0.36, s * 0.14));
    canvas.drawPath(f, paint);
  }

  @override
  bool shouldRepaint(covariant _FanboxBrandPainter oldDelegate) =>
      oldDelegate.color != color;
}
