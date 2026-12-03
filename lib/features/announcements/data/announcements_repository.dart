import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/data/data_result.dart';
import '../../../core/data/offline_first_loader.dart';
import '../../push/push_inbox.dart';
import '../domain/announcement.dart';
import 'announcements_seen.dart';

abstract interface class AnnouncementsRepository {
  Stream<DataResult<AnnouncementsData>> watch();
}

class JsonAnnouncementsRepository implements AnnouncementsRepository {
  JsonAnnouncementsRepository(this._loader);

  static const path = 'announcements.json';

  final OfflineFirstLoader _loader;

  @override
  Stream<DataResult<AnnouncementsData>> watch() =>
      _loader.watch(path, AnnouncementsData.fromJson);
}

final announcementsRepositoryProvider = Provider<AnnouncementsRepository>(
  (ref) => JsonAnnouncementsRepository(ref.watch(offlineFirstLoaderProvider)),
);

/// Panel duyuruları + telefona gelen bildirimler (push_inbox) birlikte.
final announcementsProvider = StreamProvider<DataResult<AnnouncementsData>>((ref) {
  final pushes = [for (final m in ref.watch(pushInboxProvider)) m.toAnnouncement()];
  return ref.watch(announcementsRepositoryProvider).watch().map(
        (r) => pushes.isEmpty
            ? r
            : DataResult(
                data: AnnouncementsData(items: [...r.data.items, ...pushes]),
                origin: r.origin,
                isSample: r.isSample,
                updatedAt: r.updatedAt,
                fetchedAt: r.fetchedAt,
                refreshError: r.refreshError,
              ),
      );
});

/// Okunmamış duyuru sayısı (zildeki ve uygulama simgesindeki rozet).
final unreadAnnouncementsProvider = Provider<int>((ref) {
  final now = ref.watch(nowProvider).value ?? ref.watch(clockProvider)();
  final lastSeen = ref.watch(announcementsLastSeenProvider);
  return ref.watch(announcementsProvider).value?.data
          .activeAt(now)
          .where((a) => lastSeen == null || a.publishedAt.isAfter(lastSeen))
          .length ??
      0;
});
