import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/time/calendar_date.dart';
import '../../../core/time/clock_time.dart';
import '../../../core/util/launch_or_notify.dart';
import '../../../core/util/launchers.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/app_localizations.dart';
import '../../prayer/data/prayer_repository.dart';
import '../../prayer/domain/prayer_times.dart';
import '../../sea/sea.dart';
import '../data/owm_forecast.dart';
import '../data/weather_repository.dart';
import '../domain/moon.dart';
import '../domain/solunar.dart';
import '../domain/weather.dart';
import 'rain_map_screen.dart';
import 'weather_screen.dart' show WindArrow;

Future<void> openDetailedForecast(BuildContext context) => Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const DetailedForecastScreen()),
    );

/// Windy benzeri saatlik tablo: hava, rüzgâr/ani rüzgâr, bulut, yağış, basınç,
/// sıcaklık, nem, deniz sıcaklığı, dalga (boy/yön/periyot), güneş; altta ay.
/// Kaynaklar: MET Norway (saatlik), Copernicus (dalga, 3 saatlik),
/// OpenWeather (ani rüzgâr, 3 saatlik), Diyanet vakitleri (güneş doğuşu/batışı).
class DetailedForecastScreen extends ConsumerStatefulWidget {
  const DetailedForecastScreen({super.key});

  /// En fazla kaç saat gösterilir.
  static const maxHours = 48;

  /// Ekran açıkken bu aralıkla yenilenir. MET Norway koşulu gereği yeni istek
  /// yalnızca önceki yanıtın süresi (Expires) dolduysa atılır; tahmin modeli
  /// zaten yaklaşık saatte bir güncellenir.
  static const autoRefresh = Duration(minutes: 10);

  @override
  ConsumerState<DetailedForecastScreen> createState() => _DetailedForecastScreenState();
}

class _DetailedForecastScreenState extends ConsumerState<DetailedForecastScreen> {
  WindUnit _unit = WindUnit.knots;
  Timer? _timer;
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(DetailedForecastScreen.autoRefresh, (_) => unawaited(_refresh()));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_refreshing || !mounted) return;
    setState(() => _refreshing = true);
    ref
      ..invalidate(currentWeatherProvider)
      ..invalidate(seaDataProvider)
      ..invalidate(owmForecastProvider);
    try {
      await ref.read(currentWeatherProvider.future);
    } catch (_) {
      // Hata ekranda gösterilir; eski veri kalır.
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final p = context.palette;
    final weather = ref.watch(currentWeatherProvider);
    final sea = ref.watch(seaDataProvider).value?.data;
    final prayer = ref.watch(prayerTimesProvider).value?.data;
    final owm = ref.watch(owmForecastProvider).value ?? const <OwmSlot>[];
    final now = ref.watch(clockProvider)();
    final value = weather.value;

    final children = <Widget>[
      PageHeader(
        title: l10n.forecastDetailTitle,
        subtitle: value?.fetchedAt == null
            ? l10n.forecastDetailSubtitle
            : l10n.forecastDetailUpdated(_hm(value!.fetchedAt!)),
        onBack: () => Navigator.of(context).maybePop(),
        backLabel: l10n.back,
        trailing: TextButton.icon(
          key: const Key('forecast_refresh'),
          onPressed: _refreshing ? null : () => unawaited(_refresh()),
          icon: _refreshing
              ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : AppIcon(AppIcons.refresh, size: 20, color: p.primary),
          label: Text(l10n.forecastRefresh, style: AppTypography.label.copyWith(color: p.primary)),
        ),
      ),
      SegmentedPills<WindUnit>(
        key: const Key('wind_unit'),
        options: [
          SegmentOption(value: WindUnit.knots, label: l10n.windUnitName('knots')),
          SegmentOption(value: WindUnit.kmh, label: l10n.windUnitName('kmh')),
          SegmentOption(value: WindUnit.beaufort, label: l10n.windUnitName('beaufort')),
        ],
        selected: _unit,
        onSelected: (u) => setState(() => _unit = u),
      ),
      const SizedBox(height: AppSpacing.lg),
    ];

    if (value == null) {
      children.add(
        weather.hasError
            ? MessageView(
                icon: StateIcons.error,
                iconColor: p.accentRed,
                title: l10n.loadErrorTitle,
                message: l10n.loadErrorMessage,
                actionLabel: l10n.retry,
                onAction: () => ref.invalidate(currentWeatherProvider),
              )
            : const SkeletonList(count: 4, itemHeight: 80),
      );
    } else {
      final nowUtc = now.toUtc().subtract(const Duration(minutes: 30));
      final hours = [
        for (final h in value.data.timeline)
          if (!h.time.toUtc().isBefore(nowUtc)) h,
      ].take(DetailedForecastScreen.maxHours).toList();

      if (hours.isEmpty) {
        children.add(MessageView(icon: StateIcons.empty, title: l10n.forecastDetailEmpty));
      } else {
        final periods = Solunar.periods(
          hours.first.time.toUtc(),
          hours.last.time.toUtc().add(const Duration(hours: 1)),
        );
        children.add(
          ForecastTable(
            key: const Key('forecast_table'),
            columns: [
              for (final h in hours)
                ForecastColumn.build(h, sea: sea, prayer: prayer, solunarPeriods: periods, owm: owm),
            ],
            unit: _unit,
          ),
        );
      }
    }

    final moon = MoonInfo.at(now);
    final local = now.toUtc().add(const Duration(hours: 3));
    final today = Solunar.day(local.year, local.month, local.day);
    String ranges(List<SolunarPeriod> ps) =>
        ps.isEmpty ? '–' : ps.map((x) => '${_hm(x.start)}–${_hm(x.end)}').join(', ');
    children.addAll([
      const SizedBox(height: AppSpacing.lg),
      Padding(
        padding: AppSpacing.pagePadding,
        child: Text(
          l10n.forecastDetailNote,
          style: AppTypography.tabLabel.copyWith(color: p.textSecondary),
        ),
      ),
      const SizedBox(height: AppSpacing.lg),
      GroupedCard(
        children: [
          ListTile(
            key: const Key('moon_tile'),
            leading: AppIcon(AppIcons.ramadan, size: 26, color: p.primary),
            title: Text(l10n.moonPhaseName(moon.phase.key), style: AppTypography.label.copyWith(color: p.textHeading)),
            subtitle: Text(
              l10n.moonIllumination(moon.illuminationPercent),
              style: AppTypography.tabLabel.copyWith(color: p.textSecondary),
            ),
          ),
          ListTile(
            key: const Key('solunar_tile'),
            isThreeLine: true,
            leading: AppIcon(AppIcons.fish, size: 26, color: p.primary),
            title: Text(l10n.solunarTitle, style: AppTypography.label.copyWith(color: p.textHeading)),
            subtitle: Text(
              [
                l10n.solunarMajor(ranges(today.majors)),
                l10n.solunarMinor(ranges(today.minors)),
                if (today.moonBoost > 0) l10n.solunarMoonBoost,
                l10n.solunarNote,
              ].join('\n'),
              style: AppTypography.tabLabel.copyWith(color: p.textSecondary),
            ),
          ),
          ListTile(
            key: const Key('open_rain_map'),
            leading: AppIcon(AppIcons.weather('rain'), size: 26, color: p.primary),
            title: Text(l10n.rainMapTitle, style: AppTypography.label.copyWith(color: p.textHeading)),
            trailing: AppIcon(AppIcons.caretRight, size: 18, color: p.textSecondary),
            onTap: () => unawaited(openRainMap(context)),
          ),
          ListTile(
            key: const Key('open_windy'),
            leading: AppIcon(AppIcons.globe, size: 26, color: p.primary),
            title: Text(l10n.openInWindy, style: AppTypography.label.copyWith(color: p.textHeading)),
            trailing: AppIcon(AppIcons.caretRight, size: 18, color: p.textSecondary),
            onTap: () => unawaited(launchOrNotify(context, () => Launchers.openUrl(windyUrl))),
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.xl),
      Padding(
        padding: AppSpacing.pagePadding,
        child: Text(
          l10n.forecastDetailAttribution,
          textAlign: TextAlign.center,
          style: AppTypography.tabLabel.copyWith(color: p.textSecondary),
        ),
      ),
    ]);

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + AppSpacing.xxl),
          children: children,
        ),
      ),
    );
  }

  /// "HH:mm" (Erdek saati, UTC+3).
  static String _hm(DateTime t) {
    final l = t.toUtc().add(const Duration(hours: 3));
    return '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
  }

  /// Windy'de Erdek (radar katmanı). Tarayıcıda açılır; uygulamaya gömülmez.
  static const windyUrl = 'https://www.windy.com/-Radar-radar?radar,40.396,27.793,9';
}

/// Tablonun bir sütunu (bir saat).
class ForecastColumn {
  const ForecastColumn({
    required this.hour,
    this.waterTempC,
    this.seaHour,
    this.sunrise,
    this.sunset,
    this.solunar = 0,
    this.owm,
  });

  factory ForecastColumn.build(
    HourlyWeather h, {
    SeaData? sea,
    PrayerTimesData? prayer,
    List<SolunarPeriod> solunarPeriods = const [],
    List<OwmSlot> owm = const [],
  }) {
    final local = h.erdekTime;
    final date = CalendarDate(local.year, local.month, local.day);
    final day = prayer?.dayFor(date);
    final sunrise = day?.timeOf(PrayerName.gunes);
    final sunset = day?.timeOf(PrayerName.aksam);
    return ForecastColumn(
      hour: h,
      waterTempC: sea?.waterTempOn(date),
      seaHour: sea?.hourNear(h.time.toUtc()),
      sunrise: sunrise != null && sunrise.hour == local.hour ? sunrise : null,
      sunset: sunset != null && sunset.hour == local.hour ? sunset : null,
      owm: owmSlotAt(owm, h.time.toUtc().add(const Duration(minutes: 30))),
      solunar: Solunar.hourRating(
        h.time.toUtc(),
        solunarPeriods,
        moonBoost: Solunar.moonBoost(MoonInfo.at(h.time)),
      ),
    );
  }

  /// OpenWeather 3 saatlik dilim (yağış olasılığı, kar).
  final OwmSlot? owm;

  /// Balık (solunar) puanı: 0 = dönem dışı, 1 = küçük, 2 = büyük, 3 = büyük + yeni ay/dolunay.
  final int solunar;

  final HourlyWeather hour;
  final double? waterTempC;
  final SeaHour? seaHour;

  /// Bu saatin içinde güneş doğuyor/batıyorsa saati.
  final ClockTime? sunrise;
  final ClockTime? sunset;

  /// Ani rüzgâr: OpenWeather (3 saatlik), yoksa MET.
  double? get gustMs => seaHour?.gustMs ?? hour.windGustMs;
}

/// Solda sabit başlıklar, sağda yatay kayan saat sütunları.
class ForecastTable extends StatelessWidget {
  const ForecastTable({super.key, required this.columns, required this.unit});

  final List<ForecastColumn> columns;
  final WindUnit unit;

  static const cellWidth = 52.0;
  static const labelWidth = 112.0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final p = context.palette;
    final tr = Localizations.localeOf(context).languageCode == 'tr';
    final unitName = l10n.windUnitName(unit.name);
    String dec(double v, int digits) {
      final s = v.toStringAsFixed(digits);
      return tr ? s.replaceAll('.', ',') : s;
    }

    final text = AppTypography.label.copyWith(color: p.textHeading, fontSize: 14);
    final small = AppTypography.tabLabel.copyWith(color: p.textSecondary);
    Widget t(String? s, {TextStyle? style}) =>
        Text(s ?? '–', style: style ?? text, maxLines: 1, overflow: TextOverflow.clip);

    final rows = <_Row>[
      _Row('', 26, (c) {
        final l = c.hour.erdekTime;
        final first = identical(c, columns.first) || l.hour == 0;
        if (!first) return const SizedBox.shrink();
        return OverflowBox(
          alignment: Alignment.centerLeft,
          maxWidth: 160,
          child: Text(
            '${l.day} ${l10n.monthName('${l.month}')} ${l10n.weekdayShort('${l.weekday}')}',
            style: AppTypography.label.copyWith(color: p.primary, fontWeight: FontWeight.w700, fontSize: 13),
            softWrap: false,
          ),
        );
      }),
      _Row(l10n.forecastRowHour, 30, (c) {
        final l = c.hour.erdekTime;
        return t(l.hour.toString().padLeft(2, '0'), style: text.copyWith(fontWeight: FontWeight.w700));
      }),
      _Row(l10n.forecastRowWeather, 38, (c) {
        final code = c.hour.symbolCode;
        return code == null ? t(null) : AppIcon(AppIcons.weather(code), size: 24, color: p.textHeading);
      }),
      _Row(l10n.forecastRowWindDir, 34, (c) => WindArrow(fromDegrees: c.hour.windFromDegrees, size: 20, color: p.textHeading)),
      _Row(l10n.forecastRowWind(unitName), 36, (c) => _WindCell(ms: c.hour.windSpeedMs, unit: unit)),
      _Row(l10n.forecastRowGust(unitName), 36, (c) => _WindCell(ms: c.gustMs, unit: unit)),
      _Row(l10n.forecastRowCloud, 30, (c) => t(c.hour.cloudPercent?.round().toString())),
      _Row(l10n.forecastRowRain, 30, (c) {
        final mm = c.hour.precipitationMm;
        if (mm == null) return t(null);
        if (mm < 0.05) return t('·', style: small);
        return t(dec(mm, 1), style: text.copyWith(color: const Color(0xFF1E88E5), fontWeight: FontWeight.w600));
      }),
      _Row(l10n.forecastRowPop, 30, (c) {
        final pop = c.owm?.popPercent;
        if (pop == null) return t(null);
        return t(
          '$pop',
          style: pop >= 30 ? text.copyWith(color: const Color(0xFF1E88E5), fontWeight: FontWeight.w600) : small,
        );
      }),
      _Row(l10n.forecastRowSnow, 30, (c) {
        final o = c.owm;
        if (o == null) return t(null);
        // 3 saatlik toplamın saatlik payı.
        if (!o.hasSnow) return t('·', style: small);
        return t(dec(o.snowMm / 3, 1), style: text.copyWith(color: const Color(0xFF5C6BC0), fontWeight: FontWeight.w600));
      }),
      _Row(l10n.forecastRowPressure, 30, (c) => t(c.hour.pressureHpa?.round().toString(), style: small)),
      _Row(l10n.forecastRowTemp, 30, (c) => t(c.hour.temperatureC == null ? null : '${c.hour.temperatureC!.round()}°')),
      _Row(l10n.forecastRowFeelsLike, 30, (c) {
        final f = c.hour.feelsLikeC;
        return t(f == null ? null : '${f.round()}°', style: small);
      }),
      _Row(l10n.forecastRowHumidity, 30, (c) => t(c.hour.humidityPercent?.round().toString(), style: small)),
      _Row(l10n.forecastRowSeaTemp, 30, (c) => t(c.waterTempC == null ? null : '${c.waterTempC!.round()}°')),
      _Row(l10n.forecastRowWave, 30, (c) {
        final h = c.seaHour?.waveHeightM;
        return t(h == null ? null : dec(h, 1));
      }),
      _Row(l10n.forecastRowWaveDir, 34, (c) => WindArrow(fromDegrees: c.seaHour?.waveFromDeg, size: 18, color: const Color(0xFF1E88E5))),
      _Row(l10n.forecastRowWavePeriod, 30, (c) {
        final s = c.seaHour?.wavePeriodS;
        return t(s == null ? null : dec(s, 1), style: small);
      }),
      _Row(l10n.forecastRowSolunar, 30, (c) {
        if (c.solunar == 0) return t('·', style: small);
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < c.solunar; i++)
              AppIcon(AppIcons.fish, size: 13, color: c.solunar >= 2 ? const Color(0xFF2E7D32) : p.primary),
          ],
        );
      }),
      _Row(l10n.forecastRowSun, 30, (c) {
        if (c.sunrise != null) return t('↑${c.sunrise}', style: small.copyWith(color: const Color(0xFFF49022)));
        if (c.sunset != null) return t('↓${c.sunset}', style: small.copyWith(color: const Color(0xFFF49022)));
        return const SizedBox.shrink();
      }),
    ];

    return Container(
      margin: AppSpacing.pagePadding,
      decoration: BoxDecoration(color: p.surface, borderRadius: AppRadius.cardAll),
      clipBehavior: Clip.antiAlias,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: labelWidth,
            child: Column(
              children: [
                for (final r in rows)
                  Container(
                    height: r.height,
                    padding: const EdgeInsets.only(left: AppSpacing.md, right: AppSpacing.xs),
                    alignment: Alignment.centerLeft,
                    child: Text(r.label, style: small, maxLines: 2, overflow: TextOverflow.ellipsis),
                  ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              key: const Key('forecast_scroll'),
              scrollDirection: Axis.horizontal,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final r in rows)
                    SizedBox(
                      height: r.height,
                      child: Row(
                        children: [
                          for (final c in columns)
                            SizedBox(
                              width: cellWidth,
                              child: Center(child: r.cell(c)),
                            ),
                        ],
                      ),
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

class _Row {
  const _Row(this.label, this.height, this.cell);

  final String label;
  final double height;
  final Widget Function(ForecastColumn c) cell;
}

/// Renkli rüzgâr hücresi (renk her zaman knot eşiklerine göre).
class _WindCell extends StatelessWidget {
  const _WindCell({required this.ms, required this.unit});

  final double? ms;
  final WindUnit unit;

  static Color colorFor(double ms) {
    final kts = ms * 1.943844;
    if (kts < 4) return const Color(0xFFB3E5FC);
    if (kts < 8) return const Color(0xFF81D4FA);
    if (kts < 12) return const Color(0xFFA5D6A7);
    if (kts < 16) return const Color(0xFFDCE775);
    if (kts < 20) return const Color(0xFFFFEE58);
    if (kts < 25) return const Color(0xFFFFB74D);
    if (kts < 30) return const Color(0xFFFF8A65);
    if (kts < 35) return const Color(0xFFE57373);
    return const Color(0xFFBA68C8);
  }

  @override
  Widget build(BuildContext context) {
    final v = ms;
    if (v == null) {
      return Text('–', style: AppTypography.label.copyWith(color: context.palette.textSecondary));
    }
    return Container(
      width: double.infinity,
      height: double.infinity,
      color: colorFor(v),
      alignment: Alignment.center,
      child: Text(
        '${windInUnit(v, unit)}',
        style: AppTypography.label.copyWith(color: const Color(0xDD000000), fontWeight: FontWeight.w700, fontSize: 15),
      ),
    );
  }
}
