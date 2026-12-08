import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/stats.dart';

/// Bildirim konuları (FCM topic) → paneldeki adı. Uygulamadaki PushTopic ve
/// supabase/functions/send-push içindeki TOPICS ile AYNI olmalı.
const pushTopics = {
  'duyurular': 'Önemli duyurular',
  'kesintiler': 'Su ve elektrik kesintileri',
  'ulasim': 'Ulaşım (feribot/otobüs)',
  'etkinlikler': 'Etkinlikler',
};

/// Duyuru türüne uygun bildirim konusu.
String pushTopicForCategory(String? category) => switch (category) {
      'kesinti' => 'kesintiler',
      'etkinlik' || 'pazar' => 'etkinlikler',
      'ulasim' => 'ulasim',
      _ => 'duyurular',
    };

/// Önizleme + kaç cihaza gideceği + onay; onaylanırsa gönderir ve sonucu
/// (Android/iOS sayıları) gösterir. Gönderildiyse true.
/// Duyurular ve Kesintiler sayfalarından da (hazır başlık/metinle) çağrılır.
Future<bool> confirmAndSendPush(
  BuildContext context,
  Api api, {
  required String title,
  required String body,
  String topic = 'duyurular',
  bool legacy = true,
}) async {
  final audience = api.pushAudience(topic);
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Bildirim gönderilsin mi?'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Uygulamada "${pushTopics[topic] ?? topic}" konusunu açan herkesin telefonuna şimdi gidecek. '
              'Gönderildikten sonra geri alınamaz.',
              style: const TextStyle(color: AdminColors.muted),
            ),
            const SizedBox(height: 16),
            PushPreview(title: title, body: body),
            const SizedBox(height: 16),
            FutureBuilder<Map<String, int>?>(
              future: audience,
              builder: (context, snap) {
                final a = snap.data;
                if (snap.connectionState != ConnectionState.done) {
                  return const LinearProgressIndicator(minHeight: 2);
                }
                if (a == null) {
                  return const Text(
                    'Kayıtlı cihaz sayısı bilinmiyor (0015_push_devices.sql çalıştırılmamış).',
                    style: TextStyle(fontSize: 12, color: AdminColors.muted),
                  );
                }
                return Row(
                  children: [
                    Expanded(child: MiniStat(label: 'Android', value: '${a['android']}', icon: Icons.android)),
                    const SizedBox(width: 8),
                    Expanded(child: MiniStat(label: 'iOS', value: '${a['ios']}', icon: Icons.phone_iphone)),
                    if (legacy) ...[
                      const SizedBox(width: 8),
                      const Expanded(child: MiniStat(label: 'Eski sürümler', value: '+', icon: Icons.history)),
                    ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Vazgeç')),
        FilledButton.icon(
          onPressed: () => Navigator.pop(context, true),
          icon: const Icon(Icons.send, size: 18),
          label: const Text('Gönder'),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return false;

  final messenger = ScaffoldMessenger.of(context);
  try {
    final result = await api.sendPush(title: title, body: body, topic: topic, legacy: legacy);
    if (context.mounted) {
      await showDialog<void>(context: context, builder: (_) => _SendResultDialog(result: result));
    }
    return true;
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('Bildirim gönderilemedi: $e')));
    return false;
  }
}

class _SendResultDialog extends StatelessWidget {
  const _SendResultDialog({required this.result});

  final PushSendResult result;

  @override
  Widget build(BuildContext context) {
    final r = result;
    final total = r.targetAndroid + r.targetIos;
    return AlertDialog(
      icon: const Icon(Icons.check_circle, color: AdminColors.success, size: 36),
      title: const Text('Bildirim gönderildi'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: MiniStat(
                    label: 'Android',
                    value: '${r.sentAndroid}',
                    caption: '${r.targetAndroid} cihazdan${r.failedAndroid > 0 ? ' · ${r.failedAndroid} hata' : ''}',
                    icon: Icons.android,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: MiniStat(
                    label: 'iOS',
                    value: '${r.sentIos}',
                    caption: '${r.targetIos} cihazdan${r.failedIos > 0 ? ' · ${r.failedIos} hata' : ''}',
                    icon: Icons.phone_iphone,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              [
                if (total == 0) 'Henüz kendini kaydetmiş (yeni sürüm) cihaz yok.',
                if (r.legacy == true) 'Eski uygulama sürümlerine de gönderildi (sayısı bilinmez).',
                if (r.legacy == false) 'Eski sürümlere gönderim BAŞARISIZ.',
                if (r.removed > 0) '${r.removed} cihaz uygulamayı silmiş; listeden çıkarıldı.',
                if (r.warning != null) '⚠ ${r.warning}',
                'Ulaşan ve açılan sayıları birkaç dakika içinde "Son gönderilenler"de görünür.',
              ].join('\n'),
              style: const TextStyle(fontSize: 13, color: AdminColors.muted, height: 1.5),
            ),
          ],
        ),
      ),
      actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Tamam'))],
    );
  }
}

/// iPhone kilit ekranı bildirimine benzeyen önizleme.
class PushPreview extends StatelessWidget {
  const PushPreview({super.key, required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AdminColors.faint,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AdminColors.border),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Container(
                width: 36,
                height: 36,
                color: Colors.white,
                padding: const EdgeInsets.all(3),
                child: Image.asset('assets/logo_emblem.png'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Expanded(
                        child: Text(
                          'ERDEK REHBERİ',
                          style: TextStyle(fontSize: 11, color: AdminColors.muted, letterSpacing: 0.5),
                        ),
                      ),
                      Text('şimdi', style: TextStyle(fontSize: 11, color: AdminColors.muted)),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    title.isEmpty ? 'Başlık' : title,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: AdminColors.ink),
                  ),
                  Text(
                    body.isEmpty ? 'Bildirim metni' : body,
                    style: const TextStyle(fontSize: 13, color: AdminColors.ink),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
}

/// Panel → Bildirim Gönder: başlık + metin, önizleme, son gönderilenler ve
/// her biri için Android/iOS gönderildi · ulaştı · açıldı sayıları.
class PushScreen extends StatefulWidget {
  const PushScreen({super.key, required this.api});

  final Api api;

  @override
  State<PushScreen> createState() => _PushScreenState();
}

class _PushScreenState extends State<PushScreen> {
  static const _titleMax = 80;
  static const _bodyMax = 240;

  final _title = TextEditingController();
  final _body = TextEditingController();
  bool _sending = false;
  bool _legacy = true;
  String _topic = 'duyurular';
  late Future<List<Map<String, dynamic>>> _log = widget.api.pushLog();
  late Future<Map<String, int>?> _audience = widget.api.pushAudience(_topic);

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  void _selectTopic(String topic) => setState(() {
        _topic = topic;
        _audience = widget.api.pushAudience(topic);
      });

  Future<void> _send() async {
    final title = _title.text.trim();
    final body = _body.text.trim();
    if (title.isEmpty || body.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Başlık ve metin gerekli.')));
      return;
    }
    setState(() => _sending = true);
    final sent = await confirmAndSendPush(
      context,
      widget.api,
      title: title,
      body: body,
      topic: _topic,
      legacy: _legacy,
    );
    if (!mounted) return;
    setState(() {
      _sending = false;
      if (sent) {
        _title.clear();
        _body.clear();
      }
      _log = widget.api.pushLog();
    });
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 1200;
    final compose = _composeCard();
    final history = _historySection();
    return Scaffold(
      appBar: AppBar(title: const Text('Bildirim Gönder')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1240),
              child: wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(width: 480, child: compose),
                        const SizedBox(width: 24),
                        Expanded(child: history),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [compose, const SizedBox(height: 16), history],
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _composeCard() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AdminSectionTitle(
            'Yeni bildirim',
            subtitle: 'Kesinti, yol kapanması, feribot iptali gibi önemli durumlar için. 24 saatte en fazla 10.',
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _Label('Konu'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final e in pushTopics.entries)
                        ChoiceChip(
                          label: Text(e.value),
                          selected: _topic == e.key,
                          showCheckmark: false,
                          labelStyle: TextStyle(color: _topic == e.key ? Colors.white : AdminColors.ink),
                          onSelected: (_) => _selectTopic(e.key),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  FutureBuilder<Map<String, int>?>(
                    future: _audience,
                    builder: (context, snap) {
                      final a = snap.data;
                      final text = snap.connectionState != ConnectionState.done
                          ? 'Kayıtlı cihazlar sayılıyor…'
                          : a == null
                              ? 'Bildirim yalnızca uygulamada bu konuyu açanlara gider.'
                              : 'Bu konuyu açık tutan kayıtlı cihaz: ${a['android']} Android · ${a['ios']} iOS'
                                  '${_legacy ? ' + eski sürümler' : ''}';
                      return Text(text, style: const TextStyle(fontSize: 12, color: AdminColors.muted));
                    },
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: _title,
                    maxLength: _titleMax,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Başlık',
                      hintText: 'Ör. Su kesintisi',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _body,
                    maxLength: _bodyMax,
                    minLines: 3,
                    maxLines: 5,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Metin',
                      hintText: 'Ör. Yarın 09:00–15:00 arası Cumhuriyet Mahallesi\'nde su kesintisi olacak.',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const _Label('Önizleme'),
                  const SizedBox(height: 8),
                  PushPreview(title: _title.text.trim(), body: _body.text.trim()),
                  const SizedBox(height: 12),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _legacy,
                    onChanged: (v) => setState(() => _legacy = v),
                    title: const Text('Eski uygulama sürümlerine de gönder', style: TextStyle(fontSize: 14)),
                    subtitle: const Text(
                      'Uygulamayı güncellememiş kullanıcılar için. Bu yolun kaç cihaza ulaştığı sayılamaz. '
                      'Herkes yeni sürüme geçince kapatabilirsiniz.',
                      style: TextStyle(fontSize: 12, color: AdminColors.muted),
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _sending ? null : _send,
                    icon: _sending
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.send, size: 18),
                    label: const Text('Gönder'),
                  ),
                ],
              ),
            ),
          ),
        ],
      );

  Widget _historySection() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AdminSectionTitle(
            'Son gönderilenler',
            subtitle: 'Gönderildi: Firebase cihaza iletmek üzere kabul etti · '
                'Ulaştı: telefona geldi · Açıldı: dokunuldu',
            trailing: IconButton(
              tooltip: 'Yenile',
              onPressed: () => setState(() => _log = widget.api.pushLog()),
              icon: const Icon(Icons.refresh),
            ),
          ),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _log,
            builder: (context, snap) {
              if (snap.hasError) {
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text('Liste okunamadı: ${snap.error}\n(0006_push_log.sql çalıştırıldı mı?)'),
                  ),
                );
              }
              if (!snap.hasData) {
                return const Padding(
                  padding: EdgeInsets.all(20),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              final rows = snap.data!;
              if (rows.isEmpty) {
                return const Card(
                  child: Padding(padding: EdgeInsets.all(20), child: Text('Henüz bildirim gönderilmedi.')),
                );
              }
              return Column(children: [for (final r in rows) PushLogCard(row: r)]);
            },
          ),
        ],
      );
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
        text.toUpperCase(),
        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1, color: AdminColors.muted),
      );
}

/// Bir gönderimin kartı: başlık, metin, konu, zaman ve platform sayıları.
/// Genel Bakış sayfasında da kullanılır.
class PushLogCard extends StatelessWidget {
  const PushLogCard({super.key, required this.row, this.compact = false});

  final Map<String, dynamic> row;
  final bool compact;

  int _n(String key) => (row[key] as num?)?.toInt() ?? 0;

  @override
  Widget build(BuildContext context) {
    final ok = row['ok'] == true;
    final hasCounts = row.containsKey('sent_android');
    final legacy = row['legacy_topic'] == true;
    final meta = [
      pushTopics[row['topic']] ?? row['topic'] ?? '',
      formatTrTime(row['sent_at'] as String?),
      if (!compact && row['sent_by_email'] != null) row['sent_by_email'],
    ].where((e) => '$e'.isNotEmpty).join(' · ');
    return Card(
      child: Padding(
        padding: EdgeInsets.all(compact ? 14 : 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2, right: 10),
                  child: Icon(
                    ok ? Icons.check_circle : Icons.error,
                    size: 18,
                    color: ok ? AdminColors.success : AdminColors.danger,
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${row['title']}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                      if (!compact) ...[
                        const SizedBox(height: 2),
                        Text('${row['body']}', style: const TextStyle(fontSize: 13, color: AdminColors.ink)),
                      ],
                      const SizedBox(height: 4),
                      Text(meta, style: const TextStyle(fontSize: 12, color: AdminColors.muted)),
                    ],
                  ),
                ),
              ],
            ),
            if (hasCounts) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  PlatformCounts(
                    icon: Icons.android,
                    label: 'Android',
                    target: _n('target_android'),
                    sent: _n('sent_android'),
                    failed: _n('failed_android'),
                    received: _n('received_android'),
                    opened: _n('opened_android'),
                  ),
                  PlatformCounts(
                    icon: Icons.phone_iphone,
                    label: 'iOS',
                    target: _n('target_ios'),
                    sent: _n('sent_ios'),
                    failed: _n('failed_ios'),
                    received: _n('received_ios'),
                    opened: _n('opened_ios'),
                  ),
                  if (legacy)
                    Tag(
                      row['legacy_ok'] == false ? 'Eski sürümler: HATA' : 'Eski sürümlere de gönderildi',
                      danger: row['legacy_ok'] == false,
                    ),
                ],
              ),
            ],
            if (!compact && !ok && row['result'] != null) ...[
              const SizedBox(height: 8),
              Text('${row['result']}', style: const TextStyle(fontSize: 12, color: AdminColors.danger)),
            ],
          ],
        ),
      ),
    );
  }
}
