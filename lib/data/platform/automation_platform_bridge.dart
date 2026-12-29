import 'package:flutter/services.dart';

import '../../domain/models/automation_rule.dart';
import '../../domain/models/mode_model.dart';
import '../../domain/services/rule_schema_validator.dart';
import '../repositories/mode_rule_repository_port.dart';

/// MethodChannel bridge to Android `AutomationPlatformChannel` (Part 16).
/// Uses INEXACT alarms for schedules and optional `ACCESS_NOTIFICATION_POLICY` for DND.
class AutomationPlatformBridge implements DndControllerPort, AutomationSchedulerPort {
  static const MethodChannel _channel = MethodChannel('com.daybook.daybook/automation_engine');

  const AutomationPlatformBridge();

  @override
  Future<bool> hasPermission() async {
    try {
      return await _channel.invokeMethod<bool>('hasDndPermission') ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> setEnabled(bool enabled) async {
    try {
      return await _channel.invokeMethod<bool>('setDndEnabled', {'enabled': enabled}) ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> openPermissionSettings() async {
    try {
      await _channel.invokeMethod<void>('openDndPermissionSettings');
    } catch (_) {
      // Non-Android platforms gracefully no-op.
    }
  }

  @override
  Future<void> syncSchedules({
    required List<ModeSchedule> modeSchedules,
    required List<AutomationRule> rules,
  }) async {
    final payload = <Map<String, Object>>[];

    for (final s in modeSchedules) {
      if (!s.enabled || s.sourceType != ModeSwitchSourceType.schedule || s.startMinute == null) {
        continue;
      }
      payload.add({
        'id': s.id,
        'kind': 'mode',
        'hour': s.startMinute! ~/ 60,
        'minute': s.startMinute! % 60,
      });
    }

    for (final r in rules) {
      if (!r.enabled || r.trigger.type != RuleTriggerType.schedule) continue;
      final mins = RuleSchemaValidator.parseHhmmToMinutes(r.trigger.params['time'] as String?);
      if (mins == null) continue;
      payload.add({
        'id': r.id,
        'kind': 'rule',
        'hour': mins ~/ 60,
        'minute': mins % 60,
      });
    }

    try {
      await _channel.invokeMethod<void>('syncInexactSchedules', {'schedules': payload});
    } catch (_) {
      // Non-Android platforms gracefully no-op.
    }
  }

  /// Drains any inexact schedule triggers fired while the Flutter engine was closed.
  Future<List<FiredScheduleEvent>> consumePendingFiredSchedules() async {
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('consumePendingFiredSchedules');
      if (raw == null) return const [];
      return raw
          .whereType<Map>()
          .map((item) => FiredScheduleEvent(
                id: item['id']?.toString() ?? '',
                kind: item['kind']?.toString() ?? 'rule',
                firedAt: DateTime.fromMillisecondsSinceEpoch(
                  (item['firedAtMs'] as num?)?.toInt() ?? 0,
                ),
              ))
          .where((e) => e.id.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }
}

/// Represents a persisted Android inexact schedule trigger drained back into Dart.
class FiredScheduleEvent {
  final String id;
  final String kind; // 'mode' | 'rule'
  final DateTime firedAt;

  const FiredScheduleEvent({
    required this.id,
    required this.kind,
    required this.firedAt,
  });
}
