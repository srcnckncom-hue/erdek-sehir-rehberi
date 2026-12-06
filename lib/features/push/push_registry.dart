import 'dart:convert';

import 'package:dio/dio.dart';

import '../../app/env.dart';

/// Bildirim istatistikleri için Supabase kaydı (supabase/migrations/0015_push_devices.sql).
///
/// Yalnızca iki fonksiyon çağrılır; tablolara doğrudan erişim yok:
/// - `register_push_device`: bu cihazın bildirim anahtarı (FCM token), platformu
///   ve açık konuları. Panel her cihaza ayrı gönderir; Android/iOS sayıları buradan.
/// - `push_receipt`: bildirim telefona geldi ("received") ya da dokunuldu ("opened").
///
/// Kişisel bilgi gönderilmez. Hata olursa sessizce geçilir (bildirim almayı etkilemez).
class PushRegistry {
  PushRegistry({Dio? dio, String supabaseUrl = Env.supabaseUrl, this.apiKey = Env.supabaseAnonKey})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 10),
                receiveTimeout: const Duration(seconds: 10),
                sendTimeout: const Duration(seconds: 10),
              ),
            ),
        _base = supabaseUrl.endsWith('/') ? supabaseUrl.substring(0, supabaseUrl.length - 1) : supabaseUrl;

  final Dio _dio;
  final String _base;
  final String apiKey;

  /// Test/CI derlemelerinde (örnek ayarlar) ağa hiç çıkılmaz.
  bool get isConfigured => _base.startsWith('https://') && apiKey.isNotEmpty && !_base.contains('example.');

  Options get _options => Options(
        headers: {'apikey': apiKey, 'Content-Type': 'application/json'},
        responseType: ResponseType.plain,
      );

  /// Kayıt başarılıysa true.
  Future<bool> register({
    required String token,
    required String platform,
    required Iterable<String> topics,
    String? appVersion,
    String? locale,
  }) async {
    if (!isConfigured) return false;
    try {
      await _dio.post<String>(
        '$_base/rest/v1/rpc/register_push_device',
        data: jsonEncode({
          'p_token': token,
          'p_platform': platform,
          'p_topics': topics.toList(),
          'p_app_version': appVersion,
          'p_locale': locale,
        }),
        options: _options,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  /// [kind]: "received" ya da "opened".
  Future<void> receipt({
    required int pushId,
    required String token,
    required String platform,
    required String kind,
  }) async {
    if (!isConfigured) return;
    try {
      await _dio.post<String>(
        '$_base/rest/v1/rpc/push_receipt',
        data: jsonEncode({'p_push_id': pushId, 'p_token': token, 'p_platform': platform, 'p_kind': kind}),
        options: _options,
      );
    } catch (_) {
      // Sayılamayan kayıt önemli değil.
    }
  }

  /// Panelden gelen bildirimin numarası: data.push_id ya da Android etiketi
  /// `erdek_<konu>_<numara>` (bildirim merkezinden okurken data gelmeyebilir).
  /// Eski etiketlerde üçüncü parça zaman damgasıdır; onlar sayılmaz.
  static int? pushIdOf(Map<String, Object?> data, {String? tag}) {
    final raw = data['push_id'];
    final fromData = switch (raw) {
      final int v => v,
      final String v => int.tryParse(v),
      _ => null,
    };
    if (fromData != null) return fromData;
    if (tag == null || !tag.startsWith('erdek_')) return null;
    final parts = tag.split('_');
    if (parts.length < 3 || parts[2].length > 9) return null;
    return int.tryParse(parts[2]);
  }
}
