import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../../data/repo.dart';
import '../../data/settings.dart';
import '../routes.dart';
import '../widgets/common.dart';
import '../widgets/feed_list.dart';
import '../widgets/glyphs.dart';
import '../widgets/pager.dart';
import '../widgets/reading_style.dart';
import '../widgets/refresh.dart';
import 'hot_search_page.dart';

/// 发现首屏使用微博流；进入完整榜单时只保留用户启用的榜单分类。
class DiscoveryPage extends StatelessWidget {
  const DiscoveryPage({super.key, required this.onMenu}) : initialBoard = null;
  const DiscoveryPage.ranking({super.key, required HotBoard board})
    : initialBoard = board,
      onMenu = null;

  final VoidCallback? onMenu;
  final HotBoard? initialBoard;

  @override
  Widget build(BuildContext context) {
    final enabled = context.select<Settings, Set<HotBoard>>((s) => s.hotBoards);
    final boards = HotBoard.values.where(enabled.contains).toList();
    final ranking = initialBoard != null;
    if (ranking && boards.isEmpty) boards.add(initialBoard!);
    return ColoredBox(
      color: context.paper,
      child: Column(
        children: [
          if (ranking)
            const _RankingHeader()
          else
            SafeArea(
              bottom: false,
              child: SizedBox(
                height: 48,
                child: Row(
                  children: [
                    IconButton(
                      tooltip: '功能菜单',
                      onPressed: onMenu,
                      icon: const GlyphIcon(HoboGlyphs.readingMenu, size: 22),
                    ),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => openSearch(context),
                        child: Container(
                          height: 34,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: context.insetPaper,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            children: [
                              GlyphIcon(
                                Glyphs.search,
                                size: 17,
                                color: context.readingMeta,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '搜索微博、用户、话题',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyle.body
                                      .of(context)
                                      .copyWith(
                                        fontSize: 14,
                                        color: context.readingMeta,
                                      ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (boards.isNotEmpty)
                      IconButton(
                        tooltip: '热搜榜',
                        onPressed: () async {
                          final picked = await openHotBoard(
                            context,
                            board: boards.first,
                          );
                          if (context.mounted && picked != null) {
                            openSearch(context, query: picked);
                          }
                        },
                        icon: const GlyphIcon(
                          HoboGlyphs.trending,
                          color: Color(0xFFEB602E),
                          size: 23,
                        ),
                      )
                    else
                      const SizedBox(width: 12),
                  ],
                ),
              ),
            ),
          Expanded(
            child: _Channels(
              key: ValueKey(boards.map((b) => b.name).join(',')),
              boards: boards,
              initial: initialBoard,
            ),
          ),
        ],
      ),
    );
  }
}

class _RankingHeader extends StatelessWidget {
  const _RankingHeader();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFFFBB2E), Color(0xFFFF8624), Color(0xFFF14C36)],
      ),
    ),
    child: SafeArea(
      bottom: false,
      child: SizedBox(
        height: 96,
        child: Stack(
          children: [
            for (final diameter in [170.0, 202.0, 256.0])
              Positioned(
                left: 122 - diameter / 2,
                top: 86 - diameter / 2,
                child: Container(
                  width: diameter,
                  height: diameter,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: const Color(0x38FFFFFF)),
                    color: const Color(0x0EFFFFFF),
                  ),
                ),
              ),
            const Positioned(
              right: 12,
              bottom: -31,
              child: GlyphIcon(
                HoboGlyphs.trending,
                size: 145,
                color: Color(0x30FFFFFF),
              ),
            ),
            Center(
              child: Text(
                '微博热搜',
                style: AppTextStyle.title1
                    .of(context)
                    .copyWith(
                      color: const Color(0xFFFFFFFF),
                      fontWeight: FontWeight.w800,
                      fontSize: 32,
                      fontStyle: FontStyle.italic,
                      shadows: const [
                        Shadow(
                          color: Color(0xAAAF2812),
                          offset: Offset(0, 2),
                          blurRadius: 5,
                        ),
                      ],
                    ),
              ),
            ),
            IconButton(
              tooltip: '返回',
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const GlyphIcon(
                Glyphs.arrowBack,
                color: Color(0xFFFFFFFF),
                size: 23,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _Channels extends StatefulWidget {
  const _Channels({super.key, required this.boards, this.initial});
  final List<HotBoard> boards;
  final HotBoard? initial;

  @override
  State<_Channels> createState() => _ChannelsState();
}

class _ChannelsState extends State<_Channels>
    with SingleTickerProviderStateMixin {
  bool get _discover => widget.initial == null;
  late final _labels = [
    if (_discover) ...['热门', '同城'],
    for (final b in widget.boards) b == HotBoard.realtime ? '热搜' : b.label,
  ];
  late final _keys = [for (final _ in _labels) GlobalKey()];
  late int _index = _discover
      ? 0
      : widget.boards.indexOf(widget.initial!).clamp(0, _labels.length - 1);
  late final _visited = {_index};
  late final _pager = HoboPagerController(
    vsync: this,
    count: _labels.length,
    initialPage: _index,
  );

  @override
  void initState() {
    super.initState();
    _revealTab();
  }

  void _revealTab() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final tab = _keys[_index].currentContext;
      if (tab != null) {
        Scrollable.of(tab).position.ensureVisible(
          tab.findRenderObject()!,
          alignment: .5,
          duration: const Duration(milliseconds: 180),
        );
      }
    });
  }

  void _select(int index) {
    if (index == _index) return;
    setState(() {
      _index = index;
      _visited.add(index);
    });
    _revealTab();
  }

  @override
  void dispose() {
    _pager.dispose();
    super.dispose();
  }

  Widget _channel(int index, Key cityKey) {
    if (!_visited.contains(index)) return const SizedBox.shrink();
    if (_discover && index < 2) {
      return _DiscoveryFeed(
        key: index == 1 ? cityKey : null,
        nearby: index == 1,
      );
    }
    return _BoardList(
      board: widget.boards[index - (_discover ? 2 : 0)],
      discover: _discover,
    );
  }

  @override
  Widget build(BuildContext context) {
    final cityKey = context.select<Settings, Key>(
      (s) => ValueKey((s.nearbyCustom, s.nearbyPlaceLat, s.nearbyPlaceLon)),
    );
    final accent = context.colorScheme.primary;
    return Column(
      children: [
        Container(
          height: 42,
          width: double.infinity,
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: context.hairline)),
          ),
          child: LayoutBuilder(
            builder: (context, size) => SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var i = 0; i < _labels.length; i++)
                    GestureDetector(
                      key: _keys[i],
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _select(i),
                      child: Semantics(
                        button: true,
                        selected: i == _index,
                        child: Container(
                          alignment: Alignment.center,
                          constraints: BoxConstraints(
                            minWidth:
                                size.maxWidth / _labels.length.clamp(1, 5),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(
                                width: 2.5,
                                color: i == _index
                                    ? accent
                                    : const Color(0x00000000),
                              ),
                            ),
                          ),
                          child: Text(
                            _labels[i],
                            style: AppTextStyle.body
                                .of(context)
                                .copyWith(
                                  fontSize: 14,
                                  fontWeight: i == _index
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  color: i == _index
                                      ? accent
                                      : context.readingInk,
                                ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: HoboPager(
            controller: _pager,
            index: _index,
            yieldAtStart: _discover,
            onIndexChanged: _select,
            onNeedsPage: (i) {
              if (!_visited.contains(i)) setState(() => _visited.add(i));
            },
            children: [
              for (var i = 0; i < _labels.length; i++) _channel(i, cityKey),
            ],
          ),
        ),
      ],
    );
  }
}

class _DiscoveryFeed extends StatefulWidget {
  const _DiscoveryFeed({super.key, required this.nearby});
  final bool nearby;
  @override
  State<_DiscoveryFeed> createState() => _DiscoveryFeedState();
}

class _DiscoveryFeedState extends State<_DiscoveryFeed> {
  late final _feed = FeedController((cursor, {required force}) {
    final repo = context.read<Repo>();
    if (!widget.nearby) {
      return repo.container('102803', sinceId: cursor, force: force);
    }
    final s = context.read<Settings>();
    return repo.nearby(
      s.nearbyCustom ? '${s.nearbyPlaceLat}' : '31.2304',
      s.nearbyCustom ? '${s.nearbyPlaceLon}' : '121.4737',
      maxId: cursor,
      force: force,
    );
  });

  @override
  void initState() {
    super.initState();
    _feed.ensureLoaded();
  }

  @override
  void dispose() {
    _feed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Settings>();
    return ColoredBox(
      color: context.readingBackground,
      child: StatusList(
        controller: _feed,
        padding: EdgeInsets.fromLTRB(12, 8, 12, pageBottomInset(context)),
        refreshInset: 6,
        newestFirst: s.newestFirst,
        leading: [
          if (widget.nearby)
            HoboRow(
              title: s.nearbyCustom ? s.nearbyPlaceName : '上海（默认）',
              leading: const GlyphIcon(HoboGlyphs.location, size: 18),
              onPressed: () => openNearbyCities(context),
              showChevron: true,
            ),
        ],
        onOpenStatus: (status) => openStatus(context, status),
        onOpenUser: (user) => openUser(context, user),
        onOpenImage: (pics, index) =>
            openImages(context, pics: pics, index: index),
        onOpenVideo: (videos, index) =>
            openVideos(context, videos, index: index),
        onLink: (url) => handleLink(context, url),
        onEditHistory: (status) => openStatusEditHistory(context, status),
        onLongPressStatus: (status) => showStatusActions(context, status),
      ),
    );
  }
}

class _BoardList extends StatefulWidget {
  const _BoardList({required this.board, required this.discover});
  final HotBoard board;
  final bool discover;

  @override
  State<_BoardList> createState() => _BoardListState();
}

class _BoardListState extends State<_BoardList> {
  List<HotItem>? _items;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool force = false}) async {
    if (_busy) return;
    _busy = true;
    try {
      final items = await context.read<Repo>().hot(
        board: widget.board,
        force: force,
      );
      if (mounted) {
        setState(() {
          _items = items;
          _error = null;
        });
      }
    } on Object catch (e) {
      if (!mounted) return;
      if (_items?.isNotEmpty ?? false) {
        showHoboToast(context, '刷新失败，已保留上次的榜单');
      } else {
        setState(() => _error = e.toString());
      }
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    if (items == null && _error == null) {
      return const HoboLoading(label: '正在拉热搜…');
    }
    if (items == null || items.isEmpty) {
      return HoboEmpty(
        title: _error ?? '暂时没有热搜',
        action: TextButton(
          onPressed: () => _load(force: true),
          child: const Text('重试'),
        ),
      );
    }
    return HoboRefresh(
      onRefresh: () => _load(force: true),
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.only(
          bottom: widget.discover
              ? pageBottomInset(context)
              : MediaQuery.paddingOf(context).bottom,
        ),
        itemCount: items.length,
        itemBuilder: (context, i) => HotRankRow(
          compact: true,
          item: items[i],
          showDivider: i < items.length - 1,
          onPressed: () {
            if (widget.discover) {
              openSearch(context, query: items[i].title);
            } else {
              Navigator.of(context).pop(items[i].title);
            }
          },
        ),
      ),
    );
  }
}
