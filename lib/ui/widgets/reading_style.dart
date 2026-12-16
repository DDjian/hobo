import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../data/settings.dart';

/// 阅读模式使用中性纸色，避免系统壁纸取色影响正文的对比度。
extension ReadingStyle on BuildContext {
  bool get readingFeed =>
      select<Settings?, bool>((s) => s?.readingFeed ?? false);
  bool get readingDetail => select<Settings?, bool>(
    (s) => s?.readingFeed == true && s?.commentStyle == CommentStyle.merged,
  );

  bool get _dark => colorScheme.brightness == Brightness.dark;
  Color get paper => _dark ? colorScheme.surface : const Color(0xFFFFFFFF);
  Color get readingBackground =>
      _dark ? const Color(0xFF111214) : const Color(0xFFF0F1F2);
  Color get insetPaper =>
      _dark ? colorScheme.surfaceContainerHigh : const Color(0xFFF5F6F7);
  Color get readingInk =>
      _dark ? colorScheme.onSurface : const Color(0xFF303236);
  Color get readingMeta =>
      _dark ? colorScheme.onSurfaceVariant : const Color(0xFF777C81);
  Color get readingLink =>
      _dark ? const Color(0xFF9EBFD9) : const Color(0xFF527792);
  Color get hairline => readingInk.withValues(alpha: 0.10);
}
