import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import 'reading_style.dart';

/// 发现频道和搜索结果共用文字、选中线和点击区域。
class ReadingTabs extends StatelessWidget {
  const ReadingTabs({
    super.key,
    required this.labels,
    required this.index,
    this.tabKeys,
    required this.onSelected,
  });
  final List<String> labels;
  final int index;
  final List<GlobalKey>? tabKeys;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final accent = context.colorScheme.primary;
    return Container(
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
              for (var i = 0; i < labels.length; i++)
                GestureDetector(
                  key: tabKeys?[i],
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onSelected(i),
                  child: Semantics(
                    button: true,
                    selected: i == index,
                    child: Container(
                      alignment: Alignment.center,
                      constraints: BoxConstraints(
                        minWidth: size.maxWidth / labels.length.clamp(1, 5),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            width: 2.5,
                            color: i == index
                                ? accent
                                : const Color(0x00000000),
                          ),
                        ),
                      ),
                      child: Text(
                        labels[i],
                        style: AppTextStyle.body
                            .of(context)
                            .copyWith(
                              fontSize: 14,
                              fontWeight: i == index
                                  ? FontWeight.w500
                                  : FontWeight.w400,
                              color: i == index ? accent : context.readingInk,
                            ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class ReadingSearchBox extends StatelessWidget {
  const ReadingSearchBox({super.key, this.child, this.trailing});
  final Widget? child;
  final Widget? trailing;
  static const hint = '搜索微博、用户、话题';

  static TextStyle style(BuildContext context) => AppTextStyle.body
      .of(context)
      .copyWith(
        fontSize: 14,
        height: 1.3,
        fontWeight: FontWeight.w400,
        color: context.readingInk,
      );

  @override
  Widget build(BuildContext context) => Container(
    height: 34,
    padding: EdgeInsets.only(left: 12, right: trailing == null ? 12 : 0),
    decoration: BoxDecoration(
      color: context.insetPaper,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Row(
      children: [
        GlyphIcon(Glyphs.search, size: 17, color: context.readingMeta),
        const SizedBox(width: 8),
        Expanded(
          child:
              child ??
              Text(
                hint,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: style(context).copyWith(color: context.readingMeta),
              ),
        ),
        ?trailing,
      ],
    ),
  );
}
