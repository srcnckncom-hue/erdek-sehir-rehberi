import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/system/system_bridge.dart';
import '../../core/theme/app_icons.dart';
import '../../core/widgets/widgets.dart';
import '../../features/announcements/data/announcements_repository.dart';
import '../../features/contacts/presentation/directory_screen.dart';
import '../../features/contacts/presentation/directory_selection.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/home_widget_sync/widget_sync.dart';
import '../../features/outages/outages.dart';
import '../../features/outages/outages_screen.dart';
import '../../features/pharmacy/data/pharmacy_repository.dart';
import '../../features/pharmacy/presentation/pharmacy_screen.dart';
import '../../features/prayer/data/prayer_repository.dart';
import '../../features/prayer/notifications/prayer_notifications.dart';
import '../../features/prayer/presentation/prayer_screen.dart';
import '../../features/push/push_inbox.dart';
import '../../features/push/push_service.dart';
import '../../features/ramadan/ramadan.dart';
import '../../features/reminders/reminder_scheduler.dart';
import '../../features/transport/data/transport_repository.dart';
import '../../features/transport/presentation/transport_screen.dart';
import '../providers.dart';
import '../../l10n/app_localizations.dart';
import 'app_drawer.dart';
import 'app_tab.dart';

export 'app_tab.dart';

/// Alt menülü ana iskelet. Sekmeler IndexedStack ile durumunu korur.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, this.initialTab = AppTab.home});

  final AppTab initialTab;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  late AppTab _tab = widget.initialTab;
  StreamSubscription<IncomingPush>? _pushSub;

  /// Sekme değişince içerik hafifçe belirir (0 → 1).
  late final _tabFade = AnimationController(vsync: this, duration: const Duration(milliseconds: 260), value: 1);
  late final _tabCurve = CurvedAnimation(parent: _tabFade, curve: Curves.easeOutCubic);

  void _select(AppTab tab) {
    if (tab == _tab) return;
    setState(() => _tab = tab);
    if (!MediaQuery.disableAnimationsOf(context)) unawaited(_tabFade.forward(from: 0));
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Vakit verisi ya da bildirim ayarı değişince bildirimleri yeniden kur.
    ref.listenManual(prayerTimesProvider, (_, _) => _syncNotifications(), fireImmediately: true);
    ref.listenManual(prayerNotificationSettingsProvider, (_, _) => _syncNotifications());
    // iOS ana ekran widget'ı: vakit ya da eczane verisi değişince güncelle.
    ref.listenManual(prayerTimesProvider, (_, _) => _syncWidget(), fireImmediately: true);
    ref.listenManual(pharmacyDataProvider, (_, _) => _syncWidget(), fireImmediately: true);
    ref.listenManual(transportDataProvider, (_, _) => _syncWidget(), fireImmediately: true);
    // Mahallemdeki kesintiler: veri, mahalle ya da ayar değişince hatırlatmaları yeniden kur.
    ref.listenManual(outagesDataProvider, (_, _) => _syncOutages(), fireImmediately: true);
    ref.listenManual(myAreaProvider, (_, _) => _syncOutages());
    ref.listenManual(outageRemindersProvider, (_, _) => _syncOutages());

    // Bildirimler: gelenler Duyurular'a kaydedilir; dokunulunca Duyurular açılır
    // (panelden gelen → konusunun kategorisi, Firebase konsolundan gelen → Tümü).
    _pushSub = ref.read(pushEventsProvider).incoming().listen(_onPush);
    ref.listenManual(pushOpenRequestProvider, (_, request) {
      if (request != null) _openAnnouncementsFromPush(request);
    });
    // Uygulama simgesindeki rozet = okunmamış duyuru sayısı.
    ref.listenManual(
      unreadAnnouncementsProvider,
      (_, count) => unawaited(ref.read(systemBridgeProvider).setBadgeCount(count)),
      fireImmediately: true,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_collectDeliveredPushes());
      unawaited(_handleInitialPush());
      // Tanıtımı önceki sürümde geçmiş ve bildirim seçimi yapmamış kullanıcıya
      // bir kez izin penceresi (yeni kurulumda tanıtımın sonunda sorulur).
      if (ref.read(pushAvailableProvider) && ref.read(pushTopicsProvider.notifier).undecided) {
        unawaited(ref.read(pushTopicsProvider.notifier).enableAllOnFirstRun());
      }
    });
  }

  Future<void> _onPush(IncomingPush push) async {
    await ref.read(pushInboxProvider.notifier).addAll([push.message]);
    if (push.opened && mounted) ref.read(pushOpenRequestProvider.notifier).open(push.message.category);
  }

  Future<void> _handleInitialPush() async {
    final push = await ref.read(pushEventsProvider).initialMessage();
    if (push != null && mounted) await _onPush(push);
  }

  /// Uygulama kapalıyken gelip bildirim merkezinde duranları da Duyurular'a al.
  Future<void> _collectDeliveredPushes() async {
    final delivered = await ref.read(systemBridgeProvider).deliveredNotifications();
    if (!mounted || delivered.isEmpty) return;
    final messages = <PushMessage>[];
    for (final n in delivered) {
      final date = n['date'];
      final data = n['data'];
      final Map<String, Object?> fields = data is Map ? {for (final e in data.entries) '${e.key}': e.value} : const {};
      final m = PushMessage.from(
        title: n['title'] as String?,
        body: n['body'] as String?,
        sentAt: date is int ? DateTime.fromMillisecondsSinceEpoch(date) : DateTime.now(),
        messageId: n['id'] as String?,
        data: fields,
        tag: n['tag'] as String?,
      );
      if (m != null) messages.add(m);
      // Panel istatistiği: uygulama kapalıyken gelip bildirim merkezinde duran → "ulaştı".
      unawaited(ref.read(pushDeviceSyncProvider).report(data: fields, tag: n['tag'] as String?, opened: false));
    }
    await ref.read(pushInboxProvider.notifier).addAll(messages);
  }

  void _openAnnouncementsFromPush(PushOpenRequest request) {
    ref.read(pushOpenRequestProvider.notifier).clear();
    Navigator.of(context).popUntil((route) => route.isFirst);
    _scaffoldKey.currentState?.closeDrawer();
    ref.read(directorySelectionProvider.notifier).showAnnouncements(request.category);
    _select(AppTab.directory);
  }

  void _syncOutages() {
    final l10n = lookupAppLocalizations(ref.read(localeProvider));
    final now = ref.read(clockProvider)();
    unawaited(
      syncOutageReminders(
        scheduler: ref.read(reminderSchedulerProvider),
        data: ref.read(outagesDataProvider).value?.data,
        myArea: ref.read(myAreaProvider),
        enabled: ref.read(outageRemindersProvider),
        erdekNow: now,
        title: (o) => l10n.outageReminderTitle(OutageStyle.title(l10n, o.type)),
        body: (o) => l10n.outageReminderBody(OutageStyle.areas(l10n, o), OutageStyle.when(l10n, o, now)),
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_pushSub?.cancel());
    _tabFade.dispose();
    super.dispose();
  }

  /// Uygulama öne gelince 60 bildirimlik pencereyi ileri kaydır.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _syncNotifications();
      _syncWidget();
      _syncOutages();
      unawaited(_collectDeliveredPushes());
    }
  }

  void _syncWidget() {
    final pharmacy = ref.read(pharmacyDataProvider).value;
    unawaited(
      HomeWidgetSync.push(
        HomeWidgetSync.buildSnapshot(
          erdekNow: ref.read(clockProvider)(),
          prayer: ref.read(prayerTimesProvider).value?.data,
          pharmacy: pharmacy?.data,
          pharmacyIsSample: pharmacy?.isSample ?? false,
          transport: ref.read(transportDataProvider).value?.data,
        ),
      ),
    );
  }

  void _syncNotifications() {
    unawaited(
      syncPrayerNotifications(
        scheduler: ref.read(prayerNotificationSchedulerProvider),
        data: ref.read(prayerTimesProvider).value?.data,
        settings: ref.read(prayerNotificationSettingsProvider),
        erdekNow: ref.read(clockProvider)(),
      ),
    );
    final l10n = lookupAppLocalizations(ref.read(localeProvider));
    unawaited(
      syncIftarNotifications(
        scheduler: ref.read(reminderSchedulerProvider),
        data: ref.read(prayerTimesProvider).value?.data,
        enabled: ref.read(iftarNotificationsProvider),
        erdekNow: ref.read(clockProvider)(),
        title: l10n.iftarNotifTitle,
        body: l10n.iftarNotifBody,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final items = [
      TabItem(label: l10n.tabHome, icon: AppIcons.tabHome),
      TabItem(label: l10n.tabPharmacy, icon: AppIcons.tabPharmacy),
      TabItem(label: l10n.tabPrayer, icon: AppIcons.tabPrayer),
      TabItem(label: l10n.tabTransport, icon: AppIcons.tabTransport),
      TabItem(label: l10n.tabDirectory, icon: AppIcons.tabDirectory),
    ];

    return Scaffold(
      key: _scaffoldKey,
      extendBody: true,
      drawer: const AppDrawer(),
      bottomNavigationBar: FloatingTabBar(
        items: items,
        currentIndex: _tab.index,
        onSelected: (i) => _select(AppTab.values[i]),
      ),
      body: FadeTransition(
        opacity: Tween<double>(begin: 0.35, end: 1).animate(_tabCurve),
        child: SlideTransition(
          position: Tween<Offset>(begin: const Offset(0, 0.012), end: Offset.zero).animate(_tabCurve),
          child: IndexedStack(
        index: _tab.index,
        children: [
          HomeScreen(
            onOpenTab: _select,
            onOpenMenu: () => _scaffoldKey.currentState?.openDrawer(),
          ),
          const PharmacyScreen(),
          const PrayerScreen(),
          const TransportScreen(),
          DirectoryScreen(isActive: _tab == AppTab.directory),
        ],
          ),
        ),
      ),
    );
  }
}
