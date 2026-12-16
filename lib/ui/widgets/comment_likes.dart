import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../../data/repo.dart';
import '../../data/settings.dart';
import 'common.dart';

typedef _Like = ({bool liked, int count});

/// 同一篇正文与它打开的楼中楼按评论 ID 共享点赞状态。
/// 只覆盖赞数和选中状态，不用请求前的评论对象覆盖新拉到的回复。
class CommentLikes {
  final _states = <String, ValueNotifier<_Like?>>{};
  final _pending = <String>{};

  Widget bind(Comment source, Widget Function(Comment, VoidCallback?) builder) {
    final id = source.id;
    if (id.isEmpty) return builder(source, null);
    final state = _states.putIfAbsent(id, () => ValueNotifier<_Like?>(null));
    return ValueListenableBuilder<_Like?>(
      key: ObjectKey(state),
      valueListenable: state,
      builder: (context, value, _) {
        final comment = value == null
            ? source
            : source.copyWith(liked: value.liked, likes: value.count);
        return builder(comment, () => _toggle(context, source, state));
      },
    );
  }

  Future<void> _toggle(
    BuildContext context,
    Comment source,
    ValueNotifier<_Like?> state,
  ) async {
    final id = source.id;
    if (!_pending.add(id)) return;
    final previous = state.value;
    final liked = previous?.liked ?? source.liked;
    final count = previous?.count ?? source.likes;
    try {
      if (!liked && context.read<Settings>().confirmLike) {
        final ok = await showHoboConfirm(
          context,
          title: '给 @${source.user?.name ?? '这条评论'} 点个赞？',
          confirmText: '点赞',
        );
        if (ok != true || !context.mounted) return;
      }
      state.value = (
        liked: !liked,
        count: liked ? (count > 0 ? count - 1 : 0) : count + 1,
      );
      final ok = await context.read<Repo>().likeComment(id, liked: liked);
      if (!ok) throw Exception('点赞操作失败');
    } on Object catch (e) {
      state.value = previous;
      if (context.mounted) {
        showHoboToast(context, e.toString(), level: BannerLevel.error);
      }
    } finally {
      _pending.remove(id);
    }
  }
}
