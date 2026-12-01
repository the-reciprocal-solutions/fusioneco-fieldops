import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
import '../../core/network/session_refresher.dart';
import '../../core/offline/sync_client.dart';
import '../../core/storage/secure_store.dart';
import '../../state/providers.dart';
import '../../theme/app_theme.dart';
import '../core/network/api_client.dart' as admin;
import '../core/network/session_renewer.dart' as admin;
import '../core/storage/secure_store.dart' as admin;
import '../state/auth_controller.dart' as admin;
import '../state/providers.dart' as admin;

/// Certification for admins on the phone (2026-11-14, docs/certification-boc.md).
///
/// The certification screens (lib/features/certification) run on the
/// technician [SyncClient] so saves queue in a plant room with no signal. An
/// admin is signed in through the admin keystore (`admin_token`), not the
/// technician one, so the technician client would send their saves with no
/// token. This bridge gives the same offline queue an [ApiClient] that reads
/// and renews the **admin's** session.
///
/// Why the shared queue is safe: a queued write that answers 401 stops the
/// flush and stays queued (`classifyFlushFailure`), so the technician client
/// or the OS background job (which use the technician session) never drop an
/// admin's queued save — they leave it for this client.
class AdminSessionSecureStore extends SecureStore {
  AdminSessionSecureStore(this._admin);

  final admin.SecureStore _admin;

  @override
  Future<String?> readToken() => _admin.readToken();

  @override
  Future<String?> readTokenFresh() => _admin.readToken();

  /// A renewal writes back to the admin keystore, so the admin's own client
  /// sees the new token too (one session, two clients).
  @override
  Future<void> writeToken(String token) => _admin.writeToken(token);

  @override
  Future<String?> readRefreshToken() => _admin.readRefreshToken();

  @override
  Future<void> writeRefreshToken(String? token) async {
    if (token != null && token.isNotEmpty) await _admin.writeRefreshToken(token);
  }

  @override
  Future<bool> hasRenewalCredential() async => (await _admin.readRefreshToken())?.isNotEmpty ?? false;

  /// Never fall back to a technician's saved username/password: that would
  /// renew this admin's queue as somebody else.
  @override
  Future<({String username, String password})?> readLegacyLogin() async => null;

  @override
  Future<void> writeLegacyLogin(String username, String password) async {}

  @override
  Future<void> clearLegacyLogin() async {}

  /// Signing out is the admin side's job (it clears its own keystore); this
  /// must not delete the technician keys from under the technician app.
  @override
  Future<void> clear() async {}
}

/// Renews through the **admin** client (`POST /api/auth/mobile/refresh`), never
/// the technician endpoint: an admin refresh token sent to
/// `/api/auth/technician-refresh` would be refused, and a rotating token must
/// only ever be spent by its own renewer. A refusal also ends the admin's
/// session there (the admin client fires its own `onSessionExpired`).
class AdminSessionRenewer implements SessionRenewer {
  AdminSessionRenewer(this._api, this._store);

  final admin.ApiClient _api;
  final admin.SecureStore _store;
  final _renewed = StreamController<void>.broadcast();

  @override
  Future<bool> canRenew() async => (await _store.readRefreshToken())?.isNotEmpty ?? false;

  @override
  Future<RenewOutcome> renew() async {
    final outcome = await _api.renewSession();
    switch (outcome) {
      case admin.RenewOutcome.renewed:
        _renewed.add(null);
        return RenewOutcome.renewed;
      case admin.RenewOutcome.rejected:
        return RenewOutcome.rejected;
      case admin.RenewOutcome.unavailable:
        return RenewOutcome.unavailable;
    }
  }

  @override
  Stream<void> get onRenewed => _renewed.stream;

  void dispose() => _renewed.close();
}

/// The admin's offline queue for certification saves: same offline DB and
/// queue bus as the technician app, admin session. Flushes on start, when
/// connectivity returns and on the 20 s poll ([SyncClient.startAutoFlush]).
final adminCertSyncClientProvider = Provider<SyncClient>((ref) {
  final adminStore = ref.watch(admin.secureStoreProvider);
  final adminApi = ref.watch(admin.apiClientProvider);
  final renewer = AdminSessionRenewer(adminApi, adminStore);
  ref.onDispose(renewer.dispose);
  final api = ApiClient(secureStore: AdminSessionSecureStore(adminStore), baseUrl: adminApi.baseUrl, renewer: renewer);
  final client = SyncClient(
    api: api,
    db: ref.watch(offlineDbProvider),
    bus: ref.watch(queueBusProvider),
    currentUserId: () => ref.read(admin.sessionStoreProvider).readUser()?.id,
  )..startAutoFlush();
  ref.onDispose(client.dispose);
  return client;
});

/// The queue the certification screens use: the admin's while an admin is
/// signed in (lib/app/app_root.dart shows the admin app then), else the
/// technician's.
final certSyncClientProvider = Provider<SyncClient>((ref) {
  final isAdmin = ref.watch(admin.authControllerProvider.select((s) => s.isAuthenticated));
  return isAdmin ? ref.watch(adminCertSyncClientProvider) : ref.watch(syncClientProvider);
});

/// The certification screens are FieldOps (technician) screens: their widgets
/// read the technician theme's extensions (`context.accents`, `context.chips`
/// …, `extension<…>()!`). The admin app's theme carries its own, different
/// extension classes, so without this they crash with "Null check operator
/// used on a null value" (found on a phone, 2026-11-14). Wraps them in the
/// technician theme for the current text direction.
class TechThemed extends StatelessWidget {
  const TechThemed({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Theme(data: AppTheme.build(rtl: Directionality.of(context) == TextDirection.rtl), child: child);
}
