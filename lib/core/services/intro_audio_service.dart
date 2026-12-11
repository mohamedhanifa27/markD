import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Plays and stops the synthesized `markD` intro chime via Android's native
/// [MediaPlayer], automatically respecting device ringer/media mute state.
class IntroAudioService {
  IntroAudioService._();

  static const MethodChannel _channel =
      MethodChannel('com.autobunk.seventyfive/audio');

  static Future<void> playIntroChime() async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('playIntroChime');
    } catch (_) {
      // Safe no-op in tests or unsupported platforms.
    }
  }

  static Future<void> stopIntroChime() async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('stopIntroChime');
    } catch (_) {
      // Safe no-op in tests or unsupported platforms.
    }
  }
}
