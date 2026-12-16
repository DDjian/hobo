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
import 'package:hobo/ui/widgets/status_card.dart';
import 'package:hobo/ui/widgets/weibo_text.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../tool/dense_feed_preview.dart';

void main() {
  testWidgets('渲染 390 × 844 dp 首页对照图', (tester) async {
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
    late TestGesture drag;
    for (final name in [
      'flat',
      'collapsed',
      'card',
      'reading',
      'drawer-pull',
      'drawer',
      'repost',
      'original',
      'album',
      'album-detail',
    ]) {
      if (name == 'drawer-pull') {
        drag = await tester.startGesture(const Offset(160, 360));
        await drag.moveBy(const Offset(177, 0));
      } else if (name == 'drawer') {
        await drag.up();
      } else if (name == 'repost') {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tester.tap(find.byType(WeiboText).at(1));
      } else if (name == 'original') {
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
      expect(find.byType(StatusCard), findsWidgets);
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
    await tester.pumpWidget(const SizedBox());
  });
}
