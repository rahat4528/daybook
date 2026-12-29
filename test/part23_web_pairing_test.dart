import 'dart:convert';

import 'package:daybook/domain/services/web_companion_pairing_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('WebCompanionPairingService builds valid v1 ECDH P-256 QR payload and rejects unsafe URLs', () {
    final now = DateTime.utc(2026, 12, 30, 2, 0);
    final payloadStr = WebCompanionPairingService.buildQrPairingPayloadJson(
      serverUrl: 'https://sync.daybook.local',
      userId: 'user_42',
      phoneEphemeralPublicJwk: const {'kty': 'EC', 'crv': 'P-256', 'x': 'abc', 'y': 'def'},
      now: now,
    );
    final parsed = jsonDecode(payloadStr) as Map<String, dynamic>;
    expect(parsed['version'], 1);
    expect(parsed['serverUrl'], 'https://sync.daybook.local');
    expect(parsed['userId'], 'user_42');
    expect(parsed['phonePublicJwk']['crv'], 'P-256');
    expect(DateTime.parse(parsed['expiresAt'] as String).isAfter(now), isTrue);

    expect(
      () => WebCompanionPairingService.buildQrPairingPayloadJson(
        serverUrl: 'javascript:alert(1)',
        userId: 'user_42',
        phoneEphemeralPublicJwk: const {'kty': 'EC', 'crv': 'P-256', 'x': 'abc', 'y': 'def'},
      ),
      throwsArgumentError,
    );
    expect(
      () => WebCompanionPairingService.buildQrPairingPayloadJson(
        serverUrl: 'https://sync.daybook.local',
        userId: 'user_42',
        phoneEphemeralPublicJwk: const {'kty': 'RSA'},
      ),
      throwsArgumentError,
    );
  });
}
