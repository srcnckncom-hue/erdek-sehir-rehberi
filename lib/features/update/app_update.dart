import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_info.dart';
import '../../app/providers.dart';
import '../../core/data/data_result.dart';
import '../../core/platform/device.dart';
import '../../core/system/system_bridge.dart';
import '../../core/util/launchers.dart';
import '../../l10n/app_localizations.dart';

/// Panelden ayarlanan güncelleme kuralları (data/app_config.json; panel →
/// "Uygulama Güncelleme"). Sürümler "1.2.0" biçiminde; boşsa kural yok.
/// - minVersion: bundan eski sürümler uygulamayı KULLANAMAZ, "Güncelleme gerekli"
///   ekranı çıkar (kapatılamaz).
/// - latestVersion: bundan eski sürümlere açılışta bir kez "Yeni sürüm yayında"
///   penceresi çıkar ("Sonra" ile kapatılabilir).
class AppUpdateConfig {
  const AppUpdateConfig({
    this.iosMin = '',
    this.iosLatest = '',
    this.androidMin = '',
    this.androidLatest = '',
    this.title = '',
    this.message = '',
  });

  factory AppUpdateConfig.fromJson(Map<String, dynamic> json) {
    String s(Object? map, String key) => map is Map<String, dynamic> ? (map[key] as String? ?? '').trim() : '';
    return AppUpdateConfig(
      iosMin: s(json['ios'], 'minVersion'),
      iosLatest: s(json['ios'], 'latestVersion'),
      androidMin: s(json['android'], 'minVersion'),
      androidLatest: s(json['android'], 'latestVersion'),
      title: (json['title'] as String? ?? '').trim(),
      message: (json['message'] as String? ?? '').trim(),
    );
  }

  final String iosMin;
  final String iosLatest;
  final String androidMin;
  final String androidLatest;

  /// Boşsa uygulamadaki varsayılan metin.
  final String title;
  final String message;

  String minFor({required bool android}) => android ? androidMin : iosMin;
  String latestFor({required bool android}) => android ? androidLatest : iosLatest;
}

enum UpdateNeed { none, optional, required }

/// "1.2.0 (14)" / "1.2" / "v1.2.0" → [1, 2, 0]. Okunamazsa null.
List<int>? parseVersion(String? text) {
  final m = RegExp(r'(\d+)(?:\.(\d+))?(?:\.(\d+))?').firstMatch(text ?? '');
  if (m == null) return null;
  return [for (var i = 1; i <= 3; i++) int.parse(m.group(i) ?? '0')];
}

/// a < b → negatif, eşit → 0, a > b → pozitif.
int compareVersions(List<int> a, List<int> b) {
  for (var i = 0; i < 3; i++) {
    final d = (i < a.length ? a[i] : 0) - (i < b.length ? b[i] : 0);
    if (d != 0) return d;
  }
  return 0;
}

/// Bu sürüm için güncelleme gerekiyor mu? Sürüm ya da kural okunamazsa
/// kullanıcı ASLA engellenmez (none).
UpdateNeed updateNeedFor({required String? current, String? min, String? latest}) {
  final cur = parseVersion(current);
  if (cur == null) return UpdateNeed.none;
  final lo = (min ?? '').isEmpty ? null : parseVersion(min);
  if (lo != null && compareVersions(cur, lo) < 0) return UpdateNeed.required;
  final hi = (latest ?? '').isEmpty ? null : parseVersion(latest);
  if (hi != null && compareVersions(cur, hi) < 0) return UpdateNeed.optional;
  return UpdateNeed.none;
}

final appUpdateConfigProvider = StreamProvider<DataResult<AppUpdateConfig>>(
  (ref) => ref.watch(offlineFirstLoaderProvider).watch('app_config.json', AppUpdateConfig.fromJson),
);

/// Bu cihaz için durum (iOS / Android kuralına göre).
final updateNeedProvider = Provider<UpdateNeed>((ref) {
  final current = ref.watch(appVersionProvider).value;
  final config = ref.watch(appUpdateConfigProvider).value?.data;
  if (config == null) return UpdateNeed.none;
  final android = isAndroidDevice;
  return updateNeedFor(
    current: current,
    min: config.minFor(android: android),
    latest: config.latestFor(android: android),
  );
});

/// Mağaza sayfası (App Store / Google Play).
String get storeUrl => isAndroidDevice ? AppInfo.playStoreUrl : 'https://apps.apple.com/tr/app/id${AppInfo.appStoreId}';

/// Uygulamanın en dışında: zorunlu güncellemede her şeyin üstüne kapatılamaz
/// ekran koyar; isteğe bağlı güncellemede açılışta bir kez pencere gösterir.
class UpdateGate extends ConsumerStatefulWidget {
  const UpdateGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<UpdateGate> createState() => _UpdateGateState();
}

class _UpdateGateState extends ConsumerState<UpdateGate> {
  /// Bu oturumda "Yeni sürüm yayında" gösterildi mi.
  bool _offered = false;

  void _maybeOffer(UpdateNeed need) {
    if (need != UpdateNeed.optional || _offered) return;
    _offered = true;
    // Açılış animasyonu bitsin diye biraz bekle.
    unawaited(
      Future<void>.delayed(const Duration(seconds: 4), () {
        if (!mounted || ref.read(updateNeedProvider) != UpdateNeed.optional) return;
        unawaited(showDialog<void>(context: context, builder: (_) => const _UpdateDialog()));
      }),
    );
  }

  @override
  void initState() {
    super.initState();
    ref.listenManual<UpdateNeed>(updateNeedProvider, (_, need) => _maybeOffer(need), fireImmediately: true);
  }

  @override
  Widget build(BuildContext context) {
    final required = ref.watch(updateNeedProvider) == UpdateNeed.required;
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeSemantics(excluding: required, child: IgnorePointer(ignoring: required, child: widget.child)),
        if (required) const ForceUpdateScreen(),
      ],
    );
  }
}

String _versions(WidgetRef ref, AppLocalizations l10n) {
  final current = parseVersion(ref.watch(appVersionProvider).value)?.join('.') ?? '-';
  final config = ref.watch(appUpdateConfigProvider).value?.data;
  final latest = config?.latestFor(android: isAndroidDevice) ?? '';
  final min = config?.minFor(android: isAndroidDevice) ?? '';
  return l10n.updateVersions(current, latest.isNotEmpty ? latest : (min.isNotEmpty ? min : '-'));
}

Future<void> _openStore(BuildContext context) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final message = AppLocalizations.of(context).updateStoreError;
  var ok = false;
  try {
    ok = await Launchers.openUrl(storeUrl);
  } catch (_) {
    ok = false;
  }
  if (!ok) messenger?.showSnackBar(SnackBar(content: Text(message)));
}

/// "Güncelleme gerekli" — kapatılamaz.
class ForceUpdateScreen extends ConsumerWidget {
  const ForceUpdateScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final config = ref.watch(appUpdateConfigProvider).value?.data;
    final theme = Theme.of(context);
    return Scaffold(
      key: const Key('force_update_screen'),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Image.asset('assets/images/logo_emblem.png', width: 96, height: 96),
                  const SizedBox(height: 28),
                  Text(
                    config?.title.isNotEmpty == true ? config!.title : l10n.updateRequiredTitle,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    config?.message.isNotEmpty == true ? config!.message : l10n.updateRequiredBody,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyLarge,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _versions(ref, l10n),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 28),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      key: const Key('force_update_button'),
                      onPressed: () => _openStore(context),
                      icon: const Icon(Icons.system_update),
                      label: Text(l10n.updateNow),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _UpdateDialog extends ConsumerWidget {
  const _UpdateDialog();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final config = ref.watch(appUpdateConfigProvider).value?.data;
    return AlertDialog(
      key: const Key('update_available_dialog'),
      icon: const Icon(Icons.system_update),
      title: Text(config?.title.isNotEmpty == true ? config!.title : l10n.updateAvailableTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(config?.message.isNotEmpty == true ? config!.message : l10n.updateAvailableBody),
          const SizedBox(height: 10),
          Text(_versions(ref, l10n), style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l10n.updateLater)),
        FilledButton(
          onPressed: () {
            unawaited(_openStore(context));
            Navigator.of(context).pop();
          },
          child: Text(l10n.updateNow),
        ),
      ],
    );
  }
}
