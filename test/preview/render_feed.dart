/// 无需 Android 设备，运行 flutter test test/preview/render_feed.dart。
/// 输出在 build/feed-preview。如未安装 Noto，使用 --dart-define=PREVIEW_FONT=字体路径。
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hobo/data/settings.dart';
import 'package:hobo/ui/pages/image_viewer_page.dart';
import 'package:hobo/ui/routes.dart';
import 'package:hobo/ui/widgets/common.dart';
import 'package:hobo/ui/widgets/status_card.dart';
import 'package:hobo/ui/widgets/weibo_text.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../tool/dense_feed_preview.dart';

void main() {
  testWidgets('渲染首页、发现、搜索和完整热搜榜对照图', (tester) async {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(780, 1688);
    SharedPreferences.setMockInitialValues({});
    final output = Directory('build/feed-preview')..createSync(recursive: true);
    final dir = Directory.systemTemp.createTempSync('hobo-render-');
    final app = (await tester.runAsync(() async {
      const custom = String.fromEnvironment('PREVIEW_FONT');
      const noto = '/usr/share/fonts/opentype/noto/NotoSansCJK';
      final fonts = FontLoader('Roboto');
      for (final path
          in custom.isNotEmpty
              ? [custom]
              : ['$noto-Regular.ttc', '$noto-Bold.ttc']) {
        fonts.addFont(File(path).readAsBytes().then(ByteData.sublistView));
      }
      await fonts.load();
      return previewApp(dir, signedIn: true);
    }))!;
    addTearDown(() {
      app.repo.dispose();
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });
    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(key: key, child: app));
    Future<void> capture(String name) async {
      for (
        var i = 0;
        i < 20 && PaintingBinding.instance.imageCache.pendingImageCount > 0;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final pic = await boundary.toImage(pixelRatio: 2);
        final data = await pic.toByteData(format: ui.ImageByteFormat.png);
        pic.dispose();
        await File('${output.path}/$name.png')
            .writeAsBytes(data!.buffer.asUint8List());
      });
    }

    late TestGesture drag;
    for (final name in [
      'flat',
      'collapsed',
      'card',
      'reading',
      'drawer-pull',
      'drawer',
      'repost',
      'replies',
      'original',
      'album',
      'album-detail',
      'messages',
      'message-comments',
      'message-dms',
      'discover',
      'nearby',
      'keywords',
      'ranking',
      'search-results',
    ]) {
      if (name == 'messages') {
        // 发现和榜单与手机录屏同宽高比，预留系统状态栏和手势区。
        tester.view.physicalSize = const Size(780, 1736);
        tester.view.padding = const FakeViewPadding(top: 84, bottom: 44);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tester.tap(find.text('消息'));
      } else if (name == 'message-comments') {
        await tester.tap(find.text('评论').first);
      } else if (name == 'message-dms') {
        await tester.tap(find.text('私信'));
      } else if (name == 'discover') {
        await tester.tap(find.text('发现'));
      } else if (name == 'nearby') {
        app.settings.applyNearbyPlace('杭州', 30.2936, 120.1614);
        await tester.tap(find.text('同城'));
      } else if (name == 'search-results') {
        await tester.tap(find.text('周末如何选一条适合全家人出行的城市徒步路线').hitTestable());
      } else if (name == 'keywords') {
        app.settings
          ..pushSearchHistory('露天电影')
          ..pushSearchHistory('城市徒步')
          ..pushSearchHistory('日落');
        await tester.tap(find.text('搜索微博、用户、话题'));
      } else if (name == 'ranking') {
        await tester.tap(find.text('完整热搜榜'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('社会'));
      } else if (name == 'drawer-pull') {
        drag = await tester.startGesture(const Offset(160, 360));
        await drag.moveBy(const Offset(177, 0));
      } else if (name == 'drawer') {
        await drag.up();
      } else if (name == 'repost') {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tester.tap(find.byType(WeiboText).at(1));
      } else if (name == 'replies') {
        await tester.tap(find.textContaining('周末见，记得带水', findRichText: true));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('comment-like-reply-2')));
      } else if (name == 'original') {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tester.tap(find.byType(RetweetBlock));
      } else if (name == 'album') {
        for (var i = 0; i < 2; i++) {
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
        }
        await tester.dragFrom(const Offset(200, 690), const Offset(0, -1200));
        await tester.pumpAndSettle();
        expect(find.text('+6').hitTestable(), findsOneWidget);
      } else if (name == 'album-detail') {
        await tester.tap(find.text('+6'));
        await tester.pumpAndSettle();
        final viewer = find.byType(ImageViewerPage);
        expect(tester.widget<ImageViewerPage>(viewer).pics, hasLength(15));
        final pages = find.descendant(
          of: viewer,
          matching: find.byType(PageView),
        );
        final controller = tester.widget<PageView>(pages).controller!;
        expect(controller.page, 8);
        await tester.drag(pages, const Offset(-300, 0));
        await tester.pumpAndSettle();
        expect(controller.page, 9);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tester.tap(
          find
              .descendant(
                of: find.byType(RetweetBlock),
                matching: find.byType(WeiboText),
              )
              .last,
        );
        await tester.pumpAndSettle();
        expect(find.text('+6'), findsNothing);
        expect(
          tester.widget<PicGrid>(find.byType(PicGrid).first).pics,
          hasLength(15),
        );
      } else {
        app.settings
          ..applyFeedMediaMode(
            name == 'collapsed'
                ? FeedMediaMode.collapsed
                : FeedMediaMode.normal,
          )
          ..applyFeedLayout(switch (name) {
            'card' => FeedLayout.card,
            'reading' => FeedLayout.reading,
            _ => FeedLayout.flat,
          })
          ..applyCompactNavigation(name != 'card');
      }
      await tester.pumpAndSettle();
      if (name == 'keywords') {
        expect(find.text('热门搜索'), findsOneWidget);
      } else if (name == 'ranking') {
        expect(find.text('微博热搜'), findsOneWidget);
      } else {
        if (!name.startsWith('message-') && name != 'replies') {
          expect(find.byType(StatusCard), findsWidgets);
        }
        // 文件读取和图片解码运行在真实时钟上，逐帧等待所有图像就绪。
        for (var pass = 0; pass < 50; pass++) {
          final images = tester.widgetList<RawImage>(find.byType(RawImage));
          if (images.isNotEmpty &&
              images.every((image) => image.image != null) &&
              PaintingBinding.instance.imageCache.pendingImageCount == 0) {
            break;
          }
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 30)),
          );
          await tester.pump();
        }
        await tester.pumpAndSettle();
        expect(find.byType(RawImage), findsWidgets);
      }
      await capture(name);
      if (name == 'reading' || name == 'replies') {
        await tester.longPress(
          name == 'reading'
              ? find.byType(WeiboText).at(1)
              : find.textContaining('周末见，记得带水', findRichText: true),
        );
        await tester.pumpAndSettle();
        await capture('$name-menu');
        await tester.tap(find.text(name == 'reading' ? '复制正文' : '复制评论'));
        await tester.pumpAndSettle();
        await capture('$name-copy');
        await tester.tap(find.text('关闭'));
        await tester.pumpAndSettle();
      }
    }
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    openSettings(tester.element(find.text('微博热搜').first));
    await tester.pumpAndSettle();
    await capture('settings');
    for (final (name, open) in [
      ('font', openFontSettings),
      ('accounts', openAccounts),
      ('about', openAbout),
      ('history', openHistory),
      ('drafts', openDrafts),
      ('favorites', openFavorites),
      ('glass', openDockGlassSettings),
      ('cities', openNearbyCities),
      ('notifications', openNoticeCenter),
    ]) {
      open(tester.element(find.byType(HoboPage).first));
      await tester.pumpAndSettle();
      expect(
        tester.widget<HoboPage>(find.byType(HoboPage).first).compact,
        isTrue,
      );
      await capture(name);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }
    await tester.scrollUntilVisible(
      find.text('通知'),
      260,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await capture('settings-notifications');
    await tester.tap(find.text('自动检查'));
    await tester.pumpAndSettle();
    await capture('interval');
    await tester.pumpWidget(const SizedBox());
  });
}
