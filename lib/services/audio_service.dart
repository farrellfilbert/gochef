// lib/services/audio_service.dart
// Plays notification sounds using audioplayers WAV assets on Mobile and Web Audio API on Web
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../utils/web_js.dart';

class AudioService {
  static final AudioPlayer _player = AudioPlayer();

  /// Call this once on first user interaction to unlock audio context
  static void unlock() {
    if (!kIsWeb) return;
    try {
      WebJs.callMethod('goChefUnlockAudio', []);
    } catch (_) {}
  }

  static Future<void> _playAsset(String assetPath) async {
    try {
      await _player.stop();
      await _player.play(AssetSource(assetPath));
    } catch (_) {
      try {
        await SystemSound.play(SystemSoundType.alert);
      } catch (_) {}
    }
  }

  /// Play loud chime when chef receives an incoming order (Ding-Dong-Ding! 🛎️)
  static void playOrder() {
    if (kIsWeb) {
      try {
        WebJs.callMethod('goChefPlayOrder', []);
      } catch (_) {}
    } else {
      HapticFeedback.heavyImpact();
      _playAsset('sounds/order_alert.wav');
    }
  }

  /// Play a short ding for new notifications
  static void playNotification() {
    if (kIsWeb) {
      try {
        WebJs.callMethod('goChefPlayNotification', []);
      } catch (_) {}
    } else {
      HapticFeedback.mediumImpact();
      _playAsset('sounds/notification_alert.wav');
    }
  }

  /// Play a crisp "Ding-Ding / Doorbell" chime for incoming chat messages 🔔
  static void playMessage() {
    if (kIsWeb) {
      try {
        WebJs.callMethod('goChefPlayMessage', []);
      } catch (_) {}
    } else {
      HapticFeedback.selectionClick();
      _playAsset('sounds/message_alert.wav');
    }
  }
}
