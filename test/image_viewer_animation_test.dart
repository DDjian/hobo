import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hobo/data/follow_tags.dart';
import 'package:hobo/data/models.dart';
import 'package:hobo/data/repo.dart';
import 'package:hobo/data/settings.dart';
import 'package:hobo/data/store.dart';
import 'package:hobo/ui/localizations.dart';
import 'package:hobo/ui/pages/image_viewer_page.dart';
import 'package:hobo/ui/routes.dart';
import 'package:hobo/ui/theme.dart';
import 'package:hobo/ui/widgets/status_card.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Directory tmp;
  late Settings settings;
  late Store store;
  late FollowTags tags;
  late Repo repo;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    tmp = Directory.systemTemp.createTempSync('hobo_viewer_test_');
    settings = Settings(prefs);
    store = await Store.open(tmp);
    tags = FollowTags(store);
    repo = Repo(store: store, settings: settings, followTags: tags);
  });

  tearDown(() {
    repo.dispose();
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  Future<void> openViewer(WidgetTester tester, List<Pic> pics) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: settings),
          Provider.value(value: store),
          ChangeNotifierProvider.value(value: tags),
          ChangeNotifierProvider.value(value: repo),
        ],
        child: PrismApp(
          theme: hoboTheme(brightness: Brightness.dark, accentArgb: 0),
          localizationsDelegates: HoboUiLocalizations.delegates,
          supportedLocales: const [Locale('zh', 'CN')],
          locale: const Locale('zh', 'CN'),
          builder: (context, inner) => ViewScope(
            size: MediaQuery.sizeOf(context),
            isMobile: true,
            child: inner ?? const SizedBox.shrink(),
          ),
          home: Builder(
            builder: (context) => Center(
              child: GestureDetector(
                onTap: () => openImages(context, pics: pics),
                child: const Text('打开看图'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('打开看图'));
    await tester.pumpAndSettle();
  }

  double chromeOpacity(WidgetTester tester) {
    final fade = find.ancestor(
      of: find.textContaining(RegExp(r'^\d+ / \d+$')),
      matching: find.byType(Opacity),
    );
    return tester.widget<Opacity>(fade.first).opacity;
  }

  test('同一张图在主贴与转发块里分配互不冲突的 Hero tag', () {
    const pic = Pic(
      thumb: 'https://wx1.sinaimg.cn/orj360/same.jpg',
      large: 'https://wx1.sinaimg.cn/large/same.jpg',
    );
    final a = pic.withHeroTag('s:100#0:${picHeroTag(pic)}');
    final b = pic.withHeroTag('rt:100:200#0:${picHeroTag(pic)}');
    expect(picHeroTag(a), isNot(equals(picHeroTag(b))));
    expect(picHeroTag(pic), 'hobo-pic:https://wx1.sinaimg.cn/orj360/same.jpg');
  });

  testWidgets('看图页走半透明路由展开，支持垂直下拉关闭与短拉回弹', (tester) async {
    const pics = [
      Pic(thumb: '', large: '', width: 800, height: 600, heroTag: 'test-pic-0'),
    ];
    final route = ImageViewerRoute(pics: pics, initialIndex: 0);
    expect(route.opaque, isFalse);

    await openViewer(tester, pics);
    expect(find.byType(ImageViewerPage), findsOneWidget);
    expect(find.text('1 / 1'), findsOneWidget);

    // 短距离下拉应回弹，不关闭看图页
    await tester.drag(find.byType(ImageViewerPage), const Offset(0, 40));
    await tester.pumpAndSettle();
    expect(find.byType(ImageViewerPage), findsOneWidget);

    // 超过阈值下拉直接收起关闭
    await tester.drag(find.byType(ImageViewerPage), const Offset(0, 220));
    await tester.pumpAndSettle();
    expect(find.byType(ImageViewerPage), findsNothing);
    expect(find.text('打开看图'), findsOneWidget);
  });

  testWidgets('看图页默认沉浸，单击图片显隐遮罩，隐藏层不拦点击', (tester) async {
    const pics = [
      Pic(thumb: '', large: '', width: 800, height: 600, heroTag: 'p0'),
      Pic(thumb: '', large: '', width: 800, height: 600, heroTag: 'p1'),
    ];
    await openViewer(tester, pics);

    // 顶栏渐变与整排按钮都在树里，但默认完全不可见、不可命中。
    expect(chromeOpacity(tester), 0);
    expect(find.text('1 / 2'), findsOneWidget);
    expect(find.byTooltip('保存图片').hitTestable(), findsNothing);
    expect(find.byTooltip('更多选项').hitTestable(), findsNothing);

    // 点在隐藏的「更多」原位置：事件应传给图片并唤出遮罩，而不是点到旧按钮。
    final moreCenter = tester.getCenter(find.byTooltip('更多选项'));
    await tester.tapAt(moreCenter);
    await tester.pump(const Duration(milliseconds: 350));
    // 单击手势已确认，但淡入首帧仍是透明的，不能误触下载或菜单。
    expect(find.byTooltip('保存图片').hitTestable(), findsNothing);
    expect(find.byTooltip('更多选项').hitTestable(), findsNothing);
    await tester.pumpAndSettle();
    expect(chromeOpacity(tester), 1);
    expect(find.byTooltip('保存图片').hitTestable(), findsOneWidget);
    expect(find.byTooltip('更多选项').hitTestable(), findsOneWidget);
    expect(find.text('复制图片链接'), findsNothing);

    // 显出一层后能正常用下载/更多入口；更多菜单打开期间不会把遮罩切掉。
    await tester.tap(find.byTooltip('更多选项'));
    await tester.pumpAndSettle();
    expect(find.text('保存图片'), findsOneWidget);
    expect(find.text('复制图片链接'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(chromeOpacity(tester), 1);

    // 再单击图片收起；隐藏状态下系统返回仍可直接退出看图页。
    await tester.tapAt(const Offset(400, 300));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(chromeOpacity(tester), 0);
    expect(find.byTooltip('更多选项').hitTestable(), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(ImageViewerPage), findsNothing);
  });

  testWidgets('沉浸态双击缩放、捏合、横滑翻页与下拉关闭都保持可用', (tester) async {
    const pics = [
      Pic(thumb: '', large: '', width: 800, height: 600, heroTag: 'g0'),
      Pic(thumb: '', large: '', width: 800, height: 600, heroTag: 'g1'),
    ];
    await openViewer(tester, pics);
    const center = Offset(400, 300);
    double scale() => tester
        .widget<InteractiveViewer>(find.byType(InteractiveViewer).first)
        .transformationController!
        .value
        .getMaxScaleOnAxis();

    // 双击缩放不误触单击显隐。
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(center);
    await tester.pumpAndSettle();
    expect(scale(), closeTo(2.5, 0.01));
    expect(chromeOpacity(tester), 0);

    // 再双击复位，恢复翻页。
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(center);
    await tester.pumpAndSettle();
    expect(scale(), closeTo(1, 0.01));
    expect(chromeOpacity(tester), 0);

    // 双指捏合只缩放，不把遮罩切出来。
    final a = await tester.startGesture(
      center - const Offset(36, 0),
      pointer: 1,
    );
    final b = await tester.startGesture(
      center + const Offset(36, 0),
      pointer: 2,
    );
    await tester.pump(const Duration(milliseconds: 20));
    await a.moveBy(const Offset(-54, 0));
    await b.moveBy(const Offset(54, 0));
    await tester.pump(const Duration(milliseconds: 20));
    await a.up();
    await b.up();
    await tester.pumpAndSettle();
    expect(scale(), greaterThan(1.1));
    expect(chromeOpacity(tester), 0);

    // 复位后横滑仍翻到第二张，最后从隐藏态下拉关闭。
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(center);
    await tester.pumpAndSettle();
    final pages = find.byType(PageView);
    await tester.drag(pages, const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(tester.widget<PageView>(pages).controller!.page, closeTo(1, 0.01));
    expect(chromeOpacity(tester), 0);

    await tester.drag(find.byType(ImageViewerPage), const Offset(0, 220));
    await tester.pumpAndSettle();
    expect(find.byType(ImageViewerPage), findsNothing);
  });

  testWidgets('沉浸态长按图片打开操作菜单，关闭后遮罩不自行弹出', (tester) async {
    await openViewer(tester, const [
      Pic(
        thumb: 'https://wx1.sinaimg.cn/orj360/long-press.jpg',
        large: 'https://wx1.sinaimg.cn/large/long-press.jpg',
        width: 800,
        height: 600,
        heroTag: 'long-press',
      ),
    ]);

    expect(chromeOpacity(tester), 0);
    await tester.longPressAt(const Offset(400, 300));
    await tester.pumpAndSettle();
    expect(find.text('保存图片'), findsOneWidget);
    expect(find.text('复制图片链接'), findsOneWidget);
    expect(chromeOpacity(tester), 0);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('保存图片'), findsNothing);
    expect(chromeOpacity(tester), 0);
    expect(find.byTooltip('保存图片').hitTestable(), findsNothing);
  });
}
