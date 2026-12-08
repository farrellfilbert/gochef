import 'package:app_badge_plus/app_badge_plus.dart';
import 'package:flutter/foundation.dart';
import '../utils/web_js.dart';

class AppBadgeService {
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
      final supported = await AppBadgePlus.isSupported();
      if (supported) {
        await AppBadgePlus.updateBadge(normalized);
      }
    } catch (_) {
      // Ignore on unsupported launchers / test bindings
    }
  }
}
