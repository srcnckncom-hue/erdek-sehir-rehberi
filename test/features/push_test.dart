import 'package:erdek_rehberi/features/push/push_registry.dart';
import 'package:erdek_rehberi/features/push/push_service.dart';
import 'package:erdek_rehberi/features/push/push_topics_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_overrides.dart';

class _DeniedPush implements PushService {
  @override
  Future<bool> setTopic(PushTopic topic, bool on) async => !on;
}

ProviderContainer _container(PushService service, PushPrefsStore prefs, [PushDeviceSync? sync]) {
  final c = ProviderContainer(
    overrides: [
      pushServiceProvider.overrideWithValue(service),
      pushPrefsStoreProvider.overrideWithValue(prefs),
      if (sync != null) pushDeviceSyncProvider.overrideWithValue(sync),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

void main() {
  test('konu adları panel ve send-push ile aynı', () {
    expect(PushTopic.values.map((t) => t.topic), ['duyurular', 'kesintiler', 'ulasim', 'etkinlikler']);
    expect(HivePushPrefsStore.keyFor(PushTopic.general), 'push_announcements');
    expect(HivePushPrefsStore.keyFor(PushTopic.outages), 'push_topic_kesintiler');
  });

  test('konu açılır/kapanır ve kaydedilir', () async {
    final service = NoopPushService();
    final prefs = MemoryPushPrefsStore();
    final c = _container(service, prefs);
    final notifier = c.read(pushTopicsProvider.notifier);

    expect(c.read(pushTopicsProvider), isEmpty);
    expect(await notifier.setEnabled(PushTopic.outages, true), isTrue);
    expect(await notifier.setEnabled(PushTopic.events, true), isTrue);
    expect(c.read(pushTopicsProvider), {PushTopic.outages, PushTopic.events});
    await notifier.setEnabled(PushTopic.outages, false);
    expect(c.read(pushTopicsProvider), {PushTopic.events});
    expect(prefs.values[PushTopic.outages], isFalse);
    expect(service.calls.last, (PushTopic.outages, false));
  });

  test('izin verilmezse kapalı kalır', () async {
    final prefs = MemoryPushPrefsStore();
    final c = _container(_DeniedPush(), prefs);
    expect(await c.read(pushTopicsProvider.notifier).setEnabled(PushTopic.general, true), isFalse);
    expect(c.read(pushTopicsProvider), isEmpty);
    expect(prefs.values[PushTopic.general], isFalse);
  });

  test('eski "Önemli duyurular" açıksa yeni konular da açık başlar; açılışta abone olunur', () async {
    final service = NoopPushService();
    final prefs = MemoryPushPrefsStore()..values[PushTopic.general] = true;
    prefs.values[PushTopic.events] = false; // kullanıcı kapatmış → kapalı kalır
    final c = _container(service, prefs);

    expect(c.read(pushTopicsProvider), {PushTopic.general, PushTopic.outages, PushTopic.transport});
    await c.read(pushTopicsProvider.notifier).refresh();
    expect(service.calls.map((e) => e.$1).toSet(), {PushTopic.general, PushTopic.outages, PushTopic.transport});
    expect(prefs.values[PushTopic.outages], isTrue);
  });

  test('konu değişince ve açılışta cihaz kaydı güncellenir', () async {
    final sync = NoopPushDeviceSync();
    final c = _container(NoopPushService(), MemoryPushPrefsStore(), sync);
    await c.read(pushTopicsProvider.notifier).setEnabled(PushTopic.outages, true);
    await Future<void>.delayed(Duration.zero);
    expect(sync.synced.last, {PushTopic.outages});
    await c.read(pushTopicsProvider.notifier).refresh();
    expect(sync.synced.last, {PushTopic.outages});
  });

  test('ilk açılış hatası onarılır: izin var ama dört konu da kapalıysa hepsi açılır (bir kez)', () async {
    final sync = NoopPushDeviceSync()..granted = true;
    final prefs = MemoryPushPrefsStore();
    for (final t in PushTopic.values) {
      prefs.values[t] = false;
    }
    final c = _container(NoopPushService(), prefs, sync);
    await c.read(pushTopicsProvider.notifier).refresh();
    expect(c.read(pushTopicsProvider), PushTopic.values.toSet());
    expect(prefs.values.values.every((v) => v), isTrue);
    expect(prefs.repairDone, isTrue);

    // Kullanıcı sonra hepsini kapatırsa bir daha dokunulmaz.
    for (final t in PushTopic.values) {
      await c.read(pushTopicsProvider.notifier).setEnabled(t, false);
    }
    await c.read(pushTopicsProvider.notifier).refresh();
    expect(c.read(pushTopicsProvider), isEmpty);
  });

  test('izin yoksa onarım yapılmaz', () async {
    final prefs = MemoryPushPrefsStore();
    for (final t in PushTopic.values) {
      prefs.values[t] = false;
    }
    final c = _container(NoopPushService(), prefs, NoopPushDeviceSync());
    await c.read(pushTopicsProvider.notifier).refresh();
    expect(c.read(pushTopicsProvider), isEmpty);
  });

  test('bildirim numarası data ya da Android etiketinden okunur', () {
    expect(PushRegistry.pushIdOf({'push_id': '42'}), 42);
    expect(PushRegistry.pushIdOf(const {}, tag: 'erdek_kesintiler_17'), 17);
    // Eski etiket: üçüncü parça zaman damgası → sayılmaz.
    expect(PushRegistry.pushIdOf(const {}, tag: 'erdek_duyurular_1764770000000'), isNull);
    expect(PushRegistry.pushIdOf(const {}), isNull);
  });

  test('örnek ayarlarla ağa çıkılmaz', () async {
    final r = PushRegistry(supabaseUrl: 'https://example.supabase.co', apiKey: 'x');
    expect(r.isConfigured, isFalse);
    expect(await r.register(token: 't' * 30, platform: 'ios', topics: const ['duyurular']), isFalse);
  });

  testWidgets('bildirim konuları sayfası: anahtar dokununca açılır', (tester) async {
    await tester.pumpWidget(testApp(const PushTopicsScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Su ve elektrik kesintileri'), findsOneWidget);
    await tester.tap(find.byKey(const Key('push_topic_kesintiler')));
    await tester.pumpAndSettle();
    final c = ProviderScope.containerOf(tester.element(find.byType(PushTopicsScreen)));
    expect(c.read(pushTopicsProvider), {PushTopic.outages});
  });
}
