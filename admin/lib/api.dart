import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:web/web.dart' as web;

import 'models.dart';

class ApiException implements Exception {
  ApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Supabase REST/Auth/Storage istemcisi (yalnızca publishable anahtar +
/// giriş yapan kullanıcının oturumu; secret anahtar KULLANILMAZ).
class Api {
  Api({required String url, required this.apiKey})
      : base = url.endsWith('/') ? url.substring(0, url.length - 1) : url;

  static const _storageKey = 'erdek_admin_session';
  static const bucket = 'ad-images';

  /// Gezilecek yer fotoğrafları vb. (0003_content_images.sql).
  static const contentBucket = 'content-images';

  final String base;
  final String apiKey;

  String? _accessToken;
  String? _refreshToken;
  DateTime? _expiresAt;
  String? email;

  bool get isConfigured => base.startsWith('https://') && apiKey.isNotEmpty;
  bool get isSignedIn => _refreshToken != null;

  String publicImageUrl(String path) => '$base/storage/v1/object/public/$bucket/$path';

  // ─── Oturum ──────────────────────────────────────────────────────────
  Future<bool> restoreSession() async {
    final saved = web.window.localStorage.getItem(_storageKey);
    if (saved == null) return false;
    try {
      final j = jsonDecode(saved) as Map<String, dynamic>;
      _refreshToken = j['refresh_token'] as String?;
      email = j['email'] as String?;
      if (_refreshToken == null) return false;
      await _refresh();
      return true;
    } catch (_) {
      signOut();
      return false;
    }
  }

  Future<void> signIn(String email, String password) async {
    final res = await http.post(
      Uri.parse('$base/auth/v1/token?grant_type=password'),
      headers: {'apikey': apiKey, 'Content-Type': 'application/json'},
      body: jsonEncode({'email': email, 'password': password}),
    );
    if (res.statusCode != 200) {
      throw ApiException('Giriş başarısız: e-posta veya şifre hatalı.');
    }
    _store(jsonDecode(res.body) as Map<String, dynamic>);
  }

  void signOut() {
    _accessToken = null;
    _refreshToken = null;
    _expiresAt = null;
    email = null;
    web.window.localStorage.removeItem(_storageKey);
  }

  Future<void> _refresh() async {
    final res = await http.post(
      Uri.parse('$base/auth/v1/token?grant_type=refresh_token'),
      headers: {'apikey': apiKey, 'Content-Type': 'application/json'},
      body: jsonEncode({'refresh_token': _refreshToken}),
    );
    if (res.statusCode != 200) {
      signOut();
      throw ApiException('Oturum süresi doldu, tekrar giriş yapın.');
    }
    _store(jsonDecode(res.body) as Map<String, dynamic>);
  }

  void _store(Map<String, dynamic> j) {
    _accessToken = j['access_token'] as String;
    _refreshToken = j['refresh_token'] as String;
    final expiresIn = (j['expires_in'] as num?)?.toInt() ?? 3600;
    _expiresAt = DateTime.now().add(Duration(seconds: expiresIn - 60));
    final user = j['user'] as Map<String, dynamic>?;
    email = (user?['email'] as String?) ?? email;
    web.window.localStorage.setItem(
      _storageKey,
      jsonEncode({'refresh_token': _refreshToken, 'email': email}),
    );
  }

  Future<Map<String, String>> _headers({Map<String, String> extra = const {}}) async {
    if (_refreshToken == null) throw ApiException('Giriş yapılmamış.');
    if (_accessToken == null || _expiresAt == null || DateTime.now().isAfter(_expiresAt!)) {
      await _refresh();
    }
    return {
      'apikey': apiKey,
      'Authorization': 'Bearer $_accessToken',
      'Content-Type': 'application/json',
      ...extra,
    };
  }

  // ─── REST ────────────────────────────────────────────────────────────
  Future<List<dynamic>> _get(String pathAndQuery) async {
    final res = await http.get(Uri.parse('$base/rest/v1/$pathAndQuery'), headers: await _headers());
    _check(res);
    return jsonDecode(res.body) as List<dynamic>;
  }

  void _check(http.Response res) {
    if (res.statusCode >= 200 && res.statusCode < 300) return;
    var message = 'Sunucu hatası (${res.statusCode})';
    try {
      final j = jsonDecode(res.body) as Map<String, dynamic>;
      message = (j['message'] ?? j['error_description'] ?? j['error'] ?? message).toString();
    } catch (_) {
      // gövde JSON değil
    }
    if (res.statusCode == 401 || res.statusCode == 403) {
      message = 'Yetki yok: $message';
    }
    throw ApiException(message);
  }

  Future<bool> isAdmin() async => (await _get('admins?select=user_id')).isNotEmpty;

  // Reklam işlemleri RPC ile: adresinde "/ads?" geçen istekleri tarayıcıdaki
  // reklam engelleyiciler kesiyor (ERR_BLOCKED_BY_CLIENT). supabase/migrations/0014.
  Future<Object?> _rpc(String name, [Map<String, dynamic> body = const {}]) async {
    final res = await http.post(
      Uri.parse('$base/rest/v1/rpc/$name'),
      headers: await _headers(),
      body: jsonEncode(body),
    );
    _check(res);
    return res.body.isEmpty ? null : jsonDecode(res.body);
  }

  Future<List<AdSlotInfo>> slots() async => [
        for (final j in (await _rpc('admin_promo_slots') as List<dynamic>? ?? const []))
          AdSlotInfo.fromJson(j as Map<String, dynamic>),
      ];

  Future<List<AdItem>> ads() async => [
        for (final j in (await _rpc('admin_promo_list') as List<dynamic>? ?? const []))
          AdItem.fromJson(j as Map<String, dynamic>),
      ];

  /// Son [days] günün sayaçları.
  Future<List<AdStat>> stats({String? adId, int days = 30}) async {
    final from = DateTime.now().toUtc().subtract(Duration(days: days));
    final day = '${from.year}-${from.month.toString().padLeft(2, '0')}-${from.day.toString().padLeft(2, '0')}';
    return [
      for (final j in (await _rpc('admin_promo_stats', {'p_from': day, 'p_ad_id': adId}) as List<dynamic>? ?? const []))
        AdStat.fromJson(j as Map<String, dynamic>),
    ];
  }

  /// Yeni reklam ya da güncelleme; reklam id'sini döndürür.
  Future<String> saveAd({String? id, required Map<String, dynamic> fields, required List<String> slotIds}) async {
    final result = await _rpc('admin_promo_save', {'p_id': id, 'p_fields': fields, 'p_slots': slotIds});
    return result as String;
  }

  Future<void> deleteAd(AdItem ad) async {
    await _rpc('admin_promo_delete', {'p_id': ad.id});
    // Görsel silinemese de reklam silinmiş olur.
    try {
      await http.delete(
        Uri.parse('$base/storage/v1/object/$bucket/${ad.imagePath}'),
        headers: await _headers(),
      );
    } catch (_) {
      // önemli değil
    }
  }

  // ─── İçerik belgeleri (content_docs) ─────────────────────────────────
  /// Panelden kaydedilmiş belge; yoksa null.
  Future<Map<String, dynamic>?> getContent(String id) async {
    final rows = await _get('content_docs?select=doc&id=eq.$id');
    if (rows.isEmpty) return null;
    return (rows.first as Map<String, dynamic>)['doc'] as Map<String, dynamic>;
  }

  /// GitHub Pages'te yayınlanan kopya (panel ilk kez açıldığında başlangıç).
  Future<Map<String, dynamic>> getPublishedCopy(String id) async {
    final res = await http.get(Uri.base.resolve('../data/$id.json'));
    if (res.statusCode != 200) throw ApiException('Yayındaki kopya okunamadı ($id).');
    return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
  }

  Future<void> saveContent(String id, Map<String, dynamic> doc) async {
    final res = await http.post(
      Uri.parse('$base/rest/v1/content_docs?on_conflict=id'),
      headers: await _headers(extra: {'Prefer': 'resolution=merge-duplicates'}),
      body: jsonEncode({'id': id, 'doc': doc}),
    );
    _check(res);
  }

  // ─── Bildirim (send-push Edge Function) ──────────────────────────────
  /// Seçilen konuyu açan herkese anlık bildirim gönderir. Sonuçta Android/iOS
  /// için gönderilen ve başarısız sayıları döner (0015_push_devices.sql).
  /// [legacy]: eski uygulama sürümlerine (kendini kaydetmemiş cihazlar) de gönder.
  Future<PushSendResult> sendPush({
    required String title,
    required String body,
    String topic = 'duyurular',
    bool legacy = true,
  }) async {
    final res = await http.post(
      Uri.parse('$base/functions/v1/send-push'),
      headers: await _headers(),
      body: jsonEncode({'title': title, 'body': body, 'topic': topic, 'legacy': legacy}),
    );
    if (res.statusCode == 404) {
      throw ApiException('send-push fonksiyonu kurulmamış (docs/BILDIRIM_GONDER.md).');
    }
    Map<String, dynamic> j = const {};
    try {
      j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      // gövde JSON değil
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw ApiException((j['error'] ?? j['message'] ?? 'Gönderilemedi (${res.statusCode})').toString());
    }
    return PushSendResult.fromJson(j);
  }

  /// Son gönderilen bildirimler (yeniden eskiye), Android/iOS sayılarıyla.
  /// 0015 çalıştırılmamışsa eski tablodan (sayısız) okur.
  Future<List<Map<String, dynamic>>> pushLog({int limit = 20}) async {
    try {
      return [
        for (final row in (await _rpc('admin_push_list', {'p_limit': limit}) as List<dynamic>? ?? const []))
          row as Map<String, dynamic>,
      ];
    } on ApiException {
      return [
        for (final row in await _get('push_log?select=*&order=sent_at.desc&limit=$limit')) row as Map<String, dynamic>,
      ];
    }
  }

  /// Konuyu açık tutan kayıtlı cihaz sayısı ({android, ios}); bilinmiyorsa null.
  Future<Map<String, int>?> pushAudience(String topic) async {
    try {
      final j = await _rpc('admin_push_audience', {'p_topic': topic}) as Map<String, dynamic>?;
      if (j == null) return null;
      return {'android': (j['android'] as num?)?.toInt() ?? 0, 'ios': (j['ios'] as num?)?.toInt() ?? 0};
    } on ApiException {
      return null;
    }
  }

  /// Genel Bakış: cihazlar, konular, son 14 gün (admin_push_overview).
  Future<Map<String, dynamic>> pushOverview() async =>
      await _rpc('admin_push_overview') as Map<String, dynamic>? ?? const {};

  // ─── Storage ─────────────────────────────────────────────────────────
  /// Görseli yükler, kovadaki yolunu döndürür.
  Future<String> uploadImage(Uint8List bytes, {required String contentType}) async {
    final path = 'ad_${DateTime.now().millisecondsSinceEpoch}.${_ext(contentType)}';
    final headers = await _headers(extra: {'Content-Type': contentType, 'x-upsert': 'false'});
    final res = await http.post(Uri.parse('$base/storage/v1/object/$bucket/$path'), headers: headers, body: bytes);
    _check(res);
    return path;
  }

  static String _ext(String contentType) => switch (contentType) {
        'image/png' => 'png',
        'image/webp' => 'webp',
        _ => 'jpg',
      };

  /// İçerik fotoğrafını [folder] altına yükler; herkese açık ADRESİNİ döndürür
  /// (belgeye bu adres yazılır, uygulama doğrudan okur).
  Future<String> uploadContentImage(
    Uint8List bytes, {
    required String contentType,
    required String folder,
  }) async {
    final path = '$folder/${DateTime.now().millisecondsSinceEpoch}.${_ext(contentType)}';
    final headers = await _headers(extra: {'Content-Type': contentType, 'x-upsert': 'false'});
    final res = await http.post(
      Uri.parse('$base/storage/v1/object/$contentBucket/$path'),
      headers: headers,
      body: bytes,
    );
    _check(res);
    return '$base/storage/v1/object/public/$contentBucket/$path';
  }
}
