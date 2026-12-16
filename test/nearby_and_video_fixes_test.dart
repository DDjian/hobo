import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hobo/data/api.dart';
import 'package:hobo/data/follow_tags.dart';
import 'package:hobo/data/models.dart';
import 'package:hobo/data/repo.dart';
import 'package:hobo/data/settings.dart';
import 'package:hobo/data/store.dart';
import 'package:hobo/ui/localizations.dart';
import 'package:hobo/ui/pages/nearby_page.dart';
import 'package:hobo/ui/pages/video_page.dart';
import 'package:hobo/ui/theme.dart';
import 'package:hobo/ui/widgets/city_strip.dart';
import 'package:hobo/ui/widgets/status_card.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _json(String text) {
  final decoded = jsonDecode(text);
  return {for (final e in (decoded as Map).entries) e.key.toString(): e.value};
}

class _FakeNearbyRepo extends Repo {
  _FakeNearbyRepo({
    required super.store,
    required super.settings,
    required super.followTags,
  });

  final List<({String lat, String lon, String? maxId})> calls = [];

  @override
  Future<FeedPage> nearby(
    String lat,
    String lon, {
    String? maxId,
    bool force = false,
  }) async {
    calls.add((lat: lat, lon: lon, maxId: maxId));
    return FeedPage(
      [
        Status(
          id: '90001',
          mid: '90001',
          textHtml: '同城测试微博 $lat,$lon',
          createdAt: '刚刚',
          source: '微博',
          user: const User(id: '100', name: '同城博主'),
        ),
      ],
      'p=2|cursor_1',
    );
  }

  @override
  Future<List<NearbyPlace>> nearbyCities({bool force = false}) async => const [
    NearbyPlace('北京', 39.9042, 116.4074),
    NearbyPlace('上海', 31.2304, 121.4737),
  ];
}

void main() {
  group('同城接口与分页修复', () {
    test('Api.url 保留 base 中已有的查询参数并与新参数合并', () {
      final built = Api.url(
        'https://m.weibo.cn/api/feed/trendtop?containerid=102803_2222',
        {'lat': '31.2304', 'lon': '121.4737'},
      );
      final uri = Uri.parse(built);
      expect(uri.queryParameters['containerid'], '102803_2222');
      expect(uri.queryParameters['lat'], '31.2304');
      expect(uri.queryParameters['lon'], '121.4737');

      final overridden = Api.url(
        'https://m.weibo.cn/api/feed/trendtop?containerid=old',
        {'containerid': 'new'},
      );
      expect(Uri.parse(overridden).queryParameters['containerid'], 'new');
    });

    test('Repo.parseNearbyCursor 正确拆解同城分页游标与页码', () {
      expect(Repo.parseNearbyCursor(null), (page: 1, rawMaxId: null));
      expect(
        Repo.parseNearbyCursor('p=2|2_-_m_-_121.47_31.23'),
        (page: 2, rawMaxId: '2_-_m_-_121.47_31.23'),
      );
      expect(
        Repo.parseNearbyCursor('legacy_cursor'),
        (page: 2, rawMaxId: 'legacy_cursor'),
      );
    });

    test('同城来源只保留不重复的地名，不改变正常客户端名', () {
      expect(compactStatusSource('天秤座 3小时前 来自上海', '发布于 上海'), isEmpty);
      expect(compactStatusSource('处女座 来自上海 1人互动过', '发布于 上海'), isEmpty);
      expect(compactStatusSource('白羊座 来自 上海 26人互动过', '浙江'), '来自上海');
      expect(compactStatusSource('天秤座 iPhone 17', '上海'), '天秤座 iPhone 17');
      expect(compactStatusSource('微博网页版', ''), '微博网页版');
    });

    testWidgets('同城首次加载不请求位置，按需定位只传城市中心，失败后仍能手选', (tester) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      var requests = 0;
      String? error;
      messenger.setMockMethodCallHandler(CityLocator.channel, (call) async {
        expect(call.method, 'locate');
        requests++;
        if (error != null) throw PlatformException(code: error);
        return [39.91, 116.40];
      });
      addTearDown(() => messenger.setMockMethodCallHandler(CityLocator.channel, null));
      await tester.runAsync(() => CityLocator.cities);
      SharedPreferences.setMockInitialValues({});
      final setup = await tester.runAsync(() async {
        final dir = await Directory.systemTemp.createTemp('hobo_nearby_');
        final store = await Store.open(dir);
        final prefs = await SharedPreferences.getInstance();
        return (dir: dir, store: store, prefs: prefs);
      });
      final dir = setup!.dir;
      final store = setup.store;
      final settings = Settings(setup.prefs);
      final tags = FollowTags(store);
      final repo = _FakeNearbyRepo(
        store: store,
        settings: settings,
        followTags: tags,
      );
      addTearDown(() {
        repo.dispose();
        if (dir.existsSync()) {
          try {
            dir.deleteSync(recursive: true);
          } on Object {
            // 忽略 Windows 文件句柄延迟释放。
          }
        }
      });

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<Store>.value(value: store),
            ChangeNotifierProvider<Settings>.value(value: settings),
            ChangeNotifierProvider<FollowTags>.value(value: tags),
            ChangeNotifierProvider<Repo>.value(value: repo),
          ],
          child: PrismApp(
            theme: hoboTheme(
              brightness: Brightness.light,
              accentArgb: 0xFF007AFF,
            ),
            localizationsDelegates: HoboUiLocalizations.delegates,
            supportedLocales: const [Locale('zh', 'CN')],
            locale: const Locale('zh', 'CN'),
            builder: (context, child) => AdaptiveLayoutScope(
              layout: AdaptiveLayout.phone,
              child: ViewScope(
                size: const Size(412, 915),
                isMobile: true,
                child: child ?? const SizedBox.shrink(),
              ),
            ),
            home: const NearbyPage(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(repo.calls, hasLength(1));
      expect(find.textContaining('同城测试微博 31.2304,121.4737'), findsOneWidget);
      expect(find.text('切换城市'), findsOneWidget);
      expect(requests, 0);
      await tester.tap(find.text('定位'));
      await tester.pumpAndSettle();
      expect(requests, 1);
      expect(settings.nearbyPlaceName, '北京');
      expect(repo.calls.last, (lat: '39.9075', lon: '116.3972', maxId: null));
      for (final code in ['denied', 'timeout', 'disabled']) {
        error = code;
        await tester.tap(find.text('定位'));
        await tester.pumpAndSettle();
        expect(repo.calls, hasLength(2));
        expect(find.text('北京'), findsOneWidget);
      }
      expect(requests, 4);
      await tester.tap(find.text('切换城市'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText), '杭州');
      await tester.pumpAndSettle();
      await tester.tap(find.text('杭州').last);
      await tester.pumpAndSettle();
      expect(settings.nearbyPlaceName, '杭州');
      expect(repo.calls.last, (lat: '30.2936', lon: '120.1614', maxId: null));
      expect(requests, 4);
    });
  });

  group('视频过期预刷新与分组/桌面端兼容修复', () {
    test('shouldRefreshVideoBeforePlayback 对已过期快照直链返回 true，对新鲜直链返回 false', () {
      final now = DateTime.fromMillisecondsSinceEpoch(1797345000 * 1000);
      const expired = 1797300000;
      const fresh = 1797350000;

      const expiredVideo = VideoInfo(
        title: '过期快照视频',
        cover: '',
        url: 'https://f.video.weibocdn.com/o0/a.mp4?Expires=$expired&ssig=old',
        statusId: '5376167297422515',
      );
      expect(
        shouldRefreshVideoBeforePlayback(expiredVideo, null, now: now),
        isTrue,
      );

      const freshVideo = VideoInfo(
        title: '新鲜视频',
        cover: '',
        url: 'https://f.video.weibocdn.com/o0/a.mp4?Expires=$fresh&ssig=new',
        statusId: '5376167297422515',
      );
      expect(
        shouldRefreshVideoBeforePlayback(freshVideo, null, now: now),
        isFalse,
      );

      const noIdVideo = VideoInfo(
        title: '无微博id',
        cover: '',
        url: 'https://f.video.weibocdn.com/o0/a.mp4?Expires=$expired&ssig=old',
      );
      expect(
        shouldRefreshVideoBeforePlayback(noIdVideo, null, now: now),
        isFalse,
      );
    });

    test('matchQualityAfterRefresh 在刷新后尽量保持原清晰度档位', () {
      const fresh = VideoInfo(
        title: 't',
        cover: '',
        url: 'https://f.video.weibocdn.com/o0/720.mp4',
        qualities: [
          VideoQuality(
            label: '高清 1080p',
            url: 'https://f.video.weibocdn.com/o0/1080.mp4',
            height: 1080,
          ),
          VideoQuality(
            label: '高清 720p',
            url: 'https://f.video.weibocdn.com/o0/720.mp4',
            height: 720,
          ),
          VideoQuality(
            label: '标清 480p',
            url: 'https://f.video.weibocdn.com/o0/480.mp4',
            height: 480,
          ),
        ],
      );
      const preferred = VideoQuality(
        label: '标清 480p',
        url: 'https://f.video.weibocdn.com/o0/old_480.mp4',
        height: 480,
      );
      expect(
        matchQualityAfterRefresh(fresh, preferred)?.url,
        'https://f.video.weibocdn.com/o0/480.mp4',
      );
    });

    test('桌面端 story/无 video 标记但含 playback_list 的卡片可解析，且低于 720p 也优先 H.264', () {
      final freshSec = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600;
      final status = Status.from(
        _json('''
        {
          "id": "5380000000000001",
          "text": "分组短视频",
          "page_info": {
            "type": "11",
            "object_type": "story",
            "page_title": "故事视频",
            "page_pic": "http://wx1.sinaimg.cn/orj480/story.jpg",
            "media_info": {
              "playback_list": [
                {
                  "meta": {"type": 1},
                  "play_info": {
                    "mime": "video/mp4",
                    "label": "hevc_mp4_hd",
                    "video_codecs": "hev1.1.6.L93.B0",
                    "width": 540,
                    "height": 960,
                    "url": "https://f.video.weibocdn.com/o0/hevc540.mp4?Expires=$freshSec"
                  }
                },
                {
                  "meta": {"type": 1},
                  "play_info": {
                    "mime": "video/mp4",
                    "label": "mp4_hd",
                    "video_codecs": "avc1.64001f",
                    "width": 540,
                    "height": 960,
                    "url": "https://f.video.weibocdn.com/o0/avc540.mp4?Expires=$freshSec"
                  }
                }
              ]
            }
          }
        }
        '''),
      );
      expect(status?.video, isNotNull);
      expect(status!.video!.url, contains('avc540.mp4'));
    });

    test('mix_media_info 与 page_info 指向同一视频的不同清晰度时不重复成两条视频', () {
      final status = Status.from(
        _json('''
        {
          "id": "5376058614350598",
          "text": "同一条视频",
          "mix_media_info": {
            "items": [
              {
                "type": "video",
                "data": {
                  "page_pic": {"url": "https://wx1.sinaimg.cn/orj480/cover_a.jpg"},
                  "media_info": {
                    "stream_url_hd": "https://f.video.weibocdn.com/o0/same720.mp4?label=mp4_720p"
                  }
                }
              }
            ]
          },
          "page_info": {
            "type": "video",
            "page_title": "标题",
            "page_pic": {"url": "https://wx2.sinaimg.cn/orj480/cover_b.jpg"},
            "urls": {
              "mp4_720p_mp4": "https://f.video.weibocdn.com/o0/same720.mp4?label=mp4_720p",
              "mp4_hd_mp4": "https://f.video.weibocdn.com/o0/same480.mp4?label=mp4_hd"
            },
            "media_info": {
              "stream_url_hd": "https://f.video.weibocdn.com/o0/same480.mp4?label=mp4_hd",
              "stream_url": "https://f.video.weibocdn.com/o0/same480.mp4?label=mp4_hd"
            }
          }
        }
        '''),
      );
      expect(status, isNotNull);
      expect(status!.videos, hasLength(1));
      expect(status.video!.qualities.length, 2);
    });

    test('isDirectVideoMediaUrl 支持 hevc 流并拒绝非视频后缀', () {
      expect(
        isDirectVideoMediaUrl(
          'https://f.video.weibocdn.com/o0/stream?label=hevc_mp4_hd&ssig=abc',
        ),
        isTrue,
      );
      expect(
        isDirectVideoMediaUrl(
          'https://wx1.sinaimg.cn/large/a.jpg?label=mp4_hd',
        ),
        isFalse,
      );
    });
  });
}
