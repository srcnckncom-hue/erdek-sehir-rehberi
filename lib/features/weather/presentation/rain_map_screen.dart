import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/env.dart';
import '../../../core/config/erdek_location.dart';
import '../../../core/platform/device.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/app_localizations.dart';

Future<void> openRainMap(BuildContext context) => Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const RainMapScreen()),
    );

/// Hangi OpenWeather katmanı gösterilecek.
enum RainLayer { precipitation, clouds }

/// OpenWeather "Weather maps 1.0" kare adresi ({z}/{x}/{y} yerel haritada doldurulur).
/// Ücretsiz plan; model tahmini (gerçek radar değil), ~3 saatte bir güncellenir.
String rainTileUrl(RainLayer layer, String apiKey) {
  final name = switch (layer) {
    RainLayer.precipitation => 'precipitation_new',
    RainLayer.clouds => 'clouds_new',
  };
  return 'https://tile.openweathermap.org/map/$name/{z}/{x}/{y}.png?appid=$apiKey';
}

/// Marmara geneli yağış / bulut haritası (yerel harita + OpenWeather katmanı).
class RainMapScreen extends StatefulWidget {
  const RainMapScreen({super.key, this.apiKey = Env.openWeatherApiKey, this.nativeMap});

  final String apiKey;

  /// Testlerde false verilebilir (yerel harita yok).
  final bool? nativeMap;

  @override
  State<RainMapScreen> createState() => _RainMapScreenState();
}

class _RainMapScreenState extends State<RainMapScreen> {
  RainLayer _layer = RainLayer.precipitation;
  MethodChannel? _channel;

  bool get _available => (widget.nativeMap ?? hasNativeMap) && widget.apiKey.isNotEmpty;

  void _select(RainLayer layer) {
    setState(() => _layer = layer);
    unawaited(_channel?.invokeMethod<void>('setTileUrl', rainTileUrl(layer, widget.apiKey)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final p = context.palette;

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
            ),
          ),
          SegmentedPills<RainLayer>(
            key: const Key('rain_layer'),
            options: [
              SegmentOption(value: RainLayer.precipitation, label: l10n.rainMapLayer('precipitation')),
              SegmentOption(value: RainLayer.clouds, label: l10n.rainMapLayer('clouds')),
            ],
            selected: _layer,
            onSelected: _select,
          ),
          const SizedBox(height: AppSpacing.md),
          Expanded(
            child: Padding(
              padding: AppSpacing.pagePadding,
              child: ClipRRect(
                borderRadius: AppRadius.cardAll,
                child: _available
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
                      ),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.page, AppSpacing.md, AppSpacing.page, AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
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
