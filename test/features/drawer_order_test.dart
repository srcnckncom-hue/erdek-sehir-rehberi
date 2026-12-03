import 'package:erdek_rehberi/app/shell/app_drawer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_overrides.dart';

void main() {
  testWidgets('Menü: Görünüm ve Dil logonun altında; Hava Durumu Favoriler\'in hemen altında', (tester) async {
    tester.view
      ..physicalSize = const Size(1170, 9000)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(testApp(const AppDrawer()));
    await tester.pumpAndSettle();

    double y(Key k) => tester.getTopLeft(find.byKey(k)).dy;
    expect(y(const Key('theme_mode_selector')), lessThan(y(const Key('drawer_favorites'))));
    expect(y(const Key('drawer_language')), lessThan(y(const Key('drawer_favorites'))));
    expect(y(const Key('drawer_weather')), greaterThan(y(const Key('drawer_favorites'))));
    expect(y(const Key('drawer_weather')), lessThan(y(const Key('drawer_outages'))));
  });
}
