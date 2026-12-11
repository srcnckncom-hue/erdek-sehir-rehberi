import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../theme.dart';
import 'content_editor.dart';
import 'form_kit.dart';

const _types = {
  'taksi': 'Taksi durağı',
  'atm': 'ATM',
  'otopark': 'Otopark',
  'wc': 'WC',
  'sarj': 'Elektrikli araç şarj',
  'akaryakit': 'Akaryakıt',
};

const _icons = {
  'taksi': Icons.local_taxi_outlined,
  'atm': Icons.atm_outlined,
  'otopark': Icons.local_parking_outlined,
  'wc': Icons.wc_outlined,
  'sarj': Icons.ev_station_outlined,
  'akaryakit': Icons.local_gas_station_outlined,
};

/// Panelden eklenen katmanlarda seçilebilen simgeler. Anahtarlar uygulamadaki
/// CustomLayerIcons (lib/features/services/map_layers.dart) ile AYNI.
const customLayerIcons = <String, (String, IconData)>{
  'pin': ('Konum', Icons.place_outlined),
  'health': ('Sağlık', Icons.local_hospital_outlined),
  'pharmacy': ('Eczane', Icons.medical_services_outlined),
  'money': ('Para / banka', Icons.payments_outlined),
  'car': ('Araç', Icons.directions_car_outlined),
  'fuel': ('Akaryakıt', Icons.local_gas_station_outlined),
  'charging': ('Şarj', Icons.ev_station_outlined),
  'bus': ('Otobüs', Icons.directions_bus_outlined),
  'ferry': ('Feribot / tekne', Icons.directions_boat_outlined),
  'bike': ('Bisiklet', Icons.pedal_bike_outlined),
  'walk': ('Yürüyüş', Icons.directions_walk_outlined),
  'wc': ('WC', Icons.wc_outlined),
  'water': ('Su / çeşme', Icons.water_drop_outlined),
  'shower': ('Duş', Icons.shower_outlined),
  'food': ('Yemek', Icons.restaurant_outlined),
  'cafe': ('Kafe', Icons.local_cafe_outlined),
  'market': ('Market', Icons.shopping_cart_outlined),
  'shop': ('Mağaza', Icons.shopping_bag_outlined),
  'hotel': ('Konaklama', Icons.hotel_outlined),
  'beach': ('Plaj', Icons.beach_access_outlined),
  'lifeguard': ('Cankurtaran', Icons.support_outlined),
  'nature': ('Doğa / park', Icons.park_outlined),
  'historic': ('Tarihi yer', Icons.account_balance_outlined),
  'viewpoint': ('Seyir noktası', Icons.visibility_outlined),
  'fish': ('Balık', Icons.set_meal_outlined),
  'mosque': ('Cami', Icons.mosque_outlined),
  'phone': ('Telefon', Icons.phone_outlined),
  'emergency': ('Acil', Icons.emergency_outlined),
  'assembly': ('Toplanma alanı', Icons.groups_outlined),
  'accessible': ('Engelli erişimi', Icons.accessible_outlined),
  'service': ('Servis / tamir', Icons.build_outlined),
  'info': ('Bilgi', Icons.info_outline),
  'flag': ('Bayrak', Icons.flag_outlined),
};

/// Katman renkleri (uygulamada iğne ve simge rengi).
const customLayerColors = <String, String>{
  '#E53935': 'Kırmızı',
  '#F4511E': 'Turuncu',
  '#F6B300': 'Sarı',
  '#2E7D32': 'Yeşil',
  '#00897B': 'Camgöbeği',
  '#1E88E5': 'Mavi',
  '#3949AB': 'Lacivert',
  '#8E24AA': 'Mor',
  '#D81B60': 'Pembe',
  '#6D4C41': 'Kahverengi',
  '#546E7A': 'Gri',
};

Color _hex(String? hex) =>
    hex == null || hex.length != 7 ? AdminColors.ink : Color(0xFF000000 | int.parse(hex.substring(1), radix: 16));

/// "Bisiklet Kiralama" → "bisiklet-kiralama"
String _slug(String text) {
  const tr = {'ç': 'c', 'ğ': 'g', 'ı': 'i', 'İ': 'i', 'ö': 'o', 'ş': 's', 'ü': 'u', 'Ç': 'c', 'Ğ': 'g', 'Ö': 'o', 'Ş': 's', 'Ü': 'u'};
  final ascii = text.split('').map((c) => tr[c] ?? c).join().toLowerCase();
  return ascii.replaceAll(RegExp('[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
}

/// Harita katmanları: taksi, ATM, otopark, WC, şarj, akaryakıt noktaları ve
/// panelden eklenen katmanlar (ör. "Bisiklet kiralama").
/// Uygulamada Harita ve Yakınımdakiler'de ayrı süzgeçlerle görünür.
class ServicesEditor extends StatelessWidget {
  const ServicesEditor({super.key, required this.api});

  final Api api;

  @override
  Widget build(BuildContext context) => ContentEditor(
        api: api,
        docId: 'services',
        title: 'Harita Katmanları',
        builder: (context, data, changed) => _Body(data: data, changed: changed),
      );
}

class _Body extends StatefulWidget {
  const _Body({required this.data, required this.changed});

  final Map<String, dynamic> data;
  final VoidCallback changed;

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  List<dynamic> get _points => widget.data.putIfAbsent('points', () => <dynamic>[]) as List<dynamic>;
  List<dynamic> get _categories => widget.data.putIfAbsent('categories', () => <dynamic>[]) as List<dynamic>;

  /// Hazır türler + panelden eklenen katmanlar (kimlik → ad).
  Map<String, String> get _allTypes => {
        ..._types,
        for (final c in _categories.cast<Map<String, dynamic>>()) c['id'] as String: c['title'] as String,
      };

  Future<void> _editCategory([Map<String, dynamic>? c]) async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _CategoryDialog(initial: c),
    );
    if (result == null) return;
    _apply(() {
      if (c == null) {
        final taken = {..._types.keys, for (final x in _categories.cast<Map<String, dynamic>>()) x['id'] as String};
        var id = _slug(result['title'] as String);
        if (id.isEmpty) id = newId('katman');
        final base = id;
        for (var i = 2; taken.contains(id); i++) {
          id = '$base-$i';
        }
        _categories.add({'id': id, ...result});
      } else {
        // Kimlik değişmez (noktalar ona bağlı); ad/simge/renk güncellenir.
        c
          ..remove('titleEn')
          ..addAll(result);
      }
    });
  }

  Future<void> _deleteCategory(Map<String, dynamic> c) async {
    final count = _points.cast<Map<String, dynamic>>().where((p) => p['type'] == c['id']).length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('"${c['title']}" katmanı silinsin mi?'),
        content: Text(count == 0
            ? 'Bu katmanda nokta yok.'
            : 'Bu katmandaki $count nokta da silinecek. Kaydedince uygulamadan kalkar.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Sil')),
        ],
      ),
    );
    if (ok != true) return;
    _apply(() {
      _points.removeWhere((p) => (p as Map<String, dynamic>)['type'] == c['id']);
      _categories.remove(c);
    });
  }

  void _apply(VoidCallback f) {
    setState(f);
    widget.changed();
  }

  Future<void> _edit({Map<String, dynamic>? s, String? type}) async {
    final v = await showFormDialog(
      context,
      title: s == null ? 'Nokta ekle' : 'Noktayı düzenle',
      fields: [
        FieldSpec('type', 'Tür', kind: FieldKind.choice, options: _allTypes,
            initial: (s?['type'] as String?) ?? type ?? 'taksi'),
        FieldSpec('name', 'Ad', initial: s?['name'] as String?, required: true,
            hint: 'Ör. "Merkez Taksi", "Ziraat Bankası ATM", "Liman Otoparkı"'),
        FieldSpec('latitude', 'Enlem', initial: s?['latitude']?.toString(), required: true,
            validator: numberValidator(min: 40, max: 41),
            hint: 'Google Haritalar\'da yere sağ tıklayın → ilk satırdaki sayılar (enlem, boylam).'),
        FieldSpec('longitude', 'Boylam', initial: s?['longitude']?.toString(), required: true,
            validator: numberValidator(min: 27, max: 28.5)),
        FieldSpec('note', 'Not (isteğe bağlı)', initial: s?['note'] as String?,
            hint: 'Ör. "Ziraat, Halkbank", "Ücretli", "22 kW, 2 soket"'),
        FieldSpec('hours', 'Saatler (isteğe bağlı)', initial: s?['hours'] as String?, hint: 'Ör. "7/24", "08:00–24:00"'),
        FieldSpec('phone', 'Telefon (isteğe bağlı)', initial: s?['phone'] as String?, validator: phoneValidator,
            hint: 'Taksi durakları için'),
      ],
    );
    if (v == null) return;
    String? opt(String key) => v[key]!.isEmpty ? null : v[key];
    final item = <String, dynamic>{
      'id': s?['id'] ?? newId('nk'),
      'type': v['type'],
      'name': v['name'],
      'latitude': parseNumber(v['latitude']!),
      'longitude': parseNumber(v['longitude']!),
      'note': ?opt('note'),
      'hours': ?opt('hours'),
      'phone': ?(opt('phone') == null ? null : normalizePhone(v['phone']!)),
    };
    _apply(() {
      if (s == null) {
        _points.add(item);
      } else {
        _points[_points.indexOf(s)] = item;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final all = _points.cast<Map<String, dynamic>>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdminSectionTitle(
          'Harita Katmanları (${all.length})',
          subtitle: 'Uygulamada Harita ve Yakınımdakiler\'de ayrı süzgeç olarak görünür; "en yakın ATM" gibi. '
              'Noktası olmayan katman uygulamada görünmez.',
          trailing: Wrap(
            spacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => _editCategory(),
                icon: const Icon(Icons.layers_outlined),
                label: const Text('Katman ekle'),
              ),
              FilledButton.icon(
                onPressed: () => _edit(),
                icon: const Icon(Icons.add_location_alt_outlined),
                label: const Text('Nokta ekle'),
              ),
            ],
          ),
        ),
        for (final e in _types.entries) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(_icons[e.key], color: AdminColors.blue),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${e.value} (${all.where((s) => s['type'] == e.key).length})',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              TextButton.icon(
                onPressed: () => _edit(type: e.key),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Ekle'),
              ),
            ],
          ),
          for (final s in all.where((s) => s['type'] == e.key))
            Card(
              child: ListTile(
                title: Text(s['name'] as String),
                subtitle: Text(
                  [
                    '${s['latitude']}, ${s['longitude']}',
                    if (s['note'] != null) s['note'] as String,
                    if (s['hours'] != null) s['hours'] as String,
                  ].join(' · '),
                ),
                trailing: RowActions(
                  onEdit: () => _edit(s: s),
                  onDelete: () async {
                    if (await confirmDelete(context, 'Nokta')) _apply(() => _points.remove(s));
                  },
                ),
              ),
            ),
        ],
        if (_categories.isNotEmpty) ...[
          const SizedBox(height: 24),
          const AdminSectionTitle('Eklenen katmanlar', subtitle: 'Panelden eklediğiniz katmanlar. Kalemle adını, simgesini ve rengini değiştirebilirsiniz.'),
        ],
        for (final c in _categories.cast<Map<String, dynamic>>()) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(color: _hex(c['color'] as String?), borderRadius: BorderRadius.circular(8)),
                child: Icon(customLayerIcons[c['icon']]?.$2 ?? Icons.place_outlined, color: Colors.white, size: 18),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${c['title']}${c['titleEn'] != null ? ' / ${c['titleEn']}' : ''} '
                  '(${all.where((s) => s['type'] == c['id']).length})',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              IconButton(
                tooltip: 'Katmanı düzenle',
                onPressed: () => _editCategory(c),
                icon: const Icon(Icons.edit_outlined, size: 18),
              ),
              IconButton(
                tooltip: 'Katmanı sil',
                onPressed: () => _deleteCategory(c),
                icon: const Icon(Icons.delete_outline, size: 18),
              ),
              TextButton.icon(
                onPressed: () => _edit(type: c['id'] as String),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Ekle'),
              ),
            ],
          ),
          for (final s in all.where((s) => s['type'] == c['id']))
            Card(
              child: ListTile(
                title: Text(s['name'] as String),
                subtitle: Text(
                  [
                    '${s['latitude']}, ${s['longitude']}',
                    if (s['note'] != null) s['note'] as String,
                    if (s['hours'] != null) s['hours'] as String,
                  ].join(' · '),
                ),
                trailing: RowActions(
                  onEdit: () => _edit(s: s),
                  onDelete: () async {
                    if (await confirmDelete(context, 'Nokta')) _apply(() => _points.remove(s));
                  },
                ),
              ),
            ),
        ],
      ],
    );
  }
}

/// Katman ekle / düzenle: ad, İngilizce ad, simge, renk.
class _CategoryDialog extends StatefulWidget {
  const _CategoryDialog({this.initial});

  final Map<String, dynamic>? initial;

  @override
  State<_CategoryDialog> createState() => _CategoryDialogState();
}

class _CategoryDialogState extends State<_CategoryDialog> {
  late final _title = TextEditingController(text: widget.initial?['title'] as String? ?? '');
  late final _titleEn = TextEditingController(text: widget.initial?['titleEn'] as String? ?? '');
  late String _icon = widget.initial?['icon'] as String? ?? 'pin';
  late String _color = widget.initial?['color'] as String? ?? '#1E88E5';
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _titleEn.dispose();
    super.dispose();
  }

  void _save() {
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _error = 'Katman adı gerekli.');
      return;
    }
    if (_types.values.any((t) => t.toLowerCase() == title.toLowerCase())) {
      setState(() => _error = '"$title" zaten hazır katman olarak var.');
      return;
    }
    final en = _titleEn.text.trim();
    Navigator.pop(context, <String, dynamic>{
      'title': title,
      if (en.isNotEmpty) 'titleEn': en,
      'icon': _icon,
      'color': _color,
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.initial == null ? 'Katman ekle' : 'Katmanı düzenle'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _title,
                  maxLength: 30,
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: 'Katman adı',
                    hintText: 'Ör. Bisiklet kiralama, Su sebili, Kargo noktası',
                    border: const OutlineInputBorder(),
                    errorText: _error,
                  ),
                  onChanged: (_) => setState(() => _error = null),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _titleEn,
                  maxLength: 30,
                  decoration: const InputDecoration(
                    labelText: 'İngilizce adı (isteğe bağlı)',
                    hintText: 'Ör. Bike rental — uygulama İngilizceyken görünür',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                const Text('Simge', style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final e in customLayerIcons.entries)
                      Tooltip(
                        message: e.value.$1,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => setState(() => _icon = e.key),
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: _icon == e.key ? _hex(_color) : Colors.transparent,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: _icon == e.key ? _hex(_color) : AdminColors.border),
                            ),
                            child: Icon(e.value.$2, size: 20, color: _icon == e.key ? Colors.white : AdminColors.ink),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                const Text('Renk', style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final e in customLayerColors.entries)
                      Tooltip(
                        message: e.value,
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () => setState(() => _color = e.key),
                          child: Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: _hex(e.key),
                              shape: BoxShape.circle,
                              border: Border.all(color: _color == e.key ? AdminColors.ink : Colors.transparent, width: 3),
                            ),
                            child: _color == e.key ? const Icon(Icons.check, size: 16, color: Colors.white) : null,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    const Text('Önizleme: ', style: TextStyle(color: AdminColors.muted)),
                    Icon(customLayerIcons[_icon]?.$2 ?? Icons.place_outlined, color: _hex(_color)),
                    const SizedBox(width: 6),
                    Text(_title.text.isEmpty ? 'Katman adı' : _title.text),
                  ],
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
          FilledButton(onPressed: _save, child: const Text('Kaydet')),
        ],
      );
}
