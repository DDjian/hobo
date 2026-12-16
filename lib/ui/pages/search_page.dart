import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../data/follow_tags.dart';
import '../../data/followed_search.dart';
import '../../data/font_scale.dart';
import '../../data/models.dart';
import '../../data/repo.dart';
import '../../data/settings.dart';
import '../font_tuning.dart';
import '../routes.dart';
import '../widgets/capsule.dart';
import '../widgets/common.dart';
import '../widgets/feed_list.dart';
import '../widgets/glyphs.dart';
import '../widgets/pager.dart';
import '../widgets/reading_style.dart';
import '../widgets/reading_tabs.dart';
import '../widgets/remote_image.dart';
import '../widgets/user_list.dart';
import 'hot_search_page.dart';

enum _SearchMode { feed, users, topics }

/// 发现页：搜索、热搜榜、搜索历史。
class SearchPage extends StatefulWidget {
  const SearchPage({super.key, this.initialQuery = '', this.showBack = true});

  final String initialQuery;
  final bool showBack;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> with TickerProviderStateMixin {
  late final TextEditingController _input = TextEditingController(
    text: widget.initialQuery,
  );
  final FocusNode _focus = FocusNode();
  Timer? _debounce;

  /// 点击分类与横滑结果页共用同一个翻页控制器。
  late final HoboPagerController _pager = HoboPagerController(
    vsync: this,
    count: _SearchMode.values.length,
  );

  /// 只挂载点过的分类：三个结果列表一起请求没必要。
  final Set<_SearchMode> _mounted = {_SearchMode.feed};

  String _query = '';
  String _draft = '';
  bool _updatingInput = false;
  int _suggestSeq = 0;
  _SearchMode _mode = _SearchMode.feed;
  List<String> _suggestions = const [];
  List<User> _followedCandidates = const [];
  List<HotItem> _hot = const [];
  HotBoard _hotBoard = HotBoard.realtime;
  bool _loadingHot = false;
  String? _hotError;

  FeedController? _feed;
  UserListController? _users;
  List<TopicItem> _topics = const [];
  bool _loadingTopics = false;

  @override
  void initState() {
    super.initState();
    _draft = widget.initialQuery.trim();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(context.read<Repo>().warmFollowedUsers());
      final settings = context.read<Settings>();
      if (widget.showBack &&
          settings.compactNavigation &&
          !context.usesNavigationRail &&
          settings.hotBoards.isNotEmpty) {
        _hotBoard = settings.hotBoards.first;
      }
      if (widget.initialQuery.isNotEmpty) {
        _submit(widget.initialQuery);
      } else {
        _loadHot();
      }
    });
    _input.addListener(_onInputChanged);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _input.dispose();
    _focus.dispose();
    _pager.dispose();
    _feed?.dispose();
    _users?.dispose();
    super.dispose();
  }

  /// 横滑经过哪一格就先挂上哪一格，松手落格时内容已经在了。
  void _mount(int index) {
    final mode = _SearchMode.values[index];
    if (_mounted.contains(mode)) return;
    setState(() => _mounted.add(mode));
    _ensureResults(mode);
  }

  void _onInputChanged() {
    if (_updatingInput) return;
    final text = _input.text.trim();
    if (text == _draft && _query.isEmpty) return;
    if (text == _query && _query.isNotEmpty) return;
    _debounce?.cancel();
    final seq = ++_suggestSeq;
    if (text.isEmpty) {
      setState(() {
        _draft = '';
        _query = '';
        _suggestions = const [];
        _followedCandidates = const [];
      });
      if (_hot.isEmpty && !_loadingHot) _loadHot();
      return;
    }
    final repo = context.read<Repo>();
    final localFollowed = repo.matchFollowedUsersLocally(text);
    setState(() {
      _draft = text;
      // 编辑关键词时回到候选项视图，随时能看到已关注博主推荐与关键词联想。
      _query = '';
      _suggestions = const [];
      _followedCandidates = localFollowed;
    });
    _debounce = Timer(const Duration(milliseconds: 280), () async {
      if (!mounted || seq != _suggestSeq) return;
      final results = await Future.wait<Object?>([
        repo.suggest(text).catchError((_) => const <String>[]),
        repo.matchFollowedUsers(text).catchError((_) => localFollowed),
      ]);
      if (!mounted || seq != _suggestSeq || _query.isNotEmpty) return;
      setState(() {
        _suggestions = (results[0] as List<String>?) ?? const [];
        _followedCandidates = (results[1] as List<User>?) ?? localFollowed;
      });
    });
  }

  Future<void> _loadHot() async {
    if (context.read<Settings>().hotBoards.isEmpty) return;
    setState(() {
      _loadingHot = true;
      _hotError = null;
    });
    try {
      final repo = context.read<Repo>();
      final items = await repo.hot(board: _hotBoard);
      if (!mounted) return;
      setState(() {
        _hot = items;
        _loadingHot = false;
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _hotError = e.toString();
        _loadingHot = false;
      });
    }
  }

  /// 紧凑榜单自行打开搜索结果。旧版榜单仍返回选中的热词。
  Future<void> _openHotBoard() async {
    _focus.unfocus();
    final picked = await openHotBoard(context, board: _hotBoard);
    if (!mounted || picked == null || picked.isEmpty) return;
    _submit(picked);
  }

  void _submit(String text) {
    final query = text.trim();
    if (query.isEmpty) return;
    // 发现页是底栏的一级页面，自己没有路由可退：点热搜就另起一页搜索，
    // 返回时才回得到发现页，而不是把整个 App 退掉。
    if (!widget.showBack) {
      _focus.unfocus();
      context.read<Settings>().pushSearchHistory(query);
      openSearch(context, query: query);
      return;
    }
    _debounce?.cancel();
    _suggestSeq++;
    _updatingInput = true;
    _input
      ..text = query
      ..selection = TextSelection.collapsed(offset: query.length);
    _updatingInput = false;
    _focus.unfocus();
    context.read<Settings>().pushSearchHistory(query);
    _feed?.dispose();
    _users?.dispose();
    setState(() {
      _query = query;
      _draft = query;
      _suggestions = const [];
      _followedCandidates = const [];
      _mode = _SearchMode.feed;
      _loadingTopics = false;
      _mounted
        ..clear()
        ..add(_SearchMode.feed);
      _feed = FeedController((cursor, {required force}) async {
        final page = int.tryParse(cursor ?? '1') ?? 1;
        final result = await context.read<Repo>().search(
          query,
          page: page,
          force: force,
        );
        return FeedPage(
          result.items,
          result.items.isEmpty ? null : '${page + 1}',
        );
      });
      _users = null;
      _topics = const [];
    });
    _pager.jumpToPage(0);
    _feed?.ensureLoaded();
  }

  void _switchMode(_SearchMode mode) {
    setState(() {
      _mode = mode;
      _mounted.add(mode);
    });
    _ensureResults(mode);
  }

  void _ensureResults(_SearchMode mode) {
    final query = _query;
    if (query.isEmpty) return;
    if (mode == _SearchMode.users && _users == null) {
      _users = UserListController(
        (page, {required force}) =>
            context.read<Repo>().searchUsers(query, page: page, force: force),
      )..ensureLoaded();
    }
    if (mode == _SearchMode.topics && _topics.isEmpty && !_loadingTopics) {
      _loadTopics();
    }
  }

  Future<void> _loadTopics() async {
    final query = _query;
    if (query.isEmpty) return;
    setState(() => _loadingTopics = true);
    try {
      final topics = await context.read<Repo>().searchTopics(query);
      if (mounted && query == _query) {
        setState(() {
          _topics = topics;
          _loadingTopics = false;
        });
      }
    } on Object catch (e) {
      if (!mounted || query != _query) return;
      setState(() => _loadingTopics = false);
      showHoboToast(context, e.toString(), level: BannerLevel.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    // 不要题头：搜索框直接占顶栏这一行，内容紧贴着它往下排。
    final compact =
        widget.showBack &&
        !context.usesNavigationRail &&
        context.select<Settings, bool>((s) => s.compactNavigation);
    if (compact) return _readingPage();
    return PrismScaffold(
      bar: HoboAppBar(
        leading: widget.showBack ? const HoboBackButton() : null,
        title: SearchField(
          controller: _input,
          focusNode: _focus,
          hintText: '搜索微博、用户、话题',
          onSubmitted: () => _submit(_input.text),
          onChanged: (_) {},
        ),
        titleSpacing: widget.showBack ? 0 : 16,
        toolbarHeight: 56,
      ),
      body: _buildBody(),
    );
  }

  Widget _readingPage() {
    final style = ReadingSearchBox.style(context);
    return ColoredBox(
      color: context.paper,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            children: [
              SizedBox(
                height: 48,
                child: Row(
                  children: [
                    const HoboBackButton(),
                    Expanded(
                      child: ReadingSearchBox(
                        trailing: _input.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: '清空搜索',
                                onPressed: () {
                                  _input.clear();
                                  _focus.requestFocus();
                                },
                                icon: GlyphIcon(
                                  Glyphs.clearField,
                                  size: 17,
                                  color: context.readingMeta,
                                ),
                              ),
                        child: ListenableBuilder(
                          listenable: _focus,
                          builder: (context, field) {
                            final preview =
                                _query.isNotEmpty && !_focus.hasFocus;
                            return Stack(
                              alignment: Alignment.centerLeft,
                              children: [
                                Offstage(offstage: preview, child: field),
                                if (preview)
                                  GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: _focus.requestFocus,
                                    child: SizedBox(
                                      width: double.infinity,
                                      child: Text(
                                        _query,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: style,
                                      ),
                                    ),
                                  ),
                              ],
                            );
                          },
                          child: TextField(
                            controller: _input,
                            focusNode: _focus,
                            autofocus: widget.initialQuery.isEmpty,
                            textInputAction: TextInputAction.search,
                            inputFormatters: [
                              LengthLimitingTextInputFormatter(256),
                            ],
                            style: style,
                            decoration: InputDecoration.collapsed(
                              hintText: ReadingSearchBox.hint,
                              hintStyle: style.copyWith(
                                color: context.readingMeta,
                              ),
                            ),
                            onSubmitted: _submit,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                ),
              ),
              Expanded(child: _buildBody(compact: true)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody({bool compact = false}) {
    if (_query.isEmpty) {
      return _draft.isNotEmpty
          ? _buildCandidates(compact)
          : _buildDiscover(compact);
    }
    return Column(
      children: [
        if (compact)
          ReadingTabs(
            labels: const ['综合', '用户', '话题'],
            index: _mode.index,
            onSelected: (i) => _switchMode(_SearchMode.values[i]),
          )
        else
          Padding(
            padding: EdgeInsets.fromLTRB(16, pageTopInset(context), 16, 8),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 264),
                child: HoboCapsule<_SearchMode>(
                  segments: const [
                    (_SearchMode.feed, '综合'),
                    (_SearchMode.users, '用户'),
                    (_SearchMode.topics, '话题'),
                  ],
                  value: _mode,
                  onChanged: _switchMode,
                  pageController: _pager,
                ),
              ),
            ),
          ),
        Expanded(
          child: ColoredBox(
            color: compact
                ? context.readingBackground
                : const Color(0x00000000),
            child: HoboPager(
              yieldAtStart: compact,
              controller: _pager,
              index: _mode.index,
              onIndexChanged: (index) => _switchMode(_SearchMode.values[index]),
              onNeedsPage: _mount,
              children: [
                for (final mode in _SearchMode.values)
                  _mounted.contains(mode)
                      ? _resultsFor(mode, compact)
                      : const SizedBox.shrink(),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _resultsFor(_SearchMode mode, bool compact) {
    switch (mode) {
      case _SearchMode.feed:
        final feed = _feed;
        if (feed == null) return const SizedBox.shrink();
        return StatusList(
          controller: feed,
          padding: EdgeInsets.fromLTRB(16, compact ? 8 : 0, 16, 24),
          refreshInset: compact ? 6 : null,
          dockInset: false,
          emptyTitle: '没有找到「$_query」',
          onOpenStatus: (status) => openStatus(context, status),
          onOpenUser: (user) => openUser(context, user),
          onOpenImage: (pics, index) =>
              openImages(context, pics: pics, index: index),
          onOpenVideo: (videos, index) =>
              openVideos(context, videos, index: index),
          onLink: (url) => handleLink(context, url),
          onEditHistory: (status) => openStatusEditHistory(context, status),
          onLongPressStatus: (status) => showStatusActions(context, status),
        );
      case _SearchMode.users:
        final users = _users;
        if (users == null) return const SizedBox.shrink();
        return UserListView(
          controller: users,
          compact: compact,
          onOpen: (user) => openUser(context, user),
          emptyTitle: '没有找到相关用户',
        );
      case _SearchMode.topics:
        if (_loadingTopics) return const HoboLoading(label: '正在搜索话题…');
        if (_topics.isEmpty) {
          return HoboEmpty(
            title: '没有找到相关话题',
            message: '换个关键词试试',
            icon: HoboGlyphs.tag,
          );
        }
        return ListView.separated(
          padding: EdgeInsets.fromLTRB(
            compact ? 8 : 16,
            compact ? 8 : 4,
            compact ? 8 : 16,
            pageBottomInset(context),
          ),
          itemCount: _topics.length,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            final topic = _topics[index];
            return HoboCard(
              onPressed: () => openTopic(context, topic.title),
              fill: compact ? context.paper : null,
              radius: compact ? 8 : hoboCardRadius,
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '#${topic.title}#',
                    style: AppTextStyle.body
                        .of(context)
                        .copyWith(
                          fontSize: compact ? 14 : 15,
                          fontWeight: compact
                              ? FontWeight.w500
                              : FontWeight.w600,
                          color: context.colorScheme.onSurface,
                        ),
                  ),
                  if (topic.desc1.isNotEmpty || topic.desc2.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      [
                        topic.desc1,
                        topic.desc2,
                      ].where((s) => s.isNotEmpty).join(' · '),
                      style: AppTextStyle.caption1
                          .of(context)
                          .copyWith(
                            fontSize: 11,
                            color: context.colorScheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                ],
              ),
            );
          },
        );
    }
  }

  Widget _buildCandidates(bool compact) {
    final tags = context.watch<FollowTags>();
    final draft = _draft;
    final followed = _followedCandidates;
    final suggestions = _suggestions.take(8).toList();
    final hasExactSuggestion = suggestions.any(
      (item) => item.trim().toLowerCase() == draft.toLowerCase(),
    );
    final children = <Widget>[];

    if (followed.isNotEmpty) {
      children.add(
        Text(
          '已关注博主',
          style: AppTextStyle.headline.of(context).copyWith(
            fontSize: 15,
            color: context.colorScheme.onSurface,
          ),
        ),
      );
      children.add(const SizedBox(height: 8));
      children.add(
        HoboCard(
          padding: EdgeInsets.zero,
          child: ClipRSuperellipse(
            borderRadius: BorderRadius.circular(hoboCardRadius),
            child: Column(
              children: [
                for (var i = 0; i < followed.length; i++) ...[
                  if (i > 0)
                    Container(
                      height: 0.5,
                      margin: const EdgeInsets.only(left: 64),
                      color: context.colorScheme.outlineVariant.withValues(
                        alpha: 0.4,
                      ),
                    ),
                  _FollowedCandidateRow(
                    user: followed[i],
                    query: draft,
                    tag: tags.tagOf(followed[i].id),
                    onPressed: () {
                      _focus.unfocus();
                      openUser(context, followed[i]);
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
      );
      children.add(const SizedBox(height: 20));
    }

    if (suggestions.isNotEmpty) {
      children.add(
        Text(
          '联想',
          style: AppTextStyle.headline.of(context).copyWith(
            fontSize: 15,
            color: context.colorScheme.onSurface,
          ),
        ),
      );
      children.add(const SizedBox(height: 8));
      children.add(
        HoboCard(
          padding: EdgeInsets.zero,
          child: ClipRSuperellipse(
            borderRadius: BorderRadius.circular(hoboCardRadius),
            child: Column(
              children: [
                for (final suggestion in suggestions)
                  HoboRow(
                    title: suggestion,
                    leading: const GlyphIcon(Glyphs.search, size: 18),
                    onPressed: () => _submit(suggestion),
                  ),
              ],
            ),
          ),
        ),
      );
      children.add(const SizedBox(height: 12));
    }

    if (!hasExactSuggestion) {
      children.add(
        HoboCard(
          padding: EdgeInsets.zero,
          child: ClipRSuperellipse(
            borderRadius: BorderRadius.circular(hoboCardRadius),
            child: HoboRow(
              title: '搜索「$draft」',
              leading: const GlyphIcon(Glyphs.search, size: 18),
              onPressed: () => _submit(draft),
            ),
          ),
        ),
      );
    }

    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        compact ? 8 : pageTopInset(context),
        16,
        compact
            ? MediaQuery.paddingOf(context).bottom + 16
            : pageBottomInset(context),
      ),
      children: children,
    );
  }

  Widget _keywordPreview() {
    final scheme = context.colorScheme;
    final style = AppTextStyle.body
        .of(context)
        .copyWith(fontSize: 14, color: scheme.onSurface);
    Widget keyword(HotItem item) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _submit(item.title),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          children: [
            Flexible(
              child: Text(
                item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: style,
              ),
            ),
            if (item.label.isNotEmpty) ...[
              const SizedBox(width: 4),
              HotLabel(item.label),
            ],
          ],
        ),
      ),
    );
    final items = _hot.take(10).toList();
    return Column(
      children: [
        Row(
          children: [
            Text(
              '热门搜索',
              style: style.copyWith(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            const Spacer(),
            HoboBarAction(label: '完整热搜榜', onPressed: _openHotBoard),
          ],
        ),
        if (_loadingHot)
          const HoboLoading(label: '正在拉热搜…')
        else if (_hotError != null || items.isEmpty)
          TextButton(onPressed: _loadHot, child: const Text('重新加载热搜'))
        else
          for (var i = 0; i < items.length; i += 2)
            Row(
              children: [
                Expanded(child: keyword(items[i])),
                const SizedBox(width: 14),
                Expanded(
                  child: i + 1 < items.length
                      ? keyword(items[i + 1])
                      : const SizedBox.shrink(),
                ),
              ],
            ),
      ],
    );
  }

  Widget _buildDiscover(bool compact) {
    final settings = context.watch<Settings>();
    final history = settings.searchHistory;
    final children = <Widget>[];
    if (history.isNotEmpty) {
      children.add(
        Row(
          children: [
            Text(
              '搜索历史',
              style: AppTextStyle.headline.of(context).copyWith(
                fontSize: 15,
                color: context.colorScheme.onSurface,
              ),
            ),
            const Spacer(),
            HoboBarAction(
              label: '清空',
              onPressed: () => settings.clearSearchHistory(),
            ),
          ],
        ),
      );
      children.add(const SizedBox(height: 8));
      children.add(
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final item in history)
              HoboRemovableChip(
                label: item,
                onPressed: () => _submit(item),
                onDeleted: () => settings.removeSearchHistory(item),
              ),
          ],
        ),
      );
      children.add(const SizedBox(height: 20));
    }

    final boards = HotBoard.values
        .where((board) => settings.hotBoards.contains(board))
        .toList();
    if (boards.isNotEmpty && compact) {
      children.add(_keywordPreview());
    } else if (boards.isNotEmpty) {
      children.add(
        Row(
          children: [
            // 标题换成胶囊：点它开完整热搜榜（发现页只铺前 30 条，榜单页给全量）。
            HoboCard(
              radius: 999,
              padding: const EdgeInsets.fromLTRB(14, 6, 9, 6),
              onPressed: () => unawaited(_openHotBoard()),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '热搜榜',
                    style: AppTextStyle.headline.of(context).copyWith(
                      fontSize: 15,
                      color: context.colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(width: 1),
                  GlyphIcon(
                    Glyphs.chevronForward,
                    size: 16,
                    color: context.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
            const Spacer(),
            IconButton(
              onPressed: _loadHot,
              tooltip: '刷新热搜',
              icon: const GlyphIcon(HoboGlyphs.refresh, size: 18),
            ),
          ],
        ),
      );
      children.add(const SizedBox(height: 8));
      children.add(
        SizedBox(
          height: 40,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: boards.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final board = boards[index];
              return Chip(
                label: board.label,
                selected: board == _hotBoard,
                onPressed: () {
                  setState(() => _hotBoard = board);
                  _loadHot();
                },
              );
            },
          ),
        ),
      );
      children.add(const SizedBox(height: 10));
      if (_loadingHot) {
        children.add(
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: ActivityIndicator(size: 22)),
          ),
        );
      } else if (_hotError != null) {
        children.add(
          HoboEmpty(
            title: '热搜加载失败',
            message: _hotError,
            action: TextButton(onPressed: _loadHot, child: const Text('重试')),
          ),
        );
      } else {
        children.add(
          HoboCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final item in _hot.take(30))
                  HoboRow(
                    title: '${item.rank}. ${item.title}',
                    subtitle: item.label.isEmpty ? null : item.label,
                    onPressed: () => _submit(item.title),
                  ),
              ],
            ),
          ),
        );
      }
    }

    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        compact ? 8 : pageTopInset(context),
        16,
        compact
            ? MediaQuery.paddingOf(context).bottom + 16
            : pageBottomInset(context),
      ),
      children: children,
    );
  }
}

/// 搜索候选项中的已关注博主推荐行：展示头像、高亮昵称、关注身份标签与简介，点按直达主页。
class _FollowedCandidateRow extends StatelessWidget {
  const _FollowedCandidateRow({
    required this.user,
    required this.query,
    required this.tag,
    required this.onPressed,
  });

  final User user;
  final String query;
  final FollowTag? tag;
  final VoidCallback onPressed;

  String get _badgeLabel {
    if (tag != null) return tag!.menuLabel;
    if (user.specialFollow) return '特别关注';
    return '已关注';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final nameStyle = context.tuneText(
      AppTextStyle.subheadline,
      FontCategory.author,
      emphasized: true,
      fontSize: 15,
      color: scheme.onSurface,
    );
    final subStyle = AppTextStyle.caption1.of(context).copyWith(
      fontSize: 12,
      color: scheme.onSurfaceVariant,
    );
    final subtitleText = user.remark.isNotEmpty
        ? '备注：${user.remark}'
        : user.verifiedReason.isNotEmpty
        ? user.verifiedReason
        : user.description;

    return PressSurface(
      fill: const Color(0x00000000),
      shape: AppShape.none,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      onPressed: onPressed,
      child: Row(
        children: [
          Avatar(url: user.avatar, size: 38),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: _HighlightedText(
                        text: user.name,
                        query: query,
                        style: nameStyle,
                        highlightColor: scheme.primary,
                      ),
                    ),
                    if (user.verified) ...[
                      const SizedBox(width: 4),
                      const VerifiedBadge(size: 13),
                    ],
                    if (user.membership != Membership.none) ...[
                      const SizedBox(width: 4),
                      MemberBadge(svip: user.membership == Membership.svip),
                    ],
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1.5,
                      ),
                      decoration: ShapeDecoration(
                        color: scheme.primary.withValues(alpha: 0.12),
                        shape: AppShape.full,
                      ),
                      child: Text(
                        _badgeLabel,
                        style: AppTextStyle.caption2.of(context).copyWith(
                          fontSize: 10.5,
                          height: 1.15,
                          fontWeight: FontWeight.w600,
                          color: scheme.primary,
                        ),
                      ),
                    ),
                  ],
                ),
                if (subtitleText.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  user.remark.isNotEmpty
                      ? _HighlightedText(
                          text: subtitleText,
                          query: query,
                          style: subStyle,
                          highlightColor: scheme.primary,
                        )
                      : Text(
                          subtitleText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: subStyle,
                        ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          GlyphIcon(
            Glyphs.chevronForward,
            size: 16,
            color: scheme.onSurfaceVariant,
          ),
        ],
      ),
    );
  }
}

class _HighlightedText extends StatelessWidget {
  const _HighlightedText({
    required this.text,
    required this.query,
    required this.style,
    required this.highlightColor,
  });

  final String text;
  final String query;
  final TextStyle style;
  final Color highlightColor;

  @override
  Widget build(BuildContext context) {
    final slices = highlightMatchSlices(text, query);
    return Text.rich(
      TextSpan(
        style: style,
        children: [
          for (final slice in slices)
            TextSpan(
              text: slice.text,
              style: slice.hit ? TextStyle(color: highlightColor) : null,
            ),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

/// 话题页：一个关键词的多种排序。
class TopicPage extends StatefulWidget {
  const TopicPage({super.key, required this.query});

  final String query;

  @override
  State<TopicPage> createState() => _TopicPageState();
}

class _TopicPageState extends State<TopicPage> with TickerProviderStateMixin {
  static const _channels = TopicChannel.values;

  TopicChannel _channel = TopicChannel.comprehensive;
  final Map<TopicChannel, FeedController> _feeds = {};
  final Set<TopicChannel> _mounted = {TopicChannel.comprehensive};

  /// 胶囊与六个频道页共用的一条弹簧。
  late final HoboPagerController _pager = HoboPagerController(
    vsync: this,
    count: _channels.length,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _feedFor(_channel));
  }

  @override
  void dispose() {
    _pager.dispose();
    for (final feed in _feeds.values) {
      feed.dispose();
    }
    super.dispose();
  }

  void _mount(int index) {
    final channel = _channels[index];
    if (_mounted.contains(channel)) return;
    setState(() => _mounted.add(channel));
  }

  /// 每个频道一条流：切回来时已加载的内容和滚动位置都还在。
  FeedController _feedFor(TopicChannel channel) {
    return _feeds.putIfAbsent(channel, () {
      final controller = FeedController(
        (cursor, {required force}) => context.read<Repo>().topicChannelFeed(
          widget.query,
          channel,
          cursor: cursor,
          force: force,
        ),
      );
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (mounted) await controller.ensureLoaded();
      });
      return controller;
    });
  }

  void _selectChannel(TopicChannel channel) {
    if (channel == _channel) return;
    setState(() {
      _channel = channel;
      _mounted.add(channel);
    });
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.query.startsWith('#')
        ? widget.query
        : '#${widget.query}#';
    return HoboPage(
      title: label,
      leading: const HoboBackButton(),
      body: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(16, pageTopInset(context), 16, 8),
            child: HoboCapsule<TopicChannel>(
              segments: [for (final channel in _channels) (channel, channel.label)],
              value: _channel,
              onChanged: _selectChannel,
              pageController: _pager,
            ),
          ),
          Expanded(
            child: HoboPager(
              controller: _pager,
              index: _channels.indexOf(_channel),
              onIndexChanged: (index) => _selectChannel(_channels[index]),
              onNeedsPage: _mount,
              children: [
                for (final channel in _channels)
                  _mounted.contains(channel)
                      ? _listFor(channel)
                      : const SizedBox.shrink(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _listFor(TopicChannel channel) {
    return StatusList(
      controller: _feedFor(channel),
      padding: EdgeInsets.fromLTRB(16, 0, 16, 24),
      dockInset: false,
      emptyTitle: '这个话题还没有内容',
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
}
