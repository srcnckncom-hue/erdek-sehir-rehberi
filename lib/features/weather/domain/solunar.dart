import 'dart:math' as math;

import 'moon.dart';

/// Balıkçılar için solunar tahmini (John Alden Knight yöntemi).
///
/// Ağ gerekmez; Ay'ın konumu telefonda düşük hassasiyetli efemeris
/// (Paul Schlyter, "How to compute planetary positions") ile hesaplanır.
/// Doğuş/batış/geçiş saatleri birkaç dakika sapabilir; solunar dönemleri
/// zaten ±30–60 dakikalık pencereler olduğu için bu yeterlidir.
///
/// - Büyük dönem: Ay'ın üst geçişi (tepe noktası) ve alt geçişi (ayak altı)
///   etrafında ±1 saat.
/// - Küçük dönem: Ay doğuşu ve batışı etrafında ±30 dakika.
/// - Yeni ay ve dolunaya yakın günler (±2 gün) daha verimli kabul edilir.
abstract final class Solunar {
  /// Erdek merkezi.
  static const latitude = 40.3955;
  static const longitude = 27.793;

  static const majorHalf = Duration(hours: 1);
  static const minorHalf = Duration(minutes: 30);

  /// Ay doğuş/batış eşiği: −0,57° kırılma + Ay yarıçapı (paralaks ayrıca).
  static const _horizon = -0.583;
  static const _step = Duration(minutes: 10);

  /// [fromUtc]–[toUtc] arasındaki ay olayları (zaman sırasıyla).
  static List<MoonEvent> events(
    DateTime fromUtc,
    DateTime toUtc, {
    double lat = latitude,
    double lon = longitude,
  }) {
    final out = <MoonEvent>[];
    var t0 = fromUtc.toUtc();
    final end = toUtc.toUtc();
    var p0 = moonPosition(t0, lat: lat, lon: lon);
    while (t0.isBefore(end)) {
      final t1 = t0.add(_step);
      final p1 = moonPosition(t1, lat: lat, lon: lon);
      // Doğuş / batış: yükseklik eşiği geçiyor.
      final a0 = p0.altitude - _horizon;
      final a1 = p1.altitude - _horizon;
      if (a0 * a1 < 0) {
        out.add(MoonEvent(
          p1.altitude > p0.altitude ? MoonEventType.rise : MoonEventType.set,
          _lerp(t0, a0, a1),
        ));
      }
      // Üst geçiş: saat açısı −'den +'ya geçiyor (0 civarında).
      if (p0.hourAngle < 0 && p1.hourAngle >= 0 && (p1.hourAngle - p0.hourAngle) < 90) {
        out.add(MoonEvent(MoonEventType.transit, _lerp(t0, p0.hourAngle, p1.hourAngle)));
      }
      // Alt geçiş: saat açısı +180'den −180'e sarıyor.
      if (p0.hourAngle > 90 && p1.hourAngle < -90) {
        final h0 = p0.hourAngle - 180;
        final h1 = p1.hourAngle + 180;
        out.add(MoonEvent(MoonEventType.underfoot, _lerp(t0, h0, h1)));
      }
      t0 = t1;
      p0 = p1;
    }
    return out;
  }

  /// [fromUtc]–[toUtc] aralığına dokunan solunar dönemleri.
  static List<SolunarPeriod> periods(DateTime fromUtc, DateTime toUtc) {
    // Pencere taşmasın diye aralığın biraz dışındaki olaylar da alınır.
    final ev = events(fromUtc.subtract(majorHalf), toUtc.add(majorHalf));
    return [
      for (final e in ev)
        SolunarPeriod(
          type: e.type,
          peak: e.time,
          half: e.type.isMajor ? majorHalf : minorHalf,
        ),
    ];
  }

  /// Erdek yerel günü (UTC+3) için özet.
  static SolunarDay day(int year, int month, int day) {
    final startUtc = DateTime.utc(year, month, day).subtract(const Duration(hours: 3));
    final endUtc = startUtc.add(const Duration(days: 1));
    final ev = events(startUtc, endUtc);
    final moon = MoonInfo.at(startUtc.add(const Duration(hours: 12)));
    return SolunarDay(
      events: ev,
      periods: [
        for (final e in ev)
          SolunarPeriod(type: e.type, peak: e.time, half: e.type.isMajor ? majorHalf : minorHalf),
      ],
      moonBoost: moonBoost(moon),
    );
  }

  /// Yeni ay / dolunaya ±2 gün: +1.
  static int moonBoost(MoonInfo moon) {
    final age = moon.age;
    const m = MoonInfo.synodicMonth;
    final toNew = math.min(age, m - age);
    final toFull = (age - m / 2).abs();
    return (toNew <= 2 || toFull <= 2) ? 1 : 0;
  }

  /// Bir saatlik dilim [startUtc, startUtc+1s) için 0–3 puan.
  ///
  /// Büyük dönem 2, küçük dönem 1 puan; yeni ay / dolunay +1.
  /// Hiçbir döneme denk gelmeyen saat 0'dır (ay evresi tek başına puan vermez).
  static int hourRating(DateTime startUtc, List<SolunarPeriod> periods, {int moonBoost = 0}) {
    final s = startUtc.toUtc();
    final e = s.add(const Duration(hours: 1));
    var base = 0;
    for (final p in periods) {
      if (p.start.isBefore(e) && p.end.isAfter(s)) {
        base = math.max(base, p.type.isMajor ? 2 : 1);
      }
    }
    if (base == 0) return 0;
    return math.min(3, base + moonBoost);
  }

  static DateTime _lerp(DateTime t0, double v0, double v1) {
    final f = v0 / (v0 - v1);
    return t0.add(Duration(seconds: (f * _step.inSeconds).round()));
  }

  /// Ay'ın topo-merkezli yüksekliği ve saat açısı (derece).
  static MoonPosition moonPosition(DateTime instant, {double lat = latitude, double lon = longitude}) {
    final t = instant.toUtc();
    final jd = t.millisecondsSinceEpoch / 86400000.0 + 2440587.5;
    final d = jd - 2451543.5;

    final n = _rev(125.1228 - 0.0529538083 * d);
    const inc = 5.1454;
    final w = _rev(318.0634 + 0.1643573223 * d);
    const a = 60.2666;
    const e = 0.054900;
    final m = _rev(115.3654 + 13.0649929509 * d);
    final ws = _rev(282.9404 + 4.70935e-5 * d);
    final ms = _rev(356.0470 + 0.9856002585 * d);

    var ecc = m + _deg(e * _sin(m) * (1 + e * _cos(m)));
    for (var k = 0; k < 5; k++) {
      ecc = ecc - (ecc - _deg(e * _sin(ecc)) - m) / (1 - e * _cos(ecc));
    }
    final xv = a * (_cos(ecc) - e);
    final yv = a * math.sqrt(1 - e * e) * _sin(ecc);
    final v = _deg(math.atan2(yv, xv));
    var r = math.sqrt(xv * xv + yv * yv);

    final xh = r * (_cos(n) * _cos(v + w) - _sin(n) * _sin(v + w) * _cos(inc));
    final yh = r * (_sin(n) * _cos(v + w) + _cos(n) * _sin(v + w) * _cos(inc));
    final zh = r * _sin(v + w) * _sin(inc);
    var lonEcl = _deg(math.atan2(yh, xh));
    var latEcl = _deg(math.atan2(zh, math.sqrt(xh * xh + yh * yh)));

    // Pertürbasyonlar
    final ls = _rev(ms + ws);
    final lm = _rev(m + w + n);
    final dm = _rev(lm - ls);
    final f = _rev(lm - n);
    lonEcl += -1.274 * _sin(m - 2 * dm) +
        0.658 * _sin(2 * dm) -
        0.186 * _sin(ms) -
        0.059 * _sin(2 * m - 2 * dm) -
        0.057 * _sin(m - 2 * dm + ms) +
        0.053 * _sin(m + 2 * dm) +
        0.046 * _sin(2 * dm - ms) +
        0.041 * _sin(m - ms) -
        0.035 * _sin(dm) -
        0.031 * _sin(m + ms) -
        0.015 * _sin(2 * f - 2 * dm) +
        0.011 * _sin(m - 4 * dm);
    latEcl += -0.173 * _sin(f - 2 * dm) -
        0.055 * _sin(m - f - 2 * dm) -
        0.046 * _sin(m + f - 2 * dm) +
        0.033 * _sin(f + 2 * dm) +
        0.017 * _sin(2 * m + f);
    r += -0.58 * _cos(m - 2 * dm) - 0.46 * _cos(2 * dm);

    // Ekliptik → ekvatoral
    final obl = 23.4393 - 3.563e-7 * d;
    final xg = _cos(lonEcl) * _cos(latEcl);
    final yg = _sin(lonEcl) * _cos(latEcl);
    final zg = _sin(latEcl);
    final xe = xg;
    final ye = yg * _cos(obl) - zg * _sin(obl);
    final ze = yg * _sin(obl) + zg * _cos(obl);
    final ra = _deg(math.atan2(ye, xe));
    final dec = _deg(math.atan2(ze, math.sqrt(xe * xe + ye * ye)));

    final ut = t.hour + t.minute / 60 + t.second / 3600;
    final lst = _rev(ls + 180 + ut * 15 + lon);
    final ha = _rev(lst - ra + 180) - 180;

    var alt = _deg(math.asin(_sin(lat) * _sin(dec) + _cos(lat) * _cos(dec) * _cos(ha)));
    // Topo-merkezli düzeltme (paralaks ≈ 1°).
    final parallax = _deg(math.asin(1 / r));
    alt -= parallax * _cos(alt);
    return MoonPosition(altitude: alt, hourAngle: ha);
  }

  static double _rev(double x) => ((x % 360) + 360) % 360;
  static double _rad(double d) => d * math.pi / 180;
  static double _deg(double r) => r * 180 / math.pi;
  static double _sin(double d) => math.sin(_rad(d));
  static double _cos(double d) => math.cos(_rad(d));
}

class MoonPosition {
  const MoonPosition({required this.altitude, required this.hourAngle});

  /// Ufuktan yükseklik (derece).
  final double altitude;

  /// Saat açısı (−180…180; 0 = tepe noktası / meridyen).
  final double hourAngle;
}

enum MoonEventType {
  rise,
  set,
  transit,
  underfoot;

  bool get isMajor => this == transit || this == underfoot;
}

class MoonEvent {
  const MoonEvent(this.type, this.time);

  final MoonEventType type;

  /// UTC an.
  final DateTime time;
}

class SolunarPeriod {
  const SolunarPeriod({required this.type, required this.peak, required this.half});

  final MoonEventType type;
  final DateTime peak;
  final Duration half;

  bool get isMajor => type.isMajor;
  DateTime get start => peak.subtract(half);
  DateTime get end => peak.add(half);
}

class SolunarDay {
  const SolunarDay({required this.events, required this.periods, required this.moonBoost});

  final List<MoonEvent> events;
  final List<SolunarPeriod> periods;

  /// Yeni ay / dolunay etkisi (0 veya 1).
  final int moonBoost;

  List<SolunarPeriod> get majors => [for (final p in periods) if (p.isMajor) p];
  List<SolunarPeriod> get minors => [for (final p in periods) if (!p.isMajor) p];

  MoonEvent? eventOf(MoonEventType type) {
    for (final e in events) {
      if (e.type == type) return e;
    }
    return null;
  }

}
