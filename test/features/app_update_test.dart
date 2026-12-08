import 'package:erdek_rehberi/core/data/data_result.dart';
import 'package:erdek_rehberi/core/system/system_bridge.dart';
import 'package:erdek_rehberi/features/update/app_update.dart';
import 'package:erdek_rehberi/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _app({required String? version, required AppUpdateConfig config}) => ProviderScope(
      overrides: [
        appVersionProvider.overrideWith((ref) async => version),
        appUpdateConfigProvider.overrideWith(
          (ref) => Stream.value(
            DataResult(data: config, origin: DataOrigin.network, isSample: false, updatedAt: DateTime(2026, 12, 8)),
          ),
        ),
      ],
      child: MaterialApp(
        locale: const Locale('tr'),
        supportedLocales: const [Locale('tr')],
        localizationsDelegates: [AppLocalizations.delegate, ...GlobalMaterialLocalizations.delegates],
        home: const UpdateGate(child: Scaffold(body: Text('ana sayfa'))),
      ),
    );

void main() {
  test('sürüm okunur', () {
    expect(parseVersion('1.2.0 (14)'), [1, 2, 0]);
    expect(parseVersion('1.2'), [1, 2, 0]);
    expect(parseVersion('v2'), [2, 0, 0]);
    expect(parseVersion(''), isNull);
    expect(parseVersion(null), isNull);
  });

  test('sürümler karşılaştırılır (metin değil sayı olarak)', () {
    expect(compareVersions([1, 10, 0], [1, 9, 0]), greaterThan(0));
    expect(compareVersions([1, 2, 0], [1, 2, 0]), 0);
    expect(compareVersions([1, 1, 9], [1, 2, 0]), lessThan(0));
  });

  test('güncelleme gerekliliği', () {
    expect(updateNeedFor(current: '1.1.0 (3)', min: '1.2.0', latest: '1.3.0'), UpdateNeed.required);
    expect(updateNeedFor(current: '1.2.0 (3)', min: '1.2.0', latest: '1.3.0'), UpdateNeed.optional);
    expect(updateNeedFor(current: '1.3.0 (1)', min: '1.2.0', latest: '1.3.0'), UpdateNeed.none);
    expect(updateNeedFor(current: '1.0.0', min: '', latest: ''), UpdateNeed.none);
    // Sürüm okunamazsa kullanıcı asla engellenmez.
    expect(updateNeedFor(current: null, min: '9.0.0'), UpdateNeed.none);
    expect(updateNeedFor(current: '1.0.0', min: 'abc'), UpdateNeed.none);
  });

  test('panel ayarı okunur', () {
    final c = AppUpdateConfig.fromJson({
      'ios': {'minVersion': ' 1.2.0 ', 'latestVersion': '1.3.0'},
      'android': {'minVersion': '', 'latestVersion': '1.1.0'},
      'title': 'Güncelleyin',
    });
    expect(c.minFor(android: false), '1.2.0');
    expect(c.latestFor(android: true), '1.1.0');
    expect(c.message, '');
  });

  testWidgets('en düşük sürümden eskiyse uygulama kilitlenir', (tester) async {
    await tester.pumpWidget(
      _app(version: '1.0.0 (5)', config: const AppUpdateConfig(iosMin: '1.2.0', androidMin: '1.2.0')),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('force_update_screen')), findsOneWidget);
    expect(find.text('Güncelleme gerekli'), findsOneWidget);
    expect(find.byKey(const Key('force_update_button')), findsOneWidget);
  });

  testWidgets('kural yoksa ya da sürüm yeniyse ekran çıkmaz', (tester) async {
    await tester.pumpWidget(_app(version: '1.2.0 (5)', config: const AppUpdateConfig(iosMin: '1.2.0', androidMin: '1.2.0')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('force_update_screen')), findsNothing);
    expect(find.text('ana sayfa'), findsOneWidget);
  });

  testWidgets('yeni sürüm varsa bir kez "Sonra" denebilen pencere çıkar', (tester) async {
    await tester.pumpWidget(
      _app(version: '1.2.0 (5)', config: const AppUpdateConfig(iosLatest: '1.3.0', androidLatest: '1.3.0')),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('update_available_dialog')), findsOneWidget);
    await tester.tap(find.text('Sonra'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('update_available_dialog')), findsNothing);
    expect(find.byKey(const Key('force_update_screen')), findsNothing);
  });
}
