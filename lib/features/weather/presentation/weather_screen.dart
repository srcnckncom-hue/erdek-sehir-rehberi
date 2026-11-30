import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../beaches/beaches_screen.dart';
import '../../../app/providers.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/time/calendar_date.dart';
import '../../../core/time/erdek_time.dart';
import '../../../core/util/date_texts.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/app_localizations.dart';
import '../../sea/sea.dart';
import '../data/weather_repository.dart';
import '../domain/weather.dart';
import 'detailed_forecast_screen.dart';
import 'rain_map_screen.dart';

enum WeatherTab { weather, sea, wind }

Future<void> openWeather(BuildContext context, {WeatherTab tab = WeatherTab.weather}) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => WeatherScreen(initialTab: tab)),
    );

/// Hava · Deniz · Rüzgâr sekmeleri (MET Norway + Copernicus Marine).
class WeatherScreen extends ConsumerStatefulWidget {
  const WeatherScreen({super.key, this.initialTab = WeatherTab.weather});

  final WeatherTab initialTab;

  @override
  ConsumerState<WeatherScreen> createState() => _WeatherScreenState();
}

class _WeatherScreenState extends ConsumerState<WeatherScreen> {
  late WeatherTab _tab = widget.initialTab;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final p = context.palette;
    final result = ref.watch(currentWeatherProvider);
    final value = result.value;
    final now = ref.watch(nowProvider).value ?? ref.watch(clockProvider)();

    final children = <Widget>[
      PageHeader(
        title: l10n.weatherTitle,
        subtitle: value == null || value.data.daily.isEmpty
            ? l10n.locationLabel
            : l10n.weatherSubtitle(value.data.daily.length),
        onBack: () => Navigator.of(context).maybePop(),
        backLabel: l10n.back,
      ),
      SegmentedPills<WeatherTab>(
        key: const Key('weather_tabs'),
        options: [
          SegmentOption(value: WeatherTab.weather, label: l10n.weatherTabWeather),
          SegmentOption(value: WeatherTab.sea, label: l10n.weatherTabSea),
          SegmentOption(value: WeatherTab.wind, label: l10n.weatherTabWind),
        ],
        selected: _tab,
        onSelected: (tab) => setState(() => _tab = tab),
      ),
      const SizedBox(height: AppSpacing.md),
      Padding(
        padding: AppSpacing.pagePadding,
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                key: const Key('open_detailed_forecast'),
                onPressed: () => openDetailedForecast(context),
                icon: AppIcon(AppIcons.weather('partlycloudy_day'), size: 18, color: p.primary),
                label: Text(l10n.forecastDetailOpen, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ),
            const SizedBox(width: AppSpacing.gap),
            Expanded(
              child: OutlinedButton.icon(
                key: const Key('open_rain_map_button'),
                onPressed: () => openRainMap(context),
                icon: AppIcon(AppIcons.weather('rain'), size: 18, color: p.primary),
                label: Text(l10n.rainMapShort, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.lg),
    ];

    if (_tab == WeatherTab.sea) {
      children.add(const _SeaSection());
    } else if (value == null) {
      children.add(
        result.hasError
            ? MessageView(
                icon: StateIcons.error,
                iconColor: p.accentRed,
                title: l10n.loadErrorTitle,
                message: l10n.loadErrorMessage,
                actionLabel: l10n.retry,
                onAction: () => ref.invalidate(currentWeatherProvider),
              )
            : const SkeletonList(count: 6, itemHeight: 64),
      );
    } else {
      final w = value.data;
      if (value.isOffline) {
        children
          ..add(
            InfoBanner(
              icon: AppIcons.offline,
              message: l10n.offlineBanner(
                ErdekTime.hhmm(ErdekTime.toErdek(value.fetchedAt ?? value.updatedAt)),
              ),
            ),
          )
          ..add(const SizedBox(height: AppSpacing.md));
      }
      if (_tab == WeatherTab.wind) {
        children.add(_WindSection(weather: w));
      } else {
      children
        ..add(_NowCard(weather: w))
        ..add(const SizedBox(height: AppSpacing.section));

      if (w.daily.isNotEmpty) {
        final low = w.daily.map((d) => d.minTemperatureC).reduce((a, b) => a < b ? a : b);
        final high = w.daily.map((d) => d.maxTemperatureC).reduce((a, b) => a > b ? a : b);
        final today = DateTime.utc(now.year, now.month, now.day);
        children
          ..add(SectionHeader(title: l10n.weatherDailyTitle))
          ..add(const SizedBox(height: AppSpacing.md))
          ..add(
            GroupedCard(
              children: [
                for (final day in w.daily)
                  _DayRow(
                    day: day,
                    label: _dayLabel(l10n, day, today),
                    low: low,
                    high: high,
                  ),
              ],
            ),
          );
      }
      }
    }

    if (_tab != WeatherTab.sea) {
      children
        ..add(const SizedBox(height: AppSpacing.xl))
        ..add(
          Padding(
            padding: AppSpacing.pagePadding,
            child: Text(
              l10n.weatherAttribution,
              textAlign: TextAlign.center,
              style: AppTypography.tabLabel.copyWith(color: p.textSecondary),
            ),
          ),
        );
    }

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () async {
          ref
            ..invalidate(currentWeatherProvider)
            ..invalidate(seaDataProvider);
          try {
            await ref.read(currentWeatherProvider.future);
          } catch (_) {
            // Hata ekranda gösterilir.
          }
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + AppSpacing.xxl),
          children: children,
        ),
      ),
    );
  }

  /// "Bugün", "Yarın", "Pazartesi 23.11"
  static String _dayLabel(AppLocalizations l10n, DailyForecast day, DateTime today) {
    final diff = DateTime.utc(day.year, day.month, day.day).difference(today).inDays;
    if (diff == 0) return l10n.weatherToday;
    if (diff == 1) return l10n.weatherTomorrow;
    final date = '${day.day.toString().padLeft(2, '0')}.${day.month.toString().padLeft(2, '0')}';
    return '${l10n.weekdayName('${day.weekday}')} $date';
  }
}

class _NowCard extends StatelessWidget {
  const _NowCard({required this.weather});

  final CurrentWeather weather;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final p = context.palette;
    final w = weather;
    final details = <(AppIconData, String)>[
      if (w.feelsLikeC case final f?) (AppIcons.thermometer, l10n.feelsLike(f.round())),
      if (w.relativeHumidity case final h?) (AppIcons.humidity, l10n.humidityLabel(h.round())),
      if (w.windSpeedKmh case final kmh?) (AppIcons.wind, l10n.windLabel(kmh)),
      if (w.minTemperatureC != null && w.maxTemperatureC != null)
        (
          AppIcons.thermometer,
          l10n.temperatureRange(w.minTemperatureC!.round(), w.maxTemperatureC!.round()),
        ),
    ];

    return Container(
      margin: AppSpacing.pagePadding,
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        color: p.aqua.background,
        borderRadius: AppRadius.cardAll,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.weatherNow, style: AppTypography.caption.copyWith(color: p.textSecondary)),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              Text(
                '${w.roundedTemperature}°',
                style: AppTypography.display.copyWith(color: p.textHeading),
              ),
              const SizedBox(width: AppSpacing.md),
              AppIcon(AppIcons.weather(w.symbolCode), size: 44, color: p.aqua.foreground),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(
                  l10n.weatherCondition(weatherConditionKey(w.symbolCode)),
                  style: AppTypography.label.copyWith(color: p.textHeading),
                ),
              ),
            ],
          ),
          if (details.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.lg,
              runSpacing: AppSpacing.xs,
              children: [
                for (final (icon, text) in details)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppIcon(icon, size: 18, color: p.textSecondary),
                      const SizedBox(width: AppSpacing.xxs),
                      Text(text, style: AppTypography.caption.copyWith(color: p.textBody)),
                    ],
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Gün satırı: gün adı · simge · yağış · en düşük ━━━ en yüksek.
class _DayRow extends StatelessWidget {
  const _DayRow({required this.day, required this.label, required this.low, required this.high});

  final DailyForecast day;
  final String label;

  /// Tüm günlerin en düşük / en yüksek sıcaklığı (çubuk ölçeği).
  final double low;
  final double high;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final p = context.palette;
    final condition = l10n.weatherCondition(weatherConditionKey(day.symbolCode));
    final span = (high - low).abs() < 0.1 ? 1.0 : high - low;
    final start = ((day.minTemperatureC - low) / span).clamp(0.0, 1.0);
    final end = ((day.maxTemperatureC - low) / span).clamp(0.0, 1.0);
    final caption = AppTypography.caption.copyWith(color: p.textSecondary);

    return Semantics(
      label: '$label, $condition, ${day.minTemperatureC.round()}° – ${day.maxTemperatureC.round()}°',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md),
        child: Row(
          children: [
            SizedBox(
              width: 104,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.label.copyWith(color: p.textHeading, fontSize: 14),
                  ),
                  Text(
                    condition,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: caption.copyWith(fontSize: 11),
                  ),
                ],
              ),
            ),
            AppIcon(AppIcons.weather(day.symbolCode), size: 26, color: p.aqua.foreground),
            const SizedBox(width: AppSpacing.sm),
            SizedBox(
              width: 44,
              child: day.hasPrecipitation
                  ? Text(
                      l10n.weatherPrecipitation(day.precipitationMm.toStringAsFixed(1)),
                      style: caption.copyWith(color: p.iconBlue, fontSize: 11),
                    )
                  : null,
            ),
            SizedBox(
              width: 30,
              child: Text(
                '${day.minTemperatureC.round()}°',
                textAlign: TextAlign.right,
                style: caption,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  return SizedBox(
                    height: 6,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: p.divider,
                              borderRadius: AppRadius.pillAll,
                            ),
                          ),
                        ),
                        Positioned(
                          left: width * start,
                          width: width < 6 ? width : (width * (end - start)).clamp(6.0, width),
                          top: 0,
                          bottom: 0,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(colors: [p.iconBlue, p.iconOrange]),
                              borderRadius: AppRadius.pillAll,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            SizedBox(
              width: 30,
              child: Text(
                '${day.maxTemperatureC.round()}°',
                style: AppTypography.caption.copyWith(color: p.textHeading, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Deniz: bugün su sıcaklığı + dalga, sonraki günler (Copernicus Marine).
class _SeaSection extends ConsumerWidget {
  const _SeaSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final p = context.palette;
    final now = ref.watch(nowProvider).value ?? ref.watch(clockProvider)();
    final today = CalendarDate.fromDateTime(now);
    final sea = ref.watch(seaDataProvider).value;
    final days = sea?.data.from(today) ?? const <SeaDay>[];
    if (days.isEmpty) {
      return MessageView(
        key: const Key('sea_pending'),
        icon: AppIcons.sea,
        iconColor: p.aqua.foreground,
        title: l10n.seaPendingTitle,
        message: l10n.seaPendingMessage,
      );
    }
    final first = days.first;

    String state(SeaDay d) => switch (d.seaState) {
          0 => l10n.seaCalm,
          1 => l10n.seaSlight,
          2 => l10n.seaRough,
          _ => '',
        };
    String wave(SeaDay d) => d.waveMaxM == null && d.waveHeightM == null
        ? '—'
        : l10n.seaWave(_m(d.waveHeightM ?? d.waveMaxM!), _m(d.waveMaxM ?? d.waveHeightM!));

    return Column(
      key: const Key('sea_section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SwimScoreCard(),
        Center(
          child: TextButton.icon(
            key: const Key('sea_beaches'),
            onPressed: () => openBeaches(context),
            icon: AppIcon(AppIcons.placeBeach, size: 18, color: p.primary),
            label: Text(l10n.beachesTitle),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Container(
          margin: AppSpacing.pagePadding,
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(color: p.aqua.background, borderRadius: AppRadius.cardAll),
          child: Row(
            children: [
              AppIcon(AppIcons.sea, size: 40, color: p.aqua.foreground),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      first.waterTempC == null ? l10n.seaWaterUnknown : l10n.seaWaterTemp(first.waterTempC!.round()),
                      style: AppTypography.cardTitle.copyWith(color: p.textHeading),
                    ),
                    Text(
                      [wave(first), state(first)].where((t) => t.isNotEmpty && t != '—').join(' · '),
                      style: AppTypography.caption.copyWith(color: p.textBody),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (days.length > 1) ...[
          const SizedBox(height: AppSpacing.section),
          SectionHeader(title: l10n.seaDaysTitle),
          const SizedBox(height: AppSpacing.md),
          GroupedCard(
            children: [
              for (final d in days.skip(1))
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          DateTexts.weekdayDayMonth(l10n, d.date),
                          style: AppTypography.caption.copyWith(color: p.textHeading),
                        ),
                      ),
                      SizedBox(
                        width: 56,
                        child: Text(
                          d.waterTempC == null ? '—' : '${d.waterTempC!.round()}°',
                          textAlign: TextAlign.right,
                          style: AppTypography.caption.copyWith(color: p.aqua.foreground, fontWeight: FontWeight.w600),
                        ),
                      ),
                      SizedBox(
                        width: 92,
                        child: Text(
                          wave(d),
                          textAlign: TextAlign.right,
                          style: AppTypography.caption.copyWith(color: p.textSecondary),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: AppSpacing.sm),
        Padding(
          padding: AppSpacing.pagePadding,
          child: Text(
            l10n.seaAttribution,
            style: AppTypography.tabLabel.copyWith(color: p.textSecondary),
          ),
        ),
      ],
    );
  }

  /// 0.4 → "0,4"
  static String _m(double v) => v.toStringAsFixed(1).replaceAll('.', ',');
}

/// Rüzgâr: şu an (hız, yön, Beaufort, hamle), saatlik ve günlük.
class _WindSection extends StatelessWidget {
  const _WindSection({required this.weather});

  final CurrentWeather weather;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final p = context.palette;
    final w = weather;
    final speed = w.windSpeedMs;
    final dir = w.windFromDegrees;

    String direction(double? degrees) =>
        degrees == null ? '' : l10n.windDirection(const ['n', 'ne', 'e', 'se', 's', 'sw', 'w', 'nw'][windSector8(degrees)]);

    return Column(
      key: const Key('wind_section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          margin: AppSpacing.pagePadding,
          padding: const EdgeInsets.all(AppSpacing.xl),
          decoration: BoxDecoration(color: p.primarySoft, borderRadius: AppRadius.cardAll),
          child: Row(
            children: [
              WindArrow(fromDegrees: dir, size: 56, color: p.primary),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      speed == null ? '—' : l10n.windKmh(w.windSpeedKmh!),
                      style: AppTypography.display.copyWith(color: p.textHeading, fontSize: 40),
                    ),
                    if (speed != null)
                      Text(
                        '${l10n.beaufortName('b${beaufort(speed)}')} · ${l10n.beaufortForce(beaufort(speed))}',
                        style: AppTypography.label.copyWith(color: p.textHeading),
                      ),
                    if (dir != null)
                      Text(
                        l10n.windFrom(direction(dir)),
                        style: AppTypography.caption.copyWith(color: p.textBody),
                      ),
                    if (w.windGustKmh case final gust?)
                      Text(
                        l10n.windGust(gust),
                        style: AppTypography.caption.copyWith(color: p.iconOrange, fontWeight: FontWeight.w600),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (w.hourly.length > 1) ...[
          const SizedBox(height: AppSpacing.section),
          SectionHeader(title: l10n.windHourlyTitle),
          const SizedBox(height: AppSpacing.md),
          SizedBox(
            height: 112,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: AppSpacing.pagePadding,
              itemCount: w.hourly.length,
              separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.sm),
              itemBuilder: (context, i) {
                final h = w.hourly[i];
                final t = h.erdekTime;
                return Container(
                  width: 64,
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                  decoration: BoxDecoration(color: p.surface, borderRadius: AppRadius.tileAll),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        i == 0 ? l10n.weatherNow : '${t.hour.toString().padLeft(2, '0')}:00',
                        style: AppTypography.caption.copyWith(color: p.textSecondary, fontSize: 11),
                      ),
                      WindArrow(fromDegrees: h.windFromDegrees, size: 22, color: p.primary),
                      Text(
                        h.windKmh == null ? '—' : '${h.windKmh}',
                        style: AppTypography.label.copyWith(color: p.textHeading, fontWeight: FontWeight.w700),
                      ),
                      Text(
                        h.gustKmh == null ? 'km/s' : '↑${h.gustKmh}',
                        style: AppTypography.caption.copyWith(color: p.textSecondary, fontSize: 10),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
        if (w.daily.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.section),
          SectionHeader(title: l10n.windDailyTitle),
          const SizedBox(height: AppSpacing.md),
          GroupedCard(
            children: [
              for (final d in w.daily)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${l10n.weekdayName('${d.weekday}')} '
                          '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}',
                          style: AppTypography.caption.copyWith(color: p.textHeading),
                        ),
                      ),
                      WindArrow(fromDegrees: d.windFromDegrees, size: 18, color: p.primary),
                      const SizedBox(width: AppSpacing.sm),
                      SizedBox(
                        width: 112,
                        child: Text(
                          d.windFromDegrees == null ? '' : direction(d.windFromDegrees),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.caption.copyWith(color: p.textSecondary, fontSize: 11),
                        ),
                      ),
                      SizedBox(
                        width: 72,
                        child: Text(
                          d.maxWindKmh == null ? '—' : l10n.windKmh(d.maxWindKmh!),
                          textAlign: TextAlign.right,
                          style: AppTypography.caption.copyWith(color: p.textHeading, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        Padding(
          padding: AppSpacing.pagePadding,
          child: Text(
            l10n.windDirectionNote,
            style: AppTypography.tabLabel.copyWith(color: p.textSecondary),
          ),
        ),
      ],
    );
  }
}

/// Rüzgârın estiği yöne bakan ok (geldiği yönün tersi). Yön yoksa boşluk.
class WindArrow extends StatelessWidget {
  const WindArrow({super.key, required this.fromDegrees, required this.size, required this.color});

  final double? fromDegrees;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final from = fromDegrees;
    if (from == null) return SizedBox.square(dimension: size);
    return Transform.rotate(
      angle: (from + 180) * math.pi / 180,
      child: AppIcon(AppIcons.windArrow, size: size, color: color),
    );
  }
}
