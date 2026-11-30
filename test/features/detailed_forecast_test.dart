import 'package:erdek_rehberi/features/sea/sea.dart';
import 'package:erdek_rehberi/features/weather/data/owm_forecast.dart';
import 'package:erdek_rehberi/features/weather/domain/moon.dart';
import 'package:erdek_rehberi/features/weather/domain/solunar.dart';
import 'package:erdek_rehberi/features/weather/domain/weather.dart';
import 'package:erdek_rehberi/features/weather/presentation/detailed_forecast_screen.dart';
import 'package:erdek_rehberi/features/weather/presentation/rain_map_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_overrides.dart';

void main() {
  test('ay evresi: bilinen dolunay ve yeni ay', () {
    expect(MoonInfo.at(DateTime.utc(2026, 11, 24, 15)).phase, MoonPhase.full);
    expect(MoonInfo.at(DateTime.utc(2026, 12, 9, 1)).phase, MoonPhase.newMoon);
    expect(MoonInfo.at(DateTime.utc(2026, 11, 24, 15)).illuminationPercent, greaterThan(95));
  });

  group('solunar', () {
    // Beklenen değerler (Erdek, UTC+3) aynı efemerisin Python karşılığından;
    // fiziksel kontrol: 1 Aralık 2026 son dördün → Ay sabah ~07:00'de tepede.
    Duration diff(DateTime a, DateTime b) => a.difference(b).abs();
    MoonEvent of(SolunarDay d, MoonEventType t) => d.eventOf(t)!;

    test('1 Aralık 2026: doğuş, geçiş, batış, ayak altı', () {
      final d = Solunar.day(2026, 12, 1);
      const tol = Duration(minutes: 15);
      expect(diff(of(d, MoonEventType.rise).time, DateTime.utc(2026, 11, 30, 21, 23)), lessThan(tol));
      expect(diff(of(d, MoonEventType.transit).time, DateTime.utc(2026, 12, 1, 4, 5)), lessThan(tol));
      expect(diff(of(d, MoonEventType.set).time, DateTime.utc(2026, 12, 1, 10, 34)), lessThan(tol));
      expect(diff(of(d, MoonEventType.underfoot).time, DateTime.utc(2026, 12, 1, 16, 27)), lessThan(tol));
      expect(d.majors, hasLength(2));
      expect(d.minors, hasLength(2));
    });

    test('ardışık üst geçişler arası ~24 sa 50 dk', () {
      final a = of(Solunar.day(2026, 12, 15), MoonEventType.transit).time;
      final b = of(Solunar.day(2026, 12, 16), MoonEventType.transit).time;
      final gap = b.difference(a).inMinutes;
      expect(gap, inInclusiveRange(24 * 60 + 25, 24 * 60 + 75));
    });

    test('saat puanı: büyük 2, küçük 1, dışarıda 0, ay etkisi +1', () {
      final peak = DateTime.utc(2026, 12, 1, 4);
      final periods = [
        SolunarPeriod(type: MoonEventType.transit, peak: peak, half: Solunar.majorHalf),
        SolunarPeriod(type: MoonEventType.set, peak: peak.add(const Duration(hours: 6)), half: Solunar.minorHalf),
      ];
      expect(Solunar.hourRating(peak, periods), 2);
      expect(Solunar.hourRating(peak.add(const Duration(hours: 6)), periods), 1);
      expect(Solunar.hourRating(peak.add(const Duration(hours: 3)), periods), 0);
      expect(Solunar.hourRating(peak, periods, moonBoost: 1), 3);
      expect(Solunar.hourRating(peak.add(const Duration(hours: 3)), periods, moonBoost: 1), 0);
    });

    test('yeni ay ve dolunay etkisi', () {
      expect(Solunar.moonBoost(MoonInfo.at(DateTime.utc(2026, 11, 24, 15))), 1);
      expect(Solunar.moonBoost(MoonInfo.at(DateTime.utc(2026, 12, 9))), 1);
      expect(Solunar.moonBoost(MoonInfo.at(DateTime.utc(2026, 12, 1, 6))), 0);
    });
  });

  test('OpenWeather 3 saatlik: olasılık %, yağmur, kar', () {
    final slots = parseOwmForecast({
      'list': [
        {
          'dt': 1764525600, // 2025-11-30T18:00Z
          'pop': 0.83,
          'main': {'temp': 1.2},
          'rain': {'3h': 0.4},
          'snow': {'3h': 2.25},
        },
        {'dt': 1764536400, 'pop': 0},
        {'pop': 1},
      ],
    });
    expect(slots, hasLength(2));
    expect(slots.first.popPercent, 83);
    expect(slots.first.hasSnow, isTrue);
    expect(slots.first.snowMm, 2.25);
    expect(slots.last.hasRain, isFalse);
    expect(owmSlotAt(slots, DateTime.utc(2025, 11, 30, 16, 30))?.popPercent, 83);
    expect(owmSlotAt(slots, DateTime.utc(2025, 11, 30, 19, 30))?.popPercent, 0);
    expect(owmSlotAt(slots, DateTime.utc(2025, 11, 30, 14, 30)), isNull);
  });

  test('rüzgâr birimleri', () {
    expect(windInUnit(5, WindUnit.knots), 10);
    expect(windInUnit(5, WindUnit.kmh), 18);
    expect(windInUnit(5, WindUnit.beaufort), 3);
  });

  test('deniz: 3 saatlik satırdan en yakını (en fazla 90 dk)', () {
    final sea = SeaData.fromJson({
      'location': 'Erdek',
      'days': [
        {'date': '2026-11-21', 'waterTempC': 16.4},
      ],
      'hours': [
        {'time': '2026-11-21T18:00:00+03:00', 'waveHeightM': 0.8, 'gustMs': 9.1},
        {'time': '2026-11-21T21:00:00+03:00', 'waveHeightM': 1.0},
      ],
    });
    expect(sea.hourNear(DateTime.utc(2026, 11, 21, 16))?.waveHeightM, 0.8);
    expect(sea.hourNear(DateTime.utc(2026, 11, 21, 17, 40))?.waveHeightM, 1.0);
    expect(sea.hourNear(DateTime.utc(2026, 11, 22, 12)), isNull);
  });

  test('MET saatlik: yağış, basınç, bulut, nem okunur', () {
    final h = HourlyWeather.fromMetEntry({
      'time': '2026-11-21T15:00:00Z',
      'data': {
        'instant': {
          'details': {
            'air_temperature': 12.0,
            'wind_speed': 6.0,
            'air_pressure_at_sea_level': 1012.4,
            'cloud_area_fraction': 88.0,
            'relative_humidity': 77.0,
          },
        },
        'next_1_hours': {
          'summary': {'symbol_code': 'rain'},
          'details': {'precipitation_amount': 0.7},
        },
      },
    });
    expect(h.precipitationMm, 0.7);
    expect(h.pressureHpa, 1012.4);
    expect(h.cloudPercent, 88);
    expect(h.humidityPercent, 77);
  });

  testWidgets('detaylı tahmin tablosu ve birim seçimi', (tester) async {
    tester.view
      ..physicalSize = const Size(1170, 6000)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(testApp(const DetailedForecastScreen()));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();

    expect(find.text('Detaylı tahmin'), findsOneWidget);
    expect(find.byKey(const Key('forecast_table')), findsOneWidget);
    expect(find.text('Rüzgâr, knot'), findsOneWidget);
    expect(find.text('Dalga, m'), findsOneWidget);
    expect(find.byKey(const Key('moon_tile')), findsOneWidget);
    expect(find.text('Balık (solunar)'), findsOneWidget);
    expect(find.byKey(const Key('solunar_tile')), findsOneWidget);

    await tester.tap(find.text('km/s'));
    await tester.pumpAndSettle();
    expect(find.text('Rüzgâr, km/s'), findsOneWidget);
    expect(find.text('18'), findsWidgets); // 5 m/s = 18 km/s
  });

  testWidgets('bulut/yağış haritası: katmanlar, yenile, harita yoksa bilgi', (tester) async {
    await tester.pumpWidget(testApp(const RainMapScreen(apiKey: '', nativeMap: false)));
    await tester.pumpAndSettle();
    expect(find.text('Bulut ve yağış haritası'), findsOneWidget);
    expect(find.text('Yenile'), findsOneWidget);
    expect(find.text('Yağmur (canlı)'), findsOneWidget);
    expect(find.text('Harita bu cihazda gösterilemiyor.'), findsOneWidget);

    await tester.tap(find.text('Uydu'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('rain_map_refresh')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('rain_map_time')), findsOneWidget);

    await tester.tap(find.text('Yağış/kar %'));
    await tester.pumpAndSettle();
    expect(find.text('Tahmin: OpenWeather'), findsOneWidget);

    expect(eumetsatTileUrl(eumetsatIrLayer), contains('layers=mtg_fd:ir105_hrfi'));
    expect(eumetsatTileUrl(eumetsatRainLayer), contains('bbox={bbox}'));
    // Rainbow: geçmiş kare snapshot'tan geri, tahmin karesi ofsetle (saniye).
    expect(rainbowTileUrl(1000000, -20, 'k'), contains('/precip-global/998800/0/{z}/{x}/{y}?color=0&token=k'));
    expect(rainbowTileUrl(1000000, 60, 'k'), contains('/precip-global/1000000/3600/'));
    expect(radarFrames, contains(0));
  });

  test('hissedilen sıcaklık', () {
    // Serin ve rüzgârlı: gerçekten daha soğuk hissedilir.
    expect(apparentTemperature(10, 70, 8)!, lessThan(5));
    // Sıcak ve nemli, rüzgârsız: daha sıcak hissedilir.
    expect(apparentTemperature(30, 70, 0)!, greaterThan(33));
    expect(apparentTemperature(20, null, 3), isNull);
  });

  testWidgets('detaylı tahmin: yenile düğmesi', (tester) async {
    await tester.pumpWidget(testApp(const DetailedForecastScreen()));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('forecast_refresh')), findsOneWidget);
    expect(find.text('Yenile'), findsOneWidget);
    await tester.tap(find.byKey(const Key('forecast_refresh')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('forecast_table')), findsOneWidget);
  });
}
