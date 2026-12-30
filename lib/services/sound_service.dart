import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// 一条内置打卡成功提示音。
class CheckInSoundOption {
  const CheckInSoundOption({
    required this.id,
    required this.asset,
    required this.name,
    required this.description,
  });

  /// 持久化到 meta 的标识。
  final String id;

  /// audioplayers 资源路径（相对于 assets/）。
  final String asset;

  /// 中文名称与说明，界面经本地化文本翻译。
  final String name;
  final String description;
}

/// 内置提示音列表，第一项为默认音效。
const List<CheckInSoundOption> kCheckInSounds = [
  CheckInSoundOption(
    id: 'classic',
    asset: 'sounds/check_in.wav',
    name: '经典',
    description: '简短双音，默认提示音',
  ),
  CheckInSoundOption(
    id: 'chime',
    asset: 'sounds/chime.wav',
    name: '清脆',
    description: '明亮的铃声',
  ),
  CheckInSoundOption(
    id: 'soft',
    asset: 'sounds/soft.wav',
    name: '柔和',
    description: '低柔的双音',
  ),
  CheckInSoundOption(
    id: 'rise',
    asset: 'sounds/rise.wav',
    name: '上扬',
    description: '三连上行音',
  ),
];

const String kDefaultCheckInSoundId = 'classic';

/// 按标识查找提示音；未知或缺失标识回退到默认音效。
CheckInSoundOption checkInSoundOptionById(String? id) {
  for (final option in kCheckInSounds) {
    if (option.id == id) return option;
  }
  return kCheckInSounds.first;
}

/// 成功音效播放抽象，便于 widget 测试注入替身并验证播放时机。
abstract class SoundPlayer {
  Future<void> playSuccess();

  /// 播放指定提示音；默认委托给 [playSuccess]，测试替身无需改动。
  Future<void> playSound(String soundId) => playSuccess();

  Future<void> dispose();
}

/// 生产实现：使用 audioplayers 播放自制短音效资源。
/// 延迟创建播放器，避免未开启音效或纯测试环境下触碰平台通道。
class AudioplayersSoundPlayer implements SoundPlayer {
  AudioPlayer? _player;

  @override
  Future<void> playSuccess() => playSound(kDefaultCheckInSoundId);

  @override
  Future<void> playSound(String soundId) async {
    try {
      final option = checkInSoundOptionById(soundId);
      final player = _player ??= AudioPlayer();
      await player.stop();
      await player.play(AssetSource(option.asset));
    } catch (error, stackTrace) {
      // 记录失败原因，但不影响打卡结果；仍遵循系统静音/勿扰。
      // ignore: avoid_print
      debugPrint('SoundPlayer.playSound failed: $error\n$stackTrace');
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
