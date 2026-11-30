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

Future<void> openRainMap(BuildContext context) => Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const RainMapScreen()),
    );

/// Gösterilecek katman (hepsi Erdek merkezli yerel haritada):
///  * satellite: canlı Meteosat (MTG) kızılötesi bulut görüntüsü — EUMETSAT EUMETView
///  * rain: canlı uydu yağış tahmini (H SAF H40B, GEO + mikrodalga) — EUMETSAT EUMETView
///  * forecast: OpenWeather yağış katmanı (model, ~3 saatte bir; anahtar gerekir)
enum RainLayer { satellite, rain, forecast }

/// EUMETSAT EUMETView WMS (ücretsiz, anahtarsız). Zaman verilmezse en yeni görüntü.
const eumetviewWms = 'https://view.eumetsat.int/geoserver/wms';

/// Katman adları (EUMETView GetCapabilities).
const eumetsatIrLayer = 'mtg_fd:ir105_hrfi';
const eumetsatRainLayer = 'mtg_fd:h40b';

/// WMS kare şablonu; {bbox} yerel haritada (EPSG:3857) doldurulur.
String eumetsatTileUrl(String layer) => '$eumetviewWms?service=WMS&version=1.1.1&request=GetMap'
    '&layers=$layer&styles=&srs=EPSG:3857&bbox={bbox}&width=256&height=256'
    '&format=image/png&transparent=true';

/// Katmanın kare adresi. [stamp] önbelleği aşmak için (yenile).
String rainTileUrl(RainLayer layer, String apiKey, {int stamp = 0}) {
  final base = switch (layer) {
    RainLayer.satellite => eumetsatTileUrl(eumetsatIrLayer),
    RainLayer.rain => eumetsatTileUrl(eumetsatRainLayer),
    RainLayer.forecast => 'https://tile.openweathermap.org/map/precipitation_new/{z}/{x}/{y}.png?appid=$apiKey',
  };
  return stamp == 0 ? base : '$base&_=$stamp';
}

/// Katman saydamlığı: uydu görüntüsü haritayı tamamen örtmesin.
double rainTileAlpha(RainLayer layer) => switch (layer) {
      RainLayer.satellite => 0.6,
      RainLayer.rain => 0.85,
      RainLayer.forecast => 0.8,
    };

/// Bulut ve yağış: Erdek merkezli harita üzerinde canlı uydu, canlı yağış ve tahmin.
class RainMapScreen extends ConsumerStatefulWidget {
  const RainMapScreen({super.key, this.apiKey = Env.openWeatherApiKey, this.nativeMap});

  final String apiKey;

  /// Testlerde false verilebilir (yerel harita yok).
  final bool? nativeMap;

  /// Ekran açıkken bu aralıkla kareler yeniden çekilir.
  static const autoRefresh = Duration(minutes: 10);

  /// Haritanın ilk açılış genişliği (derece): Erdek ve Kapıdağ çevresi.
  static const spanDeg = 1.4;

  @override
  ConsumerState<RainMapScreen> createState() => _RainMapScreenState();
}

class _RainMapScreenState extends ConsumerState<RainMapScreen> {
  RainLayer _layer = RainLayer.satellite;
  MethodChannel? _channel;
  Timer? _timer;
  late DateTime _refreshedAt;

  bool get _hasMap => widget.nativeMap ?? hasNativeMap;
  bool get _layerAvailable => _layer != RainLayer.forecast || widget.apiKey.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _refreshedAt = ref.read(clockProvider)();
    _timer = Timer.periodic(RainMapScreen.autoRefresh, (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Map<String, Object?> _tileArgs() => {
        'url': _layerAvailable
            ? rainTileUrl(_layer, widget.apiKey, stamp: _refreshedAt.millisecondsSinceEpoch ~/ 1000)
            : '',
        'alpha': rainTileAlpha(_layer),
      };

  void _apply() => unawaited(_channel?.invokeMethod<void>('setTileUrl', _tileArgs()));

  void _refresh() {
    if (!mounted) return;
    setState(() => _refreshedAt = ref.read(clockProvider)());
    _apply();
  }

  void _select(RainLayer layer) {
    setState(() => _layer = layer);
    _apply();
  }

  static String _hm(DateTime t) {
    final l = t.toUtc().add(const Duration(hours: 3));
    return '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final p = context.palette;
    final live = _layer != RainLayer.forecast;

    final Widget body;
    if (!_hasMap) {
      body = ColoredBox(
        color: p.surface,
        child: MessageView(icon: AppIcons.map, title: l10n.rainMapUnavailable),
      );
    } else {
      final args = _tileArgs();
      body = Stack(
        fit: StackFit.expand,
        children: [
          nativeMapView(
            params: {
              'centerLat': ErdekLocation.latitude,
              'centerLng': ErdekLocation.longitude,
              'spanDeg': RainMapScreen.spanDeg,
              'tileUrl': args['url'],
              'tileAlpha': args['alpha'],
              'pins': [
                {'id': 'erdek', 'lat': ErdekLocation.latitude, 'lng': ErdekLocation.longitude, 'title': 'Erdek'},
              ],
            },
            onCreated: (id) => _channel = MethodChannel('erdek/map_$id'),
          ),
          if (!_layerAvailable)
            ColoredBox(
              color: p.surface,
              child: MessageView(icon: AppIcons.map, title: l10n.rainMapUnavailable),
            ),
        ],
      );
    }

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
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.page, AppSpacing.md, AppSpacing.page, AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.rainMapRefreshed(_hm(_refreshedAt)),
                    key: const Key('rain_map_time'),
                    style: AppTypography.label.copyWith(color: p.textHeading),
                  ),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    live ? l10n.rainMapLiveNote : l10n.rainMapNote,
                    style: AppTypography.tabLabel.copyWith(color: p.textSecondary),
                  ),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    live ? l10n.rainMapLiveAttribution : l10n.rainMapAttribution,
                    style: AppTypography.tabLabel.copyWith(color: p.textSecondary),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
