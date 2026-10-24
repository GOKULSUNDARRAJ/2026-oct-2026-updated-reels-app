import 'package:flutter/services.dart';

class NativeMusicPlayer {
  static const MethodChannel _channel = MethodChannel('instagram_music_player');

  static Future<void> load({
    required String url,
    required int startMs,
    required int durationMs,
    bool autoPlay = true,
  }) async {
    try {
      await _channel.invokeMethod('load', {
        'url': url,
        'startMs': startMs,
        'durationMs': durationMs,
        'autoPlay': autoPlay,
      });
    } catch (_) {}
  }

  static Future<void> play() async {
    try {
      await _channel.invokeMethod('play');
    } catch (_) {}
  }

  static Future<void> pause() async {
    try {
      await _channel.invokeMethod('pause');
    } catch (_) {}
  }

  static Future<void> seek(int positionMs) async {
    try {
      await _channel.invokeMethod('seek', {
        'positionMs': positionMs,
      });
    } catch (_) {}
  }

  static Future<void> setClip({
    required int startMs,
    required int durationMs,
  }) async {
    try {
      await _channel.invokeMethod('setClip', {
        'startMs': startMs,
        'durationMs': durationMs,
      });
    } catch (_) {}
  }

  static Future<int> position() async {
    try {
      final value = await _channel.invokeMethod<int>('position');
      return value ?? 0;
    } catch (_) {
      return 0;
    }
  }

  static Future<int> duration() async {
    try {
      final value = await _channel.invokeMethod<int>('duration');
      return value ?? 0;
    } catch (_) {
      return 0;
    }
  }

  static Future<bool> isPlaying() async {
    try {
      final value = await _channel.invokeMethod<bool>('isPlaying');
      return value ?? false;
    } catch (_) {
      return false;
    }
  }
}
