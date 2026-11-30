import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/env.dart';
import '../../../app/providers.dart';
import '../../../core/config/erdek_location.dart';

/// OpenWeather 5 gün / 3 saat tahmininin bir dilimi: yağış olasılığı (%),
/// yağmur ve kar miktarı (mm, son 3 saat).
class OwmSlot {
  const OwmSlot({
    required this.time,
    required this.popPercent,
    this.rainMm = 0,
    this.snowMm = 0,
    this.temperatureC,
  });

  /// Dilimin bitiş anı (UTC). Miktarlar [time]-3 sa … [time] aralığı içindir.
  final DateTime time;

  /// Yağış olasılığı, 0–100.
  final int popPercent;
  final double rainMm;
  final double snowMm;
  final double? temperatureC;

  bool get hasSnow => snowMm >= 0.05;
  bool get hasRain => rainMm >= 0.05;

  /// [instant] anını kapsayan dilim mi (time-3 sa < instant ≤ time).
  bool covers(DateTime instant) {
    final t = instant.toUtc();
    return t.isAfter(time.subtract(const Duration(hours: 3))) && !t.isAfter(time);
  }
}

/// `/data/2.5/forecast` yanıtını okur.
List<OwmSlot> parseOwmForecast(Map<String, Object?> json) {
  final list = json['list'];
  if (list is! List) return const [];
  final out = <OwmSlot>[];
  for (final raw in list) {
    if (raw is! Map) continue;
    final dt = raw['dt'];
    if (dt is! num) continue;
    double vol(Object? m) => m is Map && m['3h'] is num ? (m['3h'] as num).toDouble() : 0;
    final main = raw['main'];
    out.add(OwmSlot(
      time: DateTime.fromMillisecondsSinceEpoch(dt.toInt() * 1000, isUtc: true),
      popPercent: ((raw['pop'] is num ? (raw['pop'] as num).toDouble() : 0.0) * 100).clamp(0, 100).round(),
      rainMm: vol(raw['rain']),
      snowMm: vol(raw['snow']),
      temperatureC: main is Map && main['temp'] is num ? (main['temp'] as num).toDouble() : null,
    ));
  }
  return out;
}

/// [instant] anını kapsayan dilim.
OwmSlot? owmSlotAt(List<OwmSlot> slots, DateTime instant) {
  for (final s in slots) {
    if (s.covers(instant)) return s;
  }
  return null;
}

/// Erdek için 5 gün / 3 saatlik yağış ve kar tahmini. Anahtar yoksa boş liste.
final owmForecastProvider = FutureProvider<List<OwmSlot>>((ref) async {
  const key = Env.openWeatherApiKey;
  if (key.isEmpty) return const [];
  final response = await ref.watch(dioProvider).get<Map<String, Object?>>(
    'https://api.openweathermap.org/data/2.5/forecast',
    queryParameters: {
      'lat': ErdekLocation.latitude,
      'lon': ErdekLocation.longitude,
      'units': 'metric',
      'appid': key,
    },
  );
  return parseOwmForecast(response.data ?? const {});
});
