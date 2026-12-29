import 'package:flutter/services.dart';

import '../repositories/life_admin_repository_port.dart';

/// MethodChannel bridge controlling Android `FLAG_SECURE` while the Vault is unlocked.
class VaultWindowSecurityBridge implements VaultSecureWindowPort {
  static const MethodChannel _channel =
      MethodChannel('com.daybook.daybook/window_security');

  const VaultWindowSecurityBridge();

  @override
  Future<void> setSecureWindow(bool enabled) async {
    try {
      await _channel.invokeMethod<void>('setSecureWindow', {'enabled': enabled});
    } catch (_) {
      // Non-Android platforms gracefully no-op.
    }
  }
}
