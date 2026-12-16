import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../data/html_text.dart';
import '../../data/models.dart';
import '../../data/repo.dart';
import '../../data/store.dart';
import '../routes.dart';
import '../widgets/capsule.dart';
import '../widgets/common.dart';
import '../widgets/feed_list.dart';
import '../widgets/glyphs.dart';
import '../widgets/notice_card.dart';
import '../widgets/notice_list.dart';
import '../widgets/pager.dart';
import '../widgets/reading_style.dart';
import '../widgets/refresh.dart';
import '../widgets/remote_image.dart';

/// 消息页用顶栏切栏目。紧凑导航时，内容区横滑留给首页、消息和发现。
class MessagesPage extends StatefulWidget {
  const MessagesPage({super.key, this.onMenu});

  final VoidCallback? onMenu;

  @override
  State<MessagesPage> createState() => _MessagesPageState();
}

/// 顶栏刷新按钮的总线：响一下，当前这几页各自回源。
class _RefreshBus extends ChangeNotifier {
  void bump() => notifyListeners();
}

class _MessagesPageState extends State<MessagesPage>
    with TickerProviderStateMixin {
  static const _labels = ['@我', '评论', '赞', '私信'];

  /// 四格胶囊在 393dp 竖屏上刚好排满顶栏剩余宽度。
  static const _capsuleWidth = 244.0;

  final _RefreshBus _bus = _RefreshBus();

  /// 胶囊滑块与四个页面共用同一条弹簧：点顶栏、滑页面都是同一套非线性运动。
  late final HoboPagerController _pager = HoboPagerController(
    vsync: this,
    count: _labels.length,
  );

  /// 只挂载点过的栏目：四个列表一起拉没必要。
  final Set<int> _mounted = {0};
  int _tab = 0;

  @override
  void dispose() {
    _pager.dispose();
    _bus.dispose();
    super.dispose();
  }

  /// 横滑经过哪一栏就先把它挂上，松手落格时内容已经在了。
  void _mount(int tab) {
    if (_mounted.contains(tab)) return;
    setState(() => _mounted.add(tab));
  }

  void _select(int tab) {
    if (tab == _tab) return;
    setState(() {
      _tab = tab;
      _mounted.add(tab);
    });
  }

  bool get _compact => widget.onMenu != null;

  Widget _pageFor(int index) => switch (index) {
    0 => _AtMeTab(reload: _bus, compact: _compact),
    1 => _CommentsTab(reload: _bus, compact: _compact),
    2 => _LikesTab(reload: _bus, compact: _compact),
    _ => _DmTab(reload: _bus, compact: _compact),
  };

  @override
  Widget build(BuildContext context) {
    final hasSession = context.select<Repo, bool>((r) => r.hasSession());
    final refresh = IconButton(
      onPressed: _bus.bump,
      tooltip: '刷新',
      icon: GlyphIcon(HoboGlyphs.refresh, size: _compact ? 20 : 22),
    );
    final pages = [
      for (var i = 0; i < _labels.length; i++)
        if (hasSession && _mounted.contains(i))
          _pageFor(i)
        else
          const SizedBox.shrink(),
    ];
    final login = HoboEmpty(
      title: '登录后可以收发私信和通知',
      action: TextButton(
        onPressed: () => openLogin(context),
        child: const Text('去登录'),
      ),
    );
    if (_compact) {
      return ColoredBox(
        color: context.paper,
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              SizedBox(
                height: 48,
                child: Row(
                  children: [
                    IconButton(
                      tooltip: '功能菜单',
                      onPressed: widget.onMenu,
                      icon: const GlyphIcon(HoboGlyphs.readingMenu, size: 22),
                    ),
                    Expanded(
                      child: _MessageTabs(
                        labels: _labels,
                        index: _tab,
                        onSelect: _select,
                      ),
                    ),
                    refresh,
                  ],
                ),
              ),
              Expanded(
                child: ColoredBox(
                  color: context.readingBackground,
                  child: hasSession ? _messageStack(_tab, pages) : login,
                ),
              ),
            ],
          ),
        ),
      );
    }
    return PrismScaffold(
      bar: HoboAppBar(
        centerTitle: true,
        title: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _capsuleWidth),
          child: HoboCapsule<int>(
            value: _tab,
            onChanged: _select,
            pageController: _pager,
            segments: _labels.indexed.toList(),
          ),
        ),
        actions: [refresh],
      ),
      body: !hasSession
          ? login
          : HoboPager(
              controller: _pager,
              index: _tab,
              onIndexChanged: _select,
              onNeedsPage: _mount,
              children: pages,
            ),
    );
  }
}

// 两级分类只响应点按。保留已访问列表的位置，横向手势交给外层三页导航。
Widget _messageStack(int index, List<Widget> pages) => IndexedStack(
  index: index,
  sizing: StackFit.expand,
  children: [
    for (final (i, page) in pages.indexed)
      TickerMode(
        enabled: i == index,
        child: HeroMode(enabled: i == index, child: page),
      ),
  ],
);

class _MessageTabs extends StatelessWidget {
  const _MessageTabs({
    required this.labels,
    required this.index,
    required this.onSelect,
    this.secondary = false,
  });
  final List<String> labels;
  final int index;
  final ValueChanged<int> onSelect;
  final bool secondary;

  @override
  Widget build(BuildContext context) {
    final accent = context.colorScheme.primary;
    Widget tab(int i) {
      final active = index == i;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onSelect(i),
        child: Semantics(
          button: true,
          selected: active,
          child: Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  width: secondary ? 0 : 2.5,
                  color: !secondary && active
                      ? accent
                      : const Color(0x00000000),
                ),
              ),
            ),
            child: Text(
              labels[i],
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyle.body
                  .of(context)
                  .copyWith(
                    fontSize: secondary ? 13 : 14,
                    fontWeight: active ? FontWeight.w500 : FontWeight.w400,
                    color: active
                        ? accent
                        : secondary
                        ? context.readingMeta
                        : context.readingInk,
                  ),
            ),
          ),
        ),
      );
    }

    if (!secondary) {
      return Row(
        children: [
          for (var i = 0; i < labels.length; i++) Expanded(child: tab(i)),
        ],
      );
    }
    return Container(
      height: 36,
      decoration: BoxDecoration(
        color: context.paper,
        border: Border(top: BorderSide(color: context.hairline)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(width: 80, child: tab(0)),
          Container(width: 1, height: 12, color: context.hairline),
          SizedBox(width: 80, child: tab(1)),
        ],
      ),
    );
  }
}

EdgeInsets _compactInsets(BuildContext context) =>
    EdgeInsets.fromLTRB(8, 8, 8, pageBottomInset(context));

/// @我：分别显示提到我的微博和评论。
class _AtMeTab extends StatefulWidget {
  const _AtMeTab({required this.reload, required this.compact});

  final bool compact;

  final Listenable reload;

  @override
  State<_AtMeTab> createState() => _AtMeTabState();
}

class _AtMeTabState extends State<_AtMeTab> with TickerProviderStateMixin {
  final Set<int> _mounted = {0};
  int _sub = 0;
  FeedController? _statuses;

  late final HoboPagerController _pager = HoboPagerController(
    vsync: this,
    count: 2,
  );

  @override
  void initState() {
    super.initState();
    widget.reload.addListener(_onReload);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _controller().ensureLoaded();
    });
  }

  @override
  void dispose() {
    widget.reload.removeListener(_onReload);
    _pager.dispose();
    _statuses?.dispose();
    super.dispose();
  }

  /// 横滑经过哪一格就先挂上哪一格，松手落格时内容已经在了。
  void _mount(int index) {
    if (_mounted.contains(index)) return;
    setState(() => _mounted.add(index));
  }

  void _onReload() => _statuses?.refresh();

  FeedController _controller() =>
      _statuses ??= FeedController.paged((page, {required force}) async {
        final batch = await context.read<Repo>().atMe(page, force: force);
        return FeedPage(batch.items, null, hasMore: batch.hasMore);
      });

  void _selectSub(int value) {
    if (value == _sub) return;
    setState(() {
      _sub = value;
      _mounted.add(value);
    });
  }

  @override
  Widget build(BuildContext context) {
    final listPadding = widget.compact
        ? _compactInsets(context)
        : EdgeInsets.fromLTRB(16, 8, 16, pageBottomInset(context));
    final pages = [
      _statusTab(listPadding),
      _mounted.contains(1) ? _commentTab(listPadding) : const SizedBox.shrink(),
    ];
    return Column(
      children: [
        if (widget.compact)
          _MessageTabs(
            labels: const ['微博', '评论'],
            index: _sub,
            onSelect: _selectSub,
            secondary: true,
          )
        else ...[
          SizedBox(height: pageTopInset(context) - 4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SizedBox(
              width: 140,
              child: HoboCapsule<int>(
                value: _sub,
                onChanged: _selectSub,
                pageController: _pager,
                segments: const [(0, '微博'), (1, '评论')],
              ),
            ),
          ),
        ],
        Expanded(
          child: widget.compact
              ? _messageStack(_sub, pages)
              : HoboPager(
                  controller: _pager,
                  index: _sub,
                  onIndexChanged: _selectSub,
                  onNeedsPage: _mount,
                  children: pages,
                ),
        ),
      ],
    );
  }

  Widget _statusTab(EdgeInsets padding) {
    return StatusList(
      controller: _controller(),
      padding: padding,
      refreshInset: 8,
      emptyTitle: '还没有人 @ 你',
      emptyMessage: '别人在微博或评论里 @ 你时会出现在这里',
      onOpenStatus: (status) => openStatus(context, status),
      onOpenUser: (user) => openUser(context, user),
      onOpenImage: (pics, index) =>
          openImages(context, pics: pics, index: index),
      onOpenVideo: (videos, index) => openVideos(context, videos, index: index),
      onLink: (url) => handleLink(context, url),
      onEditHistory: (status) => openStatusEditHistory(context, status),
      onLongPressStatus: (status) => showStatusActions(context, status),
    );
  }

  Widget _commentTab(EdgeInsets padding) {
    return NoticeList<Comment>(
      reload: widget.reload,
      loader: (page, {required force}) =>
          context.read<Repo>().atComments(page, force: force),
      keyOf: (comment) => comment.id,
      padding: padding,
      refreshInset: 8,
      emptyTitle: '还没有人 @ 你',
      emptyMessage: '别人在评论里 @ 你时会出现在这里',
      itemBuilder: (context, comment) => NoticeCard(
        compact: widget.compact,
        user: comment.user,
        action: '在评论里 @ 了你',
        createdAt: comment.createdAt,
        html: comment.textHtml,
        status: comment.status,
        onOpen: _openStatusOf(context, comment.status),
        onUser: (user) => openUser(context, user),
        onLink: (url) => handleLink(context, url),
      ),
    );
  }
}

/// 收到的评论。
class _CommentsTab extends StatelessWidget {
  const _CommentsTab({required this.reload, required this.compact});

  final bool compact;

  final Listenable reload;

  @override
  Widget build(BuildContext context) {
    return NoticeList<Comment>(
      reload: reload,
      padding: compact ? _compactInsets(context) : null,
      loader: (page, {required force}) =>
          context.read<Repo>().commentsToMe(page, force: force),
      keyOf: (comment) => comment.id,
      emptyTitle: '还没有收到评论',
      emptyMessage: '别人评论你的微博时会出现在这里',
      itemBuilder: (context, comment) => NoticeCard(
        compact: compact,
        user: comment.user,
        action: '评论了你的微博',
        createdAt: comment.createdAt,
        html: comment.textHtml,
        status: comment.status,
        onOpen: _openStatusOf(context, comment.status),
        onUser: (user) => openUser(context, user),
        onLink: (url) => handleLink(context, url),
      ),
    );
  }
}

/// 收到的赞（含微博被赞与评论被赞）。
class _LikesTab extends StatelessWidget {
  const _LikesTab({required this.reload, required this.compact});

  final bool compact;

  final Listenable reload;

  @override
  Widget build(BuildContext context) {
    return NoticeList<LikeNotice>(
      reload: reload,
      padding: compact ? _compactInsets(context) : null,
      cursorLoader: (page, {cursor, required force}) =>
          context.read<Repo>().likesToMe(page, cursor: cursor, force: force),
      keyOf: (notice) => notice.id,
      emptyTitle: '还没有收到赞',
      emptyMessage: '别人赞你的微博或评论时会出现在这里',
      itemBuilder: (context, notice) {
        final target = notice.targetStatus;
        final comment = notice.comment;
        final commentHtml = comment == null
            ? ''
            : (comment.textHtml.trim().isNotEmpty
                  ? comment.textHtml
                  : (comment.pics.isNotEmpty ? '[图片]' : ''));
        return NoticeCard(
          compact: compact,
          user: notice.user,
          action: notice.isCommentLike ? '赞了你的评论' : '赞了你的微博',
          createdAt: notice.createdAt,
          html: commentHtml,
          status: target,
          onOpen: _openStatusOf(context, target),
          onUser: (user) => openUser(context, user),
          onLink: (url) => handleLink(context, url),
        );
      },
    );
  }
}

/// 私信会话列表的一行预览：正文是微博的富文本，表情取 alt、链接只留文字，
/// 什么都没有（纯图片消息）时给个「[图片]」。
String chatPreview(String text) {
  final plain = chatPlainText(text);
  return plain.isEmpty ? '[图片]' : plain;
}

/// 点卡片进被评论 / 被赞的那条微博；微博已删就没什么可进的。
VoidCallback? _openStatusOf(BuildContext context, Status? status) =>
    status == null || status.id.isEmpty
    ? null
    : () => openStatus(context, status);

/// 私信会话列表。
class _DmTab extends StatefulWidget {
  const _DmTab({required this.reload, required this.compact});

  final bool compact;

  final Listenable reload;

  @override
  State<_DmTab> createState() => _DmTabState();
}

class _DmTabState extends State<_DmTab> {
  final List<MessageItem> _items = [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _end = false;
  bool _loadMoreQueued = false;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    widget.reload.addListener(_refresh);
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  @override
  void didUpdateWidget(covariant _DmTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reload != widget.reload) {
      oldWidget.reload.removeListener(_refresh);
      widget.reload.addListener(_refresh);
    }
  }

  @override
  void dispose() {
    widget.reload.removeListener(_refresh);
    super.dispose();
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    setState(() => _loading = _items.isEmpty);
    try {
      final items = await context.read<Repo>().messages(1, force: true);
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(items);
        _page = 1;
        _end = items.isEmpty;
        _loading = false;
      });
    } on Object {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _end || _loading) return;
    setState(() => _loadingMore = true);
    try {
      final items = await context.read<Repo>().messages(_page + 1);
      if (!mounted) return;
      setState(() {
        _items.addAll(items);
        _page++;
        _end = items.isEmpty;
        _loadingMore = false;
      });
    } on Object {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  /// 滚动通知有时是在布局里派发的，那期间 setState 会被判成「帧内调度重建」。
  void _scheduleLoadMore() {
    if (_loadMoreQueued) return;
    if (_loadingMore || _end || _loading) return;
    _loadMoreQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadMoreQueued = false;
      if (mounted) _loadMore();
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = context.read<Store>();
    final padding = widget.compact
        ? _compactInsets(context)
        : EdgeInsets.fromLTRB(
            16,
            pageTopInset(context),
            16,
            pageBottomInset(context),
          );
    return HoboRefresh(
      onRefresh: _refresh,
      topInset: padding.top,
      child: _loading && _items.isEmpty
          ? const HoboLoading(label: '正在加载消息…')
          : _items.isEmpty
          ? LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: ClampingScrollPhysics(),
                ),
                padding: padding,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: (constraints.maxHeight - padding.vertical).clamp(
                      0.0,
                      double.infinity,
                    ),
                  ),
                  child: const HoboEmpty(title: '还没有私信', message: '和关注的人聊两句吧'),
                ),
              ),
            )
          : _buildList(store, padding),
    );
  }

  Widget _buildList(Store store, EdgeInsets padding) {
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification.metrics.axis == Axis.vertical &&
            notification.metrics.extentAfter < 400) {
          _scheduleLoadMore();
        }
        return false;
      },
      child: ListView.separated(
        padding: padding,
        physics: const AlwaysScrollableScrollPhysics(
          parent: ClampingScrollPhysics(),
        ),
        itemCount: _items.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          final item = _items[index];
          final user = item.user;
          final key = user?.id ?? item.gid;
          final seen = store.chatSeen(key);
          final unread = item.unread > 0 && seen != item.id;
          return HoboCard(
            key: ValueKey(item.id),
            fill: widget.compact ? context.paper : null,
            radius: widget.compact ? 8 : hoboCardRadius,
            padding: EdgeInsets.symmetric(
              horizontal: 12,
              vertical: widget.compact ? 10 : 12,
            ),
            onPressed: () => openChat(
              context,
              uid: user?.id ?? '',
              gid: item.gid,
              name: user?.name ?? '私信',
              avatar: user?.avatar ?? '',
            ),
            child: Row(
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Avatar(
                      url: user?.avatar ?? '',
                      size: widget.compact ? 36 : 46,
                      // 点头像进主页；点这一行其余地方还是进会话。
                      onTap: user == null || user.id.isEmpty
                          ? null
                          : () => openUserById(context, user.id),
                    ),
                    if (unread)
                      Positioned(
                        right: -1,
                        top: -1,
                        child: Container(
                          width: 10,
                          height: 10,
                          decoration: ShapeDecoration(
                            color: context.colorScheme.error,
                            shape: AppShape.full,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              user?.name ?? '私信',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyle.subheadline
                                  .of(context)
                                  .copyWith(
                                    fontSize: widget.compact ? 14 : 15,
                                    fontWeight: unread
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: context.colorScheme.onSurface,
                                  ),
                            ),
                          ),
                          Text(
                            formatWeiboTime(item.createdAt),
                            style: AppTextStyle.caption1
                                .of(context)
                                .copyWith(
                                  fontSize: 11,
                                  color: context.colorScheme.onSurfaceVariant,
                                ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        chatPreview(item.text),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyle.footnote
                            .of(context)
                            .copyWith(
                              fontSize: 13,
                              color: context.colorScheme.onSurfaceVariant,
                            ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
