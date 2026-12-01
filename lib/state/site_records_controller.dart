import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../admin/cert/admin_cert_sync.dart';
import '../core/floorplan/floor_plan_image_cache.dart';
import '../core/site/site_rules.dart';
import '../data/site_records_repository.dart';

/// Pictures already on records, kept as files so they show with no signal. Cleared on admin sign-out.
final Provider<FloorPlanImageCache> sitePhotoCacheProvider = Provider<FloorPlanImageCache>((ref) => FloorPlanImageCache(folder: 'site_photos'));

/// Site records on the phone (docs/site-records.md). Like certification, the screens are technician-style
/// widgets that run on the offline queue of whoever is signed in: an admin / vendor in the admin app uses the
/// admin session's queue (`certSyncClientProvider` picks it; the name is historical, it is the one "field" queue).
final Provider<SiteRecordsRepository> siteRepositoryProvider = Provider<SiteRecordsRepository>(
  (ref) => SiteRecordsRepository(sync: ref.watch(certSyncClientProvider), photos: ref.watch(sitePhotoCacheProvider)),
);

/// Re-reads the lists once queued work reaches the server (signal back). One hook per entity type: a rebuilt
/// provider replaces it. Watched by the screens (not by the repository provider: invalidating the lists from
/// there would be a circular dependency).
final Provider<void> siteReplayRefreshProvider = Provider<void>((ref) {
  ref.watch(certSyncClientProvider).onReplayed(SiteRecordsRepository.entityType, (_) async {
    ref.invalidate(siteListProvider);
    ref.invalidate(siteDetailProvider);
    ref.invalidate(sitePendingProvider);
  });
  // A refusal (4xx) leaves the queue for the conflict log: re-read both so "Not sent" shows at once.
  ref.watch(certSyncClientProvider).onReplayFailed(SiteRecordsRepository.entityType, (_, _) async {
    ref.invalidate(sitePendingProvider);
    ref.invalidate(siteRejectedProvider);
  });
});

final AutoDisposeFutureProvider<({SiteManifest manifest, bool fromCache})> siteManifestProvider =
    FutureProvider.autoDispose<({SiteManifest manifest, bool fromCache})>((ref) => ref.watch(siteRepositoryProvider).manifest());

final AutoDisposeFutureProvider<List<Map<String, dynamic>>> siteTypesProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) => ref.watch(siteRepositoryProvider).types());

final AutoDisposeFutureProvider<List<Map<String, dynamic>>> siteFieldDefsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) => ref.watch(siteRepositoryProvider).fieldDefinitions());

/// The project the person is working on (null = the first one the manifest lists).
final StateProvider<String?> siteProjectIdProvider = StateProvider<String?>((ref) => null);

typedef SiteKey = ({String projectId, String type});
typedef SiteRecordKey = ({String projectId, String type, String id});

final AutoDisposeFutureProviderFamily<({List<Map<String, dynamic>> items, bool fromCache}), SiteKey> siteListProvider =
    FutureProvider.autoDispose.family<({List<Map<String, dynamic>> items, bool fromCache}), SiteKey>(
  (ref, k) => ref.watch(siteRepositoryProvider).list(k.projectId, k.type),
);

final AutoDisposeFutureProviderFamily<({Map<String, dynamic> record, bool fromCache}), SiteRecordKey> siteDetailProvider =
    FutureProvider.autoDispose.family<({Map<String, dynamic> record, bool fromCache}), SiteRecordKey>(
  (ref, k) => ref.watch(siteRepositoryProvider).detail(k.projectId, k.type, k.id),
);

final AutoDisposeFutureProviderFamily<List<PendingSiteWork>, String?> sitePendingProvider =
    FutureProvider.autoDispose.family<List<PendingSiteWork>, String?>((ref, projectId) => ref.watch(siteRepositoryProvider).pending(projectId: projectId));

final AutoDisposeFutureProviderFamily<List<RejectedSiteWork>, String?> siteRejectedProvider =
    FutureProvider.autoDispose.family<List<RejectedSiteWork>, String?>((ref, projectId) => ref.watch(siteRepositoryProvider).rejected(projectId: projectId));

final AutoDisposeFutureProvider<Map<String, dynamic>> siteDigestProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) => ref.watch(siteRepositoryProvider).digestSettings());
