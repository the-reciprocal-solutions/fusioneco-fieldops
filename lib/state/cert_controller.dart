import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../admin/cert/admin_cert_sync.dart';
import '../data/cert_repository.dart';

/// Certification / BOC readiness (docs/certification-boc.md).
/// Admins (the admin app) get the same screens on their own session's queue:
/// lib/admin/cert/admin_cert_sync.dart.
final Provider<CertRepository> certRepositoryProvider = Provider<CertRepository>(
  (ref) => CertRepository(sync: ref.watch(certSyncClientProvider)),
);

/// Once queued saves reach the server (signal back), the lists re-read so the
/// home card, counts and re-check queue show the server's copy — on the phone
/// they stayed at "0/13" and "1 fixed defect to re-check" after the flush
/// (2026-11-14). Its own provider, watched by the certification screens: the
/// hook can't live in [certRepositoryProvider], because invalidating the
/// lists that depend on it from there is a circular dependency (Riverpod
/// throws, and the replay hook swallows it, so nothing refreshed).
/// One hook per type: a rebuilt provider replaces it.
final Provider<void> certReplayRefreshProvider = Provider<void>((ref) {
  ref.watch(certSyncClientProvider).onReplayed(CertRepository.entityType, (_) async {
    ref.invalidate(certAssignedProvider);
    ref.invalidate(certInspectionProvider);
    ref.invalidate(certReinspectProvider);
  });
});

/// My assigned projects → their template runs (server `/technician/assigned`).
final AutoDisposeFutureProvider<List<Map<String, dynamic>>> certAssignedProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>(
  (ref) => ref.watch(certRepositoryProvider).assigned(),
);

/// One template run (items, brief, results with the local overlay, defects).
final AutoDisposeFutureProviderFamily<Map<String, dynamic>, String> certInspectionProvider = FutureProvider.autoDispose.family<Map<String, dynamic>, String>(
  (ref, id) => ref.watch(certRepositoryProvider).inspection(id),
);

/// Defects marked ready that wait for a re-inspection, per project.
final AutoDisposeFutureProviderFamily<Map<String, dynamic>, String> certReinspectProvider = FutureProvider.autoDispose.family<Map<String, dynamic>, String>(
  (ref, projectId) => ref.watch(certRepositoryProvider).reinspect(projectId),
);
