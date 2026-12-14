// 「按时间」看评论：页码翻页时新评论会把旧评论往后挤，合并后要整体按时间重排。
import 'package:flutter_test/flutter_test.dart';
import 'package:hobo/data/models.dart';

Comment _comment(String id, String time) =>
    Comment(id: id, textHtml: id, createdAt: time);

void main() {
  test('新评论挤进后一页时，合并结果仍按时间从新到旧', () {
    // 第一页：10、9、8；翻第二页前来了 11、12，第二页开头混进了 12、11。
    final merged = [
      _comment('10', '2026-12-14 10:00:00'),
      _comment('9', '2026-12-14 09:50:00'),
      _comment('8', '2026-12-14 09:40:00'),
      _comment('12', '2026-12-14 10:20:00'),
      _comment('11', '2026-12-14 10:10:00'),
      _comment('7', '2026-12-14 09:30:00'),
    ];
    final sorted = sortCommentsByTime(merged);
    expect(sorted.map((c) => c.id).toList(), ['12', '11', '10', '9', '8', '7']);
  });

  test('同一秒的评论保持原有先后（稳定排序）', () {
    final merged = [
      _comment('a', '2026-12-14 10:00:00'),
      _comment('b', '2026-12-14 10:00:00'),
      _comment('c', '2026-12-14 11:00:00'),
    ];
    expect(sortCommentsByTime(merged).map((c) => c.id).toList(), [
      'c',
      'a',
      'b',
    ]);
  });

  test('解析不出时间的评论排在最后', () {
    final merged = [
      _comment('unknown', ''),
      _comment('t', '2026-12-14 10:00:00'),
    ];
    expect(sortCommentsByTime(merged).map((c) => c.id).toList(), [
      't',
      'unknown',
    ]);
  });
}
