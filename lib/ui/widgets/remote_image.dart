import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../data/image_disk_cache.dart';
import '../../data/models.dart';
import '../../data/repo.dart';

/// 微博的图片。附件域名（`attachment.api.weibo.com`）不带 cookie 直接 403，
/// 所以给微博域名挂上当前会话的 cookie 与 UA。
class RemoteImage extends StatelessWidget {
  const RemoteImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.radius = 0,
    this.placeholderColor,
    this.filterQuality = FilterQuality.low,
    this.maxCacheWidth = 1080,
  });

  final String url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final Alignment alignment;
  final double radius;
  final Color? placeholderColor;
  final FilterQuality filterQuality;

  /// 解码宽度上限（物理像素）；超长图可传更小的值防止单张纹理打爆内存缓存。
  final int maxCacheWidth;

  Map<String, String>? _headers(BuildContext context) {
    final uri = Uri.tryParse(url);
    final host = uri?.host.toLowerCase() ?? '';
    if (host.isEmpty) return null;
    if (!(host == 'weibo.com' || host.endsWith('.weibo.com'))) return null;
    final cookie = context.read<Repo>().cookie();
    if (cookie == null || cookie.isEmpty) return null;
    return {'Cookie': cookie, 'User-Agent': 'Mozilla/5.0'};
  }

  @override
  Widget build(BuildContext context) {
    final placeholder = placeholderColor ??
        context.surfaceLevel.next.colorOf(context.colorScheme);
    // 按实际显示尺寸解码：微博原图动辄几千像素，列表里全尺寸解码会把
    // 模拟器/低端机的显存吃光。只在调用方给了明确宽度时下采样。
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final cacheWidth = width == null || !width!.isFinite
        ? null
        : (width! * dpr).round().clamp(64, maxCacheWidth);
    Widget image;
    if (url.isEmpty) {
      image = _placeholder(placeholder);
    } else {
      final provider = ResizeImage.resizeIfNeeded(
        cacheWidth,
        null,
        HoboNetworkImage(url, headers: _headers(context)),
      );
      image = Image(
        image: provider,
        width: width,
        height: height,
        fit: fit,
        alignment: alignment,
        filterQuality: filterQuality,
        gaplessPlayback: true,
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          if (wasSynchronouslyLoaded || frame != null) return child;
          return _placeholder(placeholder);
        },
        errorBuilder: (context, error, stack) => _placeholder(
          placeholder,
          child: Center(
            child: GlyphIcon(
              // 头像只有几十像素，图标跟着缩，别顶满整块。
              Glyphs.eyeOff,
              size: (width == null ? 20.0 : width! * 0.5).clamp(12.0, 20.0),
              color: context.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }
    if (radius <= 0) return image;
    if (width != null &&
        height != null &&
        width == height &&
        radius >= width! / 2) {
      return ClipOval(child: image);
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: image,
    );
  }

  /// 占位与失败态也要占住同样的地方。
  ///
  /// 只铺底色的 `ColoredBox` 在松约束下会缩成 0×0，图片解码完那一帧又变成目标尺寸：
  /// 评论区、私信里的头像就是这么「抽搐」一下的。给了宽高就按宽高撑住。
  Widget _placeholder(Color color, {Widget? child}) {
    final box = ColoredBox(color: color, child: child);
    if (width == null && height == null) return box;
    return SizedBox(width: width, height: height, child: box);
  }
}

/// 圆形头像，带一个同色占位。
class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.url, this.size = 40, this.onTap});

  final String url;
  final double size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final image = RemoteImage(
      url: url,
      width: size,
      height: size,
      radius: size / 2,
      placeholderColor: context.colorScheme.surfaceContainerHighest,
    );
    if (onTap == null) return image;
    return GestureDetector(onTap: onTap, child: image);
  }
}

/// 带边框的「V」认证标，和微博网页端一样挂在昵称后面。
class VerifiedBadge extends StatelessWidget {
  const VerifiedBadge({super.key, this.size = 14});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: ShapeDecoration(
        color: context.colorScheme.primary,
        shape: AppShape.full,
      ),
      child: Text(
        'V',
        style: AppTextStyle.caption1.of(context).copyWith(
          fontSize: size * 0.62,
          height: 1,
          fontWeight: FontWeight.w700,
          color: context.colorScheme.onPrimary,
        ),
      ),
    );
  }
}

/// 会员角标：VIP / SVIP。
class MemberBadge extends StatelessWidget {
  const MemberBadge({super.key, required this.svip});

  final bool svip;

  @override
  Widget build(BuildContext context) {
    final color = svip ? const Color(0xFFE8B339) : const Color(0xFFE38C2D);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: ShapeDecoration(color: color, shape: AppShape.full),
      child: Text(
        svip ? 'SVIP' : 'VIP',
        style: AppTextStyle.caption1.of(context).copyWith(
          fontSize: 9,
          height: 1.2,
          fontWeight: FontWeight.w700,
          color: Color(0xFF3B2400),
        ),
      ),
    );
  }
}

/// 铁粉 / 金粉 / 钻粉头衔标识：原生胶囊绘制，深浅主题自适应、无网络图闪烁。
class FanBadgeChip extends StatelessWidget {
  const FanBadgeChip({
    super.key,
    required this.badge,
    this.compact = false,
  });

  final FanBadge badge;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final dark = context.colorScheme.brightness == Brightness.dark;
    final (bg, border, fg) = switch (badge.tier) {
      FanTier.iron => dark
          ? (
              const Color(0xFF3B1E16),
              const Color(0x55FF8763),
              const Color(0xFFFF9A7B),
            )
          : (
              const Color(0xFFFFEDE6),
              const Color(0x40DF532C),
              const Color(0xFFC93D19),
            ),
      FanTier.gold => dark
          ? (
              const Color(0xFF362809),
              const Color(0x55F2C14E),
              const Color(0xFFF6CB62),
            )
          : (
              const Color(0xFFFFF4D6),
              const Color(0x47D99B16),
              const Color(0xFFA26800),
            ),
      FanTier.diamond => dark
          ? (
              const Color(0xFF142544),
              const Color(0x5575AAFF),
              const Color(0xFF8CB9FF),
            )
          : (
              const Color(0xFFE8F1FF),
              const Color(0x403E7BFA),
              const Color(0xFF2155C4),
            ),
    };
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 4 : 5,
        vertical: 1,
      ),
      decoration: ShapeDecoration(
        color: bg,
        shape: AppShape.xs.copyWith(
          side: BorderSide(color: border, width: 0.7),
        ),
      ),
      child: Text(
        badge.label,
        maxLines: 1,
        style: AppTextStyle.caption1.of(context).copyWith(
          fontSize: compact ? 8.5 : 9.5,
          height: 1.15,
          fontWeight: FontWeight.w600,
          color: fg,
        ),
      ),
    );
  }
}
