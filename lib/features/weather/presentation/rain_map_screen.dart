import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/env.dart';
import '../../../app/providers.dart';
import '../../../core/config/erdek_location.dart';
import '../../../core/platform/device.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/app_localizations.dart';
import '../data/owm_forecast.dart';

Future<void> openRainMap(BuildContext context) => Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const RainMapScreen()),
    );

/// Gösterilecek katman (Erdek merkezli yerel harita):
///  * radar: canlı yağmur haritası — Rainbow Weather (radar + uydu, 10 dk; son 1 saat
///    ve 2 saatlik tahmin kaydırıcıyla). Anahtar yoksa EUMETSAT uydu yağış tahmini.
///  * satellite: canlı Meteosat (MTG) kızılötesi bulut görüntüsü — EUMETSAT EUMETView
///  * forecast: OpenWeather 3 saatlik yağış/kar tahmini, olasılık (%) ve miktar (liste)
enum RainLayer { radar, satellite, forecast }

/// EUMETSAT EUMETView WMS (ücretsiz, anahtarsız). Zaman verilmezse en yeni görüntü.
const eumetviewWms = 'https://view.eumetsat.int/geoserver/wms';

/// Katman adları (EUMETView GetCapabilities).
const eumetsatIrLayer = 'mtg_fd:ir105_hrfi';
const eumetsatRainLayer = 'mtg_fd:h40b';

/// WMS kare şablonu; {bbox} yerel haritada (EPSG:3857) doldurulur.
String eumetsatTileUrl(String layer) => '$eumetviewWms?service=WMS&version=1.1.1&request=GetMap'
    '&layers=$layer&styles=&srs=EPSG:3857&bbox={bbox}&width=256&height=256'
    '&format=image/png&transparent=true&exceptions=application/vnd.ogc.se_blank';

/// Rainbow Weather karoları (developer.rainbow.ai). Yakınlaştırma 0–7.
const rainbowApi = 'https://api.rainbow.ai/tiles/v1';
const rainbowLayer = 'precip-global';
const rainbowMaxZoom = 7;

/// Kaydırıcıdaki kareler (dakika; eksi = geçmiş, artı = tahmin). API: geçmiş en fazla
/// 2 saat, tahmin en fazla 4 saat, 10 dk adım. Kare başına karo çağrısı ücretli
/// olduğundan seyrek tutuldu.
const radarFrames = [-60, -40, -20, 0, 20, 40, 60, 90, 120];

/// [snapshot] (UTC saniye) ve [minutes] karesi için karo şablonu.
String rainbowTileUrl(int snapshot, int minutes, String key) {
  final snap = minutes < 0 ? snapshot + minutes * 60 : snapshot;
  final offset = minutes > 0 ? minutes * 60 : 0;
  return '$rainbowApi/$rainbowLayer/$snap/$offset/{z}/{x}/{y}?color=0&token=$key';
}

/// Rainbow'un en son haritası (UTC saniye). Anahtar yoksa null.
final rainbowSnapshotProvider = FutureProvider<int?>((ref) async {
  const key = Env.rainbowApiKey;
  if (key.isEmpty) return null;
  final response = await ref.watch(dioProvider).get<Map<String, Object?>>(
    '$rainbowApi/snapshot',
    queryParameters: {'layer': rainbowLayer, 'token': key},
  );
  final snap = response.data?['snapshot'];
  return snap is num ? snap.toInt() : null;
});

/// Bulut ve yağış: Erdek merkezli harita üzerinde canlı yağmur, uydu ve tahmin.
class RainMapScreen extends ConsumerStatefulWidget {
  const RainMapScreen({
    super.key,
    this.apiKey = Env.openWeatherApiKey,
    this.radarKey = Env.rainbowApiKey,
    this.nativeMap,
  });

  /// OpenWeather (tahmin listesi).
  final String apiKey;

  /// Rainbow Weather (canlı radar). Boşsa EUMETSAT uydu yağış tahmini.
  final String radarKey;

  /// Testlerde false verilebilir (yerel harita yok).
  final bool? nativeMap;

  /// Ekran açıkken bu aralıkla yenilenir.
  static const autoRefresh = Duration(minutes: 10);

  /// Haritanın ilk açılış genişliği (derece): Erdek ve yaklaşan bulutlar görünsün.
  static const spanDeg = 2.4;

  /// En fazla bu kadar uzaklaştırılabilir (derece): Marmara ve çevresi.
  static const maxSpanDeg = 6.0;

  @override
  ConsumerState<RainMapScreen> createState() => _RainMapScreenState();
}

class _RainMapScreenState extends ConsumerState<RainMapScreen> {
  RainLayer _layer = RainLayer.radar;
  MethodChannel? _channel;
  Timer? _timer;
  Timer? _player;
  late DateTime _refreshedAt;
  int _frame = radarFrames.indexOf(0);

  bool get _hasMap => widget.nativeMap ?? hasNativeMap;
  bool get _useRainbow => widget.radarKey.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _refreshedAt = ref.read(clockProvider)();
    _timer = Timer.periodic(RainMapScreen.autoRefresh, (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _player?.cancel();
    super.dispose();
  }

  int get _stamp => _refreshedAt.millisecondsSinceEpoch ~/ 1000;

  Map<String, Object?> _tileArgs() {
    switch (_layer) {
      case RainLayer.radar:
        if (_useRainbow) {
          final snap = ref.read(rainbowSnapshotProvider).value;
          return {
            'url': snap == null ? '' : rainbowTileUrl(snap, radarFrames[_frame], widget.radarKey),
            'alpha': 0.85,
            'maxZ': rainbowMaxZoom,
          };
        }
        return {'url': '${eumetsatTileUrl(eumetsatRainLayer)}&_=$_stamp', 'alpha': 0.85, 'maxZ': 12};
      case RainLayer.satellite:
        return {'url': '${eumetsatTileUrl(eumetsatIrLayer)}&_=$_stamp', 'alpha': 0.6, 'maxZ': 12};
      case RainLayer.forecast:
        return {'url': '', 'alpha': 0.8, 'maxZ': 12};
    }
  }

  void _apply() => unawaited(_channel?.invokeMethod<void>('setTileUrl', _tileArgs()));

  void _refresh() {
    if (!mounted) return;
    setState(() => _refreshedAt = ref.read(clockProvider)());
    switch (_layer) {
      case RainLayer.forecast:
        ref.invalidate(owmForecastProvider);
      case RainLayer.radar when _useRainbow:
        ref.invalidate(rainbowSnapshotProvider); // yeni snapshot gelince _apply (listen)
      default:
        _apply();
    }
  }

  void _select(RainLayer layer) {
    _stop();
    setState(() => _layer = layer);
    _apply();
  }

  void _setFrame(int i) {
    setState(() => _frame = i);
    _apply();
  }

  void _stop() {
    _player?.cancel();
    _player = null;
  }

  void _togglePlay() {
    if (_player != null) {
      setState(_stop);
      return;
    }
    setState(() {
      _player = Timer.periodic(const Duration(milliseconds: 1200), (_) {
        if (!mounted) return;
        _setFrame((_frame + 1) % radarFrames.length);
      });
    });
  }

  static String _hm(DateTime t) {
    final l = t.toUtc().add(const Duration(hours: 3));
    return '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
  }

  String _frameLabel(AppLocalizations l10n, int? snapshot) {
    final m = radarFrames[_frame];
    if (snapshot == null) return '';
    final time = _hm(DateTime.fromMillisecondsSinceEpoch((snapshot + m * 60) * 1000, isUtc: true));
    if (m == 0) return l10n.radarFrameNow(time);
    if (m < 0) return l10n.radarFramePast(time, -m);
    return l10n.radarFrameFuture(time);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final p = context.palette;

    // Yeni snapshot gelince karoları güncelle.
    ref.listen(rainbowSnapshotProvider, (_, next) {
      if (_layer == RainLayer.radar && next.hasValue) _apply();
    });
    final snapshot = _useRainbow ? ref.watch(rainbowSnapshotProvider).value : null;
    final showTimeline = _layer == RainLayer.radar && _useRainbow && _hasMap;

    final Widget body;
    if (_layer == RainLayer.forecast) {
      body = widget.apiKey.isEmpty
          ? ColoredBox(
              color: p.surface,
              child: MessageView(icon: AppIcons.weather('rain'), title: l10n.rainMapUnavailable),
            )
          : ColoredBox(color: p.surface, child: const OwmForecastList(key: Key('owm_forecast_list')));
    } else if (!_hasMap) {
      body = ColoredBox(
        color: p.surface,
        child: MessageView(icon: AppIcons.map, title: l10n.rainMapUnavailable),
      );
    } else {
      final args = _tileArgs();
      body = nativeMapView(
        params: {
          'centerLat': ErdekLocation.latitude,
          'centerLng': ErdekLocation.longitude,
          'spanDeg': RainMapScreen.spanDeg,
          'maxSpanDeg': RainMapScreen.maxSpanDeg,
          'tileUrl': args['url'],
          'tileAlpha': args['alpha'],
          'tileMaxZ': args['maxZ'],
          'pins': [
            {'id': 'erdek', 'lat': ErdekLocation.latitude, 'lng': ErdekLocation.longitude, 'title': 'Erdek'},
          ],
        },
        onCreated: (id) {
          _channel = MethodChannel('erdek/map_$id');
          _apply();
        },
      );
    }

    final (note, attribution) = switch (_layer) {
      RainLayer.radar when _useRainbow => (l10n.radarNote, l10n.radarAttribution),
      RainLayer.radar || RainLayer.satellite => (l10n.rainMapLiveNote, l10n.rainMapLiveAttribution),
      RainLayer.forecast => (l10n.rainMapNote, l10n.rainMapAttribution),
    };

    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SafeArea(
            bottom: false,
            child: PageHeader(
              title: l10n.rainMapTitle,
              subtitle: l10n.rainMapSubtitle,
              onBack: () => Navigator.of(context).maybePop(),
              backLabel: l10n.back,
              trailing: TextButton.icon(
                key: const Key('rain_map_refresh'),
                onPressed: _refresh,
                icon: AppIcon(AppIcons.refresh, size: 20, color: p.primary),
                label: Text(l10n.forecastRefresh, style: AppTypography.label.copyWith(color: p.primary)),
              ),
            ),
          ),
          SegmentedPills<RainLayer>(
            key: const Key('rain_layer'),
            options: [
              for (final layer in RainLayer.values) SegmentOption(value: layer, label: l10n.rainMapLayer(layer.name)),
            ],
            selected: _layer,
            onSelected: _select,
          ),
          const SizedBox(height: AppSpacing.md),
          Expanded(
            child: Padding(
              padding: AppSpacing.pagePadding,
              child: ClipRRect(borderRadius: AppRadius.cardAll, child: body),
            ),
          ),
          if (showTimeline)
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.page, AppSpacing.sm, AppSpacing.page, 0),
              child: Row(
                children: [
                  IconButton(
                    key: const Key('radar_play'),
                    tooltip: _player == null ? l10n.radarPlay : l10n.radarPause,
                    onPressed: snapshot == null ? null : _togglePlay,
                    icon: AppIcon(_player == null ? AppIcons.play : AppIcons.pause, size: 26, color: p.primary),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _frameLabel(l10n, snapshot),
                          key: const Key('radar_frame_label'),
                          style: AppTypography.label.copyWith(color: p.textHeading),
                        ),
                        Slider(
                          key: const Key('radar_slider'),
                          value: _frame.toDouble(),
                          max: (radarFrames.length - 1).toDouble(),
                          divisions: radarFrames.length - 1,
                          onChanged: snapshot == null
                              ? null
                              : (v) {
                                  _stop();
                                  _setFrame(v.round());
                                },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.page, AppSpacing.sm, AppSpacing.page, AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.rainMapRefreshed(_hm(_refreshedAt)),
                    key: const Key('rain_map_time'),
                    style: AppTypography.label.copyWith(color: p.textHeading),
                  ),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(note, style: AppTypography.tabLabel.copyWith(color: p.textSecondary)),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(attribution, style: AppTypography.tabLabel.copyWith(color: p.textSecondary)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 3 saatlik yağış ve kar tahmini: olasılık (%) + miktar (mm), gün gün.
class OwmForecastList extends ConsumerWidget {
  const OwmForecastList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final p = context.palette;
    final tr = Localizations.localeOf(context).languageCode == 'tr';
    final async = ref.watch(owmForecastProvider);
    final now = ref.watch(clockProvider)().toUtc();
    final slots = async.value;
    if (slots == null) {
      return async.hasError
          ? MessageView(
              icon: StateIcons.error,
              iconColor: p.accentRed,
              title: l10n.loadErrorTitle,
              actionLabel: l10n.retry,
              onAction: () => ref.invalidate(owmForecastProvider),
            )
          : const Center(child: CircularProgressIndicator());
    }
    final shown = [for (final s in slots) if (s.time.isAfter(now)) s].take(16).toList();
    if (shown.isEmpty) return MessageView(icon: StateIcons.empty, title: l10n.forecastDetailEmpty);

    String mm(double v) {
      final s = v.toStringAsFixed(1);
      return tr ? s.replaceAll('.', ',') : s;
    }

    final rows = <Widget>[];
    int? lastDay;
    for (final s in shown) {
      final start = s.time; // Erdek saati (UTC+3): başlangıç = bitiş − 3 sa = UTC bitiş + 0
      final end = s.time.add(const Duration(hours: 3));
      if (end.day != lastDay) {
        lastDay = end.day;
        rows.add(Padding(
          padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.md, AppSpacing.md, AppSpacing.xs),
          child: Text(
            '${end.day} ${l10n.monthName('${end.month}')} ${l10n.weekdayShort('${end.weekday}')}',
            style: AppTypography.label.copyWith(color: p.primary, fontWeight: FontWeight.w700),
          ),
        ));
      }
      final wet = s.hasRain || s.hasSnow || s.popPercent >= 30;
      final color = s.popPercent >= 60
          ? const Color(0xFF1565C0)
          : s.popPercent >= 30
              ? const Color(0xFF1E88E5)
              : p.textSecondary;
      String hh(DateTime t) => t.hour.toString().padLeft(2, '0');
      rows.add(Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
        child: Row(
          children: [
            SizedBox(
              width: 92,
              child: Text('${hh(start)}–${hh(end)}', style: AppTypography.label.copyWith(color: p.textHeading)),
            ),
            AppIcon(
              AppIcons.weather(s.hasSnow ? 'snow' : (wet ? 'rain' : 'cloudy')),
              size: 22,
              color: wet ? color : p.textSecondary,
            ),
            const SizedBox(width: AppSpacing.sm),
            SizedBox(
              width: 56,
              child: Text(
                '%${s.popPercent}',
                style: AppTypography.label.copyWith(color: color, fontWeight: FontWeight.w700),
              ),
            ),
            Expanded(
              child: Text(
                [
                  if (s.hasRain) l10n.owmRainAmount(mm(s.rainMm)),
                  if (s.hasSnow) l10n.owmSnowAmount(mm(s.snowMm)),
                  if (!s.hasRain && !s.hasSnow) l10n.owmDry,
                ].join(' · '),
                style: AppTypography.tabLabel.copyWith(color: p.textSecondary),
              ),
            ),
          ],
        ),
      ));
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      children: rows,
    );
  }
}
