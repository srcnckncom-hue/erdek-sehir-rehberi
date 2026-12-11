import 'package:erdek_rehberi/features/map/map_screen.dart';
import 'package:erdek_rehberi/features/nearby/points.dart';
import 'package:erdek_rehberi/features/services/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_overrides.dart';

final _data = ServicesData.fromJson({
  'points': [
    {'id': 't', 'type': 'taksi', 'name': 'Taksi', 'latitude': 40.39, 'longitude': 27.79},
    {'id': 'a', 'type': 'atm', 'name': 'ATM', 'latitude': 40.391, 'longitude': 27.791, 'note': 'Ziraat'},
    {'id': 'x', 'type': 'yok', 'name': 'X', 'latitude': 40.39, 'longitude': 27.79},
  ],
});

final _custom = ServicesData.fromJson({
  'categories': [
    {'id': 'bisiklet', 'title': 'Bisiklet kiralama', 'titleEn': 'Bike rental', 'icon': 'bike', 'color': '#2E7D32'},
    {'id': 'atm', 'title': 'Çakışan'},
    {'id': 'sebil', 'title': 'Su sebili', 'color': 'yanlis'},
  ],
  'points': [
    {'id': 'b', 'type': 'bisiklet', 'name': 'Kordon Bisiklet', 'latitude': 40.39, 'longitude': 27.79},
    {'id': 'a', 'type': 'atm', 'name': 'ATM', 'latitude': 40.391, 'longitude': 27.791},
    {'id': 's', 'type': 'sebil', 'name': 'Sebil', 'latitude': 40.392, 'longitude': 27.792},
  ],
});

void main() {
  test('panelden eklenen katman: okunur, süzgeçte ve iğnede görünür', () {
    // Hazır türle çakışan kimlik yok sayılır.
    expect(_custom.categories.map((c) => c.id), ['bisiklet', 'sebil']);
    expect(_custom.points.first.category?.title, 'Bisiklet kiralama');
    expect(_custom.points[1].type, ServiceType.atm);

    final points = collectPoints(erdekNow: DateTime(2026, 11, 21), pharmacyLabel: '', services: _custom);
    final bike = points.first;
    expect(bike.layer, MapLayer.custom(_custom.categories.first));
    expect(bike.layer.isCustom, isTrue);
    expect(bike.toPin(), containsPair('kind', 'custom'));
    expect(bike.toPin(), containsPair('color', '#2E7D32'));
    expect(bike.toPin(), containsPair('symbol', 'bicycle'));
    // Geçersiz renk → varsayılan.
    expect(points.last.toPin()['color'], '#268FC4');

    final layers = filterLayers(points);
    expect(layers.take(4), [MapLayer.pharmacy, MapLayer.business, MapLayer.place, MapLayer.atm]);
    expect(layers.skip(4).map((l) => l.name), ['custom:bisiklet', 'custom:sebil']);

    expect(_custom.categories.first.label('en'), 'Bike rental');
    expect(_custom.categories.first.label('tr'), 'Bisiklet kiralama');
    expect(_custom.categories.last.label('en'), 'Su sebili');
  });

  test('bilinmeyen tür atlanır; katman ve iğne türü', () {
    expect(_data.points.map((p) => p.type), [ServiceType.taxi, ServiceType.atm]);
    final points = collectPoints(erdekNow: DateTime(2026, 11, 21), pharmacyLabel: '', services: _data);
    expect(points.map((p) => p.layer), [MapLayer.taxi, MapLayer.atm]);
    expect(points.last.toPin()['kind'], 'atm');
    expect(points.last.subtitle, 'Ziraat');
    expect(filterLayers(points), [MapLayer.pharmacy, MapLayer.business, MapLayer.place, MapLayer.taxi, MapLayer.atm]);
  });

  testWidgets('harita: hizmet süzgeci ve bilgi penceresi', (tester) async {
    tester.view
      ..physicalSize = const Size(1170, 4000)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(testApp(const MapScreen()));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('ATM'), 100, scrollable: find.descendant(
      of: find.byKey(const Key('map_filter')),
      matching: find.byType(Scrollable),
    ));
    await tester.tap(find.text('ATM'));
    await tester.pumpAndSettle();
    expect(find.text('Çarşı ATM'), findsOneWidget);
    expect(find.text('Merkez Taksi'), findsNothing);

    await tester.tap(find.text('Çarşı ATM'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('service_sheet')), findsOneWidget);
    expect(find.byKey(const Key('service_directions')), findsOneWidget);
  });
}
