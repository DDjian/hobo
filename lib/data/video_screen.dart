/// 视频播放期间的屏幕常亮控制。
///
/// 原生侧只操作当前窗口的 `FLAG_KEEP_SCREEN_ON`，不需要声明权限。非 Android
/// 平台或原生通道缺失时静默降级，不影响播放器本身。
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:video_player/video_player.dart';

class VideoScreen with WidgetsBindingObserver {
  VideoScreen() {
    _lifecycleState = WidgetsBinding.instance.lifecycleState;
    WidgetsBinding.instance.addObserver(this);
  }

  static const _channel = MethodChannel('hobo/screen');

  ValueListenable<VideoPlayerValue>? _controller;
  AppLifecycleState? _lifecycleState;
  bool _requested = false;
  bool _disposed = false;

  bool get _supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// 改用 [controller] 作为常亮状态的来源；传 null 会解除绑定并关闭常亮。
  void bind(ValueListenable<VideoPlayerValue>? controller) {
    if (_disposed || identical(controller, _controller)) return;
    _controller?.removeListener(_sync);
    _controller = controller;
    _controller?.addListener(_sync);
    _sync();
  }

  void _sync() {
    if (_disposed) return;
    final value = _controller?.value;
    final keepOn =
        _lifecycleState == AppLifecycleState.resumed &&
        value != null &&
        value.isInitialized &&
        value.isPlaying &&
        !value.isCompleted &&
        !value.hasError;
    _set(keepOn);
  }

  void _set(bool keepOn) {
    if (_requested == keepOn) return;
    _requested = keepOn;
    if (!_supported) return;
    unawaited(_send(keepOn));
  }

  Future<void> _send(bool keepOn) async {
    try {
      await _channel.invokeMethod<void>('setKeepScreenOn', keepOn);
    } on MissingPluginException {
      // 测试环境可能没有注册原生通道。
    } on PlatformException {
      // 窗口操作失败时不影响视频播放。
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_disposed) return;
    _lifecycleState = state;
    _sync();
  }

  /// 停止观察播放器与 App 生命周期，并清除本实例开启的常亮标记。
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _controller?.removeListener(_sync);
    _controller = null;
    WidgetsBinding.instance.removeObserver(this);
    _set(false);
  }
}
