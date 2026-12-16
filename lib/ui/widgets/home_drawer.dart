import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../../data/repo.dart';
import '../../data/settings.dart';
import '../../data/system_browser.dart';
import '../pages/settings_page.dart';
import '../routes.dart';
import 'common.dart';
import 'glyphs.dart';
import 'reading_style.dart';
import 'remote_image.dart';

/// 抽屉关闭时只争取向右的横拖，左滑交给主页面，竖滑仍交给信息流。
class _DrawerDrag extends HorizontalDragGestureRecognizer {
  bool closingAllowed = false;

  @override
  bool hasSufficientGlobalDistanceToAccept(
    PointerDeviceKind kind,
    double? slop,
  ) =>
      (closingAllowed || globalDistanceMoved > 0) &&
      super.hasSufficientGlobalDistanceToAccept(kind, slop);
}

class HomeDrawer extends StatefulWidget {
  const HomeDrawer({
    super.key,
    required this.onHome,
    required this.onSwitchAccount,
    required this.onGroups,
  });

  final bool onHome;
  final VoidCallback onSwitchAccount;
  final VoidCallback onGroups;

  @override
  State<HomeDrawer> createState() => HomeDrawerState();
}

class HomeDrawerState extends State<HomeDrawer>
    with SingleTickerProviderStateMixin {
  late final _progress = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );
  bool _dragging = false;

  bool get visible => !_progress.isDismissed;

  void open() => _progress.animateTo(1, curve: Curves.easeOutCubic);
  void close() => _progress.animateBack(0, curve: Curves.easeOutCubic);

  void _settle(double velocity) {
    if (!_dragging) return;
    _dragging = false;
    if (velocity.abs() > 365 ? velocity > 0 : _progress.value >= .5) {
      open();
    } else {
      close();
    }
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = math.min(360.0, MediaQuery.sizeOf(context).width * .75);
    // RawGestureDetector 不会自动读取 Android 的触摸阈值，必须和列表使用同一套设置。
    final gestures = MediaQuery.gestureSettingsOf(context);
    return AnimatedBuilder(
      animation: _progress,
      child: _Menu(
        width: width,
        navigationContext: context,
        close: close,
        onSwitchAccount: widget.onSwitchAccount,
        onGroups: widget.onGroups,
      ),
      builder: (context, menu) => Align(
        alignment: Alignment.centerLeft,
        child: SizedBox(
          width: visible || widget.onHome ? double.infinity : 0,
          height: double.infinity,
          child: RawGestureDetector(
            behavior: HitTestBehavior.translucent,
            excludeFromSemantics: true,
            gestures: {
              _DrawerDrag: GestureRecognizerFactoryWithHandlers<_DrawerDrag>(
                _DrawerDrag.new,
                (drag) {
                  drag
                    ..gestureSettings = gestures
                    ..closingAllowed = visible
                    ..onlyAcceptDragOnThreshold = true
                    ..dragStartBehavior = DragStartBehavior.down
                    ..onStart = (_) {
                      _dragging = true;
                      _progress.stop();
                    }
                    ..onUpdate = (details) {
                      _progress.value += details.delta.dx / width;
                    }
                    ..onEnd = (details) {
                      _settle(details.primaryVelocity ?? 0);
                    }
                    ..onCancel = () => _settle(0);
                },
              ),
            },
            child: !visible
                ? const SizedBox.expand()
                : Stack(
                    fit: StackFit.expand,
                    children: [
                      ModalBarrier(
                        onDismiss: close,
                        semanticsLabel: '关闭菜单',
                        color: Color.fromRGBO(0, 0, 0, .6 * _progress.value),
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: FractionalTranslation(
                          translation: Offset(_progress.value - 1, 0),
                          child: RepaintBoundary(child: menu),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _Menu extends StatelessWidget {
  const _Menu({
    required this.width,
    required this.navigationContext,
    required this.close,
    required this.onSwitchAccount,
    required this.onGroups,
  });

  // 菜单关闭后会卸载，后续弹窗、扫码回调使用外层仍挂载的上下文。
  final BuildContext navigationContext;
  final double width;
  final VoidCallback close;
  final VoidCallback onSwitchAccount;
  final VoidCallback onGroups;

  static Future<void> _scan(BuildContext context) async {
    final opened = await SystemBrowser.open(
      'intent://com.xiaomi.scanner/main#Intent;scheme=scanner;package=com.xiaomi.scanner;end',
    );
    if (!opened && context.mounted) {
      showHoboToast(context, '未找到小米扫一扫，请使用系统相机扫码');
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<Repo>();
    final settings = context.read<Settings>();
    final quickSwitch = context.select<Settings, bool>(
      (s) => s.quickSwitchAccount,
    );
    final uid = repo.hasSession() ? repo.session!.uid : '';
    final account = uid.isEmpty
        ? null
        : repo.store.accounts().where((a) => a.uid == uid).firstOrNull;
    final name = uid.isEmpty
        ? '登录微博'
        : account?.name.isNotEmpty == true
        ? account!.name
        : uid;
    final avatar = account?.avatar ?? '';
    final drafts = repo.store.drafts().length;
    final dark = context.colorScheme.brightness == Brightness.dark;
    final ink = context.readingInk;
    final iconColor = dark
        ? context.colorScheme.onSurfaceVariant
        : const Color(0xFF646464);
    final style = AppTextStyle.body
        .of(context)
        .copyWith(fontSize: 15, height: 1.25, color: ink);
    void profile() => uid.isEmpty
        ? openLogin(navigationContext)
        : openUserById(navigationContext, uid);
    void toggle(bool value) => settings.applyDarkMode(value ? 2 : 1);
    void navigate(VoidCallback action) {
      close();
      action();
    }

    void more() => showHoboActionSheet(
      navigationContext,
      title: '其他功能',
      actions: [
        ('账号管理', () => openAccounts(navigationContext)),
        ('附近微博', () => openNearby(navigationContext)),
        if (settings.hotBoards.isNotEmpty)
          (
            '热搜榜',
            () async {
              final picked = await openHotBoard(navigationContext);
              if (navigationContext.mounted && picked != null) {
                openSearch(navigationContext, query: picked);
              }
            },
          ),
        ('字体与字号', () => openFontSettings(navigationContext)),
        ('关于 seebo', () => openAbout(navigationContext)),
      ],
    );

    Widget accountHeader(double height) {
      final avatarSize = (height * .46).clamp(42.0, 56.0);
      return SizedBox(
        height: height,
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                button: true,
                label: uid.isEmpty ? '登录微博' : '个人主页',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => navigate(profile),
                  onLongPress: uid.isNotEmpty && quickSwitch
                      ? () => navigate(onSwitchAccount)
                      : null,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (avatar.isNotEmpty)
                          Avatar(url: avatar, size: avatarSize)
                        else
                          Container(
                            width: avatarSize,
                            height: avatarSize,
                            decoration: BoxDecoration(
                              color: context.insetPaper,
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: GlyphIcon(
                                HoboGlyphs.person,
                                color: iconColor,
                                size: avatarSize * .65,
                                fill: 1,
                              ),
                            ),
                          ),
                        const SizedBox(height: 8),
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: style.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.only(top: avatarSize),
              child: IconButton(
                tooltip: '账号管理',
                onPressed: () =>
                    navigate(() => openAccounts(navigationContext)),
                icon: GlyphIcon(
                  Glyphs.caretDown,
                  size: 18,
                  fill: 1,
                  color: iconColor,
                ),
              ),
            ),
          ],
        ),
      );
    }

    Widget item(
      Glyph icon,
      String label,
      VoidCallback action, {
      Widget? trailing,
      bool keepOpen = false,
    }) {
      return Semantics(
        button: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: keepOpen ? action : () => navigate(action),
          child: Row(
            children: [
              const SizedBox(width: 17),
              GlyphIcon(icon, size: 23, fill: 1, color: iconColor),
              SizedBox(width: width < 265 ? 18 : 32),
              Expanded(
                child: Text(
                  label,
                  style: style,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              ?trailing,
              const SizedBox(width: 16),
            ],
          ),
        ),
      );
    }

    final entries = [
      item(HoboGlyphs.like, '赞和评论', () => openNoticeCenter(navigationContext)),
      item(HoboGlyphs.star, '我的收藏', () => openFavorites(navigationContext)),
      item(HoboGlyphs.edit, '我的微博', profile),
      item(HoboGlyphs.people, '我的分组', onGroups),
      item(
        HoboGlyphs.superTopic,
        '关注的话题',
        () => openSuperTopicHub(navigationContext),
      ),
      item(
        HoboGlyphs.drafts,
        '草稿箱',
        () => openDrafts(navigationContext),
        trailing: drafts == 0
            ? null
            : Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: .65),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '$drafts',
                  style: style.copyWith(
                    color: const Color(0xFFFFFFFF),
                    fontSize: 11,
                  ),
                ),
              ),
      ),
      item(HoboGlyphs.list, '其他功能', more),
      item(HoboGlyphs.scan, '扫一扫', () => _scan(navigationContext)),
      item(
        HoboGlyphs.person,
        '我的好友',
        () => uid.isEmpty
            ? openLogin(navigationContext)
            : openRelations(
                navigationContext,
                uid: uid,
                name: '我',
                kind: RelationKind.following,
              ),
      ),
      item(HoboGlyphs.clock, '浏览记录', () => openHistory(navigationContext)),
      item(HoboGlyphs.gear, '设置', () => openSettings(navigationContext)),
      item(
        HoboGlyphs.moon,
        '夜间模式',
        () => toggle(!dark),
        keepOpen: true,
        trailing: Transform.scale(
          scale: .76,
          child: Switch(value: dark, onChanged: toggle, semanticLabel: '夜间模式'),
        ),
      ),
      item(
        HoboGlyphs.palette,
        '主题风格',
        () => showAccentPicker(navigationContext),
      ),
    ];
    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      namesRoute: true,
      label: '功能菜单',
      child: SizedBox(
        key: const ValueKey('home-drawer'),
        width: width,
        height: double.infinity,
        child: ColoredBox(
          color: context.paper,
          child: SafeArea(
            right: false,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final height = constraints.maxHeight;
                final font = MediaQuery.textScalerOf(context).scale(15);
                final header =
                    (height * .153).clamp(96.0, 132.0) +
                    math.max(0.0, font - 15);
                final row = math.max(
                  (height - header) / entries.length,
                  math.max(42.0, font * 1.25 + 12),
                );
                return SingleChildScrollView(
                  physics: const ClampingScrollPhysics(),
                  child: Column(
                    children: [
                      accountHeader(header),
                      for (final entry in entries)
                        SizedBox(height: row, child: entry),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
