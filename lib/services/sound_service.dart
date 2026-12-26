import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// 成功音效播放抽象，便于 widget 测试注入替身并验证播放时机。
abstract class SoundPlayer {
  Future<void> playSuccess();
  Future<void> dispose();
}

/// 生产实现：使用 audioplayers 播放自制短音效资源。
/// 延迟创建播放器，避免未开启音效或纯测试环境下触碰平台通道。
class AudioplayersSoundPlayer implements SoundPlayer {
  AudioPlayer? _player;

  @override
  Future<void> playSuccess() async {
    try {
      final player = _player ??= AudioPlayer();
      await player.stop();
      await player.play(AssetSource('sounds/check_in.wav'));
    } catch (error, stackTrace) {
      // 记录失败原因，但不影响打卡结果；仍遵循系统静音/勿扰。
      // ignore: avoid_print
      debugPrint('SoundPlayer.playSuccess failed: $error\n$stackTrace');
    }
  }

  @override
  Future<void> dispose() async {
    final player = _player;
    _player = null;
    if (player == null) return;
    try {
      await player.dispose();
    } catch (error, stackTrace) {
      // ignore: avoid_print
      debugPrint('SoundPlayer.dispose failed: $error\n$stackTrace');
    }
  }
}
