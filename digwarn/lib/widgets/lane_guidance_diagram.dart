import 'package:flutter/material.dart';
import '../models/clearlane_models.dart';
import '../theme/app_colors.dart';

class LaneGuidanceDiagram extends StatelessWidget {
  const LaneGuidanceDiagram({
    super.key,
    required this.trafficSide,
    this.height = 96,
    this.dark = true,
  });

  final TrafficSide trafficSide;
  final double height;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final isLeft = trafficSide == TrafficSide.leftHand;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: Stack(
          children: [
            CustomPaint(
              size: Size.infinite,
              painter: _LaneClearPainter(
                moveLeft: isLeft,
                dark: dark,
              ),
            ),
            Positioned(
              left: isLeft ? 10 : null,
              right: isLeft ? null : 10,
              top: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  isLeft ? '← MOVE LEFT' : 'MOVE RIGHT →',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LaneClearPainter extends CustomPainter {
  _LaneClearPainter({required this.moveLeft, required this.dark});

  final bool moveLeft;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final outerBg = dark ? const Color(0xFF141E30) : const Color(0xFFE2E8F0);
    final roadColor = dark ? const Color(0xFF233247) : const Color(0xFFCBD5E1);
    final shoulderColor =
        dark ? const Color(0xFF1B3A4B) : const Color(0xFFBFDBFE);

    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = outerBg);

    final roadLeft = w * 0.20;
    final roadRight = w * 0.80;
    canvas.drawRect(
      Rect.fromLTRB(roadLeft, 0, roadRight, h),
      Paint()..color = roadColor,
    );

    // Shoulder strip on target clear side
    final shoulderRect = moveLeft
        ? Rect.fromLTRB(w * 0.08, 0, roadLeft - 3, h)
        : Rect.fromLTRB(roadRight + 3, 0, w * 0.92, h);
    canvas.drawRect(shoulderRect, Paint()..color = shoulderColor);

    // Solid edge line
    final edgeX = moveLeft ? roadLeft - 1.5 : roadRight + 1.5;
    canvas.drawLine(
      Offset(edgeX, 0),
      Offset(edgeX, h),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.9)
        ..strokeWidth = 2.5,
    );

    // Dashed center line
    final centerX = (roadLeft + roadRight) / 2;
    final dashPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.72)
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    double y = 4;
    while (y < h) {
      canvas.drawLine(
        Offset(centerX, y),
        Offset(centerX, (y + 9).clamp(0, h)),
        dashPaint,
      );
      y += 17;
    }

    // Car ("YOU") & ambulance positions
    final youX = moveLeft
        ? roadLeft + (roadRight - roadLeft) * 0.30
        : roadLeft + (roadRight - roadLeft) * 0.70;
    final youY = h * 0.36;

    final ambX = youX;
    final ambY = h * 0.78;

    // Pull-over arrow curve
    final targetX = moveLeft ? w * 0.13 : w * 0.87;
    final path = Path()
      ..moveTo(youX + (moveLeft ? -11 : 11), youY)
      ..quadraticBezierTo(
        moveLeft ? roadLeft : roadRight,
        youY - 8,
        targetX,
        youY - 10,
      );
    for (final metric in path.computeMetrics()) {
      double d = 0;
      while (d < metric.length) {
        final next = (d + 5).clamp(0, metric.length).toDouble();
        canvas.drawPath(
          metric.extractPath(d, next),
          Paint()
            ..color = AppColors.clGreen
            ..strokeWidth = 2.6
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round,
        );
        d += 9;
      }
    }

    // Ambulance halo + red rounded marker
    canvas.drawCircle(
      Offset(ambX, ambY),
      20,
      Paint()..color = AppColors.clRed.withValues(alpha: 0.25),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(ambX, ambY), width: 22, height: 28),
        const Radius.circular(5),
      ),
      Paint()..color = AppColors.clRed,
    );
    final crossPaint = Paint()
      ..color = Colors.white
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.square;
    canvas.drawLine(Offset(ambX - 5, ambY), Offset(ambX + 5, ambY), crossPaint);
    canvas.drawLine(Offset(ambX, ambY - 5), Offset(ambX, ambY + 5), crossPaint);

    // YOU car marker
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(youX, youY), width: 24, height: 30),
        const Radius.circular(6),
      ),
      Paint()..color = AppColors.darkBlueDot,
    );
    final tp = TextPainter(
      text: const TextSpan(
        text: 'YOU',
        style: TextStyle(
          color: Colors.white,
          fontSize: 8,
          fontWeight: FontWeight.w800,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(youX - tp.width / 2, youY - tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant _LaneClearPainter oldDelegate) =>
      oldDelegate.moveLeft != moveLeft || oldDelegate.dark != dark;
}
