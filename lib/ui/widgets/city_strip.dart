import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../../data/settings.dart';
import '../routes.dart';
import 'common.dart';
import 'glyphs.dart';
import 'reading_style.dart';

/// 使用系统的前台粗定位，在本机匹配城市。微博接口只接收城市中心。
abstract final class CityLocator {
  static const channel = MethodChannel('seebo/city');

  static List<NearbyPlace>? _cities;
  static Future<List<NearbyPlace>> get cities async {
    if (_cities case final cached?) return cached;
    final text = await rootBundle.loadString('assets/city_centers.json');
    final data = jsonDecode(text) as Map<String, dynamic>;
    return _cities = [
      for (final entry in data.entries)
        NearbyPlace(
          entry.key,
          (entry.value[0] as num).toDouble(),
          (entry.value[1] as num).toDouble(),
        ),
    ];
  }

  static Future<NearbyPlace> locate() async {
    final point = await channel.invokeListMethod<double>('locate');
    if (point == null || point.length != 2) {
      throw PlatformException(code: 'unavailable');
    }
    final lat = point[0], lon = point[1];
    final horizontal = math.cos(lat * math.pi / 180);
    // 城市中心太远时让用户手选，避免跨省误配。
    var closest = 80.0 * 80;
    NearbyPlace? match;
    for (final city in await cities) {
      final x = (lon - city.lon) * horizontal * 111;
      final y = (lat - city.lat) * 111;
      final distance = x * x + y * y;
      if (distance < closest) {
        closest = distance;
        match = city;
      }
    }
    if (match == null) throw PlatformException(code: 'no_city');
    return match;
  }
}

class CityStrip extends StatefulWidget {
  const CityStrip({super.key, this.picker = false});
  final bool picker;

  @override
  State<CityStrip> createState() => _CityStripState();
}

class _CityStripState extends State<CityStrip> {
  bool _busy = false;

  Future<void> _locate() async {
    if (_busy) return;
    setState(() => _busy = true);
    final settings = context.read<Settings>();
    (bool, String, double, double) selection() => (
      settings.nearbyCustom,
      settings.nearbyPlaceName,
      settings.nearbyPlaceLat,
      settings.nearbyPlaceLon,
    );
    final previous = selection();
    bool stillCurrent() =>
        ModalRoute.of(context)?.isCurrent != false && selection() == previous;
    try {
      final place = await CityLocator.locate();
      if (!mounted || !stillCurrent()) return;
      settings.applyNearbyPlace(place.name, place.lat, place.lon);
      if (widget.picker && mounted) Navigator.of(context).maybePop();
    } on Object catch (e) {
      if (!mounted || !stillCurrent()) return;
      showHoboToast(context, switch (e is PlatformException ? e.code : '') {
        'denied' => '未获位置权限，可手动选择城市',
        'disabled' => '请开启系统定位服务，或手动选择城市',
        'timeout' => '定位超时，请重试或手动选择城市',
        'no_city' => '附近没有匹配的城市，请手动选择',
        _ => '暂时无法定位，请手动选择城市',
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = context.select<Settings, String>(
      (s) => s.nearbyCustom ? s.nearbyPlaceName : '上海（默认）',
    );
    final style = AppTextStyle.body
        .of(context)
        .copyWith(
          fontSize: 13,
          fontWeight: FontWeight.w400,
          color: context.readingInk,
        );
    final action = style.copyWith(color: context.readingLink);
    return ColoredBox(
      color: context.paper,
      child: SizedBox(
        height: 42,
        child: Row(
          children: [
            const SizedBox(width: 12),
            GlyphIcon(
              HoboGlyphs.location,
              size: 16,
              color: context.readingMeta,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                name,
                style: style,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            TextButton(
              onPressed: _busy ? null : _locate,
              child: Text(_busy ? '定位中…' : '定位', style: action),
            ),
            if (!widget.picker)
              TextButton(
                onPressed: () => openNearbyCities(context),
                child: Text('切换城市', style: action),
              ),
            const SizedBox(width: 4),
          ],
        ),
      ),
    );
  }
}
