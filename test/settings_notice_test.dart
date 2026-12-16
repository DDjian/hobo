import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hobo/data/follow_tags.dart';
import 'package:hobo/data/models.dart';
import 'package:hobo/data/notice_center.dart';
import 'package:hobo/data/repo.dart';
import 'package:hobo/data/settings.dart';
import 'package:hobo/data/store.dart';
import 'package:hobo/ui/chrome.dart';
import 'package:hobo/ui/localizations.dart';
import 'package:hobo/ui/pages/notice_center_page.dart';
import 'package:hobo/ui/pages/settings_page.dart';
import 'package:hobo/ui/theme.dart';
import 'package:hobo/ui/widgets/common.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Directory tmp;
  late Settings settings;
  late Store store;
  late FollowTags tags;
  late Repo repo;
  late NoticeCenter center;
  late ChromeController chrome;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    tmp = Directory.systemTemp.createTempSync('hobo_settings_notice_test_');
    settings = Settings(prefs);
    settings.applyNotifyInterval(NotifyInterval.off);
    store = await Store.open(tmp);
    tags = FollowTags(store);
    repo = Repo(store: store, settings: settings, followTags: tags);
    repo.session = Session(
      cookie: 'SUB=token',
      uid: '42',
      savedAt: DateTime.now().millisecondsSinceEpoch,
    );
    center = NoticeCenter(
      repo: repo,
      settings: settings,
      store: store,
      commentLoader: ({required force}) async => NoticeBatch<Comment>([
        Comment(
          id: '1',
          textHtml: '好看',
          createdAt: '1000',
          user: User(id: 'u1', name: '小明'),
        ),
      ]),
      likeLoader: ({required force}) async => const NoticeBatch<LikeNotice>([]),
    );
    chrome = ChromeController();
  });

  tearDown(() {
    center.dispose();
    chrome.dispose();
    repo.dispose();
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  testWidgets('设置里有通知分组：四个开关 + 通知中心入口', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    // 先拉一次，拿到 1 条评论未读，入口那行才有「条未读」。
    await center.refresh(announce: false);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: settings),
          Provider.value(value: store),
          ChangeNotifierProvider.value(value: tags),
          ChangeNotifierProvider.value(value: repo),
          ChangeNotifierProvider.value(value: center),
          ChangeNotifierProvider.value(value: chrome),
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
          home: const SettingsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 滚到这一组的最后一行，整组就都落在屏幕中间了（贴着顶栏会点不到）。
    final scrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('自动检查'),
      240,
      scrollable: scrollable,
    );
    await tester.pumpAndSettle();
    for (final label in ['通知中心', '评论通知', '点赞通知', '新通知横幅']) {
      expect(find.text(label), findsWidgets, reason: '缺少「$label」');
    }
    expect(find.textContaining('条未读'), findsOneWidget);

    expect(tester.widget<Text>(find.text('评论通知')).style?.fontSize, 14);
    final toggle = find.descendant(
      of: find.ancestor(of: find.text('点赞通知'), matching: find.byType(HoboRow)),
      matching: find.byType(Switch),
    );
    final before = settings.notifyLikes;
    await tester.ensureVisible(toggle);
    await tester.pumpAndSettle();
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(settings.notifyLikes, !before);
    await tester.ensureVisible(find.text('自动检查'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('自动检查'));
    await tester.pumpAndSettle();
    expect(find.text('自动检查通知'), findsOneWidget);
    await tester.tap(find.text('每 30 分钟'));
    await tester.pumpAndSettle();
    expect(settings.notifyInterval, NotifyInterval.thirty);
    await tester.tap(find.text('自动检查'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('关闭自动检查'));
    await tester.pumpAndSettle();
    expect(settings.notifyInterval, NotifyInterval.off);
    await tester.ensureVisible(find.text('通知中心'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('通知中心'));
    await tester.pumpAndSettle();
    expect(find.byType(NoticeCenterPage), findsOneWidget);
  });
}
