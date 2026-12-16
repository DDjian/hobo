/// 在临时目录和独立偏好中预览真实首页、看图页和详情页。
/// flutter run -t tool/dense_feed_preview.dart
library;

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:flutter/widgets.dart';
import 'package:hobo/app.dart';
import 'package:hobo/data/favorites_paging.dart';
import 'package:hobo/data/follow_tags.dart';
import 'package:hobo/data/image_disk_cache.dart';
import 'package:hobo/data/models.dart';
import 'package:hobo/data/repo.dart';
import 'package:hobo/data/settings.dart';
import 'package:hobo/data/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setPrefix('hobo.preview.');
  runApp(
    await previewApp(await Directory.systemTemp.createTemp('hobo-preview-')),
  );
}

Future<HoboApp> previewApp(
  Directory dir, {
  bool signedIn = false,
  Future<bool> Function(String, bool)? onCommentLike,
}) async {
  final settings = Settings(await SharedPreferences.getInstance())
    ..applyAutoCheckUpdate(false)
    ..applyFeedTab(const FeedTabSelection(FeedTabItem.recommend));
  final store = await Store.open(dir);
  final tags = FollowTags(store);
  await ImageDiskCache.init(dir);
  for (var i = 0; i < 4; i++) {
    await _illustration(dir, i);
  }
  final repo = _PreviewRepo(
    store: store,
    settings: settings,
    followTags: tags,
    onCommentLike: onCommentLike,
  );
  if (signedIn) {
    // 仅用于离线预览侧栏和个人主页，不使用设备上的账号。
    repo.session = const Session(cookie: 'SUB=preview', uid: 'u1', savedAt: 1);
    store.saveAccount(
      Account(uid: 'u1', name: '山野观察室', avatar: _url(0), cookie: 'SUB=preview'),
    );
    store.addDraft('日落前的山脊');
  }
  return HoboApp(
    settings: settings,
    store: store,
    followTags: tags,
    repo: repo,
  );
}

String _url(int index) => 'https://preview.invalid/scene-$index.png';

// 预先填充临时图片缓存，不需要账号和外部图床。
Future<void> _illustration(Directory dir, int index) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final colors = [
    [0xff587fa2, 0xffffd8b1, 0xff385b70, 0xff163748],
    [0xffaaa0c4, 0xffffcdc3, 0xff745c86, 0xff352f51],
    [0xff549797, 0xfff4e4af, 0xff397475, 0xff183e42],
    [0xffdd906e, 0xfff8dca2, 0xffad5c49, 0xff542f34],
  ][index].map(Color.new).toList();
  canvas.drawPaint(
    Paint()
      ..shader = ui.Gradient.linear(
        Offset.zero,
        const Offset(0, 342),
        colors.take(2).toList(),
      ),
  );
  canvas.drawCircle(
    Offset(540 - index * 90.0, 133),
    47,
    Paint()..color = const Color(0xfffff2d0),
  );
  for (var i = 0; i < 5; i++) {
    final path = Path()..moveTo(0, 420);
    for (var j = 0; j < 16; j++) {
      path.lineTo(
        j * 48,
        166 +
            i * 44.0 +
            ((j * 71 + i * 43 + index * 13) % 91) -
            (j - 8).abs() * 8,
      );
    }
    path
      ..lineTo(720, 420)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..color = Color.lerp(
          colors[2],
          colors[3],
          i / 4,
        )!.withValues(alpha: 0.4 + 0.15 * i),
    );
  }
  final image = await recorder.endRecording().toImage(720, 420);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  final key = sha256.convert(utf8.encode(_url(index)));
  await File('${dir.path}/images/$key')
      .writeAsBytes(bytes!.buffer.asUint8List());
}

Status _post(
  int id,
  String name,
  String body,
  int minutes, {
  List<int> images = const [],
  Status? quote,
}) {
  final time = DateTime.now().subtract(Duration(minutes: minutes));
  return Status(
    id: '$id',
    mid: '$id',
    textHtml: body,
    createdAt: '${time.millisecondsSinceEpoch}',
    source: id.isEven ? '微博网页版' : 'Android',
    region: '发布于 浙江',
    user: User(
      id: 'u$id',
      name: name,
      avatar: _url(id % 4),
      verified: id.isOdd,
      mbtype: id == 1 ? 12 : 0,
      mbrank: id == 1 ? 6 : 0,
      svip: id == 1,
      fanBadge: id == 2 ? const FanBadge(tier: FanTier.iron, level: 3) : null,
    ),
    retweeted: quote,
    reposts: 5 * id,
    comments: 17 * id,
    attitudes: id == 20 ? 312 : 218 - 11 * id,
    media: [
      for (final i in images)
        StatusMedia.pic(
          Pic(thumb: _url(i), large: _url(i), width: 720, height: 420),
        ),
    ],
  );
}

class _PreviewRepo extends Repo {
  _PreviewRepo({
    required super.store,
    required super.settings,
    required super.followTags,
    this.onCommentLike,
  });

  final Future<bool> Function(String, bool)? onCommentLike;

  @override
  Future<bool> likeComment(String id, {required bool liked}) async =>
      onCommentLike?.call(id, liked) ?? true;

  @override
  Future<FavoritePage> onlineFavorites({
    String? cursor,
    bool force = false,
    Set<String> known = const {},
  }) async => FavoritePage(
    items: posts,
    rawCount: posts.length,
    skipped: 0,
    nextCursor: null,
    reachedEnd: true,
    repeated: false,
  );

  final posts = [
    _post(1, '山野观察室', '清晨六点，山谷的雾终于散了。沿着山脊向东走，正好遇上今天的第一束光。', 8, images: [0]),
    _post(
      2,
      '南风来信',
      '收藏了，周末就走这条线。',
      23,
      quote: _post(
        20,
        '徒步小分队',
        '从北门出发，经过竹林和溪谷，到观景台大约两小时。返程可以坐接驳车，末班车下午五点。',
        55,
      ),
    ),
    _post(3, '城市慢报', '本周六起，江边步道全线开放。沿途新增了三处饮水点，骑行的朋友请留意分道标识。', 12),
    _post(4, '阿禾的相册', '同一片山，不同的黄昏。', 36, images: [1, 2, 3]),
    _post(5, '街角放映室', '今晚七点半，老街广场有一场露天电影。带上折叠椅，早点来占个好位置。', 48),
    _post(6, '空白书店', '新书架装好了，窗边那排留给旅行和自然。', 74, images: [2]),
    _post(
      8,
      '小城漫步',
      '最后一天的晚霞太美了，下次也去这里看日落。',
      92,
      quote: _post(
        9,
        '山间日记',
        '这半个月，每天同一时间拍下的山色。',
        115,
        images: List.generate(15, (i) => i % 4),
      ),
    ),
  ];

  @override
  Future<FeedPage> friends({String? maxId, bool force = false}) async =>
      FeedPage(posts, null);

  @override
  Future<List<FollowGroup>> followGroups({bool force = false}) async => const [
    FollowGroup('hiking', '徒步'),
  ];

  @override
  Future<NoticeBatch<Status>> atMe(int page, {bool force = false}) async =>
      NoticeBatch(
        page == 1
            ? [posts[1], posts[2], posts[3], posts[4], posts[0], posts[5]]
            : [],
      );

  @override
  Future<NoticeBatch<Comment>> atComments(
    int page, {
    bool force = false,
  }) async => NoticeBatch([
    Comment(
      id: 'at1',
      user: posts[1].user,
      textHtml: '这条路线一起去吗？',
      createdAt: '8分钟前',
      status: posts[0],
    ),
  ]);

  @override
  Future<NoticeBatch<Comment>> commentsToMe(
    int page, {
    bool force = false,
  }) async => NoticeBatch([
    for (final (i, text) in [
      '北门旁边就有公交站，周末见！',
      '我也去过这条步道，很适合傍晚散步。',
      '喜欢第三张的光。',
    ].indexed)
      Comment(
        id: 'c$i',
        user: posts[i].user,
        textHtml: text,
        createdAt: '${i * 8 + 3}分钟前',
        status: posts[i + 1],
      ),
  ]);

  @override
  Future<NoticeBatch<LikeNotice>> likesToMe(
    int page, {
    String? cursor,
    bool force = false,
  }) async => NoticeBatch([
    LikeNotice(
      id: 'l1',
      user: posts[1].user,
      status: posts.first,
      createdAt: '17分钟前',
    ),
  ]);

  @override
  Future<List<MessageItem>> messages(int page, {bool force = false}) async =>
      page == 1
      ? [
          for (final (i, text) in [
            '明天早上六点，北门集合。',
            '路线图发你了，记得带水。',
            '周末见！',
          ].indexed)
            MessageItem(
              id: 'm$i',
              user: posts[i].user,
              text: text,
              unread: i == 0 ? 1 : 0,
              createdAt: '${i * 7 + 2}分钟前',
            ),
        ]
      : [];

  @override
  Future<User?> profile(String uid, {bool force = false}) async =>
      posts.first.user;

  @override
  Future<FeedPage> userStatuses(
    String uid, {
    String? sinceId,
    bool force = false,
  }) async => FeedPage([posts.first], null);

  @override
  Future<FeedPage> container(
    String cid, {
    String? sinceId,
    Map<String, String> extra = const {},
    bool force = false,
    String? cookie,
    String? allowPromotedUid,
  }) async => FeedPage(posts, null);

  @override
  Future<FeedPage> nearby(
    String lat,
    String lon, {
    String? maxId,
    bool force = false,
  }) async => FeedPage(posts.reversed.toList(), null);

  @override
  Future<List<NearbyPlace>> nearbyCities({bool force = false}) async =>
      const [];

  @override
  Future<List<User>> searchUsers(
    String query, {
    int page = 1,
    bool force = true,
  }) async => page == 1 ? [for (final post in posts) ?post.user] : [];

  @override
  Future<List<TopicItem>> searchTopics(
    String query, {
    int page = 1,
    bool force = true,
  }) async => [TopicItem(title: query, desc1: '城市生活')];

  @override
  Future<List<User>> warmFollowedUsers({bool force = false}) async => const [];

  @override
  Future<List<String>> suggest(String keyword) async => const [];

  @override
  Future<List<HotItem>> hot({
    HotBoard board = HotBoard.realtime,
    bool force = false,
  }) async {
    const titles = [
      '今晚能看到流星雨吗',
      '江边步道周六开放',
      '山野徒步路线',
      '周末如何选一条适合全家人出行的城市徒步路线',
      '周末去看海',
      '城市观鸟指南',
      '日落时分的云海',
      '春天的第一场音乐会',
      '夜骑安全提醒',
      '旧书市集',
      '沿江轮渡新航线',
      '在小城开一家书店',
      '云端之上的风景',
      '晚风里的夏天',
      '今晚的月亮',
    ];
    return [
      for (var i = 0; i < titles.length; i++)
        HotItem(
          title: titles[(i + board.index) % titles.length],
          rank: i + 1,
          label: const {0: '热', 2: '新', 5: '沸', 9: '新'}[i] ?? '',
        ),
    ];
  }

  @override
  Future<bool> like(String id, {required bool liked}) async => true;

  @override
  Future<Status?> detail(String id, {bool force = false}) async => posts
      .expand((p) => [p, ?p.retweeted])
      .where((p) => p.id == id)
      .firstOrNull;

  @override
  Future<CommentPage> commentReplies(
    String cid, {
    String uid = '',
    String? maxId,
    int maxIdType = 0,
    bool force = false,
  }) async {
    // 两种只有计数的评论：始终为空，或点开重试后有可见内容。
    if (cid.endsWith('-2') || (cid.endsWith('-3') && !force)) {
      return const CommentPage([], '', 0);
    }
    if (cid.endsWith('-3')) {
      return const CommentPage(
        [
          Comment(
            id: 'recovered',
            user: User(id: 'u8', name: '小满'),
            textHtml: '记得带备用电池。',
          ),
        ],
        '',
        0,
        3,
      );
    }
    final id = cid.substring(1).split('-').first;
    final page = await comments(id, mid: id);
    return CommentPage(page.items.first.replies, '', 0);
  }

  @override
  Future<CommentPage> comments(
    String id, {
    required String mid,
    String uid = '',
    CommentSort sort = CommentSort.hot,
    String? maxId,
    int maxIdType = 0,
    int page = 1,
    bool force = false,
  }) async => CommentPage(
    [
      Comment(
        id: 'c$id-1',
        user: User(id: 'u7', name: '小满', avatar: _url(1)),
        textHtml: id == '20' ? '接驳车在哪一站上车？' : '谢谢分享！周末见。',
        createdAt: '5分钟前',
        region: '浙江',
        likes: 12,
        replyCount: 1,
        replies: [
          Comment(
            id: 'reply-$id',
            user: User(id: 'u$id', name: id == '20' ? '徒步小分队' : '南风来信'),
            textHtml: id == '20' ? '观景台东侧，下楼梯就能看到。' : '周末见，记得带水。',
          ),
        ],
      ),
      for (final (i, entry) in const [
        ('小溪', '昨天刚走过，竹林那一段特别凉快。'),
        ('云朵收集站', '周末带上相机去看看。'),
        ('山野手记', '北门入口有饮水点，出发前可以补水。'),
        ('木棉', '这条路很适合清晨走。'),
        ('叶子', '雨后石阶会有些滑，大家注意安全。'),
        ('小林', '收藏啦。'),
        ('行云', '下次去试试这条路线。'),
        ('汀兰', '沿途也有不少适合休息的地方。'),
      ].indexed)
        Comment(
          id: 'c$id-${i + 2}',
          user: User(id: 'h$i', name: entry.$1, avatar: _url(i % 4)),
          textHtml: entry.$2,
          createdAt: '${i + 7}分钟前',
          region: '江苏',
          likes: 9 - i,
          replyCount: i == 0 ? 1 : (i == 1 ? 3 : 0),
        ),
    ],
    '',
    0,
  );
}
