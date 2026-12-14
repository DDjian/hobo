import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hobo/ui/widgets/scroll_anchor.dart';

void main() {
  testWidgets('恢复滚动位置按真实卡片高度逼近，能落到较深的目标', (tester) async {
    final controller = ScrollController();
    final heights = [for (var i = 0; i < 40; i++) i < 8 ? 520.0 : 360.0];
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: const MediaQueryData(size: Size(400, 800)),
          child: ListView.builder(
            controller: controller,
            padding: const EdgeInsets.only(top: 100),
            itemCount: heights.length,
            itemBuilder: (context, i) =>
                SizedBox(height: heights[i], child: Text('item $i')),
          ),
        ),
      ),
    );
    await tester.pump();

    // 目标在第 31 张卡里，按旧的 320 固定估算会被卡在 maxScrollExtent 附近。
    final restore = restoreScrollTo(controller, 30, 50);
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await restore;

    final anchor = firstVisibleAnchor(controller);
    expect(anchor, isNotNull);
    expect(anchor!.index, 30);
    expect(anchor.offset, closeTo(50, 1));
    controller.dispose();
  });
}
