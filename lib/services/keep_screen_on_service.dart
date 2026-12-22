import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Ref-counted wrapper around Android's `FLAG_KEEP_SCREEN_ON` so long-running
/// library syncs and cover preloads are not interrupted by screen sleep.
class KeepScreenOnService {
  KeepScreenOnService._();

  static const _channel = MethodChannel('com.retro.rshop/storage');
  static int _activeLocks = 0;

  static Future<void> acquire() async {
    _activeLocks++;
    if (_activeLocks == 1) {
      await _set(true);
    }
  }

  static Future<void> release() async {
    if (_activeLocks <= 0) return;
    _activeLocks--;
    if (_activeLocks == 0) {
      await _set(false);
    }
  }

  static Future<void> _set(bool enabled) async {
    try {
      await _channel.invokeMethod('setKeepScreenOn', {'enabled': enabled});
    } on MissingPluginException {
      // No-op in headless unit tests.
    } catch (e) {
      debugPrint('KeepScreenOnService: failed to set=$enabled: $e');
    }
  }
}
