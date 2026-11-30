import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/data/data_result.dart';
import '../../core/time/calendar_date.dart';

/// Bir günün deniz bilgisi (Erdek Körfezi).
class SeaDay {
  const SeaDay({required this.date, this.waterTempC, this.waveHeightM, this.waveMaxM});

  factory SeaDay.fromJson(Map<String, dynamic> json) => SeaDay(
        date: CalendarDate.parse(json['date'] as String),
        waterTempC: (json['waterTempC'] as num?)?.toDouble(),
        waveHeightM: (json['waveHeightM'] as num?)?.toDouble(),
        waveMaxM: (json['waveMaxM'] as num?)?.toDouble(),
      );

  final CalendarDate date;

  /// Yüzey suyu sıcaklığı (günlük ortalama).
  final double? waterTempC;

  /// Belirgin dalga yüksekliği: gün ortalaması / en yüksek.
  final double? waveHeightM;
  final double? waveMaxM;

  /// Kabaca deniz durumu: 0 sakin (<0,5 m), 1 hafif (<1,25 m), 2 dalgalı.
  int? get seaState {
    final h = waveMaxM ?? waveHeightM;
    if (h == null) return null;
    if (h < 0.5) return 0;
    if (h < 1.25) return 1;
    return 2;
  }
}

/// 3 saatlik deniz/rüzgâr satırı (Detaylı tahmin ekranı).
/// Dalga: Copernicus küresel dalga modeli. Ani rüzgâr: OpenWeather.
class SeaHour {
  const SeaHour({
    required this.time,
    this.waveHeightM,
    this.waveFromDeg,
    this.wavePeriodS,
    this.gustMs,
    this.windMs,
  });

  factory SeaHour.fromJson(Map<String, dynamic> json) => SeaHour(
        time: DateTime.parse(json['time'] as String).toUtc(),
        waveHeightM: (json['waveHeightM'] as num?)?.toDouble(),
        waveFromDeg: (json['waveFromDeg'] as num?)?.toDouble(),
        wavePeriodS: (json['wavePeriodS'] as num?)?.toDouble(),
        gustMs: (json['gustMs'] as num?)?.toDouble(),
        windMs: (json['windMs'] as num?)?.toDouble(),
      );

  /// UTC.
  final DateTime time;
  final double? waveHeightM;

  /// Dalganın GELDİĞİ yön (derece, 0 = kuzey).
  final double? waveFromDeg;

  /// Tepe periyodu (saniye).
  final double? wavePeriodS;

  /// Ani rüzgâr (hamle) ve ortalama rüzgâr, m/s.
  final double? gustMs;
  final double? windMs;
}

/// Copernicus Marine'den günlük çekilen veri (data/sea.json, GitHub Pages).
class SeaData {
  const SeaData({required this.location, required this.days, this.hours = const []});

  factory SeaData.fromJson(Map<String, dynamic> json) => SeaData(
        location: json['location'] as String? ?? 'Erdek',
        days: [
          for (final d in json['days'] as List<dynamic>? ?? const [])
            SeaDay.fromJson(d as Map<String, dynamic>),
        ]..sort((a, b) => a.date.compareTo(b.date)),
        hours: [
          for (final h in json['hours'] as List<dynamic>? ?? const [])
            SeaHour.fromJson(h as Map<String, dynamic>),
        ]..sort((a, b) => a.time.compareTo(b.time)),
      );

  final String location;
  final List<SeaDay> days;

  /// 3 saatlik seri (boş olabilir: eski dosya ya da veri alınamadı).
  final List<SeaHour> hours;

  /// [utc] anına en yakın 3 saatlik satır (en fazla 90 dk uzaklıkta), yoksa null.
  SeaHour? hourNear(DateTime utc) {
    SeaHour? best;
    var bestGap = const Duration(minutes: 91);
    for (final h in hours) {
      final gap = h.time.difference(utc).abs();
      if (gap < bestGap) {
        best = h;
        bestGap = gap;
      }
    }
    return best;
  }

  /// [date] gününün deniz sıcaklığı (günlük ortalama).
  double? waterTempOn(CalendarDate date) {
    for (final d in days) {
      if (d.date == date) return d.waterTempC;
    }
    return null;
  }

  /// [today] ve sonrası (eski günler gösterilmez).
  List<SeaDay> from(CalendarDate today) => [for (final d in days) if (!d.date.isBefore(today)) d];
}

final seaDataProvider = StreamProvider<DataResult<SeaData>>(
  (ref) => ref.watch(offlineFirstLoaderProvider).watch('sea.json', SeaData.fromJson),
);
