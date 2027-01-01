import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/reminder_calculator.dart';
import '../theme/addad_theme.dart';

/// The «عدّاد» mark: an odometer arc ending in a gold due-zone, with an oil
/// drop in the centre. Drawn in a 120×120 box, as in the identity file.
class AddadLogo extends StatelessWidget {
  const AddadLogo({
    super.key,
    this.size = 30,
    this.arcColor = AddadColors.petrol,
    this.dropColor = AddadColors.petrol,
    this.showGoldZone = true,
  });

  final double size;
  final Color arcColor;
  final Color dropColor;

  /// Dropped at small sizes, as the identity file asks.
  final bool showGoldZone;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _LogoPainter(
          arcColor: arcColor,
          dropColor: dropColor,
          showGoldZone: showGoldZone,
        ),
      ),
    );
  }
}

class _LogoPainter extends CustomPainter {
  _LogoPainter({
    required this.arcColor,
    required this.dropColor,
    required this.showGoldZone,
  });

  final Color arcColor;
  final Color dropColor;
  final bool showGoldZone;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 120;
    canvas.scale(s);
    final rect = Rect.fromCircle(center: const Offset(60, 60), radius: 46);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12
      ..strokeCap = StrokeCap.round;
    // 270° arc from bottom-left (135°) clockwise to bottom-right (45°).
    canvas.drawArc(rect, _rad(135), _rad(270), false, stroke..color = arcColor);
    if (showGoldZone) {
      canvas.drawArc(
          rect, _rad(-45), _rad(90), false, stroke..color = AddadColors.gold);
    }
    final drop = Path()
      ..moveTo(60, 40)
      ..cubicTo(60, 40, 45, 58, 45, 68)
      ..arcToPoint(const Offset(75, 68),
          radius: const Radius.circular(15), clockwise: false)
      ..cubicTo(75, 58, 60, 40, 60, 40)
      ..close();
    canvas.drawPath(drop, Paint()..color = dropColor);
  }

  @override
  bool shouldRepaint(_LogoPainter old) =>
      old.arcColor != arcColor ||
      old.dropColor != dropColor ||
      old.showGoldZone != showGoldZone;
}

double _rad(double deg) => deg * math.pi / 180;

/// Odometer arc: how much of the distance to the next oil change is used.
class OdometerGauge extends StatelessWidget {
  const OdometerGauge({
    super.key,
    required this.progress,
    required this.child,
    this.width = 132,
    this.height = 112,
  });

  /// 0 = just changed, 1 = due.
  final double progress;
  final Widget child;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = progress.clamp(0.0, 1.0);
    return Semantics(
      label: 'قُطع ${(p * 100).round()}٪ من مسافة التغيير',
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(painter: _GaugePainter(p)),
            ),
            Positioned(
              top: height * 0.27,
              left: width * 0.18,
              right: width * 0.18,
              bottom: height * 0.12,
              // Shrinks with large system text instead of overflowing.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.topCenter,
                child: child,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  _GaugePainter(this.progress);

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    // The design's viewBox is "10 8 100 92" around a r=46 circle at (60,60).
    final sx = size.width / 100;
    final sy = size.height / 92;
    canvas.scale(sx, sy);
    canvas.translate(-10, -8);
    final rect = Rect.fromCircle(center: const Offset(60, 60), radius: 46);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, _rad(135), _rad(270), false,
        stroke..color = const Color(0x29F3F6F5));
    if (progress > 0) {
      canvas.drawArc(rect, _rad(135), _rad(270 * progress), false,
          stroke..color = AddadColors.gold);
    }
  }

  @override
  bool shouldRepaint(_GaugePainter old) => old.progress != progress;
}

/// Status pill. Always a word, never colour alone (see the identity file).
class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.urgency});

  final ReminderUrgency urgency;

  @override
  Widget build(BuildContext context) {
    final (bg, fg, label) = switch (urgency) {
      ReminderUrgency.ok => (
          AddadColors.statusGoodBg,
          const Color(0xFF165E3A),
          'سليم'
        ),
      ReminderUrgency.soon => (
          AddadColors.statusSoonBg,
          AddadColors.statusSoonText,
          'اقترب الموعد'
        ),
      ReminderUrgency.overdue => (
          AddadColors.statusLateBg,
          const Color(0xFF9C1F18),
          'متأخر'
        ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: fg,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// Arabic day count. The noun agrees with the number's last two digits:
/// «يوم واحد»، «يومان»، «5 أيام»، «42 يوماً»، «100 يوم»، «110 أيام».
String arabicDays(int n) {
  final a = n.abs();
  if (a == 1) return 'يوم واحد';
  if (a == 2) return 'يومان';
  final r = a % 100;
  if (r >= 3 && r <= 10) return '$a أيام';
  if (r >= 11) return '$a يوماً';
  return '$a يوم';
}
