import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../data/settings.dart';
import 'glyphs.dart';
import 'press_scale.dart';
import 'reading_style.dart';

/// 轻提示：走 prism 的通知横幅，和系统通知同一套观感。
void showHoboToast(
  BuildContext context,
  String message, {
  BannerLevel level = BannerLevel.info,
}) {
  if (message.trim().isEmpty) return;
  BannerHost.maybeOf(context)?.show(message, level: level);
}

Future<bool?> showHoboConfirm(
  BuildContext context, {
  required String title,
  String? message,
  String confirmText = '确定',
  String cancelText = '取消',
  bool destructive = false,
}) {
  return showFloatingDialog<bool>(
    context: context,
    child: AlertDialog(
      title: title,
      showRim: false,
      destructive: destructive,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(cancelText),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(confirmText),
        ),
      ],
      child: message == null
          ? null
          : Text(
              message,
              style: AppTextStyle.subheadline
                  .of(context)
                  .copyWith(color: context.colorScheme.onSurfaceVariant),
            ),
    ),
  );
}

Future<void> showHoboAlert(
  BuildContext context, {
  required String title,
  String? message,
}) async {
  await showFloatingDialog<void>(
    context: context,
    child: AlertDialog(
      title: title,
      showRim: false,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('知道了'),
        ),
      ],
      child: message == null ? null : Text(message),
    ),
  );
}

/// 一个输入框的弹窗，返回用户输入；取消返回 null。
Future<String?> showHoboInputDialog(
  BuildContext context, {
  required String title,
  String initial = '',
  String hint = '',
  bool multiline = false,
  String confirmText = '确定',
}) {
  return showPanelDialog<String>(
    context: context,
    child: _InputDialog(
      title: title,
      initial: initial,
      hint: hint,
      multiline: multiline,
      confirmText: confirmText,
    ),
  );
}

class _InputDialog extends StatefulWidget {
  const _InputDialog({
    required this.title,
    required this.initial,
    required this.hint,
    required this.multiline,
    required this.confirmText,
  });

  final String title;
  final String initial;
  final String hint;
  final bool multiline;
  final String confirmText;

  @override
  State<_InputDialog> createState() => _InputDialogState();
}

class _InputDialogState extends State<_InputDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    Navigator.of(context).pop(_controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    return PanelDialog(
      title: widget.title,
      hasFields: true,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        TextButton(onPressed: _submit, child: Text(widget.confirmText)),
      ],
      child: TextField(
        controller: _controller,
        autofocus: true,
        minLines: widget.multiline ? 3 : 1,
        maxLines: widget.multiline ? 6 : 1,
        decoration: InputDecoration(hintText: widget.hint),
        onSubmitted: (_) => _submit(),
      ),
    );
  }
}

/// 顶栏的毛玻璃底：内容从下面滚过时透出模糊的影子，而不是被整块底色盖住。
class HoboBlurBar extends StatelessWidget {
  const HoboBlurBar({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final tint = SurfaceLevel.page.colorOf(scheme);
    // 设置里的「模糊效果」就是给顶栏和玻璃面用的，关掉时退回实色。
    if (!context.select<Settings, bool>((settings) => settings.blurEffects)) {
      return ColoredBox(color: tint, child: child);
    }
    // sigma 12 在高分屏上仍有柔和毛玻璃感，同时显著降低逐帧回读模糊开销；
    // 外层隔离 RepaintBoundary，减少顶栏与滚动列表之间的重绘扩散。
    return RepaintBoundary(
      child: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: ColoredBox(
            color: tint.withValues(
              alpha: scheme.brightness == Brightness.dark ? 0.72 : 0.76,
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// 可滑出隐藏的顶栏壳：完全移出视口后自动 [Offstage]，把内部 [BackdropFilter]
/// 从合成树中撤掉，避免隐藏期间仍参与每帧光栅合成。
class HoboSlideHidden extends StatefulWidget {
  const HoboSlideHidden({
    super.key,
    required this.hidden,
    required this.child,
    this.offset = const Offset(0, -1),
    this.duration = const Duration(milliseconds: 220),
    this.curve = Curves.easeOutCubic,
  });

  final bool hidden;
  final Widget child;
  final Offset offset;
  final Duration duration;
  final Curve curve;

  @override
  State<HoboSlideHidden> createState() => _HoboSlideHiddenState();
}

class _HoboSlideHiddenState extends State<HoboSlideHidden> {
  late bool _offstage = widget.hidden;

  @override
  void didUpdateWidget(covariant HoboSlideHidden oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.hidden && _offstage) {
      _offstage = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Offstage(
      offstage: _offstage,
      child: AnimatedSlide(
        offset: widget.hidden ? widget.offset : Offset.zero,
        duration: widget.duration,
        curve: widget.curve,
        onEnd: () {
          if (widget.hidden && !_offstage && mounted) {
            setState(() => _offstage = true);
          }
        },
        child: widget.child,
      ),
    );
  }
}

/// prism 的��内顶栏。`PrismScaffold.bar` 要的是 [PreferredSizeWidget]，
/// 而 prism 的 [AppBar] 只是普通组件，这里补上首选高度。
class HoboAppBar extends StatelessWidget implements PreferredSizeWidget {
  const HoboAppBar({
    super.key,
    required this.title,
    this.leading,
    this.actions = const [],
    this.titleTextStyle,
    this.toolbarHeight,
    this.titleSpacing,
    this.centerTitle = false,
    this.hidden = false,
  });

  final Widget? title;
  final Widget? leading;
  final List<Widget> actions;
  final TextStyle? titleTextStyle;
  final double? toolbarHeight;

  /// 标题与 leading 之间的间距：放搜索框时用它把输入框贴到返回键边上。
  final double? titleSpacing;

  /// 标题在整条顶栏里居中，而不是排在 leading 与 actions 之间那块空档里。
  ///
  /// 中间放胶囊这类等宽控件时要用它：默认布局的「中间」右边被 actions 占掉一块，
  /// 控件看上去会偏左。
  final bool centerTitle;

  /// 滚动信息流时整条顶栏向上滑走。
  final bool hidden;

  @override
  Size get preferredSize => Size.fromHeight(toolbarHeight ?? pageToolbarHeight);

  @override
  Widget build(BuildContext context) {
    return HoboSlideHidden(
      hidden: hidden,
      // 毛玻璃：列表滚到顶栏下面时只透出模糊的一层，和底栏是同一套观感。
      child: HoboBlurBar(
        child: AppBar(
          leading: leading,
          title: title,
          actions: actions,
          centerTitle: centerTitle,
          titleTextStyle: titleTextStyle,
          toolbarHeight: toolbarHeight,
          titleSpacing: titleSpacing,
          // 不裁掉自己，向上滑出的部分才不会被 ClipRect 截断。
          clipBehavior: Clip.none,
        ),
      ),
    );
  }
}

/// 设置及其子页在手机上跟随紧凑导航。平板双栏继续使用原有布局。
extension PanelLayout on BuildContext {
  bool get compactPanel =>
      select<Settings?, bool>((s) => s?.compactNavigation ?? false) &&
      !usesNavigationRail;

  EdgeInsets panelPadding({double? side}) {
    final compact = compactPanel;
    final margin = side ?? (compact ? 8.0 : 16.0);
    return EdgeInsets.fromLTRB(
      margin,
      compact ? 8 : pageTopInset(this),
      margin,
      compact ? MediaQuery.paddingOf(this).bottom + 16 : pageBottomInset(this),
    );
  }
}

class _PanelScope extends InheritedWidget {
  const _PanelScope({required this.compact, required super.child});
  final bool compact;

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_PanelScope>()?.compact ??
      false;

  @override
  bool updateShouldNotify(_PanelScope oldWidget) =>
      compact != oldWidget.compact;
}

/// 页面骨架：浮动标题栏 + 内容。内容自己处理顶部留白（见 [pageTopInset]）。
class HoboPage extends StatelessWidget {
  const HoboPage({
    super.key,
    required this.title,
    required this.body,
    this.actions = const [],
    this.leading,
    this.titleTextStyle,
    this.foot,
    this.footActions,
    this.backgroundColor,
    this.resizeToAvoidBottomInset,
    this.hidden = false,
    this.compact = false,
  });

  final String title;
  final Widget body;
  final List<Widget> actions;
  final Widget? leading;
  final TextStyle? titleTextStyle;
  final Widget? foot;
  final Widget? footActions;
  final Color? backgroundColor;
  final bool? resizeToAvoidBottomInset;

  /// 滚动内容时整条顶栏向上滑走，和首页信息流一致。
  final bool hidden;

  /// 紧凑页固定顶栏，内容无需额外预留系统状态栏和标题栏高度。
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return PrismScaffold(
      backgroundColor:
          backgroundColor ?? (compact ? context.readingBackground : null),
      resizeToAvoidBottomInset: resizeToAvoidBottomInset,
      // 由 PrismScaffold 统一为固定标题预留安全区，避免滚动内容被顶栏遮住。
      headerBuilder: compact ? (_) => const SizedBox.shrink() : null,
      bar: compact
          ? PreferredSize(
              preferredSize: const Size.fromHeight(48),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: context.paper,
                  border: Border(
                    bottom: BorderSide(color: context.hairline, width: .5),
                  ),
                ),
                child: AppBar(
                  leading: leading,
                  title: Text(title),
                  toolbarHeight: 48,
                  titleSpacing: 0,
                  titleTextStyle:
                      titleTextStyle ??
                      AppTextStyle.body
                          .of(context)
                          .copyWith(
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                            color: context.readingInk,
                          ),
                  actions: actions,
                ),
              ),
            )
          : HoboAppBar(
              leading: leading,
              title: Text(title),
              titleTextStyle:
                  titleTextStyle ??
                  AppTextStyle.title3
                      .of(context, emphasized: true)
                      .copyWith(color: context.colorScheme.onSurface),
              actions: actions,
              hidden: hidden,
            ),
      body: _PanelScope(compact: compact, child: body),
      foot: foot,
      footActions: footActions,
    );
  }
}

/// 返回按钮：和 prism 的页内导航一致的细箭头。
class HoboBackButton extends StatelessWidget {
  const HoboBackButton({super.key, this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed ?? () => Navigator.of(context).maybePop(),
      tooltip: '返回',
      icon: const GlyphIcon(Glyphs.chevronBack, size: 26),
    );
  }
}

/// 副标题小按钮（顶栏右侧的「搜索」「更多」这类）。
class HoboBarAction extends StatelessWidget {
  const HoboBarAction({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      child: Text(
        label,
        style: AppTextStyle.footnote
            .of(context, emphasized: true)
            .copyWith(color: context.colorScheme.primary),
      ),
    );
  }
}

/// 可点选、也可单独点右侧「×」删除的胶囊标签。
///
/// `prism_ui` 的 [Chip] 把整枚胶囊的点击绑成了 `onDeleted ?? onPressed`，
/// 同时传入两个回调时会吞掉点选动作；这里把标签主体和删除键拆成两个独立命中区。
class HoboRemovableChip extends StatelessWidget {
  const HoboRemovableChip({
    super.key,
    required this.label,
    this.onPressed,
    this.onDeleted,
  });

  final String label;
  final VoidCallback? onPressed;
  final VoidCallback? onDeleted;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final deletable = onDeleted != null;
    return SizedBox(
      height: TonalButtonSize.section.button,
      child: Card(
        shape: AppShape.full,
        inert: onPressed == null,
        padding: EdgeInsets.only(left: 16, right: deletable ? 4 : 16),
        onPressed: onPressed,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyle.subheadline
                    .of(context, emphasized: true)
                    .copyWith(color: colorScheme.onSurface),
              ),
            ),
            if (deletable) ...[
              const SizedBox(width: 2),
              Semantics(
                container: true,
                button: true,
                label: '删除$label',
                child: PressSurface(
                  fill: const Color(0x00000000),
                  shape: AppShape.full,
                  padding: const EdgeInsets.all(6),
                  onPressed: onDeleted,
                  child: GlyphIcon(
                    Glyphs.close,
                    size: 16,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 页面内容顶部留白：浮动标题栏的高度。
double pageTopInset(BuildContext context) => context.appBarInset + 8;

const double compactDockHeight = 50;

/// 底部导航占掉的高度：取壳层实际底栏高度，平板只剩手势条。
///
/// 平板上还沿用底栏那 100dp 留白就会在正文底下空出一条白边。
double shellBottomInset(BuildContext context) {
  if (context.usesNavigationRail) return MediaQuery.paddingOf(context).bottom;
  final inset = BottomInsetScope.of(context);
  return inset > 0 ? inset : NavigationDock.insetOf(context);
}

/// 滚动内容底部留白：避开悬浮底栏与系统手势条。
double pageBottomInset(BuildContext context) => shellBottomInset(context) + 24;

/// 卡片的圆角，和 prism 的列表卡一致。
const hoboCardRadius = AppCorner.lg;

/// 卡片按下时缩到 98.5%：整卡够大，缩太多会显得在抖。
const hoboCardPressScale = 0.985;

/// 图片、视频这类整块内容按下时缩到 97%，比卡片明显一档。
const hoboMediaPressScale = 0.97;

/// 一张圆角卡片，可点。卡片内边距默认 16。
class HoboCard extends StatelessWidget {
  const HoboCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onPressed,
    this.onLongPress,
    this.fill,
    this.radius = hoboCardRadius,
    this.border,
    this.pressScale = hoboCardPressScale,
    this.selected = false,
  });

  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;
  final Color? fill;
  final double radius;
  final BorderSide? border;

  /// 按下时整张卡缩到多小。1 表示不动。滑动列表时不缩，只有按住 / 长按才缩。
  final double pressScale;

  /// 平板双栏里「就是右边这条」的那一张：描一圈主色细边，不抢正文的对比度。
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final edge =
        border ??
        (selected
            ? BorderSide(
                color: scheme.primary.withValues(alpha: 0.55),
                width: 1.5,
              )
            : null);
    final card = PressSurface(
      fill: fill ?? context.surfaceLevel.next.colorOf(scheme),
      shape: edge == null
          ? AppShape.all(radius)
          : AppShape.all(radius).copyWith(side: edge),
      padding: padding,
      onPressed: onPressed,
      child: child,
    );
    // 缩放放在按压面外面：prism 的 pressScale 一按下就缩，列表里划过卡片也会缩一下；
    // 这里改用 [PressScale]，滚动区域里只在按住 / 长按时才缩。
    final pressable = onPressed != null || onLongPress != null;
    final scaled = pressable && pressScale != 1
        ? PressScale(scale: pressScale, child: card)
        : card;
    if (onLongPress == null) return scaled;
    return GestureDetector(
      onLongPress: () {
        Feedback.forLongPress(context);
        onLongPress!();
      },
      behavior: HitTestBehavior.opaque,
      child: scaled,
    );
  }
}

/// 一行「标题 + 副标题 + 右侧箭头/开关」的设置项。
///
/// **别同时给 [trailing] 一个开关、又给整行 [onPressed]**：整行的按压面会在按下时
/// 先接住点击，里面的开关永远收不到。需要两者都行时，把整行包一层
/// `GestureDetector`（行本身不传 [onPressed]），开关就能自己吃掉自己那一块。
class HoboRow extends StatelessWidget {
  const HoboRow({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onPressed,
    this.showChevron = false,
    this.danger = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onPressed;
  final bool showChevron;
  final bool danger;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final compact = _PanelScope.of(context);
    final color = danger
        ? context.colorScheme.error
        : compact
        ? context.readingInk
        : context.colorScheme.onSurface;
    return PressSurface(
      fill: const Color(0x00000000),
      shape: AppShape.none,
      padding: compact
          ? EdgeInsets.symmetric(
              horizontal: padding.horizontal > 8 ? 12 : 4,
              vertical: trailing is Switch ? 2 : 6,
            )
          : padding,
      onPressed: onPressed,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: compact ? 36 : 0),
        child: Row(
          children: [
            if (leading != null) ...[
              IconTheme.merge(
                data: IconThemeData(
                  color: danger
                      ? context.colorScheme.error
                      : compact
                      ? context.readingLink
                      : context.colorScheme.primary,
                  size: 22,
                ),
                child: leading!,
              ),
              SizedBox(width: compact ? 10 : 14),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: AppTextStyle.body
                        .of(context)
                        .copyWith(
                          color: color,
                          fontSize: compact ? 14 : null,
                          fontWeight: compact ? FontWeight.w400 : null,
                          height: compact ? 1.35 : null,
                        ),
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: AppTextStyle.footnote
                          .of(context)
                          .copyWith(
                            color: compact
                                ? context.readingMeta
                                : context.colorScheme.onSurfaceVariant,
                            fontSize: compact ? 11.5 : null,
                            height: compact ? 1.35 : null,
                          ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 12),
              if (compact && trailing is Switch)
                Transform.scale(
                  scale: .8,
                  transformHitTests: false,
                  child: trailing,
                )
              else
                trailing!,
            ],
            if (showChevron)
              GlyphIcon(
                Glyphs.chevronForward,
                size: compact ? 15 : 18,
                color: context.colorScheme.onSurfaceVariant,
              ),
          ],
        ),
      ),
    );
  }
}

/// 一组设置项：卡片 + 分隔线。
class HoboSection extends StatelessWidget {
  const HoboSection({
    super.key,
    required this.title,
    required this.children,
    this.footer,
  });

  final String? title;
  final List<Widget> children;
  final String? footer;

  @override
  Widget build(BuildContext context) {
    final compact = _PanelScope.of(context);
    final radius = compact ? 8.0 : hoboCardRadius;
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) rows.add(const _Hairline());
      rows.add(children[i]);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null)
          Padding(
            padding: compact
                ? const EdgeInsets.fromLTRB(18, 12, 16, 5)
                : const EdgeInsets.fromLTRB(28, 18, 16, 8),
            child: Text(
              title!,
              style: AppTextStyle.footnote
                  .of(context, emphasized: true)
                  .copyWith(
                    fontSize: compact ? 12 : null,
                    fontWeight: compact ? FontWeight.w500 : null,
                    color: compact
                        ? context.readingLink
                        : context.colorScheme.onSurfaceVariant,
                  ),
            ),
          ),
        Container(
          margin: EdgeInsets.symmetric(horizontal: compact ? 8 : 16),
          decoration: ShapeDecoration(
            color: compact
                ? context.paper
                : context.surfaceLevel.next.colorOf(context.colorScheme),
            shape: AppShape.all(radius),
          ),
          child: ClipRSuperellipse(
            borderRadius: BorderRadius.circular(radius),
            child: Column(children: rows),
          ),
        ),
        if (footer != null)
          Padding(
            padding: compact
                ? const EdgeInsets.fromLTRB(18, 5, 18, 0)
                : const EdgeInsets.fromLTRB(28, 8, 28, 0),
            child: Text(
              footer!,
              style: AppTextStyle.caption1
                  .of(context)
                  .copyWith(
                    fontSize: compact ? 11 : null,
                    color: compact
                        ? context.readingMeta
                        : context.colorScheme.onSurfaceVariant,
                  ),
            ),
          ),
      ],
    );
  }
}

/// 空态 / 错误态。
class HoboEmpty extends StatelessWidget {
  const HoboEmpty({
    super.key,
    required this.title,
    this.message,
    this.action,
    this.icon = HoboGlyphs.list,
  });

  final String title;
  final String? message;
  final Widget? action;
  final Glyph icon;

  @override
  Widget build(BuildContext context) {
    final compact = _PanelScope.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GlyphIcon(
              icon,
              size: compact ? 32 : 44,
              color: context.colorScheme.onSurfaceVariant.withValues(
                alpha: 0.5,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: AppTextStyle.headline
                  .of(context)
                  .copyWith(
                    fontSize: compact ? 14 : null,
                    fontWeight: compact ? FontWeight.w500 : null,
                    color: context.colorScheme.onSurface,
                  ),
            ),
            if (message != null) ...[
              const SizedBox(height: 6),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: AppTextStyle.footnote
                    .of(context)
                    .copyWith(
                      fontSize: compact ? 12 : null,
                      color: context.colorScheme.onSurfaceVariant,
                    ),
              ),
            ],
            if (action != null) ...[const SizedBox(height: 18), action!],
          ],
        ),
      ),
    );
  }
}

/// 首屏加载。
class HoboLoading extends StatelessWidget {
  const HoboLoading({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const ActivityIndicator(size: 24),
          if (label != null) ...[
            const SizedBox(height: 10),
            Text(
              label!,
              style: AppTextStyle.footnote
                  .of(context)
                  .copyWith(color: context.colorScheme.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }
}

/// 列表底部「正在加载更多 / 到底了」。
class HoboListFooter extends StatelessWidget {
  const HoboListFooter({super.key, required this.loading, required this.atEnd});

  final bool loading;
  final bool atEnd;

  @override
  Widget build(BuildContext context) {
    if (!loading && !atEnd) return const SizedBox(height: 24);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Center(
        child: loading
            ? const ActivityIndicator(size: 18)
            : Text(
                '没有更多了',
                style: AppTextStyle.caption1
                    .of(context)
                    .copyWith(color: context.colorScheme.onSurfaceVariant),
              ),
      ),
    );
  }
}

/// 底部弹层的内容：`SingleChildScrollView` + 高度收缩的 Column。
class HoboSheetBody extends StatelessWidget {
  const HoboSheetBody({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        16,
        pageTopInset(context),
        16,
        16 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

/// 一个选项。
class HoboChoice<T> {
  const HoboChoice({
    required this.value,
    required this.label,
    this.subtitle,
    this.leading,
    this.selected = false,
  });

  final T value;
  final String label;
  final String? subtitle;
  final Widget? leading;
  final bool selected;
}

/// 手机紧凑模式从底部展开菜单，平板和浮岛模式保留原对话框。
Future<T?> showPanelDialog<T>({
  required BuildContext context,
  required Widget child,
}) {
  final compact =
      context.read<Settings?>()?.compactNavigation == true &&
      !context.usesNavigationRail;
  if (!compact) return showFloatingDialog<T>(context: context, child: child);
  return showGeneralDialog<T>(
    context: context,
    useRootNavigator: false,
    barrierDismissible: true,
    barrierLabel: '关闭',
    barrierColor: const Color(0x66000000),
    transitionDuration: const Duration(milliseconds: 190),
    transitionBuilder: (_, animation, _, panel) => SlideTransition(
      position: animation.drive(
        Tween(
          begin: const Offset(0, 1),
          end: Offset.zero,
        ).chain(CurveTween(curve: Curves.easeOutCubic)),
      ),
      child: panel,
    ),
    pageBuilder: (context, _, _) => Padding(
      padding: MediaQuery.viewInsetsOf(context),
      child: SafeArea(
        bottom: false,
        child: Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 560,
              maxHeight: MediaQuery.sizeOf(context).height * .8,
            ),
            child: Surface(
              color: context.paper,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
              ),
              clipBehavior: Clip.antiAlias,
              child: SafeArea(
                top: false,
                child: _PanelScope(compact: true, child: child),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// 操作菜单、复制选区与回复输入框共用标题和按钮，正文过长时单独滚动。
class PanelDialog extends StatelessWidget {
  const PanelDialog({
    super.key,
    required this.title,
    required this.child,
    required this.actions,
    this.hasFields = false,
  });

  final String title;
  final Widget child;
  final List<Widget> actions;
  final bool hasFields;

  @override
  Widget build(BuildContext context) {
    if (!_PanelScope.of(context)) {
      return AlertDialog(
        title: title,
        showRim: false,
        hasFields: hasFields,
        actions: actions,
        child: child,
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: Semantics(
            header: true,
            namesRoute: true,
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyle.body
                  .of(context)
                  .copyWith(
                    color: context.readingInk,
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                  ),
            ),
          ),
        ),
        ColoredBox(color: context.hairline, child: const SizedBox(height: .5)),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: child,
          ),
        ),
        ColoredBox(color: context.hairline, child: const SizedBox(height: .5)),
        Row(children: [for (final action in actions) Expanded(child: action)]),
      ],
    );
  }
}

/// 单选菜单返回选中的值，取消返回 null。
Future<T?> showHoboChoices<T>(
  BuildContext context, {
  required String title,
  required List<HoboChoice<T>> choices,
  String cancelText = '取消',
}) {
  return showPanelDialog<T>(
    context: context,
    child: _ChoiceCard<T>(
      title: title,
      choices: choices,
      cancelText: cancelText,
    ),
  );
}

class _ChoiceCard<T> extends StatelessWidget {
  const _ChoiceCard({
    required this.title,
    required this.choices,
    required this.cancelText,
  });

  final String title;
  final List<HoboChoice<T>> choices;
  final String cancelText;

  @override
  Widget build(BuildContext context) {
    final compact = _PanelScope.of(context);
    final rows = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final choice in choices)
          HoboRow(
            title: choice.label,
            subtitle: choice.subtitle,
            leading: choice.leading,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
            trailing: choice.selected
                ? GlyphIcon(
                    HoboGlyphs.check,
                    size: 18,
                    color: context.colorScheme.primary,
                  )
                : null,
            onPressed: () => Navigator.of(context).pop(choice.value),
          ),
      ],
    );
    return PanelDialog(
      title: title,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(cancelText),
        ),
      ],
      child: compact
          ? rows
          : ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.5,
                minWidth: 240,
              ),
              child: SingleChildScrollView(child: rows),
            ),
    );
  }
}

/// 动作菜单：一组「文字 → 动作」，点完自动收起。
Future<void> showHoboActionSheet(
  BuildContext context, {
  required String title,
  required List<(String, VoidCallback)> actions,
}) async {
  final index = await showHoboChoices<int>(
    context,
    title: title,
    choices: [
      for (final (i, action) in actions.indexed)
        HoboChoice(value: i, label: action.$1),
    ],
  );
  if (index == null || index < 0 || index >= actions.length) return;
  actions[index].$2();
}

/// 把一次异步操作的异常统一转成 banner，避免每条调用都写一遍 try/catch。
Future<void> runGuarded(
  BuildContext context,
  Future<void> Function() action, {
  void Function(Object error)? onError,
}) async {
  try {
    await action();
  } on Object catch (error) {
    final message = error.toString();
    if (!context.mounted) return;
    onError?.call(error);
    showHoboToast(
      context,
      message.isEmpty ? '操作失败' : message,
      level: BannerLevel.error,
    );
  }
}

/// 延时弹出的轻提示，避免在 build 里直接开 banner。
void scheduleToast(
  BuildContext context,
  String message, {
  BannerLevel level = BannerLevel.info,
}) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!context.mounted) return;
    showHoboToast(context, message, level: level);
  });
}

/// 0.5dp 的分隔线：prism 的 Divider 没有 color 参数，这里自己画一条。
class _Hairline extends StatelessWidget {
  const _Hairline();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 0.5,
      margin: const EdgeInsets.only(left: 16),
      color: context.colorScheme.outlineVariant.withValues(alpha: 0.4),
    );
  }
}
