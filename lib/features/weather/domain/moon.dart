import 'dart:math' as math;

/// Ay evresi (yaklaşık; ±yarım gün). Ağ gerekmez, telefonda hesaplanır.
enum MoonPhase {
  newMoon('new'),
  waxingCrescent('waxingCrescent'),
  firstQuarter('firstQuarter'),
  waxingGibbous('waxingGibbous'),
  full('full'),
  waningGibbous('waningGibbous'),
  lastQuarter('lastQuarter'),
  waningCrescent('waningCrescent');

  const MoonPhase(this.key);

  /// arb seçim anahtarı (moonPhaseName).
  final String key;
}

class MoonInfo {
  const MoonInfo({required this.age, required this.phase, required this.illumination});

  /// [instant] anı için ay bilgisi.
  factory MoonInfo.at(DateTime instant) {
    // Referans yeni ay: 6 Ocak 2000 18:14 UTC. Kavuşum ayı ≈ 29,53059 gün.
    final ref = DateTime.utc(2000, 1, 6, 18, 14);
    final days = instant.toUtc().difference(ref).inMinutes / (60 * 24);
    final age = ((days % synodicMonth) + synodicMonth) % synodicMonth;
    final fraction = age / synodicMonth;
    final illumination = (1 - math.cos(2 * math.pi * fraction)) / 2;
    return MoonInfo(age: age, phase: _phaseOf(fraction), illumination: illumination);
  }

  static const synodicMonth = 29.530588853;

  /// Yeni aydan bu yana geçen gün.
  final double age;
  final MoonPhase phase;

  /// Aydınlık oran (0–1).
  final double illumination;

  int get illuminationPercent => (illumination * 100).round();

  static MoonPhase _phaseOf(double f) {
    // Ana evreler ±1 gün civarı; aradakiler ara evreler.
    const window = 1 / 29.530588853;
    if (f < window || f > 1 - window) return MoonPhase.newMoon;
    if ((f - 0.25).abs() < window) return MoonPhase.firstQuarter;
    if ((f - 0.5).abs() < window) return MoonPhase.full;
    if ((f - 0.75).abs() < window) return MoonPhase.lastQuarter;
    if (f < 0.25) return MoonPhase.waxingCrescent;
    if (f < 0.5) return MoonPhase.waxingGibbous;
    if (f < 0.75) return MoonPhase.waningGibbous;
    return MoonPhase.waningCrescent;
  }
}

/// Rüzgâr hızı birimi (Detaylı tahmin ekranı).
enum WindUnit { knots, kmh, beaufort }

/// m/s → seçilen birim (tam sayı).
int windInUnit(double ms, WindUnit unit) => switch (unit) {
      WindUnit.knots => (ms * 1.943844).round(),
      WindUnit.kmh => (ms * 3.6).round(),
      WindUnit.beaufort => _beaufort(ms),
    };

int _beaufort(double ms) {
  const limits = [0.3, 1.6, 3.4, 5.5, 8.0, 10.8, 13.9, 17.2, 20.8, 24.5, 28.5, 32.7];
  for (var i = 0; i < limits.length; i++) {
    if (ms < limits[i]) return i;
  }
  return 12;
}
