import 'package:flutter/material.dart';

import '../../core/design/app_tokens.dart';
import '../../domain/models/accessibility_settings.dart';

/// High-contrast visual alarm pulse for deaf or hard-of-hearing users.
/// Ensures no alarm information is conveyed by sound alone.
class VisualAlarmPulse extends StatefulWidget {
  final String label;
  final String timeFormatted;
  final AlarmVibrationPattern vibrationPattern;
  final bool reducedMotion;
  final bool highContrast;
  final bool isBangla;

  const VisualAlarmPulse({
    super.key,
    required this.label,
    required this.timeFormatted,
    this.vibrationPattern = AlarmVibrationPattern.strongPulse,
    this.reducedMotion = false,
    this.highContrast = false,
    this.isBangla = false,
  });

  @override
  State<VisualAlarmPulse> createState() => _VisualAlarmPulseState();
}

class _VisualAlarmPulseState extends State<VisualAlarmPulse>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;

  @override
  void initState() {
    super.initState();
    if (!widget.reducedMotion) {
      _controller = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 650),
      )..repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant VisualAlarmPulse oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.reducedMotion && _controller != null) {
      _controller!.dispose();
      _controller = null;
    } else if (!widget.reducedMotion && _controller == null) {
      _controller = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 650),
      )..repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lime = widget.highContrast ? const Color(0xFFD4FF00) : AppColors.accentLime;
    final semanticLabel = widget.isBangla
        ? 'ভিজ্যুয়াল অ্যালার্ম পালস: ${widget.timeFormatted}, ${widget.label}, কম্পন প্যাটার্ন ${widget.vibrationPattern.label(isBangla: true)}'
        : 'Visual alarm pulse: ${widget.timeFormatted}, ${widget.label}, vibration pattern ${widget.vibrationPattern.label()}';

    Widget buildBox(double intensity) {
      final bg = Color.lerp(AppColors.bg, lime, intensity * 0.85)!;
      final fg = intensity > 0.5 ? AppColors.textOnLime : AppColors.textPrimary;
      return Semantics(
        liveRegion: true,
        label: semanticLabel,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(
              color: lime,
              width: widget.highContrast ? 3.0 : 2.0,
            ),
          ),
          child: Column(
            children: [
              Icon(Icons.vibration, color: fg, size: 36),
              const SizedBox(height: 8),
              Text(
                widget.timeFormatted,
                style: TextStyle(
                  color: fg,
                  fontSize: 32,
                  fontWeight: FontWeight.w900,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 4),
              Text(
                widget.label,
                style: TextStyle(color: fg, fontSize: 15, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                widget.vibrationPattern.label(isBangla: widget.isBangla),
                style: TextStyle(
                  color: fg.withValues(alpha: 0.9),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_controller == null) {
      return buildBox(0.35);
    }
    return AnimatedBuilder(
      animation: _controller!,
      builder: (_, _) => buildBox(_controller!.value),
    );
  }
}
