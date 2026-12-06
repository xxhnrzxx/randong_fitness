import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models.dart';

/// 圆环进度
class ProgressRing extends StatelessWidget {
  const ProgressRing({
    super.key,
    required this.progress,
    required this.size,
    this.stroke = 10,
    this.color,
    this.trackColor,
    this.child,
  });

  final double progress;
  final double size;
  final double stroke;
  final Color? color;
  final Color? trackColor;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: progress.clamp(0.0, 1.0)),
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _RingPainter(
            progress: v,
            stroke: stroke,
            color: color ?? cs.primary,
            track: trackColor ?? cs.surfaceContainerHighest,
          ),
          child: Center(child: child),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.progress, required this.stroke, required this.color, required this.track});

  final double progress;
  final double stroke;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final r = rect.deflate(stroke / 2);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(r, 0, math.pi * 2, false, base..color = track);
    if (progress > 0) {
      canvas.drawArc(r, -math.pi / 2, math.pi * 2 * progress, false, base..color = color);
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress || old.color != color || old.track != track || old.stroke != stroke;
}

/// 区块标题
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.action, this.onAction});

  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 12, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          ),
          if (action != null) TextButton(onPressed: onAction, child: Text(action!)),
        ],
      ),
    );
  }
}

/// 数值小卡片
class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.icon,
    required this.value,
    required this.unit,
    required this.label,
    this.color,
  });

  final IconData icon;
  final String value;
  final String unit;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final c = color ?? cs.primary;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: cs.surfaceContainerLow, borderRadius: BorderRadius.circular(18)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: c, size: 22),
          const SizedBox(height: 10),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: value,
                  style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
                TextSpan(
                  text: ' $unit',
                  style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                ),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(label, style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
        ],
      ),
    );
  }
}

/// 难度圆点
class LevelDots extends StatelessWidget {
  const LevelDots(this.level, {super.key, this.color = Colors.white});

  final int level;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(
        3,
        (i) => Container(
          width: 6,
          height: 6,
          margin: const EdgeInsets.only(right: 3),
          decoration: BoxDecoration(shape: BoxShape.circle, color: i < level ? color : color.withValues(alpha: 0.3)),
        ),
      ),
    );
  }
}

/// 训练计划卡片（大）
class PlanCard extends StatelessWidget {
  const PlanCard({super.key, required this.plan, required this.onTap, this.height = 150, this.badge});

  final WorkoutPlan plan;
  final VoidCallback onTap;
  final double height;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Material(
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        height: height,
        decoration: BoxDecoration(gradient: plan.gradient),
        child: InkWell(
          onTap: onTap,
          child: Stack(
            children: [
              Positioned(
                right: -18,
                bottom: -22,
                child: Icon(plan.category.icon, size: height * 0.85, color: Colors.white.withValues(alpha: 0.16)),
              ),
              Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        _Chip(plan.category.label),
                        if (badge != null) ...[const SizedBox(width: 6), _Chip(badge!)],
                      ],
                    ),
                    const Spacer(),
                    Text(
                      plan.name,
                      style: tt.titleLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w800),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Text(
                          '${plan.estimatedMinutes} 分钟 · ${plan.steps.length} 个动作 · ${plan.levelLabel}',
                          style: tt.bodySmall?.copyWith(color: Colors.white.withValues(alpha: 0.9)),
                        ),
                        const SizedBox(width: 6),
                        LevelDots(plan.level),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.22), borderRadius: BorderRadius.circular(20)),
      child: Text(
        text,
        style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// 一周柱状图（分钟）
class WeekBarChart extends StatelessWidget {
  const WeekBarChart({super.key, required this.minutes, required this.todayIndex, this.height = 150});

  /// 周一 ~ 周日
  final List<int> minutes;
  final int todayIndex;
  final double height;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final maxV = math.max(30, minutes.fold<int>(0, math.max));
    const labels = ['一', '二', '三', '四', '五', '六', '日'];
    return SizedBox(
      height: height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: List.generate(7, (i) {
          final v = minutes[i];
          final isToday = i == todayIndex;
          final barMax = height - 44;
          return Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text(
                  v > 0 ? '$v' : '',
                  style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                TweenAnimationBuilder<double>(
                  tween: Tween(end: v / maxV),
                  duration: const Duration(milliseconds: 500),
                  curve: Curves.easeOutCubic,
                  builder: (context, t, _) => Container(
                    width: 22,
                    height: math.max(6, barMax * t),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      color: v == 0
                          ? cs.surfaceContainerHighest
                          : isToday
                          ? cs.primary
                          : cs.primary.withValues(alpha: 0.45),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  labels[i],
                  style: tt.labelMedium?.copyWith(
                    color: isToday ? cs.primary : cs.onSurfaceVariant,
                    fontWeight: isToday ? FontWeight.w800 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          );
        }),
      ),
    );
  }
}

/// 折线图（体重趋势）
class LineChart extends StatelessWidget {
  const LineChart({super.key, required this.values, required this.labels, this.height = 160, this.unit = ''});

  final List<double> values;
  final List<String> labels;
  final double height;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return SizedBox(
      height: height,
      child: CustomPaint(
        painter: _LinePainter(
          values: values,
          labels: labels,
          line: cs.primary,
          grid: cs.outlineVariant.withValues(alpha: 0.5),
          labelStyle: tt.labelSmall!.copyWith(color: cs.onSurfaceVariant),
          valueStyle: tt.labelSmall!.copyWith(color: cs.onSurface, fontWeight: FontWeight.w700),
          dotFill: cs.surface,
          unit: unit,
        ),
        size: Size.infinite,
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter({
    required this.values,
    required this.labels,
    required this.line,
    required this.grid,
    required this.labelStyle,
    required this.valueStyle,
    required this.dotFill,
    required this.unit,
  });

  final List<double> values;
  final List<String> labels;
  final Color line;
  final Color grid;
  final TextStyle labelStyle;
  final TextStyle valueStyle;
  final Color dotFill;
  final String unit;

  void _text(Canvas c, String s, TextStyle st, Offset center) {
    final tp = TextPainter(
      text: TextSpan(text: s, style: st),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, center - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    const top = 22.0, bottom = 22.0, side = 18.0;
    final h = size.height - top - bottom;
    final w = size.width - side * 2;
    var minV = values.reduce(math.min);
    var maxV = values.reduce(math.max);
    if (maxV - minV < 1) {
      minV -= 0.5;
      maxV += 0.5;
    }
    final pad = (maxV - minV) * 0.15;
    minV -= pad;
    maxV += pad;

    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (var i = 0; i < 3; i++) {
      final y = top + h * i / 2;
      canvas.drawLine(Offset(side, y), Offset(size.width - side, y), gridPaint);
    }

    Offset pt(int i) {
      final x = values.length == 1 ? size.width / 2 : side + w * i / (values.length - 1);
      final y = top + h * (1 - (values[i] - minV) / (maxV - minV));
      return Offset(x, y);
    }

    final path = Path()..moveTo(pt(0).dx, pt(0).dy);
    for (var i = 1; i < values.length; i++) {
      final p0 = pt(i - 1), p1 = pt(i);
      final cx = (p0.dx + p1.dx) / 2;
      path.cubicTo(cx, p0.dy, cx, p1.dy, p1.dx, p1.dy);
    }

    if (values.length > 1) {
      final fill = Path.from(path)
        ..lineTo(pt(values.length - 1).dx, top + h)
        ..lineTo(pt(0).dx, top + h)
        ..close();
      canvas.drawPath(
        fill,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [line.withValues(alpha: 0.28), line.withValues(alpha: 0)],
          ).createShader(Rect.fromLTWH(0, top, size.width, h)),
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = line
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round,
      );
    }

    // 标签间隔，避免拥挤
    final step = math.max(1, (values.length / 6).ceil());
    for (var i = 0; i < values.length; i++) {
      final p = pt(i);
      canvas.drawCircle(p, 5, Paint()..color = line);
      canvas.drawCircle(p, 2.5, Paint()..color = dotFill);
      final isLast = i == values.length - 1;
      if (i % step == 0 || isLast) {
        _text(canvas, labels[i], labelStyle, Offset(p.dx, size.height - bottom / 2));
        _text(canvas, values[i].toStringAsFixed(1), valueStyle, Offset(p.dx, p.dy - 13));
      }
    }
  }

  @override
  bool shouldRepaint(_LinePainter old) => old.values != values || old.line != line;
}

/// 空状态
class EmptyHint extends StatelessWidget {
  const EmptyHint({super.key, required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28),
      child: Column(
        children: [
          Icon(icon, size: 44, color: cs.outline),
          const SizedBox(height: 10),
          Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(color: cs.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
