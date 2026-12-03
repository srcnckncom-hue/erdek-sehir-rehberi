import 'package:erdek_rehberi/features/announcements/domain/announcement.dart';
import 'package:erdek_rehberi/features/push/push_inbox.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final sent = DateTime.now().toUtc().subtract(const Duration(hours: 1));

  group('bildirim → duyuru', () {
    test('panelden gelen konunun kategorisinde', () {
      final m = PushMessage.from(
        title: 'Su kesintisi',
        body: 'Yalı Mah. 10:00–14:00',
        sentAt: sent,
        messageId: '1',
        data: {'source': 'panel', 'topic': 'kesintiler'},
      )!;
      expect(m.category, AnnouncementCategory.outage);
      expect(m.toAnnouncement().category, AnnouncementCategory.outage);
      expect(m.toAnnouncement().id, 'push_1');
    });

    test('ulaşım konusu → Ulaşım kategorisi', () {
      final m = PushMessage.from(title: 'Feribot iptal', body: 'Fırtına', sentAt: sent, data: {'topic': 'ulasim'})!;
      expect(m.category, AnnouncementCategory.transport);
    });

    test('Android bildirim etiketinden konu', () {
      final m = PushMessage.from(title: 'Konser', body: 'Cumartesi', sentAt: sent, tag: 'erdek_etkinlikler_1764750000000')!;
      expect(m.category, AnnouncementCategory.event);
    });

    test('Firebase konsolundan gelen: kategori yok (Tümü), kart Genel', () {
      final m = PushMessage.from(title: 'Merhaba', body: 'Yeni sürüm', sentAt: sent, tag: 'FCM-Notification:12')!;
      expect(m.category, isNull);
      expect(m.toAnnouncement().category, AnnouncementCategory.general);
    });

    test('başlık ve metin yoksa kaydedilmez', () {
      expect(PushMessage.from(title: ' ', body: null, sentAt: sent), isNull);
    });

    test('14 gün sonra duyurulardan düşer', () {
      final a = PushMessage.from(title: 'a', body: 'b', sentAt: sent)!.toAnnouncement();
      expect(a.isActiveAt(sent.add(const Duration(days: 13))), isTrue);
      expect(a.isActiveAt(sent.add(const Duration(days: 15))), isFalse);
    });
  });

  group('gelen kutusu', () {
    ProviderContainer container(MemoryPushInboxStore store) {
      final c = ProviderContainer(overrides: [pushInboxStoreProvider.overrideWithValue(store)]);
      addTearDown(c.dispose);
      return c;
    }

    test('aynı bildirim iki yoldan gelirse bir kez kaydedilir; kalıcı', () async {
      final store = MemoryPushInboxStore();
      final c = container(store);
      final a = PushMessage.from(title: 'Duyuru', body: 'Metin', sentAt: sent, messageId: 'x')!;
      // Bildirim merkezinden (farklı kimlik, aynı içerik, yakın zaman)
      final b = PushMessage.from(title: 'Duyuru', body: 'Metin', sentAt: sent.add(const Duration(seconds: 3)), messageId: 'y')!;
      expect(await c.read(pushInboxProvider.notifier).addAll([a]), isTrue);
      expect(await c.read(pushInboxProvider.notifier).addAll([b, a]), isFalse);
      expect(c.read(pushInboxProvider), hasLength(1));
      expect(store.messages, hasLength(1));
    });

    test('eski (14 günden) bildirim eklenmez; en yeni üstte', () async {
      final c = container(MemoryPushInboxStore());
      final old = PushMessage.from(title: 'eski', body: 'x', sentAt: sent.subtract(const Duration(days: 20)))!;
      final n1 = PushMessage.from(title: 'bir', body: 'x', sentAt: sent.subtract(const Duration(hours: 2)))!;
      final n2 = PushMessage.from(title: 'iki', body: 'x', sentAt: sent)!;
      await c.read(pushInboxProvider.notifier).addAll([old, n1, n2]);
      expect(c.read(pushInboxProvider).map((m) => m.title), ['iki', 'bir']);
    });

    test('JSON ile saklanıp geri okunur', () {
      final m = PushMessage.from(title: 't', body: 'b', sentAt: sent, messageId: 'k', data: {'topic': 'kesintiler'})!;
      final back = PushMessage.fromJson(m.toJson());
      expect(back.id, 'k');
      expect(back.category, AnnouncementCategory.outage);
      expect(back.sentAt, m.sentAt);
    });
  });
}
