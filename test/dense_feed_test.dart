import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hobo/data/font_scale.dart';
import 'package:hobo/data/models.dart';
import 'package:hobo/data/settings.dart';
import 'package:hobo/ui/localizations.dart';
import 'package:hobo/ui/pages/messages_page.dart';
import 'package:hobo/ui/pages/profile_page.dart';
import 'package:hobo/ui/pages/search_page.dart';
import 'package:hobo/ui/pages/settings_page.dart';
import 'package:hobo/ui/shell.dart';
import 'package:hobo/ui/theme.dart';
import 'package:hobo/ui/widgets/comment_tile.dart';
import 'package:hobo/ui/widgets/common.dart';
import 'package:hobo/ui/widgets/feed_list.dart';
import 'package:hobo/ui/widgets/remote_image.dart';
import 'package:hobo/ui/widgets/status_card.dart';
import 'package:hobo/ui/widgets/weibo_text.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../tool/dense_feed_preview.dart';

const _pic = Pic(thumb: '', large: '', width: 450, height: 960);
const _video = VideoInfo(title: '片段', cover: '', url: 'video.mp4');
Status _post(
  String id,
  String time, {
  List<StatusMedia> media = const [],
  Status? quote,
}) => Status(
  id: id,
  mid: id,
  textHtml: '正文$id',
  createdAt: time,
  source: '客户端',
  region: '浙江',
  user: const User(
    id: 'author',
    name: '作者',
    verified: true,
    mbtype: 12,
    mbrank: 4,
    svip: true,
    fanBadge: FanBadge(tier: FanTier.gold),
  ),
  media: media,
  retweeted: quote,
);

Widget _host(Settings settings, Widget child) => ChangeNotifierProvider.value(
  value: settings,
  child: PrismApp(
    theme: hoboTheme(brightness: Brightness.light, accentArgb: 0),
    localizationsDelegates: HoboUiLocalizations.delegates,
    supportedLocales: const [Locale('zh', 'CN')],
    locale: const Locale('zh', 'CN'),
    builder: (context, inner) => ViewScope(
      size: MediaQuery.sizeOf(context),
      isMobile: true,
      child: inner!,
    ),
    home: Align(
      alignment: Alignment.topLeft,
      child: SizedBox(width: 390, child: child),
    ),
  ),
);

void main() {
  late SharedPreferences prefs;
  late Settings settings;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    settings = Settings(prefs);
  });

  test('默认紧凑阅读，独立偏好可读回，老用户评论覆写优先', () async {
    expect(settings.feedLayout, FeedLayout.reading);
    expect(settings.feedDensity, FeedDensity.compact);
    expect(settings.feedMediaMode, FeedMediaMode.normal);
    expect(settings.compactNavigation, isTrue);
    expect(settings.commentStyle, CommentStyle.merged);
    expect([
      settings.newestFirst,
      settings.timeOnly,
      settings.hideVerified,
      settings.hideMembership,
      settings.hideFanBadge,
    ], everyElement(isFalse));
    settings.applyFeedLayout(FeedLayout.card);
    expect(settings.commentStyle, CommentStyle.card);
    settings
      ..applyCommentStyle(CommentStyle.merged)
      ..applyFeedDensity(FeedDensity.standard)
      ..applyFeedMediaMode(FeedMediaMode.textOnly)
      ..applyCompactNavigation(false)
      ..applyNewestFirst(true)
      ..applyTimeOnly(true)
      ..applyHideVerified(true)
      ..applyHideMembership(true)
      ..applyHideFanBadge(true);
    final restored = Settings(prefs);
    expect(restored.feedLayout, FeedLayout.card);
    expect(restored.feedDensity, FeedDensity.standard);
    expect(restored.feedMediaMode, FeedMediaMode.textOnly);
    expect(restored.compactNavigation, isFalse);
    expect(restored.commentStyle, CommentStyle.merged);
    expect([
      restored.newestFirst,
      restored.timeOnly,
      restored.hideVerified,
      restored.hideMembership,
      restored.hideFanBadge,
    ], everyElement(isTrue));
    restored.applyCommentStyle(null);
    expect(Settings(prefs).commentStyle, CommentStyle.card);
    await prefs.setString('comment_style', 'card');
    await prefs.setString('feed_layout', 'future-value');
    expect(Settings(prefs).readingFeed, isTrue);
    expect(Settings(prefs).commentStyle, CommentStyle.card);
  });

  test('跨页按时间稳定倒排，保留游标、原始顺序和点赞更新', () async {
    String? seen;
    final feed =
        FeedController((cursor, {required force}) async {
          seen = cursor;
          return FeedPage([
            _post('new', '9000'),
            _post('equal', '4000'),
          ], 'next');
        })..restore([
          _post('old', '1000'),
          _post('unknown', ''),
          _post('first', '4000'),
        ], cursor: 'saved');
    addTearDown(feed.dispose);
    expect(feed.displayItems(true).first.id, 'first');
    await feed.loadMore();
    expect(seen, 'saved');
    expect(feed.cursor, 'next');
    expect(feed.displayItems(true).map((s) => s.id), [
      'new',
      'first',
      'equal',
      'old',
      'unknown',
    ]);
    expect(feed.displayItems(false).map((s) => s.id), [
      'old',
      'unknown',
      'first',
      'new',
      'equal',
    ]);
    feed.replace(feed.items.first.copyWith(liked: true));
    expect(feed.displayItems(true)[3].liked, isTrue);
    feed.remove('new');
    expect(feed.displayItems(true).first.id, 'first');
  });

  testWidgets('三档尺寸、转发竖线、单图 Hero 和卡片回切', (tester) async {
    settings.applyFeedLayout(FeedLayout.flat);
    final status = _post(
      'a',
      '刚刚',
      media: const [StatusMedia.pic(_pic)],
      quote: _post('b', '刚刚'),
    );
    final feed = FeedController(
      (_, {required force}) async => const FeedPage([], null),
    )..restore([status, _post('c', '刚刚')], atEnd: true);
    addTearDown(feed.dispose);
    String? opened;
    await tester.pumpWidget(
      _host(
        settings,
        StatusList(
          controller: feed,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          onOpenImage: (pics, i) => opened = pics[i].heroTag,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final first = find.byType(StatusCard).first;
    expect(tester.getSize(first).width, 390);
    expect(
      tester.getBottomLeft(first).dy,
      tester.getTopLeft(find.byType(StatusCard).at(1)).dy,
    );
    final quote = find
        .descendant(
          of: find.byType(RetweetBlock),
          matching: find.byType(Container),
        )
        .first;
    final decoration =
        tester.widget<Container>(quote).decoration! as BoxDecoration;
    expect((decoration.border! as Border).left.width, 2);
    final hero = find
        .descendant(of: find.byType(PicGrid).first, matching: find.byType(Hero))
        .first;
    await tester.tap(hero);
    expect(opened, tester.widget<Hero>(hero).tag);
    for (final (density, size, font, leading, cap) in [
      (FeedDensity.compact, 32.0, 14.5, 1.32, 180.0),
      (FeedDensity.standard, 36.0, 15.0, 1.38, 220.0),
      (FeedDensity.comfortable, 40.0, 16.0, 1.42, 320.0),
    ]) {
      settings.applyFeedDensity(density);
      await tester.pump();
      expect(tester.getSize(find.byType(Avatar).first).width, size);
      expect(tester.getSize(find.byType(ActionRow).first).height, size);
      final style = tester
          .widget<WeiboText>(find.byType(WeiboText).first)
          .style!;
      expect(style.fontSize, font);
      expect(style.height, leading);
      expect(tester.getSize(hero).height, closeTo(cap, 0.01));
    }
    settings.applyFeedLayout(FeedLayout.card);
    await tester.pumpAndSettle();
    expect(tester.getSize(first).width, 358);
    expect(
      find.descendant(of: first, matching: find.byType(HoboCard)),
      findsOneWidget,
    );
    expect(tester.getSize(hero).height, greaterThan(220));
  });

  testWidgets('隐藏标识和来源，混排折叠可看全图、纯文本可播放，详情仍保留媒体', (tester) async {
    final status = _post(
      'a',
      '刚刚',
      media: const [
        StatusMedia.pic(_pic),
        StatusMedia.video(_video),
        StatusMedia.pic(_pic),
      ],
    );
    List<Pic>? opened;
    List<VideoInfo>? played;
    Widget host({bool detail = false}) => _host(
      settings,
      SingleChildScrollView(
        child: StatusCard(
          status: status,
          detail: detail,
          onImage: (pics, i) => opened = pics,
          onVideo: (videos, i) => played = videos,
        ),
      ),
    );
    await tester.pumpWidget(host());
    await tester.pumpAndSettle();
    expect(find.byType(VerifiedBadge), findsOneWidget);
    expect(find.byType(MemberBadge), findsOneWidget);
    expect(find.byType(FanBadgeChip), findsOneWidget);
    expect(find.textContaining('浙江'), findsOneWidget);
    settings
      ..applyHideVerified(true)
      ..applyHideMembership(true)
      ..applyHideFanBadge(true)
      ..applyTimeOnly(true)
      ..applyFeedMediaMode(FeedMediaMode.collapsed);
    await tester.pump();
    expect(find.byType(VerifiedBadge), findsNothing);
    expect(find.byType(MemberBadge), findsNothing);
    expect(find.byType(FanBadgeChip), findsNothing);
    expect(find.textContaining('客户端'), findsNothing);
    expect(find.textContaining('浙江'), findsNothing);
    expect(find.byType(PicGrid), findsNothing);
    expect(find.text('片段'), findsOneWidget);
    await tester.tap(find.text('[查看 2 张图片]'));
    expect(opened, [_pic, _pic]);
    settings.applyFeedMediaMode(FeedMediaMode.textOnly);
    await tester.pump();
    expect(find.byType(RemoteImage), findsOneWidget, reason: '只保留头像');
    await tester.tap(find.text('[播放 1 个视频]'));
    expect(played, [_video]);
    await tester.pumpWidget(host(detail: true));
    await tester.pumpAndSettle();
    expect(find.byType(PicGrid), findsNWidgets(2));
    expect(find.text('片段'), findsOneWidget);
    settings.applyCommentStyle(CommentStyle.card);
    await tester.pump();
    expect(find.byType(HoboCard), findsOneWidget);
  });

  testWidgets('从设置分组切换媒体和导航，选择即时刷新', (tester) async {
    await tester.pumpWidget(
      _host(
        settings,
        SingleChildScrollView(
          child: Consumer<Settings>(
            builder: (_, value, _) => FeedReadingSection(settings: value),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('信息流与阅读密度'), findsOneWidget);
    await tester.tap(find.text('媒体显示模式'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('图片折叠'));
    await tester.pumpAndSettle();
    expect(settings.feedMediaMode, FeedMediaMode.collapsed);
    expect(find.text('图片折叠'), findsOneWidget);
    final toggle = find.descendant(
      of: find.ancestor(of: find.text('紧凑导航栏'), matching: find.byType(HoboRow)),
      matching: find.byType(Switch),
    );
    await tester.ensureVisible(toggle);
    await tester.pumpAndSettle();
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(Settings(prefs).compactNavigation, isFalse);
  });

  testWidgets('三栏顺序与切换、侧滑抽屉、头像和返回键', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(369, 822);
    tester.view.padding = const FakeViewPadding(top: 42, bottom: 22);
    final dir = Directory.systemTemp.createTempSync('hobo-drawer-test-');
    final app = (await tester.runAsync(() => previewApp(dir, signedIn: true)))!;
    addTearDown(() async {
      app.repo.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();
    final dock = find.byType(CompactDock);
    final menu = find.byKey(const ValueKey('home-drawer'));
    final labels = find.descendant(of: dock, matching: find.byType(Text));
    expect(tester.widgetList<Text>(labels).map((t) => t.data), [
      '首页',
      '消息',
      '发现',
    ]);
    Future<void> tap(Finder target) async {
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await tap(labels.at(1));
    expect(find.byType(MessagesPage), findsOneWidget);
    await tap(labels.at(2));
    expect(find.byType(SearchPage), findsOneWidget);
    app.settings.applyCompactNavigation(false);
    await tester.pumpAndSettle();
    expect(find.byType(SearchPage), findsOneWidget);
    expect(
      tester.widget<NavigationDock>(find.byType(NavigationDock)).destinations,
      hasLength(4),
    );
    app.settings.applyCompactNavigation(true);
    await tester.pumpAndSettle();
    expect(tester.widget<CompactDock>(dock).selectedIndex, 2);
    await tap(labels.first);
    await tester.dragFrom(const Offset(30, 400), const Offset(245, 0));
    await tester.pumpAndSettle();
    expect(tester.getSize(menu).width, closeTo(369 * .75, .1));
    expect(find.text('主题风格').hitTestable(), findsOneWidget);
    final scroll = find.descendant(of: menu, matching: find.byType(Scrollable));
    expect(
      tester.state<ScrollableState>(scroll).position.maxScrollExtent,
      closeTo(0, .01),
    );
    expect(find.text('1').hitTestable(), findsOneWidget);
    expect(app.settings.feedTab.item, FeedTabItem.recommend);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(menu, findsNothing);
    expect(find.text('退出 Hobo?'), findsNothing);
    await tap(find.byTooltip('功能菜单'));
    await tap(find.descendant(of: menu, matching: find.byType(Avatar)));
    expect(tester.widget<ProfilePage>(find.byType(ProfilePage)).uid, 'u1');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(menu, findsNothing);
    await tap(find.byTooltip('功能菜单'));
    await tap(find.text('我的分组'));
    expect(find.text('徒步'), findsOneWidget);
    await tap(find.text('取消'));
    await tap(find.byTooltip('功能菜单'));
    await tap(find.text('夜间模式'));
    expect(app.settings.darkMode, 2);
    expect(menu, findsOneWidget);
    await tester.tapAt(const Offset(340, 315));
    await tester.pumpAndSettle();
    expect(menu, findsNothing);
    // 从正文中间起手，松手前按实际位移展开；中途回拉不应误切频道。
    final finger = await tester.startGesture(const Offset(178, 360));
    await finger.moveBy(const Offset(92, 0));
    await tester.pump();
    expect(tester.getRect(menu).right, closeTo(92, .1));
    await finger.moveBy(const Offset(-60, 0));
    await tester.pump();
    expect(tester.getRect(menu).right, closeTo(32, .1));
    await finger.up();
    await tester.pumpAndSettle();
    expect(menu, findsNothing);
    expect(app.settings.feedTab.item, FeedTabItem.recommend);
    await tester.dragFrom(const Offset(175, 360), const Offset(172, 0));
    await tester.pumpAndSettle();
    expect(tester.getRect(menu).left, closeTo(0, .1));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tap(find.text('推荐').first);
    await tap(find.text('关注').last);
    expect(app.settings.feedTab.item, FeedTabItem.follow);
    await tester.dragFrom(const Offset(300, 360), const Offset(-230, 0));
    await tester.pumpAndSettle();
    expect(app.settings.feedTab.item, FeedTabItem.recommend);
    expect(menu, findsNothing);
    await tap(find.byTooltip('功能菜单'));
    await tap(find.text('其他功能'));
    await tap(find.text('账号管理'));
    expect(find.text('账号'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(320, 540);
    await tester.pumpAndSettle();
    await tap(find.byTooltip('功能菜单'));
    await tester.drag(scroll, const Offset(0, -260));
    await tester.pumpAndSettle();
    expect(find.text('主题风格').hitTestable(), findsOneWidget);
    await tester.dragFrom(const Offset(200, 340), const Offset(-180, 0));
    await tester.pumpAndSettle();
    expect(menu, findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  testWidgets('真实首页预览：导航避开手势条，随滚动隐藏，切回浮岛保留列表', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 780);
    tester.view.padding = const FakeViewPadding(top: 28, bottom: 24);
    final dir = Directory.systemTemp.createTempSync('hobo-home-test-');
    final app = (await tester.runAsync(() => previewApp(dir)))!;
    addTearDown(() async {
      app.repo.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();
    final dock = find.byType(CompactDock);
    final cards = find.byType(StatusCard);
    expect(tester.getRect(dock), const Rect.fromLTWH(0, 706, 390, 74));
    expect(tester.getTopLeft(cards.first).dy, 84);
    expect(tester.widget<StatusCard>(cards.at(1)).status.id, '2');
    app.settings.applyNewestFirst(true);
    await tester.pumpAndSettle();
    expect(tester.widget<StatusCard>(cards.at(1)).status.id, '3');
    await tester.drag(find.byType(StatusList).first, const Offset(0, -350));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(dock).dy, greaterThanOrEqualTo(780));
    await tester.pump(const Duration(milliseconds: 720));
    expect(app.settings.feedAnchor('', 'recommend')?.id, '3');
    expect(app.store.feedSnapshot('', 'recommend')!.items[1].id, '2');
    await tester.drag(find.byType(StatusList).first, const Offset(0, 460));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(dock).dy, 706);
    app.settings.applyCompactNavigation(false);
    await tester.pumpAndSettle();
    expect(find.byType(NavigationDock), findsOneWidget);
    expect(tester.getTopLeft(cards.first).dy, 138);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  testWidgets('阅读模式下评论和引用分别打开两层正文，滚动收起写评论栏并逐层恢复位置', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(368, 750);
    tester.view.padding = const FakeViewPadding(top: 28, bottom: 22);
    final dir = Directory.systemTemp.createTempSync('hobo-detail-');
    final app = (await tester.runAsync(() => previewApp(dir)))!;
    addTearDown(() async {
      app.repo.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();
    await tester.tap(find.text('推荐').first);
    await tester.pumpAndSettle();
    expect(find.text('切换频道'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(StatusList).first, const Offset(0, -130));
    await tester.pumpAndSettle();
    final quote = find.byType(RetweetBlock);
    final before = tester.getTopLeft(quote);
    expect(find.text('推荐'), findsOneWidget);
    final list = tester.widget<ListView>(
      find
          .descendant(
            of: find.byType(StatusList).first,
            matching: find.byType(ListView),
          )
          .first,
    );
    expect(list.padding!.resolve(TextDirection.ltr).bottom, 22);
    final comment = find.descendant(
      of: find.byType(ActionRow).at(1),
      matching: find.text('34'),
    );
    await tester.tap(comment);
    await tester.pumpAndSettle();
    expect(find.text('正文'), findsOneWidget);
    expect(find.text('评论 34'), findsOneWidget);
    expect(find.text('写评论…'), findsOneWidget);
    expect(find.byType(CompactDock), findsNothing);
    final firstComment = find.byType(CommentTile).first;
    final text = find
        .descendant(of: firstComment, matching: find.byType(WeiboText))
        .first;
    expect(tester.widget<WeiboText>(text).style?.fontSize, 12.5);
    app.settings.adjustFontTuning(FontCategory.comment, scaleSteps: 2);
    await tester.pumpAndSettle();
    expect(tester.widget<WeiboText>(text).style?.fontSize, closeTo(13.75, .01));
    await tester.tap(find.textContaining('周末见，记得带水', findRichText: true));
    await tester.pumpAndSettle();
    expect(find.text('全部回复'), findsOneWidget);
    await tester.tap(find.byType(HoboBackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('按热度'));
    await tester.pumpAndSettle();
    expect(find.text('按时间'), findsOneWidget);
    await tester.drag(
      find.byType(CustomScrollView).first,
      const Offset(0, -66),
    );
    await tester.pumpAndSettle();
    expect(find.text('写评论…'), findsNothing);
    final offset = tester.getTopLeft(quote);
    await tester.tap(quote);
    await tester.pumpAndSettle();
    expect(find.text('评论 340'), findsOneWidget);
    expect(find.text('按热度'), findsOneWidget);
    expect(find.text('写评论…'), findsOneWidget);
    expect(find.textContaining('接驳车在哪', findRichText: true), findsOneWidget);
    await tester.tap(find.byType(HoboBackButton));
    await tester.pumpAndSettle();
    expect(find.text('按时间'), findsOneWidget);
    expect(tester.getTopLeft(quote), offset);
    await tester.drag(find.byType(CustomScrollView).first, const Offset(0, 56));
    await tester.pumpAndSettle();
    expect(find.text('写评论…'), findsOneWidget);
    await tester.tap(find.byType(HoboBackButton));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(quote), before);
    expect(
      tester.getTopLeft(find.byType(CompactDock)).dy,
      greaterThanOrEqualTo(750),
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  testWidgets('阅读模式在 320dp 窄屏和 130% 字号下仍可操作，隐藏标识同步到评论', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 800);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final quote = _post('b', '刚刚');
    final post = _post('a', '刚刚', quote: quote);
    var more = false;
    await tester.pumpWidget(
      _host(
        settings,
        SingleChildScrollView(
          child: Column(
            children: [
              StatusCard(status: post, onLongPress: () => more = true),
              CommentTile(
                comment: Comment(
                  id: 'reply',
                  user: post.user,
                  likes: 129000,
                  textHtml: '评论内容',
                ),
                style: CommentStyle.merged,
                authorId: 'author',
                onLike: () {},
                onReply: () {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.bySemanticsLabel('更多'));
    expect(more, isTrue);
    expect(find.byType(FanBadgeChip), findsNWidgets(2));
    settings
      ..applyHideFanBadge(true)
      ..applyHideMembership(true)
      ..applyHideVerified(true);
    await tester.pumpAndSettle();
    expect(find.byType(FanBadgeChip), findsNothing);
    expect(find.byType(VerifiedBadge), findsNothing);
    expect(find.byType(MemberBadge), findsNothing);
    expect(find.text('博主'), findsOneWidget);
  });
}
