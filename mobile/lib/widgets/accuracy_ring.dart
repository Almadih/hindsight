import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Accuracy as a ring with the value in the middle (port of AccuracyRing in SummaryCard.tsx).
class AccuracyRing extends StatelessWidget {
  const AccuracyRing({super.key, required this.value, required this.light, this.size = 64, this.winner = false, this.trackColor});
  final double? value;
  final bool light;
  final double size;
  final bool winner;
  final Color? trackColor;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Accuracy',
        value: value == null ? 'not available' : '${value!.toStringAsFixed(1)} percent',
        child: ExcludeSemantics(
          child: SizedBox.square(
            dimension: size,
            child: CustomPaint(
              painter: _RingPainter((value ?? 0) / 100, light ? kLight : kMuted, trackColor ?? kRaisedDark, winner),
              child: Center(
                child: Padding(
                  padding: EdgeInsets.all(size * 0.16),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      value?.toStringAsFixed(1) ?? '-',
                      maxLines: 1,
                      style: TextStyle(fontSize: size * 0.26, fontWeight: FontWeight.w800, fontFeatures: const [FontFeature.tabularFigures()]),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.frac, this.color, this.trackColor, this.winner);
  final double frac;
  final Color color;
  final Color trackColor;
  final bool winner;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 4.5;
    const outerGap = 3.5;
    final center = size.center(Offset.zero);
    if (winner) {
      canvas.drawCircle(
        center,
        size.shortestSide / 2 - 1.0,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = kGreen.withValues(alpha: 0.85),
      );
    }
    // Always a circle: square on the shorter side, even if the parent hands us a non-square box.
    final r = Rect.fromCircle(center: center, radius: size.shortestSide / 2 - outerGap - stroke / 2);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(r, 0, 2 * math.pi, false, p..color = trackColor);
    canvas.drawArc(r, -math.pi / 2, 2 * math.pi * frac, false, p..color = color);
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.frac != frac || o.color != color || o.trackColor != trackColor || o.winner != winner;
}
