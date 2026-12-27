import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hobo/data/video_screen.dart';
import 'package:video_player/video_player.dart';

const MethodChannel _screenChannel = MethodChannel('hobo/screen');

VideoPlayerValue _video({
  bool initialized = true,
  bool playing = false,
  bool completed = false,
  String? error,
}) {
  return VideoPlayerValue(
    duration: const Duration(minutes: 1),
    isInitialized: initialized,
    isPlaying: playing,
    isCompleted: completed,
    errorDescription: error,
  );
}

class _VideoController extends ValueNotifier<VideoPlayerValue> {
  _VideoController(super.value);

  void update({
    bool initialized = true,
    bool playing = false,
    bool completed = false,
    String? error,
  }) {
    value = _video(
      initialized: initialized,
      playing: playing,
      completed: completed,
      error: error,
    );
  }

  void notifyWithoutChangingValue() {
    notifyListeners();
  }
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<MethodCall> channelCalls;
  late VideoScreen screen;

  setUp(() {
    channelCalls = <MethodCall>[];
    messenger.setMockMethodCallHandler(_screenChannel, (call) async {
      channelCalls.add(call);
      return null;
    });
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    screen = VideoScreen();
  });

  tearDown(() {
    screen.dispose();
    messenger.setMockMethodCallHandler(_screenChannel, null);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });

  void expectKeepScreenOnCalls(List<bool> expected) {
    expect(
      channelCalls.map((call) => call.method),
      everyElement('setKeepScreenOn'),
    );
    expect(
      channelCalls.map((call) {
        expect(call.arguments, isA<bool>());
        return call.arguments as bool;
      }),
      expected,
    );
  }

  testWidgets('开始、暂停、播完、重播和出错时准确开关屏幕常亮', (tester) async {
    final controller = _VideoController(
      _video(initialized: false, playing: true),
    );

    screen.bind(controller);
    await tester.pump();
    expectKeepScreenOnCalls(<bool>[]);

    controller.update(playing: true);
    await tester.pump();
    expectKeepScreenOnCalls(<bool>[true]);

    controller.update();
    await tester.pump();
    expectKeepScreenOnCalls(<bool>[true, false]);

    controller.update(playing: true);
    controller.update(playing: true, completed: true);
    await tester.pump();
    expectKeepScreenOnCalls(<bool>[true, false, true, false]);

    controller.update(playing: true);
    controller.update(playing: true, error: '解码失败');
    await tester.pump();
    expectKeepScreenOnCalls(<bool>[true, false, true, false, true, false]);
  });

  testWidgets('切到后台时关闭，恢复前台后重新开启', (tester) async {
    final controller = _VideoController(_video(playing: true));
    screen.bind(controller);
    await tester.pump();
    expectKeepScreenOnCalls(<bool>[true]);

    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expectKeepScreenOnCalls(<bool>[true, false]);

    controller.update(playing: true);
    await tester.pump();
    expectKeepScreenOnCalls(<bool>[true, false]);

    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expectKeepScreenOnCalls(<bool>[true, false]);

    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expectKeepScreenOnCalls(<bool>[true, false]);

    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expectKeepScreenOnCalls(<bool>[true, false, true]);
  });

  testWidgets('后台暂停播放后恢复前台不会误开屏幕常亮', (tester) async {
    final controller = _VideoController(_video(playing: true));
    screen.bind(controller);
    await tester.pump();

    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    controller.update();
    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    expectKeepScreenOnCalls(<bool>[true, false]);
  });

  testWidgets('退出播放页时关闭屏幕常亮并解绑控制器', (tester) async {
    final controller = _VideoController(_video(playing: true));
    screen.bind(controller);
    await tester.pump();
    expectKeepScreenOnCalls(<bool>[true]);

    screen.bind(null);
    await tester.pump();
    expectKeepScreenOnCalls(<bool>[true, false]);

    controller.update();
    controller.update(playing: true);
    screen.dispose();
    await tester.pump();
    expectKeepScreenOnCalls(<bool>[true, false]);
  });

  testWidgets('切清晰度时立即同步新值并停止观察旧控制器', (tester) async {
    final oldController = _VideoController(_video(playing: true));
    final newController = _VideoController(_video());
    screen.bind(oldController);
    await tester.pump();
    expectKeepScreenOnCalls(<bool>[true]);

    screen.bind(newController);
    await tester.pump();
    expectKeepScreenOnCalls(<bool>[true, false]);

    oldController.update();
    oldController.update(playing: true);
    await tester.pump();
    expectKeepScreenOnCalls(<bool>[true, false]);

    newController.update(playing: true);
    await tester.pump();
    expectKeepScreenOnCalls(<bool>[true, false, true]);

    final newestController = _VideoController(_video(playing: true));
    screen.bind(newestController);
    await tester.pump();
    expectKeepScreenOnCalls(<bool>[true, false, true]);

    newController.update();
    await tester.pump();
    expectKeepScreenOnCalls(<bool>[true, false, true]);

    newestController.update();
    await tester.pump();
    expectKeepScreenOnCalls(<bool>[true, false, true, false]);
  });

  testWidgets('重复通知和重复的前台事件不会重复调用平台', (tester) async {
    final controller = _VideoController(_video(playing: true));
    screen.bind(controller);
    controller.notifyWithoutChangingValue();
    controller.notifyWithoutChangingValue();
    await tester.pump();
    expectKeepScreenOnCalls(<bool>[true]);

    controller.update(playing: true);
    controller.notifyWithoutChangingValue();
    await tester.pump();
    expectKeepScreenOnCalls(<bool>[true]);

    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expectKeepScreenOnCalls(<bool>[true]);

    controller.update();
    controller.update();
    await tester.pump();
    expectKeepScreenOnCalls(<bool>[true, false]);
  });

  testWidgets('dispose 关闭屏幕常亮并清理监听与生命周期观察', (tester) async {
    final controller = _VideoController(_video(playing: true));
    screen.bind(controller);
    await tester.pump();
    expectKeepScreenOnCalls(<bool>[true]);

    screen.dispose();
    await tester.pump();
    expectKeepScreenOnCalls(<bool>[true, false]);

    final callsAfterDispose = channelCalls.length;
    controller.update();
    controller.update(playing: true);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    expect(channelCalls, hasLength(callsAfterDispose));
  });

  testWidgets('缺少平台插件时开关屏幕常亮不会抛出异常', (tester) async {
    messenger.setMockMethodCallHandler(_screenChannel, null);
    final controller = _VideoController(_video(playing: true));

    expect(() => screen.bind(controller), returnsNormally);
    await tester.pump();
    expect(tester.takeException(), isNull);

    controller.update();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
