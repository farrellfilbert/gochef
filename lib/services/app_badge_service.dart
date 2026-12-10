import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../utils/web_js.dart';

class AppBadgeService {
  static const MethodChannel _channel = MethodChannel('com.gochef/badge');
  static int _lastCount = -1;

  /// Updates the home-screen app icon notification badge count (iOS, Android, and PWA Web).
  static Future<void> updateBadge(int count) async {
    final normalized = count < 0 ? 0 : count;
    if (normalized == _lastCount) return;
    _lastCount = normalized;

    if (kIsWeb) {
      try {
        WebJs.callMethod('goChefSetAppBadge', [normalized]);
      } catch (_) {}
      return;
    }

    try {
      await _channel.invokeMethod('updateBadge', {'count': normalized});
    } catch (_) {
      // Ignore on unsupported launchers / test bindings
    }
  }
}
