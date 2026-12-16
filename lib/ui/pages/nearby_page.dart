import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../../data/repo.dart';
import '../../data/settings.dart';
import '../routes.dart';
import '../widgets/city_strip.dart';
import '../widgets/common.dart';
import '../widgets/reading_style.dart';
import '../widgets/feed_list.dart';
import '../widgets/glyphs.dart';

/// 附近（同城）：按坐标取一条同城流，可切换到别的城市。
class NearbyPage extends StatefulWidget {
  const NearbyPage({super.key});

  @override
  State<NearbyPage> createState() => _NearbyPageState();
}

class _NearbyPageState extends State<NearbyPage> {
  FeedController? _feed;
  (double, double)? _coordinates;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = Provider.of<Settings>(context);
    final coordinates = s.nearbyCustom
        ? (s.nearbyPlaceLat, s.nearbyPlaceLon)
        : (31.2304, 121.4737);
    if (_coordinates == coordinates) return;
    _coordinates = coordinates;
    _start();
  }

  void _start() {
    final (lat, lon) = _coordinates!;
    _feed?.dispose();
    _feed = FeedController(
      (cursor, {required force}) => context.read<Repo>().nearby(
        '$lat',
        '$lon',
        maxId: cursor,
        force: force,
      ),
    )..ensureLoaded();
  }

  @override
  void dispose() {
    _feed?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final feed = _feed;
    return HoboPage(
      title: '附近微博',
      leading: const HoboBackButton(),
      actions: [
        IconButton(
          onPressed: () => feed?.refresh(),
          tooltip: '刷新',
          icon: const GlyphIcon(HoboGlyphs.refresh, size: 22),
        ),
      ],
      body: Column(
        children: [
          Padding(
            padding: EdgeInsets.only(top: pageTopInset(context)),
            child: const CityStrip(),
          ),
          Expanded(
            child: feed == null
                ? const HoboLoading()
                : StatusList(
                    controller: feed,
                    padding: EdgeInsets.fromLTRB(16, 0, 16, 24),
                    dockInset: false,
                    emptyTitle: '这里还没有内容',
                    emptyMessage: '换个城市看看',
                    onOpenStatus: (status) => openStatus(context, status),
                    onOpenUser: (user) => openUser(context, user),
                    onOpenImage: (pics, index) =>
                        openImages(context, pics: pics, index: index),
                    onOpenVideo: (videos, index) =>
                        openVideos(context, videos, index: index),
                    onLink: (url) => handleLink(context, url),
                    onEditHistory: (status) =>
                        openStatusEditHistory(context, status),
                    onLongPressStatus: (status) =>
                        showStatusActions(context, status),
                  ),
          ),
        ],
      ),
    );
  }
}

/// 城市选择页单独入口（设置里用）。
class NearbyCitiesPage extends StatefulWidget {
  const NearbyCitiesPage({super.key});

  @override
  State<NearbyCitiesPage> createState() => _NearbyCitiesPageState();
}

class _NearbyCitiesPageState extends State<NearbyCitiesPage> {
  List<NearbyPlace> _cities = const [];
  String _filter = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repo = context.read<Repo>();
    final local = await CityLocator.cities;
    if (!mounted) return;
    setState(() => _cities = local);
    try {
      final remote = await repo.nearbyCities();
      if (!mounted || remote.isEmpty) return;
      final merged = {for (final city in local) city.name: city};
      for (final city in remote) {
        merged.putIfAbsent(city.name, () => city);
      }
      setState(() => _cities = merged.values.toList());
    } on Object {
      // 网络不可用时仍能定位和手动选城。
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<Settings>();
    final cities = _cities.where((c) => c.name.contains(_filter)).toList();
    return HoboPage(
      compact: context.compactPanel,
      title: '选择城市',
      leading: const HoboBackButton(),
      backgroundColor: context.paper,
      body: Padding(
        padding: EdgeInsets.only(
          top: context.compactPanel ? 0 : pageTopInset(context),
        ),
        child: Column(
          children: [
            const CityStrip(picker: true),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: SearchField(
                hintText: '搜索城市',
                fill: context.insetPaper,
                height: 36,
                onChanged: (text) => setState(() => _filter = text.trim()),
              ),
            ),
            Expanded(
              child: cities.isEmpty
                  ? _cities.isEmpty
                        ? const HoboLoading()
                        : const HoboEmpty(title: '没有匹配的城市')
                  : ListView.builder(
                      padding: EdgeInsets.only(
                        bottom: MediaQuery.paddingOf(context).bottom,
                      ),
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      itemCount: cities.length,
                      itemBuilder: (context, index) {
                        final place = cities[index];
                        final selected =
                            settings.nearbyCustom &&
                            settings.nearbyPlaceName == place.name;
                        return PressSurface(
                          fill: context.paper,
                          shape: AppShape.none,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          onPressed: () {
                            settings.applyNearbyPlace(
                              place.name,
                              place.lat,
                              place.lon,
                            );
                            Navigator.of(context).maybePop();
                          },
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  place.name,
                                  style: AppTextStyle.body
                                      .of(context)
                                      .copyWith(
                                        fontSize: 14,
                                        color: selected
                                            ? context.readingLink
                                            : context.readingInk,
                                      ),
                                ),
                              ),
                              if (selected)
                                GlyphIcon(
                                  HoboGlyphs.check,
                                  size: 17,
                                  color: context.readingLink,
                                ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
