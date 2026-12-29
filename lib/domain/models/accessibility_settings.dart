import 'dart:math';

import 'package:flutter/material.dart';

enum AlarmVibrationPattern {
  strongPulse('strong_pulse'),
  sos('sos'),
  heartbeat('heartbeat'),
  continuousBurst('continuous_burst');

  final String value;
  const AlarmVibrationPattern(this.value);

  static AlarmVibrationPattern fromString(String? raw) =>
      AlarmVibrationPattern.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => AlarmVibrationPattern.strongPulse,
      );

  String label({bool isBangla = false}) {
    switch (this) {
      case AlarmVibrationPattern.strongPulse:
        return isBangla ? 'শক্তিশালী পালস' : 'Strong Pulse';
      case AlarmVibrationPattern.sos:
        return isBangla ? 'এসওএস সংকেত (SOS)' : 'SOS Signal';
      case AlarmVibrationPattern.heartbeat:
        return isBangla ? 'ডাবল বিট' : 'Double Beat';
      case AlarmVibrationPattern.continuousBurst:
        return isBangla ? 'দীর্ঘ কম্পন' : 'Long Burst';
    }
  }

  /// Alternating wait/vibrate durations in milliseconds (index 0 = initial delay).
  List<int> get patternMs {
    switch (this) {
      case AlarmVibrationPattern.strongPulse:
        return const [0, 600, 250, 600, 250, 600];
      case AlarmVibrationPattern.sos:
        return const [0, 200, 150, 200, 150, 200, 350, 500, 150, 500, 150, 500, 350, 200, 150, 200, 150, 200];
      case AlarmVibrationPattern.heartbeat:
        return const [0, 250, 150, 450, 600, 250, 150, 450];
      case AlarmVibrationPattern.continuousBurst:
        return const [0, 1200, 300, 1200];
    }
  }
}

/// Persisted Part 25 Accessibility & Inclusion preferences.
/// Stored inside encrypted DB `settings['accessibilitySettings']`.
@immutable
class AccessibilitySettings {
  static const double standardTouchTargetDp = 48.0;
  static const double largeTouchTargetDp = 60.0; // Within Part 25 56..64 dp range.

  final double textScaleFactor; // 0.85..2.0
  final double lineHeightMultiplier; // 1.2..2.2 (default 1.5 for Bangla matras)
  final double letterSpacing; // 0.0..2.0
  final bool highContrast;
  final bool reducedMotion;
  final bool largeTouchMode;
  final bool simplifiedMode;
  final bool keyboardFocusRings;
  final bool handsFreeVoiceEnabled;
  final bool deafFriendlyAlarms;
  final AlarmVibrationPattern alarmVibrationPattern;
  final bool alarmFlashlightBlink;
  final bool alarmVisualPulse;

  const AccessibilitySettings({
    this.textScaleFactor = 1.0,
    this.lineHeightMultiplier = 1.5,
    this.letterSpacing = 0.0,
    this.highContrast = false,
    this.reducedMotion = false,
    this.largeTouchMode = false,
    this.simplifiedMode = false,
    this.keyboardFocusRings = true,
    this.handsFreeVoiceEnabled = false,
    this.deafFriendlyAlarms = false,
    this.alarmVibrationPattern = AlarmVibrationPattern.strongPulse,
    this.alarmFlashlightBlink = false,
    this.alarmVisualPulse = true,
  });

  double get minTouchTargetDp =>
      largeTouchMode ? largeTouchTargetDp : standardTouchTargetDp;

  AccessibilitySettings copyWith({
    double? textScaleFactor,
    double? lineHeightMultiplier,
    double? letterSpacing,
    bool? highContrast,
    bool? reducedMotion,
    bool? largeTouchMode,
    bool? simplifiedMode,
    bool? keyboardFocusRings,
    bool? handsFreeVoiceEnabled,
    bool? deafFriendlyAlarms,
    AlarmVibrationPattern? alarmVibrationPattern,
    bool? alarmFlashlightBlink,
    bool? alarmVisualPulse,
  }) =>
      AccessibilitySettings(
        textScaleFactor: (textScaleFactor ?? this.textScaleFactor).clamp(0.85, 2.0),
        lineHeightMultiplier:
            (lineHeightMultiplier ?? this.lineHeightMultiplier).clamp(1.2, 2.2),
        letterSpacing: (letterSpacing ?? this.letterSpacing).clamp(0.0, 2.0),
        highContrast: highContrast ?? this.highContrast,
        reducedMotion: reducedMotion ?? this.reducedMotion,
        largeTouchMode: largeTouchMode ?? this.largeTouchMode,
        simplifiedMode: simplifiedMode ?? this.simplifiedMode,
        keyboardFocusRings: keyboardFocusRings ?? this.keyboardFocusRings,
        handsFreeVoiceEnabled: handsFreeVoiceEnabled ?? this.handsFreeVoiceEnabled,
        deafFriendlyAlarms: deafFriendlyAlarms ?? this.deafFriendlyAlarms,
        alarmVibrationPattern:
            alarmVibrationPattern ?? this.alarmVibrationPattern,
        alarmFlashlightBlink: alarmFlashlightBlink ?? this.alarmFlashlightBlink,
        alarmVisualPulse: alarmVisualPulse ?? this.alarmVisualPulse,
      );

  Map<String, dynamic> toJson() => {
        'textScaleFactor': textScaleFactor,
        'lineHeightMultiplier': lineHeightMultiplier,
        'letterSpacing': letterSpacing,
        'highContrast': highContrast,
        'reducedMotion': reducedMotion,
        'largeTouchMode': largeTouchMode,
        'simplifiedMode': simplifiedMode,
        'keyboardFocusRings': keyboardFocusRings,
        'handsFreeVoiceEnabled': handsFreeVoiceEnabled,
        'deafFriendlyAlarms': deafFriendlyAlarms,
        'alarmVibrationPattern': alarmVibrationPattern.value,
        'alarmFlashlightBlink': alarmFlashlightBlink,
        'alarmVisualPulse': alarmVisualPulse,
      };

  factory AccessibilitySettings.fromJson(Map<String, dynamic> json) =>
      AccessibilitySettings(
        textScaleFactor:
            ((json['textScaleFactor'] as num?)?.toDouble() ?? 1.0).clamp(0.85, 2.0),
        lineHeightMultiplier:
            ((json['lineHeightMultiplier'] as num?)?.toDouble() ?? 1.5).clamp(1.2, 2.2),
        letterSpacing:
            ((json['letterSpacing'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 2.0),
        highContrast: json['highContrast'] == true,
        reducedMotion: json['reducedMotion'] == true,
        largeTouchMode: json['largeTouchMode'] == true,
        simplifiedMode: json['simplifiedMode'] == true,
        keyboardFocusRings: json['keyboardFocusRings'] != false,
        handsFreeVoiceEnabled: json['handsFreeVoiceEnabled'] == true,
        deafFriendlyAlarms: json['deafFriendlyAlarms'] == true,
        alarmVibrationPattern: AlarmVibrationPattern.fromString(
          json['alarmVibrationPattern'] as String?,
        ),
        alarmFlashlightBlink: json['alarmFlashlightBlink'] == true,
        alarmVisualPulse: json['alarmVisualPulse'] != false,
      );
}

/// Computes exact WCAG 2.1 relative luminance and contrast ratio between two colors.
class ContrastAuditHelper {
  static double relativeLuminance(Color c) {
    double linear(double channel) =>
        channel <= 0.03928 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * linear(c.r) + 0.7152 * linear(c.g) + 0.0722 * linear(c.b);
  }

  static double contrastRatio(Color foreground, Color background) {
    final l1 = relativeLuminance(foreground);
    final l2 = relativeLuminance(background);
    final light = max(l1, l2);
    final dark = min(l1, l2);
    return (light + 0.05) / (dark + 0.05);
  }
}
