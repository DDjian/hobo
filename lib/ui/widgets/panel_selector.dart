import 'package:flutter/widgets.dart';

import 'capsule.dart';
import 'common.dart';
import 'reading_tabs.dart';

/// 设置里的单选项跟随导航样式，复用消息页的文字选项卡。
class PanelSelector<T> extends StatelessWidget {
  const PanelSelector({
    super.key,
    required this.segments,
    required this.value,
    required this.onChanged,
  });

  final List<(T, String)> segments;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    if (!context.compactPanel) {
      return HoboCapsule<T>(
        segments: segments,
        value: value,
        onChanged: onChanged,
      );
    }
    return ReadingTabs(
      labels: [for (final entry in segments) entry.$2],
      index: segments.indexWhere((entry) => entry.$1 == value),
      onSelected: (index) => onChanged(segments[index].$1),
    );
  }
}
