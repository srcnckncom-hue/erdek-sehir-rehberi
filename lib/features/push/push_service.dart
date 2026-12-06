import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';

import '../../core/platform/device.dart';
import '../../app/firebase_config.dart';
import 'push_inbox.dart';
import 'push_registry.dart';

/// Panelden gönderilen bildirimlerin konuları (FCM topic). Kullanıcı her birini
/// Ayarlar › Bildirim konuları'ndan ayrı ayrı açar. Konu adları panel ve
/// supabase/functions/send-push ile AYNI olmalı.
enum PushTopic {
  /// Eski sürümlerdeki "Önemli duyurular" (aboneler korunur).
  general('duyurular'),
  outages('kesintiler'),
  transport('ulasim'),
  events('etkinlikler');

  const PushTopic(this.topic);

  final String topic;
}

/// Firebase Cloud Messaging konu abonelikleri.
///
/// Kullanıcı açmadıkça Firebase hiçbir kimlik/anahtar üretmez
/// (Info.plist: FirebaseMessagingAutoInitEnabled = false).
abstract interface class PushService {
  /// Açarken iOS bildirim izni istenir; izin yoksa false döner.
  Future<bool> setTopic(PushTopic topic, bool on);
}

/// Gelen bildirim; [opened] = kullanıcı bildirime dokunarak uygulamayı açtı.
class IncomingPush {
  const IncomingPush(this.message, {required this.opened});

  final PushMessage message;
  final bool opened;
}

/// Gelen bildirimleri dinleme (Duyurular'a kaydetmek, dokununca açmak için).
abstract interface class PushEvents {
  /// Uygulama açıkken gelenler (opened: false) ve arka plandan dokunulanlar (opened: true).
  Stream<IncomingPush> incoming();

  /// Uygulama kapalıyken bildirime dokunularak açıldıysa o bildirim.
  Future<IncomingPush?> initialMessage();
}

/// Cihaz kaydı ve "ulaştı / açıldı" bildirimi (panel istatistikleri).
abstract interface class PushDeviceSync {
  /// Açık konuları sunucuya bildirir (cihaz başına gönderim için). Kayıt
  /// yapılamazsa eski yönteme (FCM konu aboneliği) döner. Hata fırlatmaz.
  Future<void> sync(Set<PushTopic> topics);

  /// Bildirim izni şu an verilmiş mi (sormadan).
  Future<bool> permissionGranted();

  /// Panelden gelen bir bildirim telefona geldi ([opened] = dokunuldu).
  Future<void> report({required Map<String, Object?> data, String? tag, required bool opened});
}

class FirebasePushService implements PushService, PushEvents, PushDeviceSync {
  FirebasePushService._(this._registry, this._appVersion, this._locale);

  /// Firebase ayarı yoksa (config/GoogleService-Info.plist eklenmemişse)
  /// null döner; uygulama bildirimsiz çalışmaya devam eder.
  ///
  /// [appVersion] ve [locale] cihaz kaydına yazılır (sürüm dağılımı için).
  static Future<FirebasePushService?> initialize({
    PushRegistry? registry,
    Future<String?> Function()? appVersion,
    String? Function()? locale,
  }) async {
    final options = FirebaseConfig.options;
    if (options == null) return null;
    try {
      await Firebase.initializeApp(options: options);
      await FirebaseMessaging.instance.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );
      // Uygulama arka plandayken gelen bildirimler için "ulaştı" kaydı.
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
      final service = FirebasePushService._(registry ?? PushRegistry(), appVersion, locale);
      // Anahtar yenilenince (uygulama yeniden kuruldu, Firebase değiştirdi) kaydı tazele.
      // getToken/onTokenRefresh firebase_messaging 17'de "eskimiş" işaretli; yerine
      // gelen register()/onRegistered Firebase Installation ID döndürüyor ve FCM
      // HTTP v1 "token" hedefiyle kullanılamıyor. send-push token'a gönderdiği için
      // (çalışmaya devam eden) eski API bilerek kullanılıyor.
      // ignore: deprecated_member_use
      FirebaseMessaging.instance.onTokenRefresh.listen((token) {
        service._token = token;
        final last = service._lastTopics;
        if (last != null) unawaited(service.sync(last));
      });
      return service;
    } on Exception catch (e) {
      debugPrint('Firebase başlatılamadı: $e');
      return null;
    }
  }

  final PushRegistry _registry;
  final Future<String?> Function()? _appVersion;
  final String? Function()? _locale;

  FirebaseMessaging get _messaging => FirebaseMessaging.instance;

  static String get _platform => isAndroidDevice ? 'android' : 'ios';

  String? _token;
  Set<PushTopic>? _lastTopics;
  Set<PushTopic>? _wanted;
  Future<void>? _running;

  static IncomingPush? _convert(RemoteMessage m, {required bool opened}) {
    final message = PushMessage.from(
      title: m.notification?.title,
      body: m.notification?.body,
      sentAt: m.sentTime ?? DateTime.now(),
      messageId: m.messageId,
      data: Map<String, Object?>.from(m.data),
    );
    return message == null ? null : IncomingPush(message, opened: opened);
  }

  @override
  Stream<IncomingPush> incoming() {
    final foreground = FirebaseMessaging.onMessage.map((m) {
      unawaited(report(data: Map<String, Object?>.from(m.data), opened: false));
      return _convert(m, opened: false);
    });
    final opened = FirebaseMessaging.onMessageOpenedApp.map((m) {
      unawaited(report(data: Map<String, Object?>.from(m.data), opened: true));
      return _convert(m, opened: true);
    });
    final controller = StreamController<IncomingPush>.broadcast();
    final subs = <StreamSubscription<IncomingPush?>>[];
    controller
      ..onListen = () {
        for (final s in [foreground, opened]) {
          subs.add(s.listen((e) {
            if (e != null) controller.add(e);
          }));
        }
      }
      ..onCancel = () async {
        for (final s in subs) {
          await s.cancel();
        }
        subs.clear();
      };
    return controller.stream;
  }

  @override
  Future<IncomingPush?> initialMessage() async {
    try {
      final m = await _messaging.getInitialMessage();
      if (m == null) return null;
      unawaited(report(data: Map<String, Object?>.from(m.data), opened: true));
      return _convert(m, opened: true);
    } on Exception {
      return null;
    }
  }

  /// Açarken bildirim izni istenir; izin yoksa false. İzin VARSA true döner —
  /// asıl kayıt [sync] ile yapılır. (Eskiden iOS'ta APNs anahtarı 5 sn içinde
  /// gelmezse abonelik hatası "izin yok" sayılıp konu kalıcı olarak kapanıyordu.)
  @override
  Future<bool> setTopic(PushTopic topic, bool on) async {
    try {
      if (!on) {
        // Eski yöntemle abone olunmuşsa çık (kayıtlı cihazda sync konuları zaten düşürür).
        unawaited(_quiet(() => _messaging.unsubscribeFromTopic(topic.topic)));
        return true;
      }
      final settings = await _messaging.requestPermission();
      final allowed = settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional;
      if (!allowed) return false;
      await _messaging.setAutoInitEnabled(true);
      return true;
    } on Exception catch (e) {
      debugPrint('Bildirim izni alınamadı: $e');
      return false;
    }
  }

  @override
  Future<bool> permissionGranted() async {
    try {
      final s = await _messaging.getNotificationSettings();
      return s.authorizationStatus == AuthorizationStatus.authorized ||
          s.authorizationStatus == AuthorizationStatus.provisional;
    } on Exception {
      return false;
    }
  }

  /// Üst üste gelen çağrılar sırayla ve en son istenen konularla çalışır.
  @override
  Future<void> sync(Set<PushTopic> topics) {
    _wanted = {...topics};
    return _running ??= _drain();
  }

  Future<void> _drain() async {
    try {
      while (_wanted != null) {
        final topics = _wanted!;
        _wanted = null;
        await _syncOnce(topics);
      }
    } finally {
      _running = null;
    }
  }

  Future<void> _syncOnce(Set<PushTopic> topics) async {
    try {
      _lastTopics = topics;
      final allowed = await permissionGranted();
      // İzin kapatıldıysa sunucuya "konu yok" bildirilir (sayılarda görünmesin).
      final effective = allowed ? topics : <PushTopic>{};
      if (allowed) await _messaging.setAutoInitEnabled(true);
      final token = await _deviceToken(waitForApns: allowed);
      final version = _appVersion;
      final registered = token != null &&
          await _registry.register(
            token: token,
            platform: _platform,
            topics: effective.map((t) => t.topic),
            appVersion: version == null ? null : await _quietValue(version),
            locale: _locale?.call(),
          );
      if (registered) {
        // Yeni yöntem: panel bu cihaza doğrudan gönderir. Konu aboneliğinden
        // çık ki aynı bildirim eski yoldan ikinci kez gelmesin.
        for (final t in PushTopic.values) {
          await _quiet(() => _messaging.unsubscribeFromTopic(t.topic));
        }
      } else if (allowed) {
        // Sunucuya ulaşılamadı: eski yöntem (konu aboneliği) ile devam.
        for (final t in PushTopic.values) {
          await _quiet(
            () => topics.contains(t) ? _messaging.subscribeToTopic(t.topic) : _messaging.unsubscribeFromTopic(t.topic),
          );
        }
      }
    } on Exception catch (e) {
      debugPrint('Bildirim kaydı güncellenemedi: $e');
    }
  }

  /// FCM anahtarı. iOS'ta önce APNs anahtarı gelmeli; ilk açılışta birkaç
  /// saniye sürebilir (en fazla ~20 sn beklenir; gelmezse bir sonraki açılışta).
  Future<String?> _deviceToken({bool waitForApns = true}) async {
    if (_token != null) return _token;
    try {
      if (!isAndroidDevice) {
        for (var i = 0; i < (waitForApns ? 40 : 1) && await _messaging.getAPNSToken() == null; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 500));
        }
        if (await _messaging.getAPNSToken() == null) return null;
      }
      // ignore: deprecated_member_use
      return _token = await _messaging.getToken();
    } on Exception catch (e) {
      debugPrint('Bildirim anahtarı alınamadı: $e');
      return null;
    }
  }

  @override
  Future<void> report({required Map<String, Object?> data, String? tag, required bool opened}) async {
    final pushId = PushRegistry.pushIdOf(data, tag: tag);
    if (pushId == null) return;
    final token = await _deviceToken(waitForApns: false);
    if (token == null) return;
    await _registry.receipt(
      pushId: pushId,
      token: token,
      platform: _platform,
      kind: opened ? 'opened' : 'received',
    );
  }

  static Future<void> _quiet(Future<void> Function() f) async {
    try {
      await f();
    } on Exception {
      // önemli değil
    }
  }

  static Future<T?> _quietValue<T>(Future<T?> Function() f) async {
    try {
      return await f();
    } on Exception {
      return null;
    }
  }
}

/// Uygulama arka plandayken (Android; iOS'ta uygulama askıdaysa) gelen
/// bildirim için "ulaştı" kaydı. Ayrı bir isolate'te çalışır.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  final pushId = PushRegistry.pushIdOf(Map<String, Object?>.from(message.data));
  final options = FirebaseConfig.options;
  if (pushId == null || options == null) return;
  try {
    if (Firebase.apps.isEmpty) await Firebase.initializeApp(options: options);
    // ignore: deprecated_member_use
    final token = await FirebaseMessaging.instance.getToken();
    if (token == null) return;
    await PushRegistry().receipt(
      pushId: pushId,
      token: token,
      platform: isAndroidDevice ? 'android' : 'ios',
      kind: 'received',
    );
  } on Exception {
    // Sayılamayan kayıt önemli değil.
  }
}

/// Testler / Firebase ayarlı değilken.
class NoopPushService implements PushService {
  final calls = <(PushTopic, bool)>[];

  @override
  Future<bool> setTopic(PushTopic topic, bool on) async {
    calls.add((topic, on));
    return true;
  }
}

class NoopPushDeviceSync implements PushDeviceSync {
  final synced = <Set<PushTopic>>[];
  final reports = <(Map<String, Object?>, bool)>[];
  bool granted = false;

  @override
  Future<void> sync(Set<PushTopic> topics) async => synced.add({...topics});

  @override
  Future<bool> permissionGranted() async => granted;

  @override
  Future<void> report({required Map<String, Object?> data, String? tag, required bool opened}) async =>
      reports.add((data, opened));
}

class NoopPushEvents implements PushEvents {
  @override
  Stream<IncomingPush> incoming() => const Stream.empty();

  @override
  Future<IncomingPush?> initialMessage() async => null;
}

/// main() içinde FirebasePushService ile override edilir (ayarlıysa).
final pushEventsProvider = Provider<PushEvents>((ref) => NoopPushEvents());

/// main() içinde FirebasePushService ile override edilir (ayarlıysa).
final pushServiceProvider = Provider<PushService>((ref) => NoopPushService());

/// main() içinde FirebasePushService ile override edilir (ayarlıysa).
final pushDeviceSyncProvider = Provider<PushDeviceSync>((ref) => NoopPushDeviceSync());

/// Firebase ayarlı mı (Ayarlar'da bildirim konularını göstermek için).
final pushAvailableProvider = Provider<bool>((ref) => false);

// ─── Tercih (cihazda) ───────────────────────────────────────────────────

abstract interface class PushPrefsStore {
  /// Kayıt yoksa null.
  bool? read(PushTopic topic);
  Future<void> write(PushTopic topic, bool on);

  /// İlk açılış hatasının onarımı (r52) yapıldı mı.
  bool get repairDone;
  Future<void> markRepairDone();
}

class HivePushPrefsStore implements PushPrefsStore {
  HivePushPrefsStore(this.box);

  /// "Önemli duyurular" eski anahtarıyla aynı (güncellemede kaybolmasın).
  static String keyFor(PushTopic topic) =>
      topic == PushTopic.general ? 'push_announcements' : 'push_topic_${topic.topic}';

  final Box<String> box;

  @override
  bool? read(PushTopic topic) => switch (box.get(keyFor(topic))) {
        'true' => true,
        'false' => false,
        _ => null,
      };

  @override
  Future<void> write(PushTopic topic, bool on) => box.put(keyFor(topic), '$on');

  static const repairKey = 'push_repair_r52';

  @override
  bool get repairDone => box.get(repairKey) == 'true';

  @override
  Future<void> markRepairDone() => box.put(repairKey, 'true');
}

class MemoryPushPrefsStore implements PushPrefsStore {
  final values = <PushTopic, bool>{};

  @override
  bool? read(PushTopic topic) => values[topic];

  @override
  Future<void> write(PushTopic topic, bool on) async => values[topic] = on;

  @override
  bool repairDone = false;

  @override
  Future<void> markRepairDone() async => repairDone = true;
}

final pushPrefsStoreProvider = Provider<PushPrefsStore>((ref) => MemoryPushPrefsStore());

/// Açık bildirim konuları.
///
/// Eski sürümde "Önemli duyurular"ı açmış kullanıcıda yeni konular (henüz
/// seçim yapmadıysa) açık sayılır; açılışta [PushTopicsNotifier.refresh] abone eder.
final pushTopicsProvider = NotifierProvider<PushTopicsNotifier, Set<PushTopic>>(PushTopicsNotifier.new);

class PushTopicsNotifier extends Notifier<Set<PushTopic>> {
  @override
  Set<PushTopic> build() {
    final store = ref.watch(pushPrefsStoreProvider);
    final general = store.read(PushTopic.general) ?? false;
    return {
      for (final t in PushTopic.values)
        if (store.read(t) ?? (t != PushTopic.general && general)) t,
    };
  }

  /// İzin verilmezse false döner ve kapalı kalır.
  Future<bool> setEnabled(PushTopic topic, bool on) async {
    final ok = await ref.read(pushServiceProvider).setTopic(topic, on);
    final value = on && ok;
    state = {...state.where((t) => t != topic), if (value) topic};
    await ref.read(pushPrefsStoreProvider).write(topic, value);
    // Sunucudaki cihaz kaydını güncelle (arka planda; iOS'ta birkaç saniye sürebilir).
    unawaited(ref.read(pushDeviceSyncProvider).sync(state));
    return ok;
  }

  /// Kullanıcı hiçbir konu için seçim yapmamış mı (ilk kurulum).
  bool get undecided {
    final store = ref.read(pushPrefsStoreProvider);
    return PushTopic.values.every((t) => store.read(t) == null);
  }

  /// İlk kurulumda: bildirim izni penceresi çıkar, izin verilirse tüm konular
  /// açılır. Kullanıcı daha önce bir seçim yaptıysa (ör. tanıtımda kapattıysa)
  /// dokunulmaz. İzin verilmezse konular kapalı kaydedilir; Ayarlar'dan açılabilir.
  Future<void> enableAllOnFirstRun() async {
    if (!undecided) return;
    for (final t in PushTopic.values) {
      if (!await setEnabled(t, true)) {
        for (final rest in PushTopic.values) {
          if (ref.read(pushPrefsStoreProvider).read(rest) == null) {
            await ref.read(pushPrefsStoreProvider).write(rest, false);
          }
        }
        return;
      }
    }
  }

  /// Açılışta: açık konulara aboneliği tazele (yeni cihaz anahtarı, yeni konu).
  /// İzin penceresi yalnızca daha önce izin verilmişse sessizce geçer.
  Future<void> refresh() async {
    final store = ref.read(pushPrefsStoreProvider);
    await _repairFirstRun(store);
    for (final t in state) {
      final ok = await ref.read(pushServiceProvider).setTopic(t, true);
      if (ok && store.read(t) == null) await store.write(t, true);
    }
    await ref.read(pushDeviceSyncProvider).sync(state);
  }

  /// r52 onarımı (bir kez): eski sürümde iOS'ta ilk açılışta APNs anahtarı geç
  /// gelince abonelik hatası "izin yok" sayılıyor ve TÜM konular kapalı
  /// kaydediliyordu — kullanıcı izin verdiği hâlde hiç bildirim almıyordu.
  /// Bildirim izni VERİLMİŞ ve dört konunun dördü de kapalıysa hepsi açılır.
  Future<void> _repairFirstRun(PushPrefsStore store) async {
    if (store.repairDone) return;
    final allOff = PushTopic.values.every((t) => store.read(t) == false);
    if (allOff && await ref.read(pushDeviceSyncProvider).permissionGranted()) {
      for (final t in PushTopic.values) {
        await store.write(t, true);
      }
      state = {...PushTopic.values};
    }
    await store.markRepairDone();
  }
}
