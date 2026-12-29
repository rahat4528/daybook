import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

/// Generates phone-side QR pairing payloads matching `web-companion/src/lib/crypto.ts`
/// (`QrPairingPayload` v1: ephemeral ECDH P-256 + HKDF-SHA256 + AES-256-GCM).
class WebCompanionPairingService {
  static String generateSaltBase64({int length = 16}) {
    final rng = Random.secure();
    final bytes = Uint8List.fromList(List.generate(length, (_) => rng.nextInt(256)));
    return base64Encode(bytes);
  }

  /// Creates a short-lived QR pairing JSON string containing ONLY public key metadata
  /// (never the passphrase or long-term database encryption key).
  static String buildQrPairingPayloadJson({
    required String serverUrl,
    required String userId,
    required Map<String, dynamic> phoneEphemeralPublicJwk,
    Duration ttl = const Duration(minutes: 2),
    DateTime? now,
    String? pairingId,
    String? saltBase64,
  }) {
    final uri = Uri.tryParse(serverUrl);
    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
      throw ArgumentError('serverUrl must use http or https scheme.');
    }
    if (phoneEphemeralPublicJwk['kty'] != 'EC' ||
        phoneEphemeralPublicJwk['crv'] != 'P-256') {
      throw ArgumentError('phoneEphemeralPublicJwk must be an EC P-256 JWK.');
    }
    final ts = now ?? DateTime.now().toUtc();
    final payload = {
      'version': 1,
      'pairingId': pairingId ?? 'pair_${ts.microsecondsSinceEpoch}',
      'serverUrl': serverUrl,
      'userId': userId,
      'saltBase64': saltBase64 ?? generateSaltBase64(),
      'phonePublicJwk': phoneEphemeralPublicJwk,
      'expiresAt': ts.add(ttl).toIso8601String(),
    };
    return jsonEncode(payload);
  }
}
