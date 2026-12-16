import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../data/font_scale.dart';
import '../../data/links.dart';
import '../../data/models.dart';
import '../../data/settings.dart';
import '../font_tuning.dart';
import '../theme.dart';
import 'common.dart';
import 'glyphs.dart';
import 'press_scale.dart';
import 'reading_style.dart';
import 'remote_image.dart';
import 'weibo_text.dart';

/// 缩略图与看图页共用的 Hero tag：点开缩略图时做放大动画。
String hoboPicHeroTag(String url) => 'hobo-pic:$url';

/// 一张图在卡片与看图页里用同一个 tag（优先使用带作用域的唯一 tag，防止同屏重图冲突）。
String picHeroTag(Pic pic) => pic.heroTag.isNotEmpty
    ? pic.heroTag
    : hoboPicHeroTag(pic.thumb.isNotEmpty ? pic.thumb : pic.large);

RectTween _linearPicRectTween(Rect? begin, Rect? end) =>
    RectTween(begin: begin, end: end);

/// 卡片缩略图 Hero 的穿梭层：默认的穿梭层只画 `Hero.child`（RemoteImage），
/// 圆角在外层 ClipRRect 上；从信息流点进正文时两处同名 Hero 会配对，
/// 飞行中的图没有圆角，落地又突然变圆，看着像闪了一下方角。
/// 这里让穿梭层和两端缩略图用同一档圆角，整个展开/收起过程都是圆的。
Widget _picFlightShuttle(
  BuildContext flightContext,
  Animation<double> animation,
  HeroFlightDirection flightDirection,
  BuildContext fromHeroContext,
  BuildContext toHeroContext,
) {
  final hero =
      (flightDirection == HeroFlightDirection.push
              ? toHeroContext.widget
              : fromHeroContext.widget)
          as Hero;
  return ClipRRect(
    borderRadius: BorderRadius.circular(AppCorner.md),
    child: hero.child,
  );
}

/// 正文里「查看图片」这类链接：点了直接进看图页，而不是跳网页或原微博。
const _viewImageLabels = {'查看图片', '查看大图', '查看原图'};

bool _isViewImageLink(String text) => _viewImageLabels.contains(text.trim());

/// 「查看图片」链接指向的那张图。微博把它包在 `sinaurl?u=` 里，解开后是
/// `sinaimg.cn/large/xxx.jpg` 这样的直链；解不出图片地址就返回 null。
Pic? _linkedPic(String url) {
  final resolved = unwrapSinaUrl(url) ?? url;
  if (!isImageLink(resolved)) return null;
  return Pic(thumb: resolved, large: resolved);
}

/// 点「查看图片」时该看哪几张：链接自己指向的那张优先，其次本条配图，
/// 最后退回转发原博的配图。
List<Pic> _viewImageTargets(Status status, String url) {
  final linked = _linkedPic(url);
  if (linked != null) return [linked];
  if (status.pics.isNotEmpty) return status.pics;
  return status.retweeted?.pics ?? const [];
}

/// 只把排版数值留在 UI 层。原版卡片不受密度设置影响。
extension FeedMetrics on FeedDensity {
  double get horizontal => switch (this) {
    FeedDensity.compact => 10,
    FeedDensity.standard => 12,
    FeedDensity.comfortable => 16,
  };
  double get vertical => switch (this) {
    FeedDensity.compact => 8,
    FeedDensity.standard => 10,
    FeedDensity.comfortable => 14,
  };
  double get gap => switch (this) {
    FeedDensity.compact => 4,
    FeedDensity.standard => 6,
    FeedDensity.comfortable => 8,
  };
  double get avatar => switch (this) {
    FeedDensity.compact => 32,
    FeedDensity.standard => 36,
    FeedDensity.comfortable => 40,
  };
  double get actionHeight => switch (this) {
    FeedDensity.compact => 32,
    FeedDensity.standard => 36,
    FeedDensity.comfortable => 40,
  };
  double get commentSize => switch (this) {
    FeedDensity.compact => 12.5,
    FeedDensity.standard => 13.5,
    FeedDensity.comfortable => 14.5,
  };
  double get fontSize => switch (this) {
    FeedDensity.compact => 14.5,
    FeedDensity.standard => 15,
    FeedDensity.comfortable => 16,
  };
  double get lineHeight => switch (this) {
    FeedDensity.compact => 1.32,
    FeedDensity.standard => 1.38,
    FeedDensity.comfortable => 1.42,
  };
  double get maxImageHeight => switch (this) {
    FeedDensity.compact => 180,
    FeedDensity.standard => 220,
    FeedDensity.comfortable => 320,
  };
}

/// prism 版微博卡片：头部（头像 / 昵称 / 时间来源）+ 正文 + 九宫格 + 视频 + 转发块 + 操作栏。
class StatusCard extends StatelessWidget {
  const StatusCard({
    super.key,
    required this.status,
    this.onOpen,
    this.onUser,
    this.onImage,
    this.onLongPressImage,
    this.onVideo,
    this.onLongPress,
    this.onLink,
    this.onLike,
    this.onComment,
    this.onRepost,
    this.onFavorite,
    this.onMore,
    this.onOpenQuoted,
    this.onEditHistory,
    this.onQuotedEditHistory,
    this.showActions = true,
    this.detail = false,
    this.selected = false,
  });

  final Status status;
  final VoidCallback? onOpen;
  final ValueChanged<User>? onUser;
  final void Function(List<Pic> pics, int index)? onImage;

  /// 长按缩略图：看原图 / 存到相册 / 复制链接。
  final void Function(List<Pic> pics, int index)? onLongPressImage;
  /// 点缩略图打开播放器：第一个参数是这条微博的全部视频，第二个是当前序号。
  final void Function(List<VideoInfo> videos, int index)? onVideo;
  final VoidCallback? onLongPress;
  final ValueChanged<String>? onLink;
  final VoidCallback? onLike;
  final VoidCallback? onComment;
  final VoidCallback? onRepost;
  final VoidCallback? onFavorite;
  final VoidCallback? onMore;

  /// 点转发块时打开被引用的原微博。
  final ValueChanged<Status>? onOpenQuoted;

  /// 点击卡片右上角「已编辑」标签查看编辑历史。
  final VoidCallback? onEditHistory;

  /// 点击转发块里的「已编辑」标签查看原博编辑历史。
  final ValueChanged<Status>? onQuotedEditHistory;
  final bool showActions;
  final bool detail;

  /// 平板双栏里右栏正在显示这一条时描一圈主色边，列表和详情对得上。
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final density = context.select<Settings?, FeedDensity?>((s) {
      final flat = detail
          ? s?.commentStyle == CommentStyle.merged
          : s?.denseFeed == true;
      return flat ? s!.feedDensity : null;
    });
    final mediaMode = detail
        ? FeedMediaMode.normal
        : context.select<Settings?, FeedMediaMode>(
            (s) => s?.feedMediaMode ?? FeedMediaMode.normal,
          );
    final reading = detail ? context.readingDetail : context.readingFeed;
    final gap = reading ? density!.gap + 2 : density?.gap;
    final inset = reading ? density!.horizontal + 2 : 0.0;
    final main = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Header(
          density: density,
          status: status,
          onUser: onUser,
          onEditHistory: onEditHistory,
        ),
        SizedBox(height: gap ?? 8),
        WeiboText(
          html: status.textHtml,
          linkColor: reading ? context.readingLink : null,
          style: context.tuneText(
            AppTextStyle.body,
            FontCategory.body,
            fontSize: reading
                ? density!.fontSize - 1.5
                : density?.fontSize ?? 16,
            height: reading
                ? density!.lineHeight + .06
                : density?.lineHeight ?? 1.42,
            defaultWeight: reading ? FontWeight.w400 : null,
            color: reading ? context.readingInk : context.colorScheme.onSurface,
          ),
          maxLines: detail ? 400 : 10,
          onLink: onLink,
          onLinkSegment: onLink == null
              ? null
              : (url, text) {
                  if (_isViewImageLink(text)) {
                    final pics = _viewImageTargets(status, url);
                    if (pics.isNotEmpty) {
                      onImage?.call(pics, 0);
                      return;
                    }
                  }
                  onLink?.call(url);
                },
        ),
        if (status.visibility != null && !status.visibility!.isPublic) ...[
          SizedBox(height: gap ?? 8),
          _VisibilityTag(label: status.visibility!.label),
        ],
        if (status.media.isNotEmpty) ...[
          SizedBox(height: gap ?? 10),
          StatusMediaView(
            mode: mediaMode,
            detail: detail,
            maxImageHeight: detail ? null : density?.maxImageHeight,
            media: status.media,
            heroScope: status.id.isNotEmpty ? 's:${status.id}' : null,
            onImage: onImage,
            onLongPressImage: onLongPressImage,
            onVideo: onVideo,
          ),
        ],
        if (status.bigPic != null) ...[
          SizedBox(height: gap ?? 10),
          _BigPicBlock(
            bigPic: status.bigPic!,
            mode: mediaMode,
            maxHeight: detail ? null : density?.maxImageHeight,
            onImage: onImage,
          ),
        ],
        if (status.isVote && !detail) ...[
          SizedBox(height: gap ?? 10),
          _VoteTag(voteId: status.voteId),
        ],
      ],
    );
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (reading)
          Padding(
            padding: EdgeInsets.symmetric(horizontal: inset),
            child: main,
          )
        else
          main,
        if (status.retweeted != null) ...[
          SizedBox(height: gap ?? 10),
          RetweetBlock(
            density: density,
            mode: mediaMode,
            detail: detail,
            status: status.retweeted!,
            heroScope: 'rt:${status.id}:${status.retweeted!.id}',
            onOpen: onOpenQuoted == null
                ? null
                : () => onOpenQuoted!(status.retweeted!),
            onUser: onUser,
            onImage: onImage,
            onLongPressImage: onLongPressImage,
            onVideo: onVideo,
            onLink: onLink,
            onEditHistory: onQuotedEditHistory == null
                ? null
                : () => onQuotedEditHistory!(status.retweeted!),
          ),
        ],
        if (showActions) ...[
          SizedBox(height: gap ?? 12),
          ActionRow(
            height: density?.actionHeight ?? 40,
            status: status,
            onLike: onLike,
            onComment: onComment,
            onRepost: onRepost,
            onFavorite: onFavorite,
            onMore:
                onMore ??
                (reading && !detail && onFavorite == null ? onLongPress : null),
            reading: reading,
            compact: !detail,
          ),
        ],
      ],
    );
    if (density == null) {
      return HoboCard(
        onPressed: onOpen,
        onLongPress: onLongPress,
        selected: selected,
        child: content,
      );
    }
    if (reading) {
      return Padding(
        padding: detail
            ? EdgeInsets.zero
            : const EdgeInsets.fromLTRB(8, 0, 8, 8),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onOpen,
          onLongPress: onLongPress,
          child: Container(
            padding: EdgeInsets.only(
              top: density.vertical + 2,
              bottom: showActions
                  ? 4
                  : status.retweeted == null
                  ? 10
                  : 0,
            ),
            decoration: BoxDecoration(
              color: selected
                  ? Color.alphaBlend(
                      context.readingLink.withValues(alpha: .10),
                      context.paper,
                    )
                  : context.paper,
              borderRadius: detail ? null : BorderRadius.circular(8),
            ),
            child: content,
          ),
        ),
      );
    }
    final scheme = context.colorScheme;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onOpen,
      onLongPress: onLongPress,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: detail ? 0 : density.horizontal,
          vertical: density.vertical,
        ),
        decoration: BoxDecoration(
          color: selected ? scheme.primary.withValues(alpha: 0.09) : null,
          border: Border(
            bottom: BorderSide(
              color: scheme.outlineVariant.withValues(alpha: 0.6),
            ),
          ),
        ),
        child: content,
      ),
    );
  }
}

// 同城接口会把星座、相对时间和互动数一起塞进来源。仅处理这类
// 组合描述，普通客户端名和没有重复的地名照常显示。
final _nearbySource = RegExp(
  r'^(?:(?:白羊|金牛|双子|巨蟹|狮子|处女|天秤|天蝎|射手|摩羯|水瓶|双鱼)座\s*)?'
  r'(?:(?:刚刚|\d+(?:秒|分钟|小时|天)前)\s*)?'
  r'来自\s*(\S+?)(?:\s*\d+人互动过)?$',
);

String compactStatusSource(String source, String region) {
  final match = _nearbySource.firstMatch(source.trim());
  if (match == null) return source;
  final place = match[1]!;
  if (place == region.replaceFirst(RegExp(r'^发布于\s*'), '').trim()) return '';
  return '来自$place';
}

class _Header extends StatelessWidget {
  final FeedDensity? density;
  const _Header({
    required this.density,
    required this.status,
    this.onUser,
    this.onEditHistory,
  });

  final Status status;
  final ValueChanged<User>? onUser;
  final VoidCallback? onEditHistory;

  @override
  Widget build(BuildContext context) {
    final user = status.user;
    final reading = density != null && context.readingFeed;
    final (hideVerified, hideMembership, hideFan, timeOnly) = context.select(
      (Settings? s) => (
        s?.hideVerified ?? false,
        s?.hideMembership ?? false,
        s?.hideFanBadge ?? false,
        s?.timeOnly ?? false,
      ),
    );
    final meta = joinMeta([
      formatWeiboTime(status.createdAt),
      // 「1小时前」这类相对时间再补一条准确发布时间。
      if (density == null && isRelativeWeiboTime(status.createdAt))
        formatWeiboTimeExact(status.createdAt),
      if (!timeOnly)
        density == null
            ? status.source
            : compactStatusSource(status.source, status.region),
      if (!timeOnly && status.region.isNotEmpty) status.region,
    ]);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Avatar(
          url: user?.avatar ?? '',
          size: density?.avatar ?? 40,
          onTap: user == null ? null : () => onUser?.call(user),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: user == null ? null : () => onUser?.call(user),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        user?.name ?? '微博',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.tuneText(
                          AppTextStyle.subheadline,
                          FontCategory.author,
                          emphasized: !reading,
                          defaultWeight: reading ? FontWeight.w500 : null,
                          fontSize: reading ? density!.fontSize - 2.5 : 15,
                          color: context.colorScheme.onSurface,
                        ),
                      ),
                    ),
                    if (!hideVerified && user?.verified == true) ...[
                      const SizedBox(width: 4),
                      VerifiedBadge(size: reading ? 12 : 14),
                    ],
                    if (!hideMembership &&
                        user != null &&
                        user.membership != Membership.none) ...[
                      const SizedBox(width: 4),
                      MemberBadge(svip: user.membership == Membership.svip),
                    ],
                    if (user?.fanBadge case final fanBadge? when !hideFan) ...[
                      const SizedBox(width: 4),
                      FanBadgeChip(badge: fanBadge),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  meta,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.caption1
                      .of(context)
                      .copyWith(
                        fontSize: reading ? 10 : 12,
                        color: reading
                            ? context.readingMeta
                            : context.colorScheme.onSurfaceVariant,
                      ),
                ),
              ],
            ),
          ),
        ),
        if (status.isEdited)
          Padding(
            padding: const EdgeInsets.only(left: 6),
            child: _EditedTag(onTap: onEditHistory),
          ),
      ],
    );
  }
}

/// 卡片右上角与转发块里的「已编辑」标签：支持直接点击查看编辑历史。
class _EditedTag extends StatelessWidget {
  const _EditedTag({this.onTap, this.compact = false});

  final VoidCallback? onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final clickable = onTap != null;
    final fg = clickable ? scheme.primary : scheme.onSurfaceVariant;
    final bg = clickable
        ? scheme.primaryContainer.withValues(alpha: 0.55)
        : scheme.surfaceContainerHighest.withValues(alpha: 0.7);
    final pill = Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 7,
        vertical: compact ? 2 : 3,
      ),
      decoration: ShapeDecoration(color: bg, shape: AppShape.full),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GlyphIcon(HoboGlyphs.edit, size: compact ? 10 : 11, color: fg),
          const SizedBox(width: 3),
          Text(
            '已编辑',
            style: AppTextStyle.caption2.of(context).copyWith(
              fontSize: compact ? 10 : 11,
              fontWeight: clickable ? FontWeight.w500 : FontWeight.w400,
              color: fg,
            ),
          ),
        ],
      ),
    );
    if (!clickable) return pill;
    return Semantics(
      button: true,
      label: '查看编辑历史',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: pill,
        ),
      ),
    );
  }
}

class _VisibilityTag extends StatelessWidget {
  const _VisibilityTag({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: ShapeDecoration(
        color: context.colorScheme.primaryContainer.withValues(alpha: 0.6),
        shape: AppShape.full,
      ),
      child: Text(
        label,
        style: AppTextStyle.caption2.of(context).copyWith(
          fontSize: 11,
          color: context.colorScheme.onPrimaryContainer,
        ),
      ),
    );
  }
}

List<Pic> _tagPics(List<Pic> pics, String? scope) {
  if (scope == null ||
      scope.isEmpty ||
      pics.every((p) => p.heroTag.isNotEmpty)) {
    return pics;
  }
  return [
    for (var i = 0; i < pics.length; i++)
      pics[i].heroTag.isNotEmpty
          ? pics[i]
          : pics[i].withHeroTag('$scope#$i:${picHeroTag(pics[i])}'),
  ];
}

/// 九宫格。单图可限高，两张/四张走两列，其余三列。
class PicGrid extends StatelessWidget {
  const PicGrid({
    super.key,
    required this.pics,
    this.onOpen,
    this.onLongPress,
    this.hero = true,
    this.heroScope,
    this.maxImageHeight,
    this.maxWidthFactor = 1,
    this.remaining = 0,
  });

  final List<Pic> pics;
  final void Function(List<Pic> pics, int index)? onOpen;

  /// 长按缩略图（看原图 / 存到相册）。
  final void Function(List<Pic> pics, int index)? onLongPress;

  /// 是否启用 Hero 展开动画。配合 [heroScope] 为每处上下文生成唯一 tag，
  /// 转发块与评论区也能安全参与无缝展开动画。
  final bool hero;

  /// Hero 作用域前缀（如微博 id、转发块 id、评论 id），避免同屏重图冲突。
  final String? heroScope;

  /// 整格最宽占可用宽度的比例：评论区的图比正文小一号。
  final double maxWidthFactor;
  final double? maxImageHeight;

  /// 最后一格额外标出的未展示图片数。
  final int remaining;

  int get _columns => pics.length == 1
      ? 1
      : (pics.length == 2 || pics.length == 4)
      ? 2
      : 3;

  @override
  Widget build(BuildContext context) {
    if (pics.isEmpty) return const SizedBox.shrink();
    final reading = context.readingFeed;
    final items = _tagPics(pics, hero ? heroScope : null);
    final columns = _columns;
    return LayoutBuilder(
      builder: (context, constraints) {
        final full = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 320.0;
        // 宽栏（平板单栏 / 双栏右半边）里单图不跟着一路放大：上限走
        // [mediaMaxWidthFor]，手机上的可用宽度远小于它，尺寸逐像素不变。
        final available = mediaMaxWidthFor(full) * maxWidthFactor;
        if (items.length == 1) {
          final pic = items.first;
          final ratio = pic.width > 0 && pic.height > 0
              ? pic.width / pic.height
              : 3 / 4;
          final width = available * (ratio < 1 ? 0.52 : 1.0);
          final aspect = ratio.clamp(0.55, 2.2);
          // 保留原来的宽度，超过高度上限时由 BoxFit.cover 居中裁切。
          return Align(
            alignment: AlignmentDirectional.centerStart,
            child: SizedBox(
              width: width,
              child: _SinglePic(
                remaining: remaining,
                pic: pic,
                hero: hero,
                radius: reading
                    ? 4
                    : maxImageHeight == null
                    ? AppCorner.md
                    : 10,
                aspectRatio: maxImageHeight == null
                    ? aspect
                    : math.max(aspect, width / maxImageHeight!),
                width: width,
                onTap: onOpen == null ? null : () => onOpen!(items, 0),
                onLongPress: onLongPress == null
                    ? null
                    : () => onLongPress!(items, 0),
              ),
            ),
          );
        }
        // 卡片宽是确定的，按格宽下采样解码，九宫格不再整张原图进显存。
        final spacing = maxImageHeight == null ? 4.0 : 3.0;
        final cellWidth = (available - spacing * (columns - 1)) / columns;
        final rows = <Widget>[];
        for (var row = 0; row * columns < items.length; row++) {
          final slice = items.skip(row * columns).take(columns).toList();
          rows.add(
            Padding(
              padding: EdgeInsets.only(top: row == 0 ? 0 : spacing),
              child: SizedBox(
                width: available,
                child: Row(
                  children: [
                    for (var col = 0; col < columns; col++) ...[
                      if (col > 0) SizedBox(width: spacing),
                      Expanded(
                        child: col < slice.length
                            ? _PicTile(
                                remaining:
                                    row * columns + col == items.length - 1
                                    ? remaining
                                    : 0,
                                radius: reading
                                    ? 4
                                    : maxImageHeight == null
                                    ? AppCorner.md
                                    : 8,
                                pic: slice[col],
                                hero: hero,
                                width: cellWidth > 0 ? cellWidth : null,
                                onTap: onOpen == null
                                    ? null
                                    : () => onOpen!(
                                        items,
                                        row * columns + col,
                                      ),
                                onLongPress: onLongPress == null
                                    ? null
                                    : () => onLongPress!(
                                        items,
                                        row * columns + col,
                                      ),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: rows,
        );
      },
    );
  }
}

/// 单图预览使用 mw690 尺寸解码，看图页再拉原图。
class _SinglePic extends StatelessWidget {
  const _SinglePic({
    required this.pic,
    required this.remaining,
    required this.aspectRatio,
    required this.radius,
    required this.width,
    this.hero = true,
    this.onTap,
    this.onLongPress,
  });

  final Pic pic;
  final int remaining;
  final double aspectRatio;
  final double radius;
  final double width;
  final bool hero;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final raw = pic.large.isNotEmpty ? pic.large : pic.thumb;
    final url = sizedImageUrl(raw, 690);
    // 超长截屏在列表里只露出一小段比例框，限制解码宽度避免单张就打爆内存图片缓存。
    final isTallLong = pic.width > 0 && pic.height > pic.width * 3;
    Widget image = RemoteImage(
      url: url,
      width: width,
      maxCacheWidth: isTallLong ? 480 : 1080,
      alignment: pic.width > 0 && pic.height >= pic.width * 2
          ? Alignment.topCenter
          : Alignment.center,
      fit: BoxFit.cover,
      filterQuality: FilterQuality.medium,
      placeholderColor: context.colorScheme.surfaceContainerHighest,
    );
    if (hero) {
      image = Hero(
        tag: picHeroTag(pic),
        createRectTween: _linearPicRectTween,
        flightShuttleBuilder: _picFlightShuttle,
        child: image,
      );
    }
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: PressScale(
        scale: hoboMediaPressScale,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: AspectRatio(
            aspectRatio: aspectRatio,
            child: Stack(
              fit: StackFit.expand,
              children: [
                image,
                if (remaining > 0) _MorePictures(remaining),
                if (pic.isLive)
                  const Positioned(
                    right: 8,
                    top: 8,
                    child: _LiveBadge(),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MorePictures extends StatelessWidget {
  const _MorePictures(this.count);

  final int count;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0x66000000),
    child: Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          '+$count',
          semanticsLabel: '还有 $count 张图片',
          style: const TextStyle(
            color: Color(0xFFFFFFFF),
            fontSize: 24,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    ),
  );
}

class _LiveBadge extends StatelessWidget {
  const _LiveBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: const ShapeDecoration(
        color: Color(0x99000000),
        shape: AppShape.full,
      ),
      child: Text(
        'LIVE',
        style: AppTextStyle.caption2.of(context).copyWith(
          fontSize: 9,
          fontWeight: FontWeight.w700,
          color: const Color(0xFFFFFFFF),
        ),
      ),
    );
  }
}

class _PicTile extends StatelessWidget {
  const _PicTile({
    required this.radius,
    required this.pic,
    required this.remaining,
    this.hero = true,
    this.width,
    this.onTap,
    this.onLongPress,
  });

  final double radius;
  final Pic pic;
  final int remaining;
  final bool hero;
  final double? width;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final url = pic.thumb.isNotEmpty ? pic.thumb : pic.large;
    final isTallLong = pic.width > 0 && pic.height > pic.width * 3;
    Widget image = RemoteImage(
      url: url,
      width: width,
      height: null,
      maxCacheWidth: isTallLong ? 360 : 720,
      fit: BoxFit.cover,
      placeholderColor: context.colorScheme.surfaceContainerHighest,
    );
    if (hero) {
      image = Hero(
        tag: picHeroTag(pic),
        createRectTween: _linearPicRectTween,
        flightShuttleBuilder: _picFlightShuttle,
        child: image,
      );
    }
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: PressScale(
        scale: hoboMediaPressScale,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: AspectRatio(
            aspectRatio: 1,
            child: Stack(
              fit: StackFit.expand,
              children: [
                image,
                if (remaining > 0) _MorePictures(remaining),
                if (pic.isLive)
                  const Positioned(
                    right: 6,
                    top: 6,
                    child: _LiveBadge(),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 卡片上的媒体区：按接口顺序铺图片与视频。
///
/// 一条微博可能是纯图、纯视频，也可能是「图 + 视频 + 图」的混排 ——
/// 相邻的同类媒体合成一块（多张图走九宫格，多个视频走视频墙），
/// 顺序与微博客户端一致。多视频微博在这里就能看到一共几个。
class StatusMediaView extends StatelessWidget {
  const StatusMediaView({
    super.key,
    required this.media,
    this.mode = FeedMediaMode.normal,
    this.detail = false,
    this.maxImageHeight,
    this.heroScope,
    this.onImage,
    this.onLongPressImage,
    this.onVideo,
  });

  final List<StatusMedia> media;
  final FeedMediaMode mode;
  final bool detail;
  final double? maxImageHeight;

  /// Hero 作用域前缀；为空时本块不参与展开动画（避免同屏重图撞 tag）。
  final String? heroScope;
  final void Function(List<Pic> pics, int index)? onImage;
  final void Function(List<Pic> pics, int index)? onLongPressImage;

  /// 打开播放器：带上这条微博的全部视频与当前是第几个。
  final void Function(List<VideoInfo> videos, int index)? onVideo;

  @override
  Widget build(BuildContext context) {
    if (media.isEmpty) return const SizedBox.shrink();
    final videos = [
      for (final item in media)
        if (item.video != null) item.video!,
    ];
    if (mode != FeedMediaMode.normal) {
      // 混排也只显示一条图片入口，传给看图页的是完整图片序列。
      final pics = [
        for (final item in media)
          if (item.pic != null) item.pic!,
      ];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (pics.isNotEmpty)
            _MediaLink(
              label: '[查看 ${pics.length} 张图片]',
              onTap: () => onImage?.call(pics, 0),
              onLongPress: onLongPressImage == null
                  ? null
                  : () => onLongPressImage!(pics, 0),
            ),
          if (videos.isNotEmpty && mode == FeedMediaMode.textOnly)
            _MediaLink(
              label: '[播放 ${videos.length} 个视频]',
              onTap: () => onVideo?.call(videos, 0),
            )
          else if (videos.isNotEmpty)
            StatusMediaView(
              media: media.where((item) => item.isVideo).toList(),
              onVideo: onVideo,
            ),
        ],
      );
    }
    final hero = heroScope != null && heroScope!.isNotEmpty;

    // 相邻同类合成一段：九宫格不能把视频插在中间，视频墙也不该被单张图劈开。
    final runs = <_MediaRun>[];
    for (final item in media) {
      if (runs.isNotEmpty && runs.last.isVideo == item.isVideo) {
        runs.last.add(item);
      } else {
        runs.add(_MediaRun(isVideo: item.isVideo, first: item));
      }
    }

    final blocks = <Widget>[];
    // 只限制列表中实际构建的缩略图。跨视频分段的图片共用整条微博的看图序列。
    final gallery = <Pic>[];
    final total = media.length - videos.length;
    final visible = detail ? total : math.min(9, total);
    var videoCursor = 0;
    for (var run = 0; run < runs.length; run++) {
      final current = runs[run];
      if (current.isVideo) {
        final runVideos = [for (final item in current.items) item.video!];
        final start = videoCursor;
        videoCursor += runVideos.length;
        blocks.add(
          runVideos.length == 1
              ? _VideoBlock(
                  video: runVideos.single,
                  onTap: () => onVideo?.call(videos, start),
                )
              : _VideoGrid(
                  videos: runVideos,
                  startIndex: start,
                  total: videos.length,
                  onTap: (index) => onVideo?.call(videos, start + index),
                ),
        );
      } else {
        final scope = runs.length == 1
            ? heroScope
            : '${heroScope ?? 'm'}#r$run';
        final start = gallery.length;
        gallery.addAll(
          _tagPics([
            for (final item in current.items) item.pic!,
          ], hero ? scope : null),
        );
        final end = math.min(gallery.length, visible);
        if (start >= end) continue;
        blocks.add(
          PicGrid(
            maxImageHeight: maxImageHeight,
            pics: gallery.sublist(start, end),
            remaining: end == visible ? total - visible : 0,
            heroScope: scope,
            hero: hero,
            onOpen: onImage == null
                ? null
                : (_, index) => onImage!(gallery, start + index),
            onLongPress: onLongPressImage == null
                ? null
                : (_, index) => onLongPressImage!(gallery, start + index),
          ),
        );
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < blocks.length; i++) ...[
          if (i > 0) const SizedBox(height: 4),
          blocks[i],
        ],
      ],
    );
  }
}

class _MediaLink extends StatelessWidget {
  const _MediaLink({
    required this.label,
    required this.onTap,
    this.onLongPress,
  });

  final String label;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text(
          label,
          style: AppTextStyle.footnote
              .of(context)
              .copyWith(color: context.colorScheme.primary),
        ),
      ),
    ),
  );
}

class _MediaRun {
  _MediaRun({required this.isVideo, required StatusMedia first}) {
    items.add(first);
  }

  final bool isVideo;
  final List<StatusMedia> items = [];

  void add(StatusMedia item) => items.add(item);
}

/// 视频墙：2 个两列、3 个以上三列。每格封面 + 播放角标 + 「第几个/共几个」，
/// 右下角补上时长 —— 多视频微博一眼能看出这条里有几段，点哪段都能进播放页。
class _VideoGrid extends StatelessWidget {
  const _VideoGrid({
    required this.videos,
    required this.startIndex,
    required this.total,
    required this.onTap,
  });

  final List<VideoInfo> videos;

  /// 本段第一个视频在整条微博视频序列里的位置。
  final int startIndex;
  final int total;
  final void Function(int index) onTap;

  int get _columns => videos.length == 2 ? 2 : 3;

  @override
  Widget build(BuildContext context) {
    final columns = _columns;
    return LayoutBuilder(
      builder: (context, constraints) {
        final full = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width - 64;
        final cellWidth =
            (mediaMaxWidthFor(full) - 4.0 * (columns - 1)) / columns;
        final rows = <Widget>[];
        for (var row = 0; row * columns < videos.length; row++) {
          final slice = videos.skip(row * columns).take(columns).toList();
          rows.add(
            Padding(
              padding: EdgeInsets.only(top: row == 0 ? 0 : 4),
              child: Row(
                children: [
                  for (var col = 0; col < columns; col++) ...[
                    if (col > 0) const SizedBox(width: 4),
                    Expanded(
                      child: col < slice.length
                          ? _VideoTile(
                              key: ValueKey(
                                'video-tile-${startIndex + row * columns + col + 1}',
                              ),
                              video: slice[col],
                              width: cellWidth > 0 ? cellWidth : null,
                              position: startIndex + row * columns + col + 1,
                              total: total,
                              onTap: () => onTap(row * columns + col),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            ),
          );
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: rows);
      },
    );
  }
}

class _VideoTile extends StatelessWidget {
  const _VideoTile({
    super.key,
    required this.video,
    this.width,
    required this.position,
    required this.total,
    required this.onTap,
  });

  final VideoInfo video;
  final double? width;
  final int position;
  final int total;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final duration = video.durationLabel;
    return Semantics(
      button: true,
      label: total > 1 ? '第 $position 个视频，共 $total 个' : '播放视频',
      child: GestureDetector(
        onTap: onTap,
        child: PressScale(
          scale: hoboMediaPressScale,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppCorner.md),
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  RemoteImage(
                    url: video.cover,
                    width: width,
                    fit: BoxFit.cover,
                    placeholderColor: const Color(0xFF1A1A1A),
                  ),
                  const Center(child: _PlayBadge(size: 34)),
                  if (total > 1)
                    Positioned(
                      left: 6,
                      top: 6,
                      child: _MediaCounter(label: '$position/$total'),
                    ),
                  if (duration.isNotEmpty)
                    Positioned(
                      right: 6,
                      bottom: 6,
                      child: _MediaCounter(label: duration),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 视频封面上的小角标（序号 / 时长）：黑底白字，压在封面四个角上。
class _MediaCounter extends StatelessWidget {
  const _MediaCounter({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: const ShapeDecoration(
        color: Color(0x99000000),
        shape: AppShape.full,
      ),
      child: Text(
        label,
        style: AppTextStyle.caption2.of(context).copyWith(
          fontSize: 9.5,
          fontWeight: FontWeight.w600,
          color: const Color(0xFFFFFFFF),
        ),
      ),
    );
  }
}

class _VideoBlock extends StatelessWidget {
  const _VideoBlock({required this.video, required this.onTap});

  final VideoInfo video;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width - 64;
        return GestureDetector(
          onTap: onTap,
          child: PressScale(
            scale: hoboMediaPressScale,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppCorner.md),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    RemoteImage(
                      url: video.cover,
                      width: width,
                      fit: BoxFit.cover,
                      placeholderColor: const Color(0xFF1A1A1A),
                    ),
                    const Center(child: _PlayBadge()),
                    if (video.title.isNotEmpty)
                      Positioned(
                        left: 10,
                        right: 10,
                        bottom: 8,
                        child: Text(
                          video.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyle.caption1.of(context).copyWith(
                            fontSize: 12,
                            color: const Color(0xFFFFFFFF),
                            shadows: const [
                              Shadow(color: Color(0x99000000), blurRadius: 4),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _PlayBadge extends StatelessWidget {
  const _PlayBadge({this.size = 46});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: const ShapeDecoration(
        color: Color(0x73000000),
        shape: AppShape.full,
      ),
      child: Padding(
        padding: const EdgeInsets.only(left: 3),
        child: GlyphIcon(
          HoboGlyphs.play,
          size: size * 0.48,
          color: const Color(0xFFFFFFFF),
        ),
      ),
    );
  }
}

class _BigPicBlock extends StatelessWidget {
  const _BigPicBlock({
    required this.bigPic,
    required this.onImage,
    required this.mode,
    this.maxHeight,
  });

  final BigPicInfo bigPic;
  final void Function(List<Pic>, int)? onImage;
  final FeedMediaMode mode;
  final double? maxHeight;

  @override
  Widget build(BuildContext context) {
    void open() =>
        onImage?.call([Pic(thumb: bigPic.url, large: bigPic.url)], 0);
    if (mode != FeedMediaMode.normal) {
      return _MediaLink(label: '[查看 1 张图片]', onTap: open);
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width - 64;
        return GestureDetector(
          onTap: open,
          child: PressScale(
            scale: hoboMediaPressScale,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppCorner.md),
              child: AspectRatio(
                aspectRatio: maxHeight == null
                    ? 16 / 9
                    : math.max(16 / 9, width / maxHeight!),
                child: RemoteImage(
                  url: sizedImageUrl(bigPic.url, 690),
                  width: width,
                  fit: BoxFit.cover,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _VoteTag extends StatelessWidget {
  const _VoteTag({this.voteId});

  final String? voteId;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        GlyphIcon(
          HoboGlyphs.vote,
          size: 16,
          color: context.colorScheme.primary,
        ),
        const SizedBox(width: 6),
        Text(
          '投票',
          style: AppTextStyle.caption1.of(context).copyWith(
            fontSize: 12,
            color: context.colorScheme.primary,
          ),
        ),
      ],
    );
  }
}

class RetweetBlock extends StatelessWidget {
  const RetweetBlock({
    super.key,
    required this.status,
    this.density,
    this.mode = FeedMediaMode.normal,
    this.detail = false,
    this.heroScope,
    this.onOpen,
    this.onUser,
    this.onImage,
    this.onLongPressImage,
    this.onVideo,
    this.onLink,
    this.onEditHistory,
  });

  final Status status;
  final FeedDensity? density;
  final FeedMediaMode mode;
  final bool detail;
  final String? heroScope;

  /// 点整块转发内容都进原微博，不只昵称可点。
  final VoidCallback? onOpen;
  final ValueChanged<User>? onUser;
  final void Function(List<Pic> pics, int index)? onImage;
  final void Function(List<Pic> pics, int index)? onLongPressImage;
  final void Function(List<VideoInfo> videos, int index)? onVideo;
  final ValueChanged<String>? onLink;
  final VoidCallback? onEditHistory;

  @override
  Widget build(BuildContext context) {
    final reading = density != null && context.readingFeed;
    final nameStyle = context.tuneText(
      AppTextStyle.caption1,
      FontCategory.author,
      fontSize: reading ? density!.fontSize - 1.5 : 12,
      color: reading ? context.readingLink : context.colorScheme.primary,
    );
    final author = GestureDetector(
      onTap: status.user == null ? null : () => onUser?.call(status.user!),
      child: Text(
        '@${status.user?.name ?? ''}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: nameStyle,
      ),
    );
    return GestureDetector(
      onTap: onOpen,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: reading ? double.infinity : null,
        padding: reading
            ? EdgeInsets.fromLTRB(
                density!.horizontal,
                7,
                density!.horizontal + 2,
                7,
              )
            : density == null
            ? const EdgeInsets.all(10)
            : const EdgeInsets.fromLTRB(8, 4, 2, 4),
        decoration: density != null
            ? BoxDecoration(
                color: reading
                    ? context.insetPaper
                    : context.colorScheme.primary.withValues(alpha: 0.035),
                border: Border(
                  left: BorderSide(
                    width: 2,
                    color:
                        (reading
                                ? context.readingLink
                                : context.colorScheme.primary)
                            .withValues(alpha: 0.45),
                  ),
                ),
              )
            : ShapeDecoration(
                color: context.colorScheme.surfaceContainerHigh.withValues(
                  alpha: 0.6,
                ),
                shape: AppShape.all(AppCorner.md),
              ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!reading || status.isEdited) ...[
              Row(
                children: [
                  Flexible(child: author),
                  if (status.isEdited) ...[
                    const SizedBox(width: 6),
                    _EditedTag(onTap: onEditHistory, compact: true),
                  ],
                ],
              ),
              const SizedBox(height: 4),
            ],
            WeiboText(
              html: status.textHtml,
              linkColor: reading ? context.readingLink : null,
              prefix: reading && !status.isEdited && status.user != null
                  ? WidgetSpan(
                      alignment: PlaceholderAlignment.baseline,
                      baseline: TextBaseline.alphabetic,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: author,
                      ),
                    )
                  : null,
              style: context.tuneText(
                AppTextStyle.body,
                FontCategory.retweet,
                fontSize: reading ? density!.fontSize - 1.75 : 14,
                height: reading
                    ? density!.lineHeight + .06
                    : density?.lineHeight ?? 1.4,
                color: context.colorScheme.onSurfaceVariant,
              ),
              maxLines: 6,
              onLink: onLink,
              onLinkSegment: onLink == null
                  ? null
                  : (url, text) {
                      if (_isViewImageLink(text)) {
                        final pics = _viewImageTargets(status, url);
                        if (pics.isNotEmpty) {
                          onImage?.call(pics, 0);
                          return;
                        }
                      }
                      onLink?.call(url);
                    },
            ),
            if (reading) ...[
              const SizedBox(height: 5),
              Text(
                '转发 ${status.reposts}  |  评论 ${status.comments}  |  赞 ${status.attitudes}',
                style: AppTextStyle.caption1
                    .of(context)
                    .copyWith(fontSize: 10, color: context.readingMeta),
              ),
            ],
            if (status.media.isNotEmpty) ...[
              const SizedBox(height: 6),
              StatusMediaView(
                mode: mode,
                detail: detail,
                maxImageHeight: detail ? null : density?.maxImageHeight,
                media: status.media,
                heroScope: heroScope ?? (status.id.isNotEmpty ? 'rt:${status.id}' : null),
                onImage: onImage,
                onLongPressImage: onLongPressImage,
                onVideo: onVideo,
              ),
            ],
            if (status.bigPic != null) ...[
              const SizedBox(height: 6),
              _BigPicBlock(
                bigPic: status.bigPic!,
                mode: mode,
                maxHeight: detail ? null : density?.maxImageHeight,
                onImage: onImage,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 操作栏：转发 / 评论 / 赞（详情页再加收藏与更多）。
class ActionRow extends StatelessWidget {
  const ActionRow({
    super.key,
    required this.status,
    this.onLike,
    this.compact = true,
    this.reading = false,
    this.height = 40,
    this.onComment,
    this.onRepost,
    this.onFavorite,
    this.onMore,
  });

  final Status status;
  final VoidCallback? onLike;
  final bool compact;
  final bool reading;
  final double height;
  final VoidCallback? onComment;
  final VoidCallback? onRepost;
  final VoidCallback? onFavorite;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    // 参考三组图标在卡片里均分宽度居中，右侧留给收藏与「更多」。
    final row = Row(
      children: [
        Expanded(
          child: Center(
            child: _ActionButton(
              height: height,
              expand: true,
              reading: reading,
              glyph: reading ? HoboGlyphs.readingRepost : HoboGlyphs.repost,
              label: compact ? '${status.reposts}' : '转发 ${status.reposts}',
              semanticLabel: '转发 ${status.reposts}',
              onPressed: onRepost,
            ),
          ),
        ),
        Expanded(
          child: Center(
            child: _ActionButton(
              height: height,
              expand: true,
              reading: reading,
              glyph: reading ? HoboGlyphs.readingComment : HoboGlyphs.comment,
              label: compact ? '${status.comments}' : '评论 ${status.comments}',
              semanticLabel: '评论 ${status.comments}',
              onPressed: onComment,
            ),
          ),
        ),
        Expanded(
          child: Center(
            child: _ActionButton(
              height: height,
              expand: true,
              reading: reading,
              glyph: reading ? HoboGlyphs.readingHeart : HoboGlyphs.like,
              label: compact ? '${status.attitudes}' : '赞 ${status.attitudes}',
              semanticLabel: status.liked
                  ? '取消赞 ${status.attitudes}'
                  : '赞 ${status.attitudes}',
              filled: status.liked,
              animateFill: true,
              color: status.liked ? context.colorScheme.error : null,
              onPressed: onLike,
            ),
          ),
        ),
        if (onFavorite != null)
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: _ActionButton(
              height: height,
              glyph: HoboGlyphs.bookmark,
              label: status.favorited ? '已收藏' : '收藏',
              semanticLabel: status.favorited ? '取消收藏' : '收藏',
              filled: status.favorited,
              animateFill: true,
              color: status.favorited ? context.colorScheme.primary : null,
              onPressed: onFavorite,
            ),
          ),
        if (onMore != null)
          Semantics(
            label: '更多',
            button: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onMore,
              child: SizedBox(
                width: reading ? 60 : 36,
                height: height,
                child: Center(
                  child: GlyphIcon(
                    HoboGlyphs.more,
                    size: 20,
                    color: reading
                        ? context.readingMeta
                        : context.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
    // 宽栏里三个按钮均分整行会被拉到彼此很远：限到 460 更像一条操作栏。
    // 手机上可用宽度本来就小于它，布局逐像素不变。
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SizedBox(width: double.infinity, child: row),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.height,
    this.expand = false,
    this.reading = false,
    required this.glyph,
    required this.label,
    required this.semanticLabel,
    this.onPressed,
    this.color,
    this.filled = false,
    this.animateFill = false,
  });

  final double height;
  final bool expand;
  final bool reading;
  final Glyph glyph;
  final String label;
  final String semanticLabel;
  final VoidCallback? onPressed;
  final Color? color;

  /// 描边图标在点亮时由外向内填满，而不是换一枚图标硬切。
  final bool filled;

  /// 仅点赞 / 收藏等可切换状态的按钮才挂载 [AnimatedGlyph]（双 AnimationController）。
  final bool animateFill;

  @override
  Widget build(BuildContext context) {
    final tint =
        color ??
        (reading ? context.readingMeta : context.colorScheme.onSurfaceVariant);
    return Semantics(
      button: true,
      label: semanticLabel,
      onTap: onPressed,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onPressed,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          height: height,
          child: Row(
            mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _ActionGlyph(
                size: reading ? 19 : 17,
                glyph: glyph,
                filled: filled,
                animateFill: animateFill,
                color: tint,
              ),
              SizedBox(width: reading ? 5 : 4),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.caption1
                      .of(context)
                      .copyWith(fontSize: reading ? 10.5 : 12, color: tint),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 图标本体：可切换态用 prism 的 [AnimatedGlyph] 做填充过渡，普通按钮直接画静态描边。
class _ActionGlyph extends StatelessWidget {
  final double size;
  const _ActionGlyph({
    required this.size,
    required this.glyph,
    required this.filled,
    required this.animateFill,
    required this.color,
  });

  final Glyph glyph;
  final bool filled;
  final bool animateFill;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final icon = IconTheme.merge(
      data: IconThemeData(color: color, size: size),
      child: !animateFill || context.disableAnimations
          ? GlyphIcon(glyph, fill: filled ? 1 : 0)
          : AnimatedGlyph(glyph: glyph, filled: filled),
    );
    return icon;
  }
}
