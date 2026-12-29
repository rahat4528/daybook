import 'dart:math';

import 'package:flutter/material.dart';

import '../../core/design/app_tokens.dart';
import '../../domain/models/life_area.dart';

/// Monochrome Black / White / Lime radar chart for Life Areas.
///
/// Design rules strictly enforced:
/// - Solid lime (#B6FF00) polygon = Current Week
/// - Dashed gray (#A3A3A3) polygon = 4-Week Average
/// - Dotted (#262626) spoke = No target set (excluded from Balance Index)
/// - Every spoke exposes a TalkBack [Semantics] node with value, target,
///   "≈ estimated" note (when applicable), percent, and 4-week average.
class BalanceWheel extends StatelessWidget {
  final List<AreaSpokeMetric> spokes;
  final String? selectedAreaId;
  final ValueChanged<AreaSpokeMetric> onSpokeTap;
  final bool isBangla;
  final double size;

  const BalanceWheel({
    super.key,
    required this.spokes,
    this.selectedAreaId,
    required this.onSpokeTap,
    this.isBangla = false,
    this.size = 290,
  });

  @override
  Widget build(BuildContext context) {
    if (spokes.isEmpty) {
      return SizedBox(
        height: size,
        child: Center(
          child: Text(
            isBangla ? 'কোনো ক্ষেত্র যোগ করা হয়নি।' : 'No life areas configured.',
            style: const TextStyle(color: AppColors.textSecondary),
          ),
        ),
      );
    }

    final radius = size * 0.30;
    final center = Offset(size / 2, size / 2);
    final labelRadius = radius + 34;

    return Center(
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            ExcludeSemantics(
              child: CustomPaint(
                size: Size(size, size),
                painter: _BalanceWheelPainter(
                  spokes: spokes,
                  radius: radius,
                  selectedAreaId: selectedAreaId,
                ),
              ),
            ),
            // Individual interactive + TalkBack-accessible spoke targets.
            for (int i = 0; i < spokes.length; i++)
              _buildSpokeNode(
                spoke: spokes[i],
                index: i,
                total: spokes.length,
                center: center,
                labelRadius: labelRadius,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSpokeNode({
    required AreaSpokeMetric spoke,
    required int index,
    required int total,
    required Offset center,
    required double labelRadius,
  }) {
    final angle = (-pi / 2) + (2 * pi * index / total);
    final posX = center.dx + cos(angle) * labelRadius;
    final posY = center.dy + sin(angle) * labelRadius;
    final isSelected = selectedAreaId == spoke.area.id;
    const double boxWidth = 76;
    const double boxHeight = 46;

    final metricText = spoke.hasTarget
        ? '${((spoke.score ?? 0) * 100).round()}%${spoke.hasEstimatedHours ? " ≈" : ""}'
        : (isBangla ? 'অলক্ষ্য' : 'Off');

    return Positioned(
      left: posX - boxWidth / 2,
      top: posY - boxHeight / 2,
      width: boxWidth,
      height: boxHeight,
      child: Semantics(
        button: true,
        selected: isSelected,
        label: spoke.semanticsLabel(isBangla: isBangla),
        onTap: () => onSpokeTap(spoke),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.chip),
          onTap: () => onSpokeTap(spoke),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    resolveAreaIcon(spoke.area.iconKey),
                    size: 13,
                    color: isSelected
                        ? AppColors.accentLime
                        : (spoke.hasTarget
                            ? AppColors.textPrimary
                            : AppColors.textSecondary),
                  ),
                  const SizedBox(width: 2),
                  Flexible(
                    child: Text(
                      spoke.area.label(isBangla: isBangla),
                      style: TextStyle(
                        color: isSelected
                            ? AppColors.accentLime
                            : AppColors.textPrimary,
                        fontSize: 9.5,
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                        height: 1.2,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              Text(
                metricText,
                style: TextStyle(
                  color: spoke.hasTarget
                      ? AppColors.accentLime
                      : AppColors.textSecondary,
                  fontSize: 9,
                  fontWeight: FontWeight.bold,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
                maxLines: 1,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BalanceWheelPainter extends CustomPainter {
  final List<AreaSpokeMetric> spokes;
  final double radius;
  final String? selectedAreaId;

  _BalanceWheelPainter({
    required this.spokes,
    required this.radius,
    this.selectedAreaId,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final n = spokes.length;
    if (n == 0) return;

    // 1. Concentric grid polygons (4 tiers: 25%, 50%, 75%, 100%)
    final gridPaint = Paint()
      ..color = AppColors.border
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    for (final level in const [0.25, 0.5, 0.75, 1.0]) {
      final path = Path();
      for (int i = 0; i < n; i++) {
        final angle = (-pi / 2) + (2 * pi * i / n);
        final p = Offset(
          center.dx + cos(angle) * radius * level,
          center.dy + sin(angle) * radius * level,
        );
        if (i == 0) {
          path.moveTo(p.dx, p.dy);
        } else {
          path.lineTo(p.dx, p.dy);
        }
      }
      path.close();
      canvas.drawPath(path, gridPaint);
    }

    // 2. Radial spokes styled by AreaLineStyle (dotted #262626 when untargeted).
    for (int i = 0; i < n; i++) {
      final spoke = spokes[i];
      final angle = (-pi / 2) + (2 * pi * i / n);
      final end = Offset(
        center.dx + cos(angle) * radius,
        center.dy + sin(angle) * radius,
      );
      final isSelected = spoke.area.id == selectedAreaId;
      final paint = Paint()
        ..color = isSelected
            ? AppColors.accentLime
            : (spoke.hasTarget ? AppColors.textSecondary.withValues(alpha: 0.45) : AppColors.border)
        ..style = PaintingStyle.stroke
        ..strokeWidth = isSelected ? 2.0 : 1.0;

      if (!spoke.hasTarget || spoke.area.lineStyle == AreaLineStyle.dotted) {
        _drawDashedLine(canvas, center, end, paint, dash: 2.0, gap: 4.0);
      } else if (spoke.area.lineStyle == AreaLineStyle.dashed) {
        _drawDashedLine(canvas, center, end, paint, dash: 5.0, gap: 4.0);
      } else {
        canvas.drawLine(center, end, paint);
      }
    }

    // 3. 4-week average polygon (dashed #A3A3A3, no fill).
    final avgPoints = <Offset>[];
    for (int i = 0; i < n; i++) {
      final angle = (-pi / 2) + (2 * pi * i / n);
      final val = (spokes[i].fourWeekAvgScore ?? 0.0).clamp(0.0, 1.0);
      avgPoints.add(Offset(
        center.dx + cos(angle) * radius * val,
        center.dy + sin(angle) * radius * val,
      ));
    }
    if (spokes.any((s) => s.fourWeekAvgScore != null)) {
      final avgPaint = Paint()
        ..color = AppColors.textSecondary
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5;
      for (int i = 0; i < n; i++) {
        _drawDashedLine(
          canvas,
          avgPoints[i],
          avgPoints[(i + 1) % n],
          avgPaint,
          dash: 6.0,
          gap: 4.0,
        );
      }
    }

    // 4. Current week polygon (solid #B6FF00 stroke + 18% fill).
    final currentPath = Path();
    final currentPoints = <Offset>[];
    for (int i = 0; i < n; i++) {
      final angle = (-pi / 2) + (2 * pi * i / n);
      final val = (spokes[i].score ?? 0.0).clamp(0.0, 1.0);
      final pt = Offset(
        center.dx + cos(angle) * radius * val,
        center.dy + sin(angle) * radius * val,
      );
      currentPoints.add(pt);
      if (i == 0) {
        currentPath.moveTo(pt.dx, pt.dy);
      } else {
        currentPath.lineTo(pt.dx, pt.dy);
      }
    }
    currentPath.close();

    final fillPaint = Paint()
      ..color = AppColors.accentLime.withValues(alpha: 0.18)
      ..style = PaintingStyle.fill;
    final strokePaint = Paint()
      ..color = AppColors.accentLime
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    canvas.drawPath(currentPath, fillPaint);
    canvas.drawPath(currentPath, strokePaint);

    // 5. Vertex dots (highlight selected node with thicker lime ring).
    for (int i = 0; i < n; i++) {
      final pt = currentPoints[i];
      final isSelected = spokes[i].area.id == selectedAreaId;
      if (isSelected) {
        canvas.drawCircle(
          pt,
          6.5,
          Paint()..color = AppColors.bg,
        );
        canvas.drawCircle(
          pt,
          6.5,
          Paint()
            ..color = AppColors.accentLime
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5,
        );
      } else if (spokes[i].hasTarget) {
        canvas.drawCircle(
          pt,
          3.5,
          Paint()..color = AppColors.accentLime,
        );
      }
    }
  }

  void _drawDashedLine(
    Canvas canvas,
    Offset start,
    Offset end,
    Paint paint, {
    required double dash,
    required double gap,
  }) {
    final dx = end.dx - start.dx;
    final dy = end.dy - start.dy;
    final dist = sqrt(dx * dx + dy * dy);
    if (dist <= 0) return;

    final ux = dx / dist;
    final uy = dy / dist;
    double traveled = 0.0;
    while (traveled < dist) {
      final segEnd = min(traveled + dash, dist);
      canvas.drawLine(
        Offset(start.dx + ux * traveled, start.dy + uy * traveled),
        Offset(start.dx + ux * segEnd, start.dy + uy * segEnd),
        paint,
      );
      traveled += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _BalanceWheelPainter oldDelegate) {
    return oldDelegate.spokes != spokes ||
        oldDelegate.selectedAreaId != selectedAreaId ||
        oldDelegate.radius != radius;
  }
}

/// Line-style legend distinguishing series strictly without extra hues.
class AreaStyleLegend extends StatelessWidget {
  final bool isBangla;

  const AreaStyleLegend({super.key, this.isBangla = false});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 14,
      runSpacing: 6,
      children: [
        _legendItem(
          isBangla ? '── চলতি সপ্তাহ' : '── Current week',
          AppColors.accentLime,
        ),
        _legendItem(
          isBangla ? '- - ৪-সপ্তাহের গড়' : '- - 4w average',
          AppColors.textSecondary,
        ),
        _legendItem(
          isBangla ? '··· লক্ষ্য নেই' : '··· No target',
          AppColors.textSecondary.withValues(alpha: 0.7),
        ),
      ],
    );
  }

  Widget _legendItem(String text, Color color) => Text(
        text,
        style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w500),
      );
}
