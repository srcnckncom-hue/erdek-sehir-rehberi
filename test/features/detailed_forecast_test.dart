import 'package:erdek_rehberi/features/sea/sea.dart';
import 'package:erdek_rehberi/features/weather/domain/moon.dart';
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

    await tester.tap(find.text('km/s'));
    await tester.pumpAndSettle();
    expect(find.text('Rüzgâr, km/s'), findsOneWidget);
    expect(find.text('18'), findsWidgets); // 5 m/s = 18 km/s
  });

  testWidgets('bulut/yağış haritası: uydu sekmesi, harita yoksa bilgi', (tester) async {
    await tester.pumpWidget(
      testApp(const RainMapScreen(apiKey: 'x', nativeMap: false, loadSatellite: false)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Bulut ve yağış haritası'), findsOneWidget);
    expect(find.byKey(const Key('satellite_area')), findsOneWidget);
    expect(find.byKey(const Key('satellite_refresh')), findsOneWidget);

    await tester.tap(find.text('Yağış'));
    await tester.pumpAndSettle();
    expect(find.text('Harita bu cihazda gösterilemiyor.'), findsOneWidget);
    expect(find.byKey(const Key('satellite_area')), findsNothing);
    expect(rainTileUrl(RainLayer.clouds, 'k'), contains('clouds_new'));
    expect(satelliteUrl(SatelliteArea.europe), contains('area=europe&type=infrared'));
  });

  testWidgets('detaylı tahmin: yenile düğmesi', (tester) async {
    await tester.pumpWidget(testApp(const DetailedForecastScreen()));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('forecast_refresh')), findsOneWidget);
    await tester.tap(find.byKey(const Key('forecast_refresh')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('forecast_table')), findsOneWidget);
  });
}
