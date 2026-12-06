import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/stats.dart';
import 'push_screen.dart';

/// Panelin ilk sayfası: cihazlar (Android/iOS), bildirimler, reklamlar.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key, required this.api, this.onOpenSection});

  final Api api;

  /// Kenar çubuğundaki bir bölümü açar (ör. "Bildirim Gönder").
  final ValueChanged<String>? onOpenSection;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardData {
  _DashboardData({this.push, this.pushError, this.log = const [], this.ads = const [], this.adStats = const []});

  final Map<String, dynamic>? push;
  final String? pushError;
  final List<Map<String, dynamic>> log;
  final List<AdItem> ads;
  final List<AdStat> adStats;
}

class _DashboardScreenState extends State<DashboardScreen> {
  late Future<_DashboardData> _data = _load();

  Future<_DashboardData> _load() async {
    final api = widget.api;
    Map<String, dynamic>? push;
    String? pushError;
    try {
      push = await api.pushOverview();
    } catch (e) {
      pushError = '$e';
    }
    List<Map<String, dynamic>> log = const [];
    List<AdItem> ads = const [];
    List<AdStat> adStats = const [];
    try {
      log = await api.pushLog(limit: 5);
    } catch (_) {
      // bildirim kaydı yoksa boş
    }
    try {
      ads = await api.ads();
      adStats = await api.stats(days: 30);
    } catch (_) {
      // reklam tabloları yoksa boş
    }
    return _DashboardData(push: push, pushError: pushError, log: log, ads: ads, adStats: adStats);
  }

  void _reload() => setState(() => _data = _load());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Genel Bakış'),
        actions: [
          IconButton(tooltip: 'Yenile', onPressed: _reload, icon: const Icon(Icons.refresh)),
          if (widget.onOpenSection != null)
            Padding(
              padding: const EdgeInsets.only(right: 16, left: 4),
              child: FilledButton.icon(
                onPressed: () => widget.onOpenSection!('Bildirim Gönder'),
                icon: const Icon(Icons.send, size: 18),
                label: const Text('Bildirim gönder'),
              ),
            ),
        ],
      ),
      body: FutureBuilder<_DashboardData>(
        future: _data,
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          return LayoutBuilder(
            builder: (context, box) => ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1240),
                    child: _Body(data: snap.data!, width: box.maxWidth - 48, onOpenSection: widget.onOpenSection),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.data, required this.width, this.onOpenSection});

  final _DashboardData data;
  final double width;
  final ValueChanged<String>? onOpenSection;

  static int _i(Object? v) => (v as num?)?.toInt() ?? 0;

  /// Genişliğe göre sütun sayısı.
  int get _cols => width >= 1000 ? 4 : (width >= 620 ? 2 : 1);

  Widget _grid(List<Widget> children, {int? cols}) {
    final c = cols ?? _cols;
    const gap = 16.0;
    final avail = width > 1240 ? 1240.0 : width;
    final w = c == 1 ? double.infinity : (avail - gap * (c - 1)) / c;
    return Wrap(
      spacing: gap,
      runSpacing: gap,
      children: [for (final ch in children) SizedBox(width: w, child: ch)],
    );
  }

  @override
  Widget build(BuildContext context) {
    final push = data.push;
    final devices = (push?['devices'] as Map<String, dynamic>?) ?? const {};
    final pushes = (push?['pushes'] as Map<String, dynamic>?) ?? const {};
    final android = _i(devices['android']);
    final ios = _i(devices['ios']);
    final active = _i(devices['active7_android']) + _i(devices['active7_ios']);

    final now = DateTime.now().toUtc();
    final activeAds = data.ads
        .where((a) => a.isActive && !a.startsAt.isAfter(now) && (a.endsAt == null || a.endsAt!.isAfter(now)))
        .length;
    final impressions = data.adStats.fold<int>(0, (s, a) => s + a.impressions);
    final clicks = data.adStats.fold<int>(0, (s, a) => s + a.clicks);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (push == null) _SetupNotice(error: data.pushError),
        _grid([
          StatCard(
            label: 'Kayıtlı cihaz',
            value: formatCount(android + ios),
            caption: 'Android ${formatCount(android)} · iOS ${formatCount(ios)}',
            icon: Icons.smartphone,
            dark: true,
          ),
          StatCard(
            label: 'Son 7 gün aktif',
            value: formatCount(active),
            caption: '${formatPercent(active, android + ios)} · bu hafta yeni ${_i(devices['new7'])}',
            icon: Icons.bolt,
          ),
          StatCard(
            label: 'Bildirim (30 gün)',
            value: formatCount(_i(pushes['last30d'])),
            caption: 'Son 24 saat ${_i(pushes['last24h'])}/10'
                '${_i(pushes['failed30d']) > 0 ? ' · başarısız ${_i(pushes['failed30d'])}' : ''}',
            icon: Icons.notifications_none,
          ),
          StatCard(
            label: 'Reklam gösterimi (30 gün)',
            value: formatCount(impressions),
            caption: 'Tıklama ${formatCount(clicks)} (${formatPercent(clicks, impressions)}) · yayında $activeAds',
            icon: Icons.campaign_outlined,
          ),
        ]),
        const SizedBox(height: 16),
        if (push != null) ...[
          _grid(cols: _cols >= 2 ? 2 : 1, [
            _PlatformCard(android: android, ios: ios, devices: devices, disabled: _i(push['disabled'])),
            _DailyCard(daily: (push['daily'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>()),
          ]),
          const SizedBox(height: 16),
          _grid(cols: _cols >= 2 ? 2 : 1, [
            _TopicsCard(topics: (push['topics'] as Map<String, dynamic>?) ?? const {}),
            _VersionsCard(
              versions: (push['versions'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>(),
            ),
          ]),
          const SizedBox(height: 16),
        ],
        AdminSectionTitle(
          'Son bildirimler',
          trailing: onOpenSection == null
              ? null
              : TextButton(onPressed: () => onOpenSection!('Bildirim Gönder'), child: const Text('Tümü →')),
        ),
        if (data.log.isEmpty)
          const Card(child: Padding(padding: EdgeInsets.all(20), child: Text('Henüz bildirim gönderilmedi.')))
        else
          for (final r in data.log) PushLogCard(row: r, compact: true),
      ],
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.title, required this.child, this.subtitle, this.trailing});

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AdminColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AdminColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                      if (subtitle != null)
                        Text(subtitle!, style: const TextStyle(fontSize: 12, color: AdminColors.muted)),
                    ],
                  ),
                ),
                ?trailing,
              ],
            ),
            const SizedBox(height: 16),
            child,
          ],
        ),
      );
}

class _PlatformCard extends StatelessWidget {
  const _PlatformCard({required this.android, required this.ios, required this.devices, required this.disabled});

  final int android;
  final int ios;
  final Map<String, dynamic> devices;
  final int disabled;

  @override
  Widget build(BuildContext context) {
    const grey = Color(0xFFBDBDBD);
    Widget row(IconData icon, String name, int all, int active, Color dot) => Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Row(
            children: [
              Container(width: 10, height: 10, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
              const SizedBox(width: 8),
              Icon(icon, size: 18),
              const SizedBox(width: 6),
              Expanded(child: Text(name, style: const TextStyle(fontWeight: FontWeight.w600))),
              Text(formatCount(all), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(width: 8),
              SizedBox(
                width: 52,
                child: Text(
                  formatPercent(all, android + ios),
                  textAlign: TextAlign.right,
                  style: const TextStyle(color: AdminColors.muted),
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 92,
                child: Text(
                  '7 gün: ${formatCount(active)}',
                  textAlign: TextAlign.right,
                  style: const TextStyle(fontSize: 12, color: AdminColors.muted),
                ),
              ),
            ],
          ),
        );
    return _Panel(
      title: 'Platform dağılımı',
      subtitle: 'Bildirim almak için kayıtlı cihazlar (uygulamanın yeni sürümü)',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RatioBar(parts: [(android, AdminColors.ink), (ios, grey)], height: 12),
          row(Icons.android, 'Android', android, (devices['active7_android'] as num?)?.toInt() ?? 0, AdminColors.ink),
          row(Icons.phone_iphone, 'iOS', ios, (devices['active7_ios'] as num?)?.toInt() ?? 0, grey),
          if (disabled > 0) ...[
            const SizedBox(height: 14),
            Text(
              '$disabled cihaz uygulamayı silmiş ya da bildirimi kapatmış (listeden çıkarıldı).',
              style: const TextStyle(fontSize: 12, color: AdminColors.muted),
            ),
          ],
        ],
      ),
    );
  }
}

class _DailyCard extends StatelessWidget {
  const _DailyCard({required this.daily});

  final List<Map<String, dynamic>> daily;

  @override
  Widget build(BuildContext context) {
    int n(Map<String, dynamic> d, String k) => (d[k] as num?)?.toInt() ?? 0;
    final received = daily.fold<int>(0, (s, d) => s + n(d, 'received'));
    final opened = daily.fold<int>(0, (s, d) => s + n(d, 'opened'));
    final sent = daily.fold<int>(0, (s, d) => s + n(d, 'sent'));
    return _Panel(
      title: 'Son 14 gün',
      subtitle: 'Gönderildi ${formatCount(sent)} · ulaştı ${formatCount(received)} '
          '(${formatPercent(received, sent)}) · açıldı ${formatCount(opened)} (${formatPercent(opened, received)})',
      trailing: const Legend(items: [('ulaştı', AdminColors.ink), ('açıldı', Color(0xFFBDBDBD))]),
      child: DailyBars(days: [for (final d in daily) ('${d['day']}', n(d, 'received'), n(d, 'opened'))]),
    );
  }
}

class _TopicsCard extends StatelessWidget {
  const _TopicsCard({required this.topics});

  final Map<String, dynamic> topics;

  @override
  Widget build(BuildContext context) {
    int n(Object? m, String k) => m is Map<String, dynamic> ? (m[k] as num?)?.toInt() ?? 0 : 0;
    final totals = {for (final t in pushTopics.keys) t: n(topics[t], 'android') + n(topics[t], 'ios')};
    final max = totals.values.fold<int>(1, (m, v) => v > m ? v : m);
    return _Panel(
      title: 'Konulara göre aboneler',
      subtitle: 'Bu konunun bildirimini açık tutan kayıtlı cihaz',
      child: Column(
        children: [
          for (final e in pushTopics.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(e.value, style: const TextStyle(fontWeight: FontWeight.w600))),
                      Text(
                        'Android ${n(topics[e.key], 'android')} · iOS ${n(topics[e.key], 'ios')}',
                        style: const TextStyle(fontSize: 12, color: AdminColors.muted),
                      ),
                      const SizedBox(width: 10),
                      Text(formatCount(totals[e.key]!), style: const TextStyle(fontWeight: FontWeight.w700)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  RatioBar(
                    parts: [(totals[e.key]!, AdminColors.ink), (max - totals[e.key]!, AdminColors.faint)],
                    height: 6,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _VersionsCard extends StatelessWidget {
  const _VersionsCard({required this.versions});

  final List<Map<String, dynamic>> versions;

  @override
  Widget build(BuildContext context) {
    final total = versions.fold<int>(0, (s, v) => s + ((v['count'] as num?)?.toInt() ?? 0));
    return _Panel(
      title: 'Uygulama sürümleri',
      subtitle: 'Kayıtlı cihazlarda kurulu sürüm',
      child: versions.isEmpty
          ? const Text('Henüz kayıtlı cihaz yok.', style: TextStyle(color: AdminColors.muted))
          : Column(
              children: [
                for (final v in versions)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 80,
                          child: Text('${v['version']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                        ),
                        Expanded(
                          child: RatioBar(
                            parts: [
                              ((v['count'] as num?)?.toInt() ?? 0, AdminColors.ink),
                              (total - ((v['count'] as num?)?.toInt() ?? 0), AdminColors.faint),
                            ],
                            height: 6,
                          ),
                        ),
                        const SizedBox(width: 10),
                        SizedBox(
                          width: 64,
                          child: Text(
                            formatCount((v['count'] as num?) ?? 0),
                            textAlign: TextAlign.right,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

class _SetupNotice extends StatelessWidget {
  const _SetupNotice({this.error});

  final String? error;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AdminColors.ink),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.info_outline),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Android/iOS bildirim istatistikleri için Supabase\'te '
                'supabase/migrations/0015_push_devices.sql çalıştırılmalı ve send-push güncellenmeli '
                '(docs/BILDIRIM_GONDER.md).${error == null ? '' : '\nAyrıntı: $error'}',
                style: const TextStyle(fontSize: 13),
              ),
            ),
          ],
        ),
      );
}
