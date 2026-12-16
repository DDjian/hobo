import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../data/notice_center.dart';
import '../data/repo.dart';
import '../data/settings.dart';
import 'chrome.dart';
import 'pages/discovery_page.dart';
import 'pages/feed_page.dart';
import 'pages/messages_page.dart';
import 'pages/profile_page.dart';
import 'pages/search_page.dart';
import 'routes.dart';
import 'seebo_release.dart';
import 'widgets/common.dart';
import 'widgets/glyphs.dart';
import 'widgets/home_drawer.dart';
import 'widgets/pager.dart';
import 'widgets/remote_image.dart';
import 'widgets/update_dialog.dart';

/// 紧凑底栏使用三个入口，浮岛和大屏侧栏保留原来的四个入口。
class HoboShell extends StatefulWidget {
  const HoboShell({super.key});

  @override
  State<HoboShell> createState() => _HoboShellState();
}

class _HoboShellState extends State<HoboShell>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  // 内部索引沿用原版顺序，紧凑底栏按首页、消息、发现映射。
  int _index = 0;
  final _drawer = GlobalKey<HomeDrawerState>();
  // 切换浮岛和紧凑导航时，页面会在 IndexedStack 和分页器之间移动。
  final _homeKey = GlobalKey();
  final _messagesKey = GlobalKey();
  late final _tabs = HoboPagerController(vsync: this, count: 3);
  bool _visitedDiscovery = false;
  void _openDrawer() => _drawer.currentState?.open();

  /// 平板双栏右侧那半边的状态：跨栏切换不丢，返回键也先落到它身上。
  final DetailPaneController _detailPane = DetailPaneController();
  bool _autoUpdateTriggered = false;

  /// 退出确认对话框开着的时候，连续按返回不再叠第二个。
  bool _exitPrompting = false;
  NoticeCenter? _notices;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_checkAutoUpdate());
      if (!mounted) return;
      // 通知中心起来以后自己排定时拉取，新通知回到这里弹横幅。
      final center = context.read<NoticeCenter>();
      _notices = center..onHeadsUp = _onHeadsUp;
      center.bootstrap();
    });
  }

  /// 切到后台别继续按分钟拉通知，回来再补一次。
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _notices?.setForeground(state == AppLifecycleState.resumed);
  }

  /// 新通知：顶上弹一条 prism 横幅，点开进通知中心。
  void _onHeadsUp(List<NoticeItem> fresh) {
    if (!mounted || fresh.isEmpty) return;
    // 只在主界面（没有盖着别的页面）弹，别在图看页、登录页上面挡一层。
    if (ModalRoute.of(context)?.isCurrent != true) return;
    final first = fresh.first;
    final name = first.user?.name ?? '有人';
    final text = fresh.length == 1
        ? '$name ${first.action}'
        : '$name ${first.action}，还有 ${fresh.length - 1} 条新通知';
    BannerHost.maybeOf(context)?.show(
      text,
      onTap: () {
        if (mounted) openNoticeCenter(context);
      },
    );
  }

  /// 冷启动后在首页静默检测一次更新；有新版本且未勾选「不再提醒」时弹出更新窗口。
  Future<void> _checkAutoUpdate() async {
    if (_autoUpdateTriggered || !mounted) return;
    _autoUpdateTriggered = true;
    final settings = context.read<Settings>();
    if (!settings.autoCheckUpdate) return;
    await Future<void>.delayed(const Duration(milliseconds: 600));
    if (!mounted) return;
    final result = await SeeboRelease.checkForUpdate(settings: settings);
    if (!mounted || !result.shouldPrompt) return;
    // 只在首页本身处于前台顶层时弹窗，避免盖住登录页、看图页或视频页。
    if (_index != 0) return;
    if (ModalRoute.of(context)?.isCurrent != true) return;
    final info = result.update!;
    final action = await showUpdateDialog(
      context,
      info,
      currentVersion: result.currentVersion,
      showDontRemind: true,
    );
    if (!mounted) return;
    if (action.dontRemind) {
      settings.applySkippedUpdate(info.version);
    }
    if (action.update) {
      await openReleasePage(context, info);
    }
  }

  void _onDockSelected(int index) {
    // 换页时顶栏底栏都回来，不然藏在底部就没法再切回去。
    context.read<ChromeController>().setHidden(false);
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _index = index;
      if (index == 1) _visitedDiscovery = true;
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tabs.dispose();
    _detailPane.dispose();
    if (_notices?.onHeadsUp == _onHeadsUp) _notices?.onHeadsUp = null;
    super.dispose();
  }

  /// 单击已选中的当前格：首页立即可响应平滑回顶（已在顶时触发刷新）。
  void _onNavReselected(int index) {
    if (index != 0) return;
    final chrome = context.read<ChromeController>();
    chrome.setHidden(false);
    chrome.requestHomeTop();
  }

  /// 再点一次当前格：首页回顶并刷新。底栏与侧栏共用（探针按各自的几何判落点）。
  void _onNavDoubleTap(int index) {
    if (index != 0) return;
    _refreshHome();
  }

  /// 按住「我」约半秒：弹出账号切换。
  void _onNavLongPress(int index) {
    if (index != 3) return;
    if (!context.read<Settings>().quickSwitchAccount) return;
    if (!context.read<Repo>().hasSession()) return;
    unawaited(_quickSwitchAccount());
  }

  void _refreshHome() {
    final chrome = context.read<ChromeController>();
    chrome.setHidden(false);
    if (_index != 0) setState(() => _index = 0);
    chrome.requestHomeRefresh();
  }

  Future<void> _quickSwitchAccount() async {
    final repo = context.read<Repo>();
    final accounts = repo.store.accounts();
    if (accounts.length < 2) {
      showHoboToast(context, '只有一个账号，可在 设置 → 账号 里添加');
      return;
    }
    HapticFeedback.mediumImpact();
    final current = repo.session?.uid ?? '';
    final picked = await showHoboChoices<int>(
      context,
      title: '切换账号',
      choices: [
        for (var i = 0; i < accounts.length; i++)
          HoboChoice(
            value: i,
            label: accounts[i].name.isEmpty
                ? accounts[i].uid
                : accounts[i].name,
            subtitle: accounts[i].uid == current ? '当前账号' : accounts[i].uid,
            leading: Avatar(url: accounts[i].avatar, size: 30),
            selected: accounts[i].uid == current,
          ),
      ],
    );
    if (picked == null || !mounted) return;
    final account = accounts[picked];
    if (account.uid == current) return;
    await repo.switchAccount(account);
    if (!mounted) return;
    context.read<ChromeController>().setHidden(false);
    showHoboToast(
      context,
      '已切换到 ${account.name.isEmpty ? account.uid : account.name}',
    );
  }

  /// 返回键在壳层没有可退的页面了：问一句再退，还是直接退，看设置。
  Future<void> _requestExit() async {
    if (_exitPrompting) return;
    if (!context.read<Settings>().confirmExit) {
      await SystemNavigator.pop();
      return;
    }
    _exitPrompting = true;
    try {
      final ok = await showHoboConfirm(
        context,
        title: '退出 seebo？',
        confirmText: '是',
        cancelText: '否',
        destructive: true,
      );
      if (ok == true && mounted) await SystemNavigator.pop();
    } finally {
      _exitPrompting = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    // 只订阅壳层真正关心的字段：避免滚动显隐底栏或无关设置/Cookie 更新重建整棵四栏页面树。
    final (:hasSession, :uid, :ownAvatar) = context
        .select<Repo, ({bool hasSession, String uid, String ownAvatar})>(
          (repo) => (
            hasSession: repo.hasSession(),
            uid: repo.session?.uid ?? '',
            ownAvatar: repo.hasSession() ? repo.ownAvatar() : '',
          ),
        );
    final (:profileTabAvatar, :blurEffects, :dockGlassStyle, :glassStyle) =
        context.select<
          Settings,
          ({
            bool profileTabAvatar,
            bool blurEffects,
            DockGlassPreset dockGlassStyle,
            NavigationDockGlassStyle glassStyle,
          })
        >(
          (s) => (
            profileTabAvatar: s.profileTabAvatar,
            blurEffects: s.blurEffects,
            dockGlassStyle: s.dockGlassStyle,
            glassStyle: s.navigationDockGlassStyle,
          ),
        );
    final dockAvatar = profileTabAvatar && hasSession ? ownAvatar : '';
    final compact = context.select<Settings, bool>((s) => s.compactNavigation);
    final drawer = compact && !context.usesNavigationRail;
    final order = drawer ? const [0, 2, 1] : const [0, 1, 2, 3];
    if (drawer && _index == 3) _index = 0;
    final selected = order.indexOf(_index);
    void select(int index) => _onDockSelected(order[index]);
    final items = [
      NavigationDockDestination(
        glyph: HoboGlyphs.home,
        label: drawer ? '首页' : '微博',
      ),
      NavigationDockDestination(
        glyph: drawer ? Glyphs.search : HoboGlyphs.explore,
        label: '发现',
      ),
      const NavigationDockDestination(glyph: HoboGlyphs.messages, label: '消息'),
      NavigationDockDestination(
        glyph: HoboGlyphs.person,
        label: '我',
        icon: dockAvatar.isEmpty ? null : Avatar(url: dockAvatar, size: 28),
      ),
    ];
    final destinations = [for (final i in order) items[i]];
    final pages = <Widget>[
      KeyedSubtree(
        key: _homeKey,
        child: FeedPage(
          key: ValueKey('feed-$uid'),
          onMenu: drawer ? _openDrawer : null,
        ),
      ),
      if (!drawer)
        const SearchPage(showBack: false)
      else if (_visitedDiscovery || _index == 1)
        DiscoveryPage(key: ValueKey('discover-$uid'), onMenu: _openDrawer)
      else
        const SizedBox.shrink(),
      MessagesPage(key: _messagesKey, onMenu: drawer ? _openDrawer : null),
      if (!drawer)
        hasSession
            ? ProfilePage(key: ValueKey('me-$uid'), showBack: false)
            : const _GuestMePage(),
    ];
    final tabs = drawer
        ? HoboPager(
            controller: _tabs,
            index: selected,
            yieldAtStart: true,
            onIndexChanged: select,
            onNeedsPage: (i) {
              if (i == 2 && !_visitedDiscovery) {
                setState(() => _visitedDiscovery = true);
              }
            },
            children: [for (final i in order) pages[i]],
          )
        : IndexedStack(
            index: _index,
            children: [
              for (final (i, page) in pages.indexed)
                HeroMode(enabled: i == _index, child: page),
            ],
          );
    // 10 寸以上的平板（短边 ≥ 600dp 且够宽）把详情放右栏：左列表点一条，
    // 右栏就地展开，来回比较不用退页面。手机形态这个分支不存在。
    final twoPane = context.canShowTwoPane;
    return PopScope(
      // 壳层是栈底：返回键落到这里就是要退出 App，先问一句再走。
      // 设置里关掉「退出前二次确认」时直接交给系统。
      // 双栏时先让右栏退：右栏自己的页面栈 → 清空右栏 → 才轮到退出确认。
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_drawer.currentState?.visible == true) {
          _drawer.currentState?.close();
          return;
        }
        if (twoPane && _detailPane.hasContent) {
          _detailPane.handleBack();
          return;
        }
        unawaited(_requestExit());
      },
      child: Surface(
        color: SurfaceLevel.page.colorOf(context.colorScheme),
        child: Stack(
          fit: StackFit.expand,
          children: [
            AdaptiveShellScaffold(
              body: BottomInsetScope(
                inset: context.usesNavigationRail
                    ? 0
                    : compact
                    ? compactDockHeight + MediaQuery.paddingOf(context).bottom
                    : NavigationDock.insetOf(context),
                child: buildShellContent(
                  twoPane: twoPane,
                  pane: _detailPane,
                  master: tabs,
                ),
              ),
              destinations: destinations,
              selectedIndex: selected,
              onSelected: select,
              // 单击当前「微博」平滑回顶、双击回顶刷新、长按切账号：底栏与侧栏共用同一套探针。
              onReselected: _onNavReselected,
              onDoubleTap: _onNavDoubleTap,
              onLongPress: _onNavLongPress,
              // 双栏时两栏各自够窄，再把整对框进 840 的内容列只会浪费平板给的空间。
              capped: !twoPane,
              tintSelection:
                  blurEffects && dockGlassStyle == DockGlassPreset.crystal,
              glassStyle: glassStyle,
              // 滚动隐藏只对底栏有意义：侧栏收起来等于把导航收没了。
              dockWrapper: (context, dock) => Selector<ChromeController, bool>(
                selector: (_, chrome) => chrome.hidden,
                child: compact
                    ? CompactDock(
                        destinations: destinations,
                        selectedIndex: selected,
                        onSelected: select,
                        onReselected: _onNavReselected,
                        onDoubleTap: _onNavDoubleTap,
                        onLongPress: _onNavLongPress,
                      )
                    : dock,
                builder: (_, hidden, child) => AnimatedSlide(
                  offset: hidden ? const Offset(0, 1) : Offset.zero,
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  child: compact
                      ? ExcludeSemantics(
                          excluding: hidden,
                          child: IgnorePointer(ignoring: hidden, child: child),
                        )
                      : AnimatedLiquidGlassFade(
                          opacity: hidden ? 0 : 1,
                          duration: const Duration(milliseconds: 160),
                          child: child,
                        ),
                ),
              ),
            ),
            if (drawer)
              HomeDrawer(
                key: _drawer,
                onHome: _index == 0,
                onSwitchAccount: _quickSwitchAccount,
                onGroups: () {
                  _onDockSelected(0);
                  context.read<ChromeController>().requestHomeChannels();
                },
              ),
          ],
        ),
      ),
    );
  }
}

/// 平铺导航以整格为触摸区，底部系统手势区只铺底色。
class CompactDock extends StatefulWidget {
  const CompactDock({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    required this.onReselected,
    required this.onDoubleTap,
    required this.onLongPress,
  });

  final List<NavigationDockDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final ValueChanged<int> onReselected;
  final ValueChanged<int> onDoubleTap;
  final ValueChanged<int> onLongPress;

  @override
  State<CompactDock> createState() => _CompactDockState();
}

class _CompactDockState extends State<CompactDock> {
  int? _lastIndex;
  final _elapsed = Stopwatch();

  // 与原底栏一样，第一次点击立即回顶，第二次再刷新。
  void _tap(int index) {
    if (_lastIndex == index &&
        _elapsed.elapsed <= AdaptiveShellScaffold.doubleTapWindow) {
      _lastIndex = null;
      widget.onDoubleTap(index);
      return;
    }
    _lastIndex = index;
    _elapsed
      ..reset()
      ..start();
    if (index == widget.selectedIndex) {
      widget.onReselected(index);
    } else {
      widget.onSelected(index);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: compactDockHeight,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, item) in widget.destinations.indexed)
                Expanded(child: _destination(context, item, index)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _destination(
    BuildContext context,
    NavigationDockDestination item,
    int index,
  ) {
    final selected = index == widget.selectedIndex;
    final scheme = context.colorScheme;
    final color = selected ? scheme.primary : scheme.onSurfaceVariant;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _tap(index),
        onLongPress: () => widget.onLongPress(index),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            item.icon == null
                ? GlyphIcon(
                    item.glyph,
                    size: 22,
                    color: color,
                    fill: selected ? 1 : 0,
                  )
                : SizedBox.square(dimension: 22, child: item.icon),
            const SizedBox(height: 2),
            Text(
              item.label,
              maxLines: 1,
              style: AppTextStyle.caption2
                  .of(context, emphasized: selected)
                  .copyWith(color: color, fontSize: 11, height: 1.15),
            ),
          ],
        ),
      ),
    );
  }
}

/// 壳层内容的组合：手机只有主格；平板把主格与右栏拼成两栏。
///
/// 单独抽出来是为了平板回归测试能直接复用同一份装配 —— 测试里再抄一遍双栏
/// 结构，抄出来的东西和真机跑的不是一回事，断言也就没意义了。
Widget buildShellContent({
  required bool twoPane,
  required DetailPaneController pane,
  required Widget master,
}) {
  if (!twoPane) return master;
  return DetailPaneScope(
    controller: pane,
    child: TwoPaneScaffold(
      master: master,
      detail: DetailPane(
        controller: pane,
        placeholder: const _DetailPlaceholder(),
      ),
    ),
  );
}

/// 双栏右栏还空着时的占位：告诉人点左边就行，不用找「返回」。
class _DetailPlaceholder extends StatelessWidget {
  const _DetailPlaceholder();

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Surface(
      color: SurfaceLevel.page.colorOf(scheme),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GlyphIcon(
              HoboGlyphs.home,
              size: 40,
              color: scheme.onSurfaceVariant.withValues(alpha: 0.45),
            ),
            const SizedBox(height: 12),
            Text(
              '点左边任意一条看详情',
              style: AppTextStyle.subheadline
                  .of(context)
                  .copyWith(fontSize: 14, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

/// 未登录时的「我」：提示登录或进入本地模式。
class _GuestMePage extends StatelessWidget {
  const _GuestMePage();

  @override
  Widget build(BuildContext context) {
    return PrismScaffold(
      bar: HoboAppBar(
        title: Text(
          '我',
          style: AppTextStyle.title1
              .of(context)
              .copyWith(
                color: context.colorScheme.onSurface,
                fontWeight: FontWeight.w700,
              ),
        ),
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: HoboEmpty(
              title: '还没有登录',
              message: '登录后可以关注、评论、发微博和看私信',
              icon: HoboGlyphs.person,
              action: Column(
                children: [
                  SizedBox(
                    width: 180,
                    child: FilledButton(
                      onPressed: () => openLogin(context),
                      child: const Text('登录微博'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextButton(
                    onPressed: () async {
                      await context.read<Repo>().enterLocalMode();
                      if (context.mounted) {
                        showHoboToast(context, '已进入纯本地浏览');
                      }
                    },
                    child: const Text('不登录，纯本地浏览'),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => openSettings(context),
                    child: const Text('设置'),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            right: 12,
            top: MediaQuery.paddingOf(context).top + 6,
            child: IconButton(
              onPressed: () => openSettings(context),
              tooltip: '设置',
              icon: const GlyphIcon(HoboGlyphs.wrench, size: 22),
            ),
          ),
        ],
      ),
    );
  }
}
