import 'package:flutter/foundation.dart';

/// 首页的「顶栏 / 底栏是否隐藏」、「回到顶部」与「刷新到最新」请求。
///
/// 信息流滚动时由 [FeedPage] 置位，外壳据此把顶栏和底栏一起滑走；
/// 单击已选中的底栏「微博」通过 [requestHomeTop] 立即平滑回到顶部（已在顶则刷新），
/// 双击底栏「微博」通过 [requestHomeRefresh] 回顶并刷新到最新一条。
class ChromeController extends ChangeNotifier {
  bool _hidden = false;
  int _homeTopRequests = 0;
  int _homeRequests = 0;
  int _homeChannelRequests = 0;

  int get homeChannelRequests => _homeChannelRequests;

  void requestHomeChannels() {
    _homeChannelRequests++;
    notifyListeners();
  }

  bool get hidden => _hidden;

  /// 单击已选中「微博」格的累加计数：列表不在顶部时平滑回顶，已在顶部时刷新。
  int get homeTopRequests => _homeTopRequests;

  /// 双击底栏「微博」的累加计数，按钮在收不到命令时才复用。
  int get homeRequests => _homeRequests;

  void setHidden(bool value) {
    if (_hidden == value) return;
    _hidden = value;
    notifyListeners();
  }

  void requestHomeTop() {
    _homeTopRequests++;
    notifyListeners();
  }

  void requestHomeRefresh() {
    _homeRequests++;
    notifyListeners();
  }
}
