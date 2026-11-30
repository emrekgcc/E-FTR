import 'dart:math';
import 'package:flutter/material.dart';
import 'theme.dart';

class ExerciseDiagram extends StatelessWidget {
  const ExerciseDiagram({super.key, required this.movement, this.height = 112});
  final String movement;
  final double height;
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Şematik hareket: başlangıç ve son pozisyon',
    child: SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(painter: _ExercisePainter(movement)),
    ),
  );
}

class _Pose {
  _Pose();
  Offset head = const Offset(50, 17), neck = const Offset(50, 29);
  Offset shoulderL = const Offset(37, 36), shoulderR = const Offset(63, 36);
  Offset elbowL = const Offset(32, 52), elbowR = const Offset(68, 52);
  Offset handL = const Offset(31, 66), handR = const Offset(69, 66);
  Offset hipL = const Offset(43, 62), hipR = const Offset(57, 62);
  Offset kneeL = const Offset(43, 77), kneeR = const Offset(57, 77);
  Offset footL = const Offset(41, 92), footR = const Offset(59, 92);
  double headAngle = 0;
}

class _ExercisePainter extends CustomPainter {
  _ExercisePainter(this.movement);
  final String movement;

  _Pose pose(bool end) {
    final p = _Pose();
    if (movement.startsWith('neck_') || movement == 'chin_retraction') {
      if (movement == 'neck_sidebend' && end) {
        p.head = const Offset(42, 19);
        p.headAngle = -.3;
      }
      if (['neck_flexion', 'neck_posterior'].contains(movement) && end) {
        p.head = const Offset(57, 22);
        p.headAngle = .55;
      }
      if (['neck_extension', 'neck_anterior'].contains(movement) && end) {
        p.head = const Offset(43, 20);
        p.headAngle = -.55;
      }
      if (movement == 'chin_retraction' && end) p.head = const Offset(45, 17);
    }
    if (movement == 'shoulder_forward') {
      p.shoulderR = const Offset(55, 36);
      p.elbowR = end ? const Offset(74, 37) : const Offset(61, 55);
      p.handR = end ? const Offset(93, 35) : const Offset(63, 72);
    }
    if (movement == 'shoulder_control') {
      p.elbowL = const Offset(26, 48);
      p.handL = const Offset(20, 35);
      p.elbowR = const Offset(74, 48);
      p.handR = const Offset(80, 35);
      if (end) {
        p.shoulderL = const Offset(40, 36);
        p.shoulderR = const Offset(60, 36);
      }
    }
    if (['bridge', 'gluteal_static'].contains(movement)) {
      p.head = const Offset(11, 73);
      p.neck = const Offset(22, 78);
      p.shoulderL = const Offset(27, 76);
      p.shoulderR = const Offset(28, 80);
      p.elbowL = const Offset(37, 83);
      p.handL = const Offset(48, 83);
      p.elbowR = const Offset(38, 85);
      p.handR = const Offset(49, 85);
      p.hipL = Offset(55, end && movement == 'bridge' ? 56 : 78);
      p.hipR = Offset(56, end && movement == 'bridge' ? 60 : 82);
      p.kneeL = Offset(74, movement == 'bridge' ? 56 : 81);
      p.kneeR = Offset(75, movement == 'bridge' ? 60 : 85);
      p.footL = const Offset(91, 85);
      p.footR = const Offset(92, 89);
      p.headAngle = -pi / 2;
    }
    if (movement == 'hip_abduction') {
      p.head = const Offset(12, 64);
      p.neck = const Offset(23, 70);
      p.shoulderL = const Offset(28, 73);
      p.shoulderR = const Offset(29, 68);
      p.elbowL = const Offset(21, 81);
      p.handL = const Offset(13, 78);
      p.elbowR = const Offset(39, 76);
      p.handR = const Offset(46, 82);
      p.hipL = const Offset(55, 75);
      p.hipR = const Offset(55, 69);
      p.kneeL = const Offset(73, 79);
      p.footL = const Offset(94, 81);
      p.kneeR = Offset(74, end ? 48 : 70);
      p.footR = Offset(92, end ? 33 : 71);
      p.headAngle = -pi / 2;
    }
    if (movement == 'hip_stretch') {
      p.head = Offset(end ? 40 : 51, end ? 25 : 20);
      p.neck = Offset(end ? 42 : 52, 34);
      p.shoulderL = Offset(end ? 35 : 44, 40);
      p.shoulderR = Offset(end ? 48 : 58, 40);
      p.elbowL = const Offset(34, 51);
      p.handL = const Offset(29, 61);
      p.elbowR = const Offset(50, 53);
      p.handR = const Offset(54, 64);
      p.hipL = Offset(end ? 40 : 48, 62);
      p.hipR = Offset(end ? 49 : 59, 63);
      p.kneeL = const Offset(26, 66);
      p.footL = const Offset(22, 88);
      p.kneeR = Offset(72, end ? 86 : 77);
      p.footR = const Offset(92, 89);
    }
    if (movement == 'single_leg' && end) {
      p.kneeR = const Offset(74, 65);
      p.footR = const Offset(72, 82);
      p.elbowL = const Offset(29, 46);
      p.handL = const Offset(17, 45);
    }
    return p;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final half = size.width / 2;
    for (final end in [false, true]) {
      canvas.save();
      final scale = min(half / 110, (size.height - 18) / 102);
      canvas.translate((end ? half : 0) + (half - 110 * scale) / 2, 0);
      canvas.scale(scale);
      final p = pose(end);
      final background = Paint()
        ..color = line
        ..strokeWidth = .7;
      canvas.drawLine(const Offset(8, 94), const Offset(102, 94), background);
      final body = Paint()
        ..color = const Color(0xff6f7b91)
        ..strokeWidth = 5.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      final highlight = Paint()
        ..color = accent
        ..strokeWidth = 5.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      void limb(List<Offset> points, bool active) {
        final path = Path()..moveTo(points.first.dx, points.first.dy);
        for (final point in points.skip(1)) {
          path.lineTo(point.dx, point.dy);
        }
        canvas.drawPath(path, active ? highlight : body);
      }

      final torso = Path()
        ..moveTo(p.shoulderL.dx, p.shoulderL.dy)
        ..lineTo(p.shoulderR.dx, p.shoulderR.dy)
        ..lineTo(p.hipR.dx, p.hipR.dy)
        ..lineTo(p.hipL.dx, p.hipL.dy)
        ..close();
      canvas.drawPath(torso, Paint()..color = const Color(0xffdbe1ed));
      canvas.drawPath(
        torso,
        Paint()
          ..color = const Color(0xff929db0)
          ..strokeWidth = 1.5
          ..style = PaintingStyle.stroke,
      );
      limb([p.neck, (p.shoulderL + p.shoulderR) / 2], false);
      limb([p.shoulderL, p.elbowL, p.handL], movement == 'shoulder_control');
      limb([p.shoulderR, p.elbowR, p.handR], movement.startsWith('shoulder'));
      limb([p.hipL, p.kneeL, p.footL], false);
      limb(
        [p.hipR, p.kneeR, p.footR],
        movement.startsWith('hip') ||
            movement == 'single_leg' ||
            movement == 'bridge',
      );
      limb([
        p.neck,
        p.head,
      ], movement.startsWith('neck') || movement == 'chin_retraction');
      canvas.save();
      canvas.translate(p.head.dx, p.head.dy);
      canvas.rotate(p.headAngle);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset.zero,
          width: movement == 'neck_rotation' && end ? 11 : 15,
          height: 17,
        ),
        Paint()..color = const Color(0xffe4c4aa),
      );
      final noseX = movement == 'neck_rotation' && end ? -8.0 : 8.0;
      canvas.drawLine(
        Offset(noseX * .55, -1),
        Offset(noseX, 1),
        Paint()
          ..color = const Color(0xffa78267)
          ..strokeWidth = 1.4
          ..strokeCap = StrokeCap.round,
      );
      canvas.restore();
      for (final point
          in movement.startsWith('neck') || movement == 'chin_retraction'
              ? [p.neck]
              : movement.startsWith('shoulder')
              ? [p.shoulderR]
              : [p.hipR]) {
        canvas.drawCircle(point, 4.2, Paint()..color = Colors.white);
        canvas.drawCircle(point, 2.5, Paint()..color = accent);
      }
      if (movement == 'gluteal_static') {
        canvas.drawCircle(
          p.hipR,
          end ? 10 : 6,
          Paint()..color = accent.withValues(alpha: .2),
        );
      }
      canvas.restore();
      final label = TextPainter(
        text: TextSpan(
          text: end ? 'Son' : 'Başlangıç',
          style: const TextStyle(
            fontFamily: 'Inter',
            color: muted,
            fontSize: 9,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      label.paint(
        canvas,
        Offset((end ? half : 0) + (half - label.width) / 2, size.height - 14),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ExercisePainter oldDelegate) =>
      oldDelegate.movement != movement;
}
