import 'dart:async';
import 'dart:io' show HttpDate;
import 'dart:typed_data';

import 'package:dio/dio.dart';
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

/// Gösterilecek katman.
///  * satellite: canlı Meteosat kızılötesi (MET Norway geosatellite, CC BY 4.0)
///  * precipitation / clouds: OpenWeather model katmanları (~3 saatte bir)
enum RainLayer { satellite, precipitation, clouds }

/// MET Norway geosatellite bölgesi.
enum SatelliteArea { mediterranean, europe }

/// OpenWeather "Weather maps 1.0" kare adresi ({z}/{x}/{y} yerel haritada doldurulur).
String rainTileUrl(RainLayer layer, String apiKey) {
  final name = switch (layer) {
    RainLayer.clouds => 'clouds_new',
    _ => 'precipitation_new',
  };
  return 'https://tile.openweathermap.org/map/$name/{z}/{x}/{y}.png?appid=$apiKey';
}

/// MET Norway geosatellite 1.4 — son kızılötesi görüntü (zaman verilmezse en yenisi).
String satelliteUrl(SatelliteArea area) =>
    'https://api.met.no/weatherapi/geosatellite/1.4/?area=${area.name}&type=infrared';

/// Bulut ve yağış: canlı uydu görüntüsü + tahmin haritaları.
class RainMapScreen extends ConsumerStatefulWidget {
  const RainMapScreen({super.key, this.apiKey = Env.openWeatherApiKey, this.nativeMap, this.loadSatellite = true});

  final String apiKey;

  /// Testlerde false verilebilir (yerel harita yok).
  final bool? nativeMap;

  /// Testlerde ağ isteğini kapatmak için.
  final bool loadSatellite;

  @override
  ConsumerState<RainMapScreen> createState() => _RainMapScreenState();
}

class _SatelliteImage {
  const _SatelliteImage(this.bytes, this.takenAt);

  final Uint8List bytes;
  final DateTime? takenAt;
}

class _RainMapScreenState extends ConsumerState<RainMapScreen> {
  RainLayer _layer = RainLayer.satellite;
  SatelliteArea _area = SatelliteArea.mediterranean;
  MethodChannel? _channel;

  Future<_SatelliteImage>? _satellite;

  bool get _mapAvailable => (widget.nativeMap ?? hasNativeMap) && widget.apiKey.isNotEmpty;

  @override
  void initState() {
    super.initState();
    if (widget.loadSatellite) _satellite = _loadSatellite();
  }

  /// MET kullanım koşulu: iletişim bilgili User-Agent zorunlu.
  Future<_SatelliteImage> _loadSatellite() async {
    final response = await ref.read(dioProvider).get<List<int>>(
          satelliteUrl(_area),
          options: Options(
            responseType: ResponseType.bytes,
            headers: {'User-Agent': Env.weatherUserAgent},
          ),
        );
    DateTime? taken;
    final modified = response.headers.value('last-modified');
    if (modified != null) {
      try {
        taken = HttpDate.parse(modified);
      } catch (_) {
        taken = null;
      }
    }
    return _SatelliteImage(Uint8List.fromList(response.data ?? const []), taken);
  }

  void _reloadSatellite() {
    if (!widget.loadSatellite) return;
    setState(() => _satellite = _loadSatellite());
  }

  void _select(RainLayer layer) {
    setState(() => _layer = layer);
    if (layer != RainLayer.satellite) {
      unawaited(_channel?.invokeMethod<void>('setTileUrl', rainTileUrl(layer, widget.apiKey)));
    }
  }

  static String _hm(DateTime t) {
    final l = t.toUtc().add(const Duration(hours: 3));
    return '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final p = context.palette;
    final satellite = _layer == RainLayer.satellite;

    final Widget body;
    if (satellite) {
      body = _satellite == null
          ? ColoredBox(color: p.surface)
          : FutureBuilder<_SatelliteImage>(
              future: _satellite,
              builder: (context, snap) {
                if (snap.hasError) {
                  return ColoredBox(
                    color: p.surface,
                    child: MessageView(
                      icon: StateIcons.error,
                      iconColor: p.accentRed,
                      title: l10n.satelliteError,
                      actionLabel: l10n.retry,
                      onAction: _reloadSatellite,
                    ),
                  );
                }
                final image = snap.data;
                if (image == null) {
                  return ColoredBox(color: p.surface, child: const Center(child: CircularProgressIndicator()));
                }
                return ColoredBox(
                  color: const Color(0xFF000000),
                  child: InteractiveViewer(
                    maxScale: 8,
                    child: Center(child: Image.memory(image.bytes, fit: BoxFit.contain, gaplessPlayback: true)),
                  ),
                );
              },
            );
    } else {
      body = _mapAvailable
          ? nativeMapView(
              params: {
                'centerLat': ErdekLocation.latitude,
                'centerLng': ErdekLocation.longitude,
                'spanDeg': 2.6,
                'tileUrl': rainTileUrl(_layer, widget.apiKey),
                'pins': const <Object?>[],
              },
              onCreated: (id) => _channel = MethodChannel('erdek/map_$id'),
            )
          : ColoredBox(
              color: p.surface,
              child: MessageView(icon: AppIcons.map, title: l10n.rainMapUnavailable),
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
              trailing: satellite
                  ? IconButton(
                      key: const Key('satellite_refresh'),
                      tooltip: l10n.forecastRefresh,
                      onPressed: _reloadSatellite,
                      icon: AppIcon(AppIcons.refresh, size: 22, color: p.primary),
                    )
                  : null,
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
          if (satellite) ...[
            const SizedBox(height: AppSpacing.sm),
            SegmentedPills<SatelliteArea>(
              key: const Key('satellite_area'),
              options: [
                for (final area in SatelliteArea.values) SegmentOption(value: area, label: l10n.satelliteArea(area.name)),
              ],
              selected: _area,
              onSelected: (area) {
                setState(() => _area = area);
                _reloadSatellite();
              },
            ),
          ],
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
                children: satellite
                    ? [
                        FutureBuilder<_SatelliteImage>(
                          future: _satellite,
                          builder: (context, snap) {
                            final taken = snap.data?.takenAt;
                            if (taken == null) return const SizedBox.shrink();
                            return Text(
                              l10n.satelliteTakenAt(_hm(taken)),
                              key: const Key('satellite_time'),
                              style: AppTypography.label.copyWith(color: p.textHeading),
                            );
                          },
                        ),
                        const SizedBox(height: AppSpacing.xxs),
                        Text(l10n.satelliteNote, style: AppTypography.tabLabel.copyWith(color: p.textSecondary)),
                        const SizedBox(height: AppSpacing.xxs),
                        Text(l10n.satelliteAttribution, style: AppTypography.tabLabel.copyWith(color: p.textSecondary)),
                      ]
                    : [
                        Text(l10n.rainMapNote, style: AppTypography.tabLabel.copyWith(color: p.textSecondary)),
                        const SizedBox(height: AppSpacing.xxs),
                        Text(l10n.rainMapAttribution, style: AppTypography.tabLabel.copyWith(color: p.textSecondary)),
                      ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
