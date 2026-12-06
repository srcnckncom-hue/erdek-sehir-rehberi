import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// "06.12.2026 21:45" (Türkiye saati).
String formatTrTime(String? iso) {
  final t = DateTime.tryParse(iso ?? '')?.toUtc().add(const Duration(hours: 3));
  if (t == null) return '';
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(t.day)}.${two(t.month)}.${t.year} ${two(t.hour)}:${two(t.minute)}';
}

/// 12345 → "12.345"
String formatCount(num n) {
  final s = n.round().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return b.toString();
}

/// Yüzde: 0 paydada "—".
String formatPercent(num part, num whole) => whole <= 0 ? '—' : '%${(part * 100 / whole).round()}';

/// Genel Bakış'taki büyük sayı kartı.
class StatCard extends StatelessWidget {
  const StatCard({
    super.key,
    required this.label,
    required this.value,
    this.caption,
    this.icon,
    this.dark = false,
  });

  final String label;
  final String value;
  final String? caption;
  final IconData? icon;

  /// Siyah zeminli vurgu kartı.
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final fg = dark ? Colors.white : AdminColors.ink;
    final sub = dark ? const Color(0xFFA3A3A3) : AdminColors.muted;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: dark ? AdminColors.ink : AdminColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: dark ? AdminColors.ink : AdminColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label.toUpperCase(),
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1, color: sub),
                ),
              ),
              if (icon != null) Icon(icon, size: 18, color: sub),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            value,
            style: TextStyle(fontSize: 32, fontWeight: FontWeight.w700, letterSpacing: -1, color: fg, height: 1),
          ),
          if (caption != null) ...[
            const SizedBox(height: 8),
            Text(caption!, style: TextStyle(fontSize: 12, color: sub)),
          ],
        ],
      ),
    );
  }
}

/// Küçük sayı kutusu (onay ve sonuç pencerelerinde).
class MiniStat extends StatelessWidget {
  const MiniStat({super.key, required this.label, required this.value, this.caption, this.icon});

  final String label;
  final String value;
  final String? caption;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AdminColors.faint,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (icon != null) ...[Icon(icon, size: 14, color: AdminColors.muted), const SizedBox(width: 4)],
                Flexible(
                  child: Text(label, style: const TextStyle(fontSize: 12, color: AdminColors.muted)),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: AdminColors.ink)),
            if (caption != null)
              Text(caption!, style: const TextStyle(fontSize: 11, color: AdminColors.muted)),
          ],
        ),
      );
}

/// Küçük etiket (ör. "Eski sürümlere de gönderildi").
class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, this.danger = false});

  final String text;
  final bool danger;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: danger ? AdminColors.danger : AdminColors.border),
        ),
        child: Text(
          text,
          style: TextStyle(fontSize: 12, color: danger ? AdminColors.danger : AdminColors.muted),
        ),
      );
}

/// Bir platform için gönderildi · ulaştı · açıldı.
class PlatformCounts extends StatelessWidget {
  const PlatformCounts({
    super.key,
    required this.icon,
    required this.label,
    required this.target,
    required this.sent,
    required this.failed,
    required this.received,
    required this.opened,
  });

  final IconData icon;
  final String label;
  final int target;
  final int sent;
  final int failed;
  final int received;
  final int opened;

  @override
  Widget build(BuildContext context) {
    Widget cell(String name, String value, {Color? color}) => Padding(
          padding: const EdgeInsets.only(right: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: color ?? AdminColors.ink)),
              Text(name, style: const TextStyle(fontSize: 11, color: AdminColors.muted)),
            ],
          ),
        );
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 0, 10),
      decoration: BoxDecoration(color: AdminColors.faint, borderRadius: BorderRadius.circular(10)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: AdminColors.ink),
          const SizedBox(width: 6),
          Text(label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
          const SizedBox(width: 14),
          cell('gönderildi', '$sent/$target'),
          cell('ulaştı', '$received', color: received > 0 ? AdminColors.success : null),
          cell('açıldı', '$opened'),
          if (failed > 0) cell('hata', '$failed', color: AdminColors.danger),
        ],
      ),
    );
  }
}

/// Basit yatay çubuk (oran göstergesi).
class RatioBar extends StatelessWidget {
  const RatioBar({super.key, required this.parts, this.height = 10});

  /// (değer, renk) çiftleri.
  final List<(int, Color)> parts;
  final double height;

  @override
  Widget build(BuildContext context) {
    final total = parts.fold<int>(0, (a, p) => a + p.$1);
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: SizedBox(
        height: height,
        child: total == 0
            ? const ColoredBox(color: AdminColors.faint)
            : Row(
                children: [
                  for (final p in parts)
                    if (p.$1 > 0) Expanded(flex: p.$1, child: ColoredBox(color: p.$2)),
                ],
              ),
      ),
    );
  }
}

/// Günlük sütun grafiği: her gün için iki seri (ör. ulaştı / açıldı).
class DailyBars extends StatelessWidget {
  const DailyBars({super.key, required this.days, this.height = 160});

  /// (etiket, birinci değer, ikinci değer)
  final List<(String, int, int)> days;
  final double height;

  @override
  Widget build(BuildContext context) {
    final max = days.fold<int>(1, (m, d) => math.max(m, math.max(d.$2, d.$3)));
    return SizedBox(
      height: height + 22,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final d in days)
            Expanded(
              child: Tooltip(
                message: '${d.$1}\nulaştı: ${d.$2} · açıldı: ${d.$3}',
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        _bar(d.$2 / max * height, AdminColors.ink),
                        const SizedBox(width: 2),
                        _bar(d.$3 / max * height, const Color(0xFFBDBDBD)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(d.$1.substring(d.$1.length - 2), style: const TextStyle(fontSize: 10, color: AdminColors.muted)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  static Widget _bar(double h, Color c) => Container(
        width: 7,
        height: h < 2 ? 2 : h,
        decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3)),
      );
}

/// Grafik açıklaması: ● ulaştı  ● açıldı
class Legend extends StatelessWidget {
  const Legend({super.key, required this.items});

  final List<(String, Color)> items;

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 14,
        children: [
          for (final i in items)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(width: 8, height: 8, decoration: BoxDecoration(color: i.$2, shape: BoxShape.circle)),
                const SizedBox(width: 6),
                Text(i.$1, style: const TextStyle(fontSize: 12, color: AdminColors.muted)),
              ],
            ),
        ],
      );
}
