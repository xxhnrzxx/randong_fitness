import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../gym_models.dart';

// 肢段长度（身高约 1.0）
const _ls = 0.25, _lt = 0.25, _lto = 0.30, _la = 0.17, _lf = 0.15, _headR = 0.065;

Offset _v(double deg, double len) => Offset(math.cos(deg * math.pi / 180) * len, math.sin(deg * math.pi / 180) * len);

/// 正运动学：根据姿势角度计算各关节坐标（y 向上）
Map<J, Offset> solvePose(ExerciseAnim anim, Pose p) {
  if (anim.front) return _solveFront(p);
  late Offset ankle, knee, hip, neck, elbow, wrist;
  switch (anim.root) {
    case Root.feet:
      ankle = Offset(0, p.lift);
      knee = ankle + _v(p.shin, _ls);
      hip = knee + _v(p.thigh, _lt);
      neck = hip + _v(p.torso, _lto);
      elbow = neck + _v(p.arm, _la * p.armLen);
      wrist = elbow + _v(p.fore, _lf);
    case Root.hip:
      hip = Offset.zero;
      knee = hip - _v(p.thigh, _lt);
      ankle = knee - _v(p.shin, _ls);
      neck = hip + _v(p.torso, _lto);
      elbow = neck + _v(p.arm, _la * p.armLen);
      wrist = elbow + _v(p.fore, _lf);
    case Root.hands:
      wrist = Offset.zero;
      elbow = wrist - _v(p.fore, _lf);
      neck = elbow - _v(p.arm, _la * p.armLen);
      hip = neck - _v(p.torso, _lto);
      knee = hip - _v(p.thigh, _lt);
      ankle = knee - _v(p.shin, _ls);
  }
  final kneeF = hip - _v(p.thighF ?? p.thigh, _lt);
  final ankleF = kneeF - _v(p.shinF ?? p.shin, _ls);
  final elbowF = neck + _v(p.armF ?? p.arm, _la * p.armLen);
  final wristF = elbowF + _v(p.foreF ?? p.fore, _lf);
  final toe = anim.root == Root.feet && p.lift > 0 ? const Offset(0.09, 0) : ankle + _v(p.shin - 90, 0.09);
  return {
    J.ankle: ankle,
    J.knee: knee,
    J.hip: hip,
    J.neck: neck,
    J.head: neck + _v(p.torso, 0.1),
    J.elbow: elbow,
    J.wrist: wrist,
    J.kneeF: kneeF,
    J.ankleF: ankleF,
    J.elbowF: elbowF,
    J.wristF: wristF,
    J.toe: toe,
  };
}

/// 正面视角：只有手臂运动，左右对称。近侧 = 画面右侧手臂，远侧 = 左侧（镜像）
Map<J, Offset> _solveFront(Pose p) {
  const neck = Offset(0, 0.8);
  const shoulderR = Offset(0.11, 0.77);
  const shoulderL = Offset(-0.11, 0.77);
  // armLen < 1：手臂向前伸（夹胸），正面看大臂变短
  final elbow = shoulderR + _v(p.arm, _la * p.armLen);
  final wrist = elbow + _v(p.fore, _lf);
  final elbowF = shoulderL + _v(180 - p.arm, _la * p.armLen);
  final wristF = elbowF + _v(180 - p.fore, _lf);
  return {
    J.neck: neck,
    J.head: const Offset(0, 0.9),
    J.hip: const Offset(0, 0.5),
    J.elbow: elbow,
    J.wrist: wrist,
    J.elbowF: elbowF,
    J.wristF: wristF,
    J.knee: const Offset(0.075, 0.25),
    J.kneeF: const Offset(-0.075, 0.25),
    J.ankle: const Offset(0.08, 0),
    J.ankleF: const Offset(-0.08, 0),
    J.toe: const Offset(0.1, 0),
  };
}

/// 0~1 的循环进度 → 动作插值 t 与当前阶段
(double t, bool toB) _phase(double c) {
  double ease(double x) => Curves.easeInOut.transform(x.clamp(0.0, 1.0));
  if (c < 0.12) return (0, true);
  if (c < 0.48) return (ease((c - 0.12) / 0.36), true);
  if (c < 0.60) return (1, false);
  if (c < 0.96) return (1 - ease((c - 0.60) / 0.36), false);
  return (0, true);
}

/// 动作示范动画
class PoseView extends StatefulWidget {
  const PoseView({
    super.key,
    required this.exercise,
    this.height = 220,
    this.playing = true,
    this.showLabel = true,
    this.staticT = 1,
    this.accent,
  });

  final GymExercise exercise;
  final double height;
  final bool playing;
  final bool showLabel;

  /// 不播放时显示的帧（0 = 起始，1 = 终点）
  final double staticT;
  final Color? accent;

  @override
  State<PoseView> createState() => _PoseViewState();
}

class _PoseViewState extends State<PoseView> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 3600));

  @override
  void initState() {
    super.initState();
    if (widget.playing) _c.repeat();
  }

  @override
  void didUpdateWidget(PoseView old) {
    super.didUpdateWidget(old);
    if (widget.playing && !_c.isAnimating) {
      _c.repeat();
    } else if (!widget.playing && _c.isAnimating) {
      _c.stop();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ex = widget.exercise;
    final accent = widget.accent ?? cs.primary;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final (t, toB) = widget.playing ? _phase(_c.value) : (widget.staticT, true);
        final label = toB ? ex.anim.toB : ex.anim.toA;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: widget.height,
              width: double.infinity,
              child: CustomPaint(
                painter: _PosePainter(
                  exercise: ex,
                  t: t,
                  body: cs.onSurface,
                  equipment: cs.outline,
                  accent: accent,
                  floor: cs.outlineVariant,
                ),
              ),
            ),
            if (widget.showLabel && label.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: Container(
                    key: ValueKey(label),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      label,
                      style: TextStyle(color: accent, fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _PosePainter extends CustomPainter {
  _PosePainter({
    required this.exercise,
    required this.t,
    required this.body,
    required this.equipment,
    required this.accent,
    required this.floor,
  });

  final GymExercise exercise;
  final double t;
  final Color body, equipment, accent, floor;

  ExerciseAnim get anim => exercise.anim;

  /// 所有帧 + 道具的包围盒，保证动画过程中不跳动
  Rect _bounds() {
    final pts = <Offset>[];
    for (var i = 0; i <= 8; i++) {
      final j = solvePose(anim, Pose.lerp(anim.a, anim.b, i / 8));
      pts.addAll(j.values);
      for (final p in anim.props) {
        if (p.kind == PropKind.plate && p.joint != null) {
          final c = j[p.joint]!;
          pts.addAll([c + const Offset(0.1, 0.1), c - const Offset(0.1, 0.1)]);
        }
      }
    }
    pts.add(solvePose(anim, anim.a)[J.head]! + const Offset(0, _headR));
    pts.add(solvePose(anim, anim.b)[J.head]! + const Offset(0, _headR));
    for (final p in anim.props) {
      if (p.a != null) pts.add(p.a!);
      if (p.b != null) pts.add(p.b!);
      if (anim.front && p.kind == PropKind.cable) pts.add(Offset(-p.a!.dx, p.a!.dy));
    }
    var r = Rect.fromPoints(pts.first, pts.first);
    for (final p in pts) {
      r = r.expandToInclude(Rect.fromPoints(p, p));
    }
    return r.inflate(0.07);
  }

  double _floorY() {
    var y = double.infinity;
    for (var i = 0; i <= 8; i++) {
      final j = solvePose(anim, Pose.lerp(anim.a, anim.b, i / 8));
      y = [y, j[J.ankle]!.dy, j[J.ankleF]!.dy, j[J.toe]!.dy].reduce(math.min);
    }
    return y;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final b = _bounds();
    final scale = math.min(size.width / b.width, size.height / b.height);
    final dx = (size.width - b.width * scale) / 2;
    final dy = (size.height - b.height * scale) / 2;
    Offset map(Offset p) => Offset(dx + (p.dx - b.left) * scale, dy + (b.bottom - p.dy) * scale);

    final pose = Pose.lerp(anim.a, anim.b, t);
    final j = solvePose(anim, pose);
    final w = 0.045 * scale;

    final limb = Paint()
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final farLimb = Paint()
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke
      ..color = body.withValues(alpha: 0.28);
    final eq = Paint()
      ..color = equipment
      ..strokeCap = StrokeCap.round;

    // 地面
    if (anim.floor) {
      final fy = map(Offset(0, _floorY())).dy + w / 2;
      canvas.drawLine(
        Offset(size.width * 0.04, fy),
        Offset(size.width * 0.96, fy),
        Paint()
          ..color = floor
          ..strokeWidth = 2,
      );
    }

    // 固定道具（画在人物后面）
    for (final p in anim.props) {
      switch (p.kind) {
        case PropKind.bench:
          final r = Rect.fromPoints(map(p.a!), map(p.b!));
          canvas.drawRRect(
            RRect.fromRectAndRadius(r, Radius.circular(w * 0.4)),
            Paint()..color = equipment.withValues(alpha: 0.35),
          );
        case PropKind.pad:
          canvas.drawLine(
            map(p.a!),
            map(p.b!),
            eq
              ..strokeWidth = w * 1.3
              ..color = equipment.withValues(alpha: 0.45),
          );
        case PropKind.bar:
          final c = map(p.a!);
          canvas.drawLine(
            c + Offset(-w * 3, 0),
            c + Offset(w * 3, 0),
            eq
              ..strokeWidth = w * 0.5
              ..color = equipment,
          );
          canvas.drawCircle(c, w * 0.45, Paint()..color = equipment);
        case PropKind.cable:
          // 正面视角：左右两根绳索对称
          final pairs = [(j[p.joint]!, p.a!), if (anim.front) (j[J.wristF]!, Offset(-p.a!.dx, p.a!.dy))];
          for (final (from, anchor) in pairs) {
            canvas.drawLine(
              map(from),
              map(anchor),
              Paint()
                ..color = equipment
                ..strokeWidth = 1.5,
            );
            canvas.drawCircle(map(anchor), w * 0.5, Paint()..color = equipment);
          }
        default:
          break;
      }
    }

    void seg(Paint paint, J a, J b) => canvas.drawLine(map(j[a]!), map(j[b]!), paint);

    if (anim.front) {
      _paintFront(canvas, j, map, limb, w);
    } else {
      // 远侧肢体
      seg(farLimb, J.hip, J.kneeF);
      seg(farLimb, J.kneeF, J.ankleF);
      seg(farLimb, J.neck, J.elbowF);
      seg(farLimb, J.elbowF, J.wristF);
      // 近侧
      limb.color = body;
      seg(limb, J.ankle, J.knee);
      seg(limb, J.knee, J.hip);
      seg(limb, J.hip, J.neck);
      seg(limb..strokeWidth = w * 0.7, J.ankle, J.toe);
      limb.strokeWidth = w;
      canvas.drawCircle(map(j[J.head]!), _headR * scale, Paint()..color = body);
    }

    // 目标肌肉高亮（画在躯干上、手臂下）
    for (final m in exercise.secondary) {
      _muscle(canvas, m, j, pose, map, scale, accent.withValues(alpha: 0.35));
    }
    for (final m in exercise.primary) {
      _muscle(canvas, m, j, pose, map, scale, accent.withValues(alpha: 0.85));
    }

    if (!anim.front) {
      seg(limb, J.neck, J.elbow);
      seg(limb, J.elbow, J.wrist);
    }

    // 挂在关节上的道具
    for (final p in anim.props) {
      if (p.joint == null) continue;
      final c = map(j[p.joint]!);
      final targets = anim.front && (p.kind == PropKind.dumbbell || p.kind == PropKind.handle)
          ? [c, map(j[J.wristF]!)]
          : [c];
      for (final c in targets) {
        switch (p.kind) {
          case PropKind.plate:
            canvas.drawCircle(c, 0.095 * scale, Paint()..color = equipment);
            canvas.drawCircle(c, 0.03 * scale, Paint()..color = body.withValues(alpha: 0.6));
          case PropKind.dumbbell:
            canvas.drawRRect(
              RRect.fromRectAndRadius(
                Rect.fromCenter(center: c, width: 0.11 * scale, height: 0.055 * scale),
                Radius.circular(0.015 * scale),
              ),
              Paint()..color = equipment,
            );
          case PropKind.handle:
            canvas.drawCircle(c, 0.028 * scale, Paint()..color = equipment);
          case PropKind.roller:
            canvas.drawCircle(c + Offset(0, -0.0 * scale), 0.04 * scale, Paint()..color = equipment);
          case PropKind.platform:
            final d = _v(p.angle, 0.12);
            canvas.drawLine(
              map(j[p.joint]! + d),
              map(j[p.joint]! - d),
              eq
                ..strokeWidth = w * 0.8
                ..color = equipment,
            );
          default:
            break;
        }
      }
    }
  }

  void _paintFront(Canvas canvas, Map<J, Offset> j, Offset Function(Offset) map, Paint limb, double w) {
    limb.color = body;
    final sR = map(const Offset(0.11, 0.77)), sL = map(const Offset(-0.11, 0.77));
    final hR = map(const Offset(0.07, 0.5)), hL = map(const Offset(-0.07, 0.5));
    // 躯干
    final torso = Path()
      ..moveTo(sL.dx, sL.dy)
      ..lineTo(sR.dx, sR.dy)
      ..lineTo(hR.dx, hR.dy)
      ..lineTo(hL.dx, hL.dy)
      ..close();
    canvas.drawPath(torso, Paint()..color = body);
    canvas.drawPath(
      torso,
      Paint()
        ..color = body
        ..style = PaintingStyle.stroke
        ..strokeWidth = w
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawLine(hR, map(j[J.knee]!), limb);
    canvas.drawLine(map(j[J.knee]!), map(j[J.ankle]!), limb);
    canvas.drawLine(hL, map(j[J.kneeF]!), limb);
    canvas.drawLine(map(j[J.kneeF]!), map(j[J.ankleF]!), limb);
    canvas.drawCircle(
      map(j[J.head]!),
      _headR * (map(const Offset(1, 0)).dx - map(Offset.zero).dx),
      Paint()..color = body,
    );
    canvas.drawLine(sR, map(j[J.elbow]!), limb);
    canvas.drawLine(map(j[J.elbow]!), map(j[J.wrist]!), limb);
    canvas.drawLine(sL, map(j[J.elbowF]!), limb);
    canvas.drawLine(map(j[J.elbowF]!), map(j[J.wristF]!), limb);
  }

  /// 在肢段上画一个椭圆表示肌肉
  void _muscle(
    Canvas canvas,
    Muscle m,
    Map<J, Offset> j,
    Pose p,
    Offset Function(Offset) map,
    double scale,
    Color color,
  ) {
    final paint = Paint()..color = color;

    void blob(Offset from, Offset to, double t, double normalDeg, double off, double rx, double ry) {
      final center = Offset.lerp(from, to, t)! + _v(normalDeg, off);
      final c = map(center);
      final d = to - from;
      final angle = -math.atan2(d.dy, d.dx); // 画布 y 轴向下
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(angle);
      canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: rx * 2 * scale, height: ry * 2 * scale), paint);
      canvas.restore();
    }

    if (anim.front) {
      const sR = Offset(0.11, 0.77), sL = Offset(-0.11, 0.77);
      switch (m) {
        case Muscle.shoulders:
          canvas.drawCircle(map(sR + const Offset(0.015, 0)), 0.05 * scale, paint);
          canvas.drawCircle(map(sL - const Offset(0.015, 0)), 0.05 * scale, paint);
        case Muscle.triceps || Muscle.biceps:
          blob(sR, j[J.elbow]!, 0.5, 0, 0, 0.07, 0.03);
          blob(sL, j[J.elbowF]!, 0.5, 0, 0, 0.07, 0.03);
        case Muscle.chest:
          canvas.drawOval(
            Rect.fromCenter(center: map(const Offset(0, 0.71)), width: 0.17 * scale, height: 0.07 * scale),
            paint,
          );
        case Muscle.core:
          canvas.drawOval(
            Rect.fromCenter(center: map(const Offset(0, 0.6)), width: 0.1 * scale, height: 0.13 * scale),
            paint,
          );
        default:
          break;
      }
      return;
    }

    final hip = j[J.hip]!, neck = j[J.neck]!, knee = j[J.knee]!, ankle = j[J.ankle]!;
    final elbow = j[J.elbow]!;
    switch (m) {
      case Muscle.chest:
        blob(hip, neck, 0.78, p.torso - 90, 0.035, 0.07, 0.035);
      case Muscle.back:
        blob(hip, neck, 0.62, p.torso + 90, 0.035, 0.11, 0.035);
      case Muscle.core:
        blob(hip, neck, 0.35, p.torso - 90, 0.03, 0.08, 0.03);
      case Muscle.glutes:
        blob(hip, neck, 0.0, p.torso + 90, 0.04, 0.05, 0.045);
      case Muscle.shoulders:
        canvas.drawCircle(map(neck + _v(p.arm, 0.035)), 0.045 * scale, paint);
      case Muscle.biceps:
        blob(neck, elbow, 0.55, p.arm + 90, 0.018, 0.06, 0.026);
      case Muscle.triceps:
        blob(neck, elbow, 0.55, p.arm - 90, 0.018, 0.06, 0.026);
      case Muscle.quads:
        blob(knee, hip, 0.5, p.thigh - 90, 0.028, 0.09, 0.032);
      case Muscle.hamstrings:
        blob(knee, hip, 0.5, p.thigh + 90, 0.028, 0.09, 0.03);
      case Muscle.calves:
        blob(ankle, knee, 0.62, p.shin + 90, 0.022, 0.06, 0.026);
    }
  }

  @override
  bool shouldRepaint(_PosePainter old) =>
      old.t != t || old.exercise != exercise || old.accent != accent || old.body != body;
}
