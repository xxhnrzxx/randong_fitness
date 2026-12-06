import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// 提示音
enum Sfx {
  /// 倒计时 3-2-1
  tick,

  /// 开始 / 休息结束
  go,

  /// 完成一组
  done,

  /// 训练完成
  finish,

  /// 按键音
  tap,
}

/// 提示音 + 中文语音播报。
///
/// 只有 main() 里调用 [init] 之后才会发声（测试环境下所有调用都是空操作）。
/// 播放时会让音乐类 App 临时降低音量，而不是把用户的音乐停掉。
class CoachAudio {
  CoachAudio._();

  /// 由 AppStore 根据用户设置同步
  static bool soundOn = true;
  static bool voiceOn = true;
  static bool tapOn = true;

  static final Map<Sfx, AudioPlayer> _players = {};
  static FlutterTts? _tts;
  static Timer? _pendingSpeech;

  static bool get voiceAvailable => _tts != null;

  /// init 是否已经跑完（之前不知道 TTS 是否可用）
  static bool initialized = false;

  static Future<void> init() async {
    try {
      await _init();
    } finally {
      initialized = true;
    }
  }

  static Future<void> _init() async {
    try {
      await AudioPlayer.global.setAudioContext(AudioContextConfig(focus: AudioContextConfigFocus.duckOthers).build());
      for (final s in Sfx.values) {
        final p = AudioPlayer(playerId: 'sfx_${s.name}');
        await p.setReleaseMode(ReleaseMode.stop);
        if (!kIsWeb) await p.setPlayerMode(PlayerMode.lowLatency);
        if (s == Sfx.tap) {
          // 按键音不抢音频焦点：点按钮时音乐音量不变
          await p.setAudioContext(AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers).build());
          await p.setVolume(0.6);
          // 提前加载，第一次点击就能立刻响
          if (!kIsWeb) await p.setSource(AssetSource('sounds/tap.wav'));
        }
        _players[s] = p;
      }
    } catch (e) {
      debugPrint('提示音初始化失败：$e');
      _players.clear();
    }
    try {
      final tts = FlutterTts();
      if (!kIsWeb) {
        final ok = await tts.isLanguageAvailable('zh-CN');
        if (ok != true) {
          debugPrint('系统 TTS 不支持中文，语音播报不可用');
          return;
        }
      }
      await tts.setLanguage('zh-CN');
      await tts.setSpeechRate(kIsWeb ? 1.0 : 0.5);
      if (defaultTargetPlatform == TargetPlatform.android && !kIsWeb) {
        await tts.setAudioAttributesForNavigation();
      }
      _tts = tts;
    } catch (e) {
      debugPrint('语音播报初始化失败：$e');
    }
  }

  /// 按键音能否由 App 自己播放（否则交给系统的触摸提示音）
  static bool get tapReady => tapOn && _players.containsKey(Sfx.tap);

  static void tap() {
    if (!tapOn) return;
    _start(Sfx.tap);
  }

  static void play(Sfx s) {
    if (!soundOn) return;
    _start(s);
  }

  static void _start(Sfx s) {
    final p = _players[s];
    if (p == null) return;
    p.stop().then((_) => p.play(AssetSource('sounds/${s.name}.wav'))).catchError((Object e) {
      debugPrint('播放提示音失败：$e');
    });
  }

  /// 播报一句话；[delayMs] 用于和提示音错开
  static void say(String text, {int delayMs = 0}) {
    if (!voiceOn || _tts == null) return;
    _pendingSpeech?.cancel();
    void run() {
      final tts = _tts!;
      tts.stop().then((_) => tts.speak(text, focus: true)).catchError((Object e) {
        debugPrint('语音播报失败：$e');
      });
    }

    if (delayMs <= 0) {
      run();
    } else {
      _pendingSpeech = Timer(Duration(milliseconds: delayMs), run);
    }
  }

  /// 提示音 + 稍后播报
  static void cue(Sfx s, String text) {
    play(s);
    say(text, delayMs: soundOn ? 550 : 0);
  }

  static void stop() {
    _pendingSpeech?.cancel();
    _tts?.stop().catchError((_) {});
  }
}

/// 把秒数读成自然的中文
String speakSeconds(int s) {
  if (s < 60) return '$s 秒';
  final m = s ~/ 60, r = s % 60;
  if (r == 0) return '$m 分钟';
  if (r == 30) return '$m 分半';
  return '$m 分 $r 秒';
}

/// 把重量读出来：20.0 → 20，22.5 → 22.5
String speakKg(double kg) => kg == kg.roundToDouble() ? kg.toStringAsFixed(0) : kg.toString();

/// 把 Flutter 按钮的系统点击音（SystemSound.click）换成 App 自己的按键音。
///
/// Material 的按钮、列表项、Chip、底部导航在 Android 上点击时都会发一条
/// `SystemSound.play` 消息，系统只有在"触摸提示音"打开时才会响。
/// 这里拦截这条消息：按键音打开时播放 App 的声音，关闭时原样交给系统。
class TapSoundMessenger extends BinaryMessenger {
  TapSoundMessenger(this._inner, {bool Function()? enabled, VoidCallback? onTap})
    : _enabled = enabled ?? (() => CoachAudio.tapReady),
      _onTap = onTap ?? CoachAudio.tap;

  final BinaryMessenger _inner;
  final bool Function() _enabled;
  final VoidCallback _onTap;

  static const _codec = JSONMethodCodec();

  bool _isClick(String channel, ByteData? message) {
    if (channel != SystemChannels.platform.name || message == null) return false;
    try {
      final call = _codec.decodeMethodCall(message);
      return call.method == 'SystemSound.play' && call.arguments == SystemSoundType.click.toString();
    } catch (_) {
      return false;
    }
  }

  @override
  Future<ByteData?>? send(String channel, ByteData? message) {
    if (_enabled() && _isClick(channel, message)) {
      _onTap();
      return Future.value(_codec.encodeSuccessEnvelope(null));
    }
    return _inner.send(channel, message);
  }

  @override
  void setMessageHandler(String channel, MessageHandler? handler) => _inner.setMessageHandler(channel, handler);

  @override
  // ignore: deprecated_member_use
  Future<void> handlePlatformMessage(String channel, ByteData? data, PlatformMessageResponseCallback? callback) =>
      // ignore: deprecated_member_use
      _inner.handlePlatformMessage(channel, data, callback);
}

/// 启动时用它代替 WidgetsFlutterBinding，让所有按钮都走 [TapSoundMessenger]
class AppBinding extends WidgetsFlutterBinding {
  @override
  BinaryMessenger createBinaryMessenger() => TapSoundMessenger(super.createBinaryMessenger());

  static void ensureInitialized() {
    // 测试或其他地方已经创建了 binding 时不重复创建
    try {
      WidgetsBinding.instance;
    } catch (_) {
      AppBinding();
    }
  }
}
