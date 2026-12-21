// 评论区按时间排序楼中楼 + 铁粉头衔标识回归测试。
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hobo/data/models.dart';
import 'package:hobo/data/settings.dart';
import 'package:hobo/ui/theme.dart';
import 'package:hobo/ui/widgets/comment_tile.dart';
import 'package:hobo/ui/widgets/reading_style.dart';
import 'package:hobo/ui/widgets/remote_image.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _json(String raw) {
  final decoded = jsonDecode(raw);
  return {for (final e in (decoded as Map).entries) e.key.toString(): e.value};
}

Widget _wrap(Widget child, Settings settings, {Brightness brightness = Brightness.light}) {
  return ChangeNotifierProvider<Settings>.value(
    value: settings,
    child: PrismApp(
      theme: hoboTheme(brightness: brightness, accentArgb: 0xFF007AFF),
      home: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(width: 400, child: child),
      ),
    ),
  );
}

RichText _richWith(WidgetTester tester, String text) {
  return tester
      .widgetList<RichText>(find.byType(RichText))
      .firstWhere((rich) => rich.text.toPlainText().contains(text));
}

Color? _colorOf(RichText rich, String text) {
  Color? findColor(InlineSpan span, Color? inherited) {
    if (span is! TextSpan) return null;
    final color = span.style?.color ?? inherited;
    if (span.text?.contains(text) == true) return color;
    for (final child in span.children ?? const <InlineSpan>[]) {
      final match = findColor(child, color);
      if (match != null) return match;
    }
    return null;
  }

  return findColor(rich.text, null);
}

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  group('按时间排序评论（buildComments flow=1）与楼中楼解析', () {
    test('保留一级评论楼中楼预览、total_number、游标以及正确的子评论回复目标', () {
      final root = _json('''
      {
        "ok": 1,
        "max_id": 5376503424484988,
        "max_id_type": 0,
        "data": [
          {
            "idstr": "5376504214586427",
            "rootidstr": "5376504214586427",
            "created_at": "Tue Dec 15 21:39:17 +0800 2026",
            "text": "平安",
            "source": "广东",
            "like_counts": 12,
            "total_number": 10,
            "user": {
              "idstr": "8418979552",
              "screen_name": "小鱼",
              "fansIcon": {
                "lighting": true,
                "name": "loyal_fans",
                "icon_url": "https://h5.sinaimg.cn/upload/114/962/2022/07/08/member_1_bigfan2_3.png"
              }
            },
            "comments": [
              {
                "idstr": "5376504290000001",
                "rootidstr": "5376504214586427",
                "created_at": "Tue Dec 15 21:39:30 +0800 2026",
                "text": "直接回复顶层",
                "user": {
                  "idstr": "111",
                  "screen_name": "粉丝甲",
                  "fansIcon": {
                    "lighting": true,
                    "name": "loyal_fans",
                    "icon_url": "https://h5.sinaimg.cn/upload/114/962/2022/07/08/member_0_bigfan1_3.png"
                  }
                },
                "reply_comment": {
                  "idstr": "5376504214586427",
                  "text": "平安",
                  "user": {"idstr": "8418979552", "screen_name": "小鱼"}
                }
              },
              {
                "idstr": "5376504290000002",
                "rootidstr": "5376504214586427",
                "created_at": "Tue Dec 15 21:39:50 +0800 2026",
                "text": "同意你的看法",
                "user": {
                  "idstr": "222",
                  "screen_name": "粉丝乙",
                  "fansIcon": {
                    "lighting": false,
                    "name": "",
                    "icon_url": "https://h5.sinaimg.cn/upload/114/962/2022/07/08/member_3_bigfan1_1.png"
                  }
                },
                "reply_comment": {
                  "idstr": "5376504290000001",
                  "text": "直接回复顶层",
                  "user": {"idstr": "111", "screen_name": "粉丝甲"}
                }
              }
            ]
          }
        ]
      }
      ''');

      final page = parseBuildCommentsPage(root);
      expect(page.maxId, '5376503424484988');
      expect(page.items.length, 1);

      final parent = page.items.single;
      expect(parent.replyCount, 10);
      expect(parent.replies.length, 2);
      expect(parent.fanBadge?.tier, FanTier.gold);
      expect(parent.fanBadge?.level, 3);
      expect(parent.fanBadge?.label, '金粉3');

      // 直接回复 rootid 的子评论不重复套一层 reply。
      final sub1 = parent.replies[0];
      expect(sub1.reply, isNull);
      expect(sub1.fanBadge?.tier, FanTier.iron);
      expect(sub1.fanBadge?.label, '铁粉3');

      // 回复另一条子评论的回复正确保留 reply.user。
      final sub2 = parent.replies[1];
      expect(sub2.reply?.user?.name, '粉丝甲');
      // lighting == false 的未点亮粉丝牌不显示铁粉标识。
      expect(sub2.fanBadge, isNull);
    });

    test('hotflow 的 comment_badge 正确解析铁粉/金粉/钻粉及等级', () {
      final diamond = Comment.from(_json('''
      {
        "id": "c1",
        "text": "来打卡",
        "user": {"id": "1", "screen_name": "铁粉A"},
        "comment_badge": [
          {
            "pic_url": "https://h5.sinaimg.cn/upload/114/962/2022/07/08/member_vvip2_bigfan3_4.png",
            "name": "loyal_fans",
            "type_and_level": "3_4"
          }
        ]
      }
      '''))!;
      expect(diamond.fanBadge?.tier, FanTier.diamond);
      expect(diamond.fanBadge?.level, 4);
      expect(diamond.fanBadge?.label, '钻粉4');

      final iron = Comment.from(_json('''
      {
        "id": "c2",
        "text": "支持",
        "user": {"id": "2", "screen_name": "铁粉B"},
        "comment_badge": [
          {
            "pic_url": "https://h5.sinaimg.cn/upload/114/962/2022/07/08/member_0_bigfan1_2.png",
            "name": "loyal_fans"
          }
        ]
      }
      '''))!;
      expect(iron.fanBadge?.tier, FanTier.iron);
      expect(iron.fanBadge?.level, 2);
      expect(iron.fanBadge?.label, '铁粉2');
    });

    test('兜底旧接口 api/comments/show 的 reply_text 也能解析出被回复内容', () {
      final legacy = Comment.from(_json('''
      {
        "id": "c3",
        "text": "回复@小明:确实",
        "reply_id": "c0",
        "reply_text": "原评论内容",
        "user": {"id": "3", "screen_name": "小红"}
      }
      '''))!;
      expect(legacy.reply, isNotNull);
      expect(legacy.reply!.id, 'c0');
      expect(legacy.reply!.plainText, '原评论内容');
    });
  });

  group('铁粉头衔标识 UI 渲染', () {
    testWidgets('CommentTile 在卡片、融合与楼中楼内联中正确展示铁粉/金粉/钻粉头衔且不溢出', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final settings = Settings(await SharedPreferences.getInstance());
      const comment = Comment(
        id: 'p1',
        user: User(id: 'u1', name: '忠实粉丝昵称', verified: true),
        textHtml: '好喜欢这条微博',
        fanBadge: FanBadge(tier: FanTier.diamond, level: 4),
        replyCount: 5,
        replies: [
          Comment(
            id: 'r1',
            user: User(id: 'u2', name: '子评铁粉'),
            textHtml: '加一',
            fanBadge: FanBadge(tier: FanTier.iron, level: 3),
          ),
        ],
      );

      for (final style in CommentStyle.values) {
        for (final brightness in Brightness.values) {
          await tester.pumpWidget(
            _wrap(
              CommentTile(
                comment: comment,
                style: style,
                onOpenReplies: () {},
              ),
              settings,
              brightness: brightness,
            ),
          );
          await tester.pump();
          expect(find.byType(FanBadgeChip), findsNWidgets(2));
          expect(find.text('钻粉4'), findsOneWidget);
          expect(find.text('铁粉3'), findsOneWidget);
          expect(find.textContaining('查看全部 5 条回复'), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      }
    });
  });

  group('评论配图标签配色', () {
    const wrapped =
        'https://weibo.cn/sinaurl?u=https%3A%2F%2Fwx1.sinaimg.cn%2Flarge%2Fy.jpg';
    const comment = Comment(
      id: 'pic-label',
      user: User(id: 'u1', name: '带图评论'),
      textHtml:
          "普通正文 <a href='https://wx1.sinaimg.cn/large/x.jpg'>评论配图</a> 后文",
      replyCount: 1,
      replies: [
        Comment(
          id: 'pic-label-reply',
          user: User(id: 'u2', name: '楼中楼'),
          textHtml: "回复内容<a href='$wrapped'>评论配图</a>仍在正文里",
        ),
      ],
    );

    Future<void> expectCommentMediaColor(
      WidgetTester tester,
      Settings settings, {
      required CommentStyle style,
      required Brightness brightness,
    }) async {
      await tester.pumpWidget(
        _wrap(
          CommentTile(
            comment: comment,
            style: style,
            onOpenReplies: () {},
          ),
          settings,
          brightness: brightness,
        ),
      );
      await tester.pumpAndSettle();

      final context = tester.element(find.byType(CommentTile));
      final expected = context.commentMediaLink;
      final scheme = context.colorScheme;
      final reading =
          settings.readingFeed &&
          settings.commentStyle == CommentStyle.merged &&
          style == CommentStyle.merged;
      final bodyColor = reading ? context.readingInk : scheme.onSurface;
      final page = SurfaceLevel.page.colorOf(scheme);
      final card = SurfaceLevel.card.colorOf(scheme);
      for (final background in {
        scheme.surface,
        context.paper,
        context.insetPaper,
        page,
        card,
        neutralBlockFill(scheme, behind: page),
        neutralBlockFill(scheme, behind: card),
      }) {
        expect(
          _contrast(expected, background),
          greaterThanOrEqualTo(4.5),
          reason: '$brightness / $style 的评论配图在底色 $background 上需可读',
        );
      }
      expect(expected, isNot(bodyColor));
      expect(expected.b, greaterThan(expected.g));
      expect(expected.g, greaterThan(expected.r));

      final main = _richWith(tester, '普通正文');
      expect(main.text.toPlainText(), '普通正文 评论配图 后文');
      expect(_colorOf(main, '评论配图'), expected);
      expect(_colorOf(main, '普通正文'), bodyColor);
      expect(_colorOf(main, '后文'), bodyColor);

      // 楼中楼预览走的是另一条 TextSpan 分支，标签也得分出来。
      final reply = _richWith(tester, '回复内容');
      expect(reply.text.toPlainText(), contains('回复内容评论配图仍在正文里'));
      expect(_colorOf(reply, '评论配图'), expected);
      expect(_colorOf(reply, '仍在正文里'), scheme.onSurface);
    }

    testWidgets('点标签保留原始图片链接，点楼中楼正文仍进回复', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final settings = Settings(await SharedPreferences.getInstance());
      final actions = <String>[];
      await tester.pumpWidget(
        _wrap(
          CommentTile(
            comment: comment,
            onLink: actions.add,
            onOpenReplies: () => actions.add('replies'),
          ),
          settings,
        ),
      );
      final labels = find.textRange.ofSubstring('评论配图');
      await tester.tapOnText(labels.first);
      await tester.tapOnText(labels.last);
      await tester.tapOnText(find.textRange.ofSubstring('回复内容'));
      await tester.pumpAndSettle();
      expect(actions, ['https://wx1.sinaimg.cn/large/x.jpg', wrapped, 'replies']);
    });

    testWidgets('有图的纯文字标记才变蓝，同名正文、昵称和话题保持原色', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final settings = Settings(await SharedPreferences.getInstance());
      await tester.pumpWidget(
        _wrap(
          const CommentTile(
            comment: Comment(
              id: 'plain',
              textHtml: '评论配图功能 @评论配图 #评论配图#',
              replies: [
                Comment(id: 'ordinary', textHtml: '我在讨论 评论配图'),
                Comment(
                  id: 'attached',
                  textHtml: '看这里 [评论配图]',
                  pics: [Pic(thumb: '', large: '')],
                ),
              ],
            ),
          ),
          settings,
        ),
      );
      final context = tester.element(find.byType(CommentTile));
      final main = _richWith(tester, '评论配图功能');
      expect(_colorOf(main, '评论配图功能'), context.ink);
      expect(_colorOf(main, '@评论配图'), context.accent);
      expect(_colorOf(main, '#评论配图#'), context.ink);
      expect(_colorOf(_richWith(tester, '讨论'), '评论配图'), context.ink);
      expect(_colorOf(_richWith(tester, '看这里'), '评论配图'), context.commentMediaLink);
    });

    testWidgets('卡片与融合样式下，浅深色主题的评论配图都是可读蓝色', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final settings = Settings(await SharedPreferences.getInstance())
        ..applyFeedLayout(FeedLayout.flat);
      for (final style in CommentStyle.values) {
        for (final brightness in Brightness.values) {
          await expectCommentMediaColor(
            tester,
            settings,
            style: style,
            brightness: brightness,
          );
        }
      }
    });

    testWidgets('阅读模式分支同样着色，且不把正文一起染蓝', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final settings = Settings(await SharedPreferences.getInstance())
        ..applyFeedLayout(FeedLayout.reading)
        ..applyCommentStyle(CommentStyle.merged);
      for (final brightness in Brightness.values) {
        await expectCommentMediaColor(
          tester,
          settings,
          style: CommentStyle.merged,
          brightness: brightness,
        );
      }
    });
  });
}
