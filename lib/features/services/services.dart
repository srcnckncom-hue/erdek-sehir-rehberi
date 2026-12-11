import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/data/data_result.dart';

/// Haritadaki hizmet noktası türü (panelde seçilir). Adlar MapLayer ile aynı.
enum ServiceType {
  taxi('taksi'),
  atm('atm'),
  parking('otopark'),
  wc('wc'),
  charging('sarj'),
  fuel('akaryakit');

  const ServiceType(this.jsonValue);

  final String jsonValue;

  static ServiceType? fromJson(String? v) => values.where((t) => t.jsonValue == v).firstOrNull;
}

/// Panelden eklenen harita katmanı (ör. "Bisiklet kiralama", "Su sebili").
/// [icon]: simge anahtarı (map_layers.dart → CustomLayerIcons), [color]: "#RRGGBB".
@immutable
class ServiceCategory {
  const ServiceCategory({required this.id, required this.title, this.titleEn, this.icon = 'pin', this.colorHex});

  /// Kimliği ya da adı yoksa, ya da hazır türlerle çakışıyorsa null.
  static ServiceCategory? fromJson(Map<String, dynamic> json) {
    final id = _text(json['id']);
    final title = _text(json['title']);
    if (id == null || title == null || ServiceType.fromJson(id) != null) return null;
    final hex = _text(json['color']);
    return ServiceCategory(
      id: id,
      title: title,
      titleEn: _text(json['titleEn']),
      icon: _text(json['icon']) ?? 'pin',
      colorHex: hex != null && RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(hex) ? hex : null,
    );
  }

  final String id;
  final String title;
  final String? titleEn;
  final String icon;
  final String? colorHex;

  Color? get color => colorHex == null ? null : Color(0xFF000000 | int.parse(colorHex!.substring(1), radix: 16));

  /// İngilizce arayüzde (varsa) İngilizce ad.
  String label(String languageCode) => languageCode == 'en' ? (titleEn ?? title) : title;

  @override
  bool operator ==(Object other) => other is ServiceCategory && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// Taksi durağı, ATM, otopark, WC, şarj istasyonu, akaryakıt ya da panelden
/// eklenen bir katmanın noktası (data/services.json). [type] ya da [category]
/// dolu (ikisi birden değil).
@immutable
class ServicePoint {
  const ServicePoint({
    required this.id,
    this.type,
    this.category,
    required this.name,
    required this.latitude,
    required this.longitude,
    this.note,
    this.hours,
    this.phone,
  });

  final String id;
  final ServiceType? type;
  final ServiceCategory? category;
  final String name;
  final double latitude;
  final double longitude;

  /// "Ziraat, İş Bankası" (ATM), "Ücretli" (otopark), "22 kW" (şarj)…
  final String? note;
  final String? hours;
  final String? phone;

  /// Bilinmeyen tür (ne hazır tür ne de tanımlı katman) → null (gösterilmez).
  static ServicePoint? fromJson(Map<String, dynamic> json, {Map<String, ServiceCategory> categories = const {}}) {
    final raw = json['type'] as String?;
    final type = ServiceType.fromJson(raw);
    final category = type == null ? categories[raw] : null;
    if (type == null && category == null) return null;
    return ServicePoint(
      id: json['id'] as String,
      type: type,
      category: category,
      name: json['name'] as String,
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      note: _text(json['note']),
      hours: _text(json['hours']),
      phone: _text(json['phone']),
    );
  }
}

class ServicesData {
  const ServicesData({required this.points, this.categories = const []});

  factory ServicesData.fromJson(Map<String, dynamic> json) {
    final categories = [
      for (final c in json['categories'] as List<dynamic>? ?? const []) ?ServiceCategory.fromJson(c as Map<String, dynamic>),
    ];
    final byId = {for (final c in categories) c.id: c};
    return ServicesData(
      categories: categories,
      points: [
        for (final p in json['points'] as List<dynamic>? ?? const [])
          ?ServicePoint.fromJson(p as Map<String, dynamic>, categories: byId),
      ],
    );
  }

  final List<ServicePoint> points;

  /// Panelden eklenen katmanlar (sırasıyla).
  final List<ServiceCategory> categories;
}

String? _text(Object? v) {
  final t = (v as String?)?.trim();
  return t == null || t.isEmpty ? null : t;
}

final servicesDataProvider = StreamProvider<DataResult<ServicesData>>(
  (ref) => ref.watch(offlineFirstLoaderProvider).watch('services.json', ServicesData.fromJson),
);
