import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';

import '../announcements/domain/announcement.dart';

/// Telefona gelen bir bildirim (panelden ya da Firebase konsolundan).
///
/// Uygulama bunları cihazda saklar ve Rehber › Duyurular'da gösterir:
/// - Panelden gönderilenler (data.source = "panel") konusunun kategorisinde,
/// - Firebase konsolundan gönderilenler "Genel" olarak, "Tümü" altında.
class PushMessage {
  const PushMessage({
    required this.id,
    required this.title,
    required this.body,
    required this.sentAt,
    this.category,
  });

  factory PushMessage.fromJson(Map<String, dynamic> json) => PushMessage(
        id: json['id'] as String,
        title: json['title'] as String,
        body: json['body'] as String,
        sentAt: DateTime.parse(json['sentAt'] as String),
        category: json['category'] == null ? null : AnnouncementCategory.fromJson(json['category'] as String),
      );

  /// Bildirim gelen ham alanlardan. Başlık ve metin yoksa (sessiz bildirim) null.
  ///
  /// [data]: FCM data alanları (panel: source, topic, category).
  /// [tag]: Android bildirim etiketi ("erdek_<konu>_<zaman>"); data'ya erişilemeyen
  /// bildirim merkezinden okurken konu buradan bulunur.
  static PushMessage? from({
    required String? title,
    required String? body,
    required DateTime sentAt,
    String? messageId,
    Map<String, Object?> data = const {},
    String? tag,
  }) {
    final t = title?.trim() ?? '';
    final b = body?.trim() ?? '';
    if (t.isEmpty && b.isEmpty) return null;
    final topic = (data['topic'] as String?) ??
        ((tag != null && tag.startsWith('erdek_')) ? tag.substring('erdek_'.length).split('_').first : null);
    final fromPanel = data['source'] == 'panel' || topic != null;
    final category = switch (data['category']) {
      final String c => AnnouncementCategory.fromJson(c),
      _ => fromPanel ? categoryForTopic(topic) : null,
    };
    return PushMessage(
      id: messageId ?? 'h${Object.hash(t, b, sentAt.millisecondsSinceEpoch ~/ 60000)}',
      title: t,
      body: b,
      sentAt: sentAt.toUtc(),
      category: category,
    );
  }

  /// Panel konusu (FCM topic) → duyuru kategorisi.
  static AnnouncementCategory categoryForTopic(String? topic) => switch (topic) {
        'kesintiler' => AnnouncementCategory.outage,
        'etkinlikler' => AnnouncementCategory.event,
        'ulasim' => AnnouncementCategory.transport,
        _ => AnnouncementCategory.general,
      };

  final String id;
  final String title;
  final String body;
  final DateTime sentAt;

  /// Panelden gelenlerde konunun kategorisi; Firebase konsolundan gelenlerde null
  /// (Duyurular "Tümü" ile açılır, kart "Genel" görünür).
  final AnnouncementCategory? category;

  /// Duyurularda bu kadar süre görünür.
  static const visibleFor = Duration(days: 14);

  Announcement toAnnouncement() => Announcement(
        id: 'push_$id',
        category: category ?? AnnouncementCategory.general,
        title: title,
        body: body,
        publishedAt: sentAt,
        endsAt: sentAt.add(visibleFor),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        'body': body,
        'sentAt': sentAt.toIso8601String(),
        if (category != null) 'category': category!.jsonValue,
      };

  /// Aynı bildirim iki yoldan gelebilir (ön planda + bildirim merkezi).
  bool sameAs(PushMessage o) =>
      id == o.id ||
      (title == o.title && body == o.body && sentAt.difference(o.sentAt).abs() < const Duration(minutes: 10));
}

// ─── Saklama ─────────────────────────────────────────────────────────────

abstract interface class PushInboxStore {
  List<PushMessage> load();
  Future<void> save(List<PushMessage> messages);
}

class HivePushInboxStore implements PushInboxStore {
  HivePushInboxStore(this.box);

  static const key = 'push_inbox';

  final Box<String> box;

  @override
  List<PushMessage> load() {
    final raw = box.get(key);
    if (raw == null) return const [];
    try {
      return [
        for (final e in jsonDecode(raw) as List<dynamic>) PushMessage.fromJson(e as Map<String, dynamic>),
      ];
    } on Object {
      return const [];
    }
  }

  @override
  Future<void> save(List<PushMessage> messages) =>
      box.put(key, jsonEncode([for (final m in messages) m.toJson()]));
}

class MemoryPushInboxStore implements PushInboxStore {
  List<PushMessage> messages = const [];

  @override
  List<PushMessage> load() => messages;

  @override
  Future<void> save(List<PushMessage> messages) async => this.messages = messages;
}

/// main() içinde HivePushInboxStore ile override edilir.
final pushInboxStoreProvider = Provider<PushInboxStore>((ref) => MemoryPushInboxStore());

/// Gelen bildirimler (en yeni üstte, en fazla [PushInboxNotifier.maxItems]).
final pushInboxProvider = NotifierProvider<PushInboxNotifier, List<PushMessage>>(PushInboxNotifier.new);

class PushInboxNotifier extends Notifier<List<PushMessage>> {
  static const maxItems = 50;

  @override
  List<PushMessage> build() => ref.watch(pushInboxStoreProvider).load();

  /// Yeni olanları ekler; eklenen varsa true.
  Future<bool> addAll(Iterable<PushMessage> incoming) async {
    final cutoff = DateTime.now().toUtc().subtract(PushMessage.visibleFor);
    final list = [...state];
    var added = false;
    for (final m in incoming) {
      if (m.sentAt.isBefore(cutoff) || list.any(m.sameAs)) continue;
      list.add(m);
      added = true;
    }
    if (!added) return false;
    list.sort((a, b) => b.sentAt.compareTo(a.sentAt));
    final kept = list.where((m) => !m.sentAt.isBefore(cutoff)).take(maxItems).toList();
    state = kept;
    await ref.read(pushInboxStoreProvider).save(kept);
    return true;
  }
}

// ─── Bildirime dokunulunca açılacak yer ─────────────────────────────────

/// Kullanıcı bir bildirime dokundu: Duyurular bu kategoriyle (null = Tümü) açılsın.
class PushOpenRequest {
  const PushOpenRequest(this.category);

  final AnnouncementCategory? category;
}

final pushOpenRequestProvider = NotifierProvider<PushOpenRequestNotifier, PushOpenRequest?>(PushOpenRequestNotifier.new);

class PushOpenRequestNotifier extends Notifier<PushOpenRequest?> {
  @override
  PushOpenRequest? build() => null;

  void open(AnnouncementCategory? category) => state = PushOpenRequest(category);

  void clear() => state = null;
}
