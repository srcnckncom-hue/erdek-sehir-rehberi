import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'content/announcements_editor.dart';
import 'content/app_update_editor.dart';
import 'content/appearance_editor.dart';
import 'content/businesses_editor.dart';
import 'content/contacts_editor.dart';
import 'content/events_editor.dart';
import 'content/history_editor.dart';
import 'content/markets_editor.dart';
import 'content/outages_editor.dart';
import 'content/pharmacy_editor.dart';
import 'content/places_editor.dart';
import 'content/social_editor.dart';
import 'content/services_editor.dart';
import 'content/stories_editor.dart';
import 'content/trips_editor.dart';
import 'content/transport_editor.dart';
import 'screens/ads_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/login_screen.dart';
import 'screens/push_screen.dart';
import 'theme.dart';

/// Kenar çubuğundaki bir bölüm.
class _Section {
  const _Section(this.icon, this.label, this.build);

  final IconData icon;
  final String label;
  /// [open]: başka bir bölümü adıyla açar (Genel Bakış'taki kısayollar için).
  final Widget Function(Api api, ValueChanged<String> open) build;
}

/// Kenar çubuğundaki grup ("Genel", "Rehber", "Keşfet").
class _Group {
  const _Group(this.title, this.sections);

  final String title;
  final List<_Section> sections;
}

final _groups = <_Group>[
  _Group('Panel', [
    _Section(Icons.space_dashboard_outlined, 'Genel Bakış', (api, open) => DashboardScreen(api: api, onOpenSection: open)),
    _Section(Icons.system_update_outlined, 'Uygulama Güncelleme', (api, _) => AppUpdateEditor(api: api)),
  ]),
  _Group('Genel', [
    _Section(Icons.campaign_outlined, 'Reklamlar', (api, _) => AdsScreen(api: api)),
    _Section(Icons.notifications_outlined, 'Duyurular', (api, _) => AnnouncementsEditor(api: api)),
    _Section(Icons.amp_stories_outlined, 'Hikâyeler', (api, _) => StoriesEditor(api: api)),
    _Section(Icons.event_outlined, 'Etkinlikler', (api, _) => EventsEditor(api: api)),
    _Section(Icons.send_outlined, 'Bildirim Gönder', (api, _) => PushScreen(api: api)),
    _Section(Icons.share_outlined, 'Sosyal Medya', (api, _) => SocialEditor(api: api)),
    _Section(Icons.wallpaper_outlined, 'Görünüm', (api, _) => AppearanceEditor(api: api)),
  ]),
  _Group('Şehir Rehberi', [
    _Section(Icons.local_pharmacy_outlined, 'Nöbetçi Eczane', (api, _) => PharmacyEditor(api: api)),
    _Section(Icons.bolt_outlined, 'Kesintiler', (api, _) => OutagesEditor(api: api)),
    _Section(Icons.storefront_outlined, 'Semt Pazarları', (api, _) => MarketsEditor(api: api)),
    _Section(Icons.layers_outlined, 'Harita Katmanları', (api, _) => ServicesEditor(api: api)),
    _Section(Icons.phone_outlined, 'Telefonlar', (api, _) => ContactsEditor(api: api)),
    _Section(Icons.directions_boat_outlined, 'Ulaşım', (api, _) => TransportEditor(api: api)),
  ]),
  _Group('Keşfet', [
    _Section(Icons.storefront_outlined, 'İşletmeler', (api, _) => BusinessesEditor(api: api)),
    _Section(Icons.map_outlined, 'Gezilecek Yerler', (api, _) => PlacesEditor(api: api)),
    _Section(Icons.route_outlined, 'Gezi Rotaları', (api, _) => TripsEditor(api: api)),
    _Section(Icons.history_edu_outlined, 'Erdek Tarihi', (api, _) => HistoryEditor(api: api)),
  ]),
];

final _sections = [for (final g in _groups) ...g.sections];

/// Panelin ana iskeleti: solda gruplanmış bölümler, sağda seçili sayfa.
/// Dar ekranda (telefon/tablet) kenar çubuğu menüye dönüşür.
class AdminShell extends StatefulWidget {
  const AdminShell({super.key, required this.api});

  final Api api;

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  int _index = 0;

  Future<void> _signOut() async {
    widget.api.signOut();
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => LoginScreen(api: widget.api)),
    );
  }

  void _openByLabel(String label) {
    final i = _sections.indexWhere((s) => s.label == label);
    if (i >= 0) setState(() => _index = i);
  }

  Widget _sidebar({required bool closeOnSelect}) => _Sidebar(
        selected: _index,
        email: widget.api.email,
        onSelect: (i) {
          setState(() => _index = i);
          if (closeOnSelect) Navigator.of(context).pop();
        },
        onSignOut: _signOut,
      );

  @override
  Widget build(BuildContext context) {
    // Bölüm değişince sayfa sıfırdan kurulur (kaydedilmemiş değişiklik kaybolur).
    final page = KeyedSubtree(key: ValueKey(_index), child: _sections[_index].build(widget.api, _openByLabel));
    final wide = MediaQuery.sizeOf(context).width >= 900;
    if (wide) {
      return Scaffold(
        body: Row(
          children: [
            _sidebar(closeOnSelect: false),
            Expanded(child: page),
          ],
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AdminColors.sidebar,
        foregroundColor: Colors.white,
        titleTextStyle: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w600),
        title: Text(_sections[_index].label),
      ),
      drawer: Drawer(
        backgroundColor: AdminColors.sidebar,
        child: _sidebar(closeOnSelect: true),
      ),
      body: page,
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.selected,
    required this.onSelect,
    required this.onSignOut,
    this.email,
  });

  final int selected;
  final ValueChanged<int> onSelect;
  final VoidCallback onSignOut;
  final String? email;

  @override
  Widget build(BuildContext context) {
    var index = 0;
    final children = <Widget>[];
    for (final group in _groups) {
      children.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 6),
          child: Text(
            group.title.toUpperCase(),
            style: const TextStyle(
              color: AdminColors.sidebarMuted,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
            ),
          ),
        ),
      );
      for (final section in group.sections) {
        final i = index++;
        children.add(
          _SidebarItem(
            icon: section.icon,
            label: section.label,
            selected: i == selected,
            onTap: () => onSelect(i),
          ),
        );
      }
    }

    return Container(
      width: 260,
      color: AdminColors.sidebar,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
                    child: ColorFiltered(
                      // Siyah-beyaz panelde logo da gri tonlu.
                      colorFilter: const ColorFilter.matrix(<double>[
                        0.2126, 0.7152, 0.0722, 0, 0,
                        0.2126, 0.7152, 0.0722, 0, 0,
                        0.2126, 0.7152, 0.0722, 0, 0,
                        0, 0, 0, 1, 0,
                      ]),
                      child: Image.asset('assets/logo_emblem.png'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Erdek Rehberi',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2,
                          ),
                        ),
                        Text('Yönetim Paneli', style: TextStyle(color: AdminColors.sidebarMuted, fontSize: 12)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(child: ListView(padding: EdgeInsets.zero, children: children)),
            const Divider(color: Color(0x22FFFFFF)),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 12, 16),
              child: Row(
                children: [
                  const Icon(Icons.account_circle_outlined, color: AdminColors.sidebarMuted, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      email ?? 'Admin',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: AdminColors.sidebarMuted, fontSize: 12),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: onSignOut,
                    style: TextButton.styleFrom(foregroundColor: Colors.white),
                    icon: const Icon(Icons.logout, size: 18),
                    label: const Text('Çıkış'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SidebarItem extends StatelessWidget {
  const _SidebarItem({required this.icon, required this.label, required this.selected, required this.onTap});

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        child: Material(
          color: selected ? Colors.white : Colors.transparent,
          borderRadius: const BorderRadius.all(Radius.circular(10)),
          child: InkWell(
            onTap: onTap,
            borderRadius: const BorderRadius.all(Radius.circular(10)),
            hoverColor: const Color(0x14FFFFFF),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  Icon(icon, size: 19, color: selected ? AdminColors.ink : AdminColors.sidebarMuted),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(
                        color: selected ? AdminColors.ink : const Color(0xFFD4D4D4),
                        fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}
