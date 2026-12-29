import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

enum SpaceRole {
  owner('owner'),
  editor('editor'),
  viewer('viewer');

  final String value;
  const SpaceRole(this.value);

  static SpaceRole fromString(String? raw) => SpaceRole.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => SpaceRole.viewer,
      );
}

enum SpaceItemKind {
  listItem('list_item'),
  reminder('reminder'),
  countdown('countdown');

  final String value;
  const SpaceItemKind(this.value);

  static SpaceItemKind fromString(String? raw) =>
      SpaceItemKind.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => SpaceItemKind.listItem,
      );
}

enum QuestKind {
  wake7d('wake_7d'),
  noSpendWeek('no_spend_week'),
  focusRoom('focus_room');

  final String value;
  const QuestKind(this.value);

  static QuestKind fromString(String? raw) => QuestKind.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => QuestKind.wake7d,
      );

  String label({bool isBangla = false}) {
    switch (this) {
      case QuestKind.wake7d:
        return isBangla ? '৭ দিনের ঘুম ভাঙা চ্যালেঞ্জ' : '7-Day Wake-Up Challenge';
      case QuestKind.noSpendWeek:
        return isBangla ? 'খরচবিহীন সপ্তাহ' : 'No-Spend Week';
      case QuestKind.focusRoom:
        return isBangla ? 'ফোকাস রুম (শেয়ার্ড টাইমার)' : 'Focus Room (Shared Timer)';
    }
  }
}

/// Computes deterministic out-of-band safety number from two members' public keys
/// using standard SHA-256 (`package:crypto`). Never uses custom hash primitives.
String computeSpaceSafetyNumber(String pubKeyA, String pubKeyB) {
  final sorted = [pubKeyA, pubKeyB]..sort();
  final digest = sha256.convert(utf8.encode(sorted.join('|'))).bytes;
  final buf = StringBuffer();
  for (int i = 0; i < 30; i++) {
    buf.write((digest[i] % 100).toString().padLeft(2, '0'));
  }
  final s = buf.toString();
  final groups = <String>[];
  for (int i = 0; i < s.length; i += 5) {
    groups.add(s.substring(i, i + 5));
  }
  return groups.join(' ');
}

@immutable
class SharedSpace {
  final String id;
  final String label;
  final int maxMembers; // Strictly 2..8
  final int keyEpoch;
  final String inviteCode;
  final DateTime createdAt;

  const SharedSpace({
    required this.id,
    required this.label,
    this.maxMembers = 8,
    this.keyEpoch = 1,
    required this.inviteCode,
    required this.createdAt,
  });

  SharedSpace copyWith({int? keyEpoch, String? label}) => SharedSpace(
        id: id,
        label: label ?? this.label,
        maxMembers: maxMembers,
        keyEpoch: keyEpoch ?? this.keyEpoch,
        inviteCode: inviteCode,
        createdAt: createdAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'maxMembers': maxMembers,
        'keyEpoch': keyEpoch,
        'inviteCode': inviteCode,
        'createdAt': createdAt.toIso8601String(),
      };

  factory SharedSpace.fromJson(Map<String, dynamic> json) => SharedSpace(
        id: json['id'] as String,
        label: json['label'] as String? ?? '',
        maxMembers: ((json['maxMembers'] as num?)?.toInt() ?? 8).clamp(2, 8),
        keyEpoch: (json['keyEpoch'] as num?)?.toInt() ?? 1,
        inviteCode: json['inviteCode'] as String? ?? '',
        createdAt: DateTime.parse(json['createdAt'] as String),
      );
}

@immutable
class SpaceMember {
  final String id;
  final String spaceId;
  final String userId;
  final SpaceRole role;
  final String publicKeyBase64;
  final String safetyNumber;

  const SpaceMember({
    required this.id,
    required this.spaceId,
    required this.userId,
    required this.role,
    required this.publicKeyBase64,
    required this.safetyNumber,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'spaceId': spaceId,
        'userId': userId,
        'role': role.value,
        'publicKeyBase64': publicKeyBase64,
        'safetyNumber': safetyNumber,
      };

  factory SpaceMember.fromJson(Map<String, dynamic> json) => SpaceMember(
        id: json['id'] as String,
        spaceId: json['spaceId'] as String? ?? '',
        userId: json['userId'] as String? ?? '',
        role: SpaceRole.fromString(json['role'] as String?),
        publicKeyBase64: json['publicKeyBase64'] as String? ?? '',
        safetyNumber: json['safetyNumber'] as String? ?? '',
      );
}

/// Ciphertext-only shared item envelope (`space_items` table).
@immutable
class SpaceItemEnvelope {
  final String id;
  final String spaceId;
  final SpaceItemKind kind;
  final int keyEpoch;
  final int clientTimestamp;
  final String ivBase64;
  final String ciphertextBase64;
  final String macTagBase64;
  final bool isTombstone;

  const SpaceItemEnvelope({
    required this.id,
    required this.spaceId,
    required this.kind,
    required this.keyEpoch,
    required this.clientTimestamp,
    required this.ivBase64,
    required this.ciphertextBase64,
    required this.macTagBase64,
    this.isTombstone = false,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'spaceId': spaceId,
        'kind': kind.value,
        'keyEpoch': keyEpoch,
        'clientTimestamp': clientTimestamp,
        'ivBase64': ivBase64,
        'ciphertextBase64': ciphertextBase64,
        'macTagBase64': macTagBase64,
        'isTombstone': isTombstone,
      };

  factory SpaceItemEnvelope.fromJson(Map<String, dynamic> json) =>
      SpaceItemEnvelope(
        id: json['id'] as String,
        spaceId: json['spaceId'] as String? ?? '',
        kind: SpaceItemKind.fromString(json['kind'] as String?),
        keyEpoch: (json['keyEpoch'] as num?)?.toInt() ?? 1,
        clientTimestamp: (json['clientTimestamp'] as num?)?.toInt() ?? 0,
        ivBase64: json['ivBase64'] as String? ?? '',
        ciphertextBase64: json['ciphertextBase64'] as String? ?? '',
        macTagBase64: json['macTagBase64'] as String? ?? '',
        isTombstone: json['isTombstone'] == true,
      );
}

@immutable
class SocialQuest {
  final String id;
  final String spaceId;
  final QuestKind kind;
  final DateTime? timerEndsAt;

  const SocialQuest({
    required this.id,
    required this.spaceId,
    required this.kind,
    this.timerEndsAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'spaceId': spaceId,
        'kind': kind.value,
        'timerEndsAt': timerEndsAt?.toIso8601String(),
      };

  factory SocialQuest.fromJson(Map<String, dynamic> json) => SocialQuest(
        id: json['id'] as String,
        spaceId: json['spaceId'] as String? ?? '',
        kind: QuestKind.fromString(json['kind'] as String?),
        timerEndsAt: json['timerEndsAt'] != null
            ? DateTime.parse(json['timerEndsAt'] as String)
            : null,
      );
}

/// Shares streak/completion status ONLY — never journal entries.
@immutable
class QuestMemberStatus {
  final String id;
  final String questId;
  final String userId;
  final int streakCount;
  final bool completedToday;

  const QuestMemberStatus({
    required this.id,
    required this.questId,
    required this.userId,
    required this.streakCount,
    required this.completedToday,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'questId': questId,
        'userId': userId,
        'streakCount': streakCount,
        'completedToday': completedToday,
      };

  factory QuestMemberStatus.fromJson(Map<String, dynamic> json) =>
      QuestMemberStatus(
        id: json['id'] as String,
        questId: json['questId'] as String? ?? '',
        userId: json['userId'] as String? ?? '',
        streakCount: (json['streakCount'] as num?)?.toInt() ?? 0,
        completedToday: json['completedToday'] == true,
      );
}
