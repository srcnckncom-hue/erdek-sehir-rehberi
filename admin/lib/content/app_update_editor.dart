import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../theme.dart';
import 'content_editor.dart';

/// Uygulama Güncelleme: eski sürümleri "Güncelleme gerekli" ekranıyla kilitler
/// ya da "Yeni sürüm yayında" penceresi gösterir (data/app_config.json).
/// Uygulamadaki karşılığı: lib/features/update/app_update.dart
class AppUpdateEditor extends StatelessWidget {
  const AppUpdateEditor({super.key, required this.api});

  final Api api;

  static final _version = RegExp(r'^\d+(\.\d+){0,2}$');

  static List<int> _parse(String v) => [for (final p in v.split('.')) int.parse(p)];

  static bool _less(String a, String b) {
    final x = _parse(a), y = _parse(b);
    for (var i = 0; i < 3; i++) {
      final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0);
      if (d != 0) return d < 0;
    }
    return false;
  }

  static String? _validate(Map<String, dynamic> data) {
    for (final p in const ['ios', 'android']) {
      final m = (data[p] as Map<String, dynamic>?) ?? const {};
      final lo = (m['minVersion'] as String? ?? '').trim();
      final hi = (m['latestVersion'] as String? ?? '').trim();
      final name = p == 'ios' ? 'iOS' : 'Android';
      for (final v in [lo, hi]) {
        if (v.isNotEmpty && !_version.hasMatch(v)) return '$name: "$v" geçerli bir sürüm değil (ör. 1.2.0).';
      }
      if (lo.isNotEmpty && hi.isNotEmpty && _less(hi, lo)) {
        return '$name: en düşük sürüm ($lo) güncel sürümden ($hi) büyük olamaz.';
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => ContentEditor(
        api: api,
        docId: 'app_config',
        title: 'Uygulama Güncelleme',
        validate: _validate,
        builder: (context, data, changed) => _Body(data: data, changed: changed),
      );
}

class _Body extends StatelessWidget {
  const _Body({required this.data, required this.changed});

  final Map<String, dynamic> data;
  final VoidCallback changed;

  Map<String, dynamic> _platform(String key) => data.putIfAbsent(key, () => <String, dynamic>{}) as Map<String, dynamic>;

  Widget _field(Map<String, dynamic> map, String key, String label, {String? hint, int maxLines = 1, int? maxLength}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          initialValue: (map[key] as String?) ?? '',
          maxLines: maxLines,
          maxLength: maxLength,
          decoration: InputDecoration(labelText: label, hintText: hint, border: const OutlineInputBorder()),
          onChanged: (v) {
            map[key] = v.trim();
            changed();
          },
        ),
      );

  Widget _platformCard(String key, String name, IconData icon) {
    final m = _platform(key);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, size: 20),
                const SizedBox(width: 8),
                Text(name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 16),
            _field(
              m,
              'minVersion',
              'En düşük sürüm (zorunlu)',
              hint: 'Ör. 1.2.0 — bundan eski sürümler uygulamayı kullanamaz',
            ),
            _field(
              m,
              'latestVersion',
              'Güncel sürüm (öneri)',
              hint: 'Ör. 1.3.0 — bundan eski sürümlere "Yeni sürüm yayında" penceresi çıkar',
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              border: Border.all(color: AdminColors.ink),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Text(
              'Sürüm numarasını App Store / Google Play\'deki sürüm adıyla yazın (ör. 1.2.0).\n'
              '• En düşük sürüm: bundan ESKİ sürümü açan herkes "Güncelleme gerekli" ekranını görür; '
              'tek seçenek "Şimdi güncelle" (mağazayı açar). Yeni sürüm mağazada YAYINLANMADAN doldurmayın.\n'
              '• Güncel sürüm: bundan eski sürümlere açılışta bir kez "Yeni sürüm yayında" penceresi çıkar ("Sonra" denebilir).\n'
              '• Boş bırakılan kural uygulanmaz. Kuralı kaldırmak için alanı silip kaydedin.\n'
              'Not: Bu özellik 1.2.0 ve sonraki sürümlerde çalışır; daha eski sürümler bu ekranı tanımaz.',
              style: TextStyle(fontSize: 13, height: 1.5),
            ),
          ),
          _platformCard('ios', 'iPhone (iOS)', Icons.phone_iphone),
          _platformCard('android', 'Android', Icons.android),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Mesaj (isteğe bağlı)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  const Text(
                    'Boş bırakılırsa uygulamadaki hazır metin kullanılır ("Güncelleme gerekli" / "Yeni sürüm yayında").',
                    style: TextStyle(fontSize: 12, color: AdminColors.muted),
                  ),
                  const SizedBox(height: 16),
                  _field(data, 'title', 'Başlık', maxLength: 60),
                  _field(
                    data,
                    'message',
                    'Metin',
                    hint: 'Ör. Yeni sürümde bildirimler daha hızlı geliyor. Lütfen güncelleyin.',
                    maxLines: 3,
                    maxLength: 300,
                  ),
                ],
              ),
            ),
          ),
        ],
      );
}
