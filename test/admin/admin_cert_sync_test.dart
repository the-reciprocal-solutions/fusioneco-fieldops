// Admin access to Certification (2026-11-14): the technician offline queue
// signed with the ADMIN session (lib/admin/cert/admin_cert_sync.dart).
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:technician_portal/admin/cert/admin_cert_sync.dart';
import 'package:technician_portal/admin/core/network/api_client.dart' as admin;
import 'package:technician_portal/admin/core/network/session_renewer.dart' as admin;
import 'package:technician_portal/admin/core/storage/secure_store.dart' as admin;
import 'package:technician_portal/admin/theme/app_theme.dart' as admin_theme;
import 'package:technician_portal/core/network/session_refresher.dart';
import 'package:technician_portal/core/storage/secure_store.dart';
import 'package:technician_portal/theme/theme_extensions.dart' as tech_ext;
import 'package:technician_portal/theme/theme_extensions.dart' show FeThemeAccess;
import 'package:technician_portal/widgets/tech_popup.dart';

class _FakeAdminApi implements admin.ApiClient {
  admin.RenewOutcome outcome = admin.RenewOutcome.renewed;
  var renewCalls = 0;

  @override
  Future<admin.RenewOutcome> renewSession() async {
    renewCalls++;
    return outcome;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  techThemeTests();
  techPopupTests();
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({
      'admin_token': 'admin-access',
      'admin_refresh_token': 'admin-refresh',
      'token': 'tech-access',
      'refresh_token': 'tech-refresh',
      'legacy_login': '{"u":"tech","p":"pw"}',
    });
  });

  test('reads the admin session, never the technician one', () async {
    final store = AdminSessionSecureStore(admin.SecureStore());
    expect(await store.readToken(), 'admin-access');
    expect(await store.readTokenFresh(), 'admin-access');
    expect(await store.readRefreshToken(), 'admin-refresh');
    expect(await store.hasRenewalCredential(), isTrue);
    expect(await store.readLegacyLogin(), isNull, reason: 'never renew an admin queue as a saved technician');
  });

  test('clear() and legacy-login writes leave the technician keys alone', () async {
    final store = AdminSessionSecureStore(admin.SecureStore());
    await store.clear();
    await store.writeLegacyLogin('x', 'y');
    await store.clearLegacyLogin();
    final tech = SecureStore();
    expect(await tech.readToken(), 'tech-access');
    expect(await tech.readRefreshToken(), 'tech-refresh');
    expect(await tech.readLegacyLogin(), isNotNull);
  });

  test('renewal goes through the admin client and maps its outcome', () async {
    final api = _FakeAdminApi();
    final renewer = AdminSessionRenewer(api, admin.SecureStore());
    final renewedEvents = <void>[];
    final sub = renewer.onRenewed.listen(renewedEvents.add);

    expect(await renewer.canRenew(), isTrue);
    expect(await renewer.renew(), RenewOutcome.renewed);
    api.outcome = admin.RenewOutcome.rejected;
    expect(await renewer.renew(), RenewOutcome.rejected);
    api.outcome = admin.RenewOutcome.unavailable;
    expect(await renewer.renew(), RenewOutcome.unavailable);
    await Future<void>.delayed(Duration.zero);

    expect(api.renewCalls, 3);
    expect(renewedEvents, hasLength(1));
    await sub.cancel();
    renewer.dispose();
  });

  test('no admin refresh token: cannot renew', () async {
    FlutterSecureStorage.setMockInitialValues({'admin_token': 'a'});
    final renewer = AdminSessionRenewer(_FakeAdminApi(), admin.SecureStore());
    expect(await renewer.canRenew(), isFalse);
    renewer.dispose();
  });
}

// The phone crash (2026-11-14): technician widgets inside the admin app's
// theme hit `extension<FeAccents>()!` on null. TechThemed restores it.
void techThemeTests() {
  testWidgets('technician theme lookups fail under the admin theme, work inside TechThemed', (tester) async {
    Object? bare;
    Object? wrapped;
    await tester.pumpWidget(
      MaterialApp(
        theme: admin_theme.AppTheme.build(),
        home: Column(
          children: [
            Builder(builder: (c) {
              bare = Theme.of(c).extension<tech_ext.FeAccents>();
              return const SizedBox();
            }),
            TechThemed(
              child: Builder(builder: (c) {
                wrapped = c.accents;
                return const SizedBox();
              }),
            ),
          ],
        ),
      ),
    );
    expect(bare, isNull, reason: 'the admin theme carries its own extension classes');
    expect(wrapped, isA<tech_ext.FeAccents>());
  });
}

// Second phone crash (2026-11-14): the "saved, will send when online" toast is
// inserted in the ROOT overlay, above TechThemed. It must carry the caller's
// theme, or it builds on the admin theme and throws.
void techPopupTests() {
  testWidgets('a toast raised inside TechThemed renders under the admin theme', (tester) async {
    late BuildContext inner;
    await tester.pumpWidget(
      MaterialApp(
        theme: admin_theme.AppTheme.build(),
        home: TechThemed(
          child: Builder(builder: (c) {
            inner = c;
            return const Scaffold(body: SizedBox());
          }),
        ),
      ),
    );
    showTechPopup(inner, message: 'Saved on the phone', queued: true);
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('Saved on the phone'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });
}
