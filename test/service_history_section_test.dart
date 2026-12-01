import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localization/flutter_localization.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:technician_portal/domain/asset_service_history.dart';
import 'package:technician_portal/features/order_detail/service_history_section.dart';
import 'package:technician_portal/state/asset_service_history_controller.dart';
import 'package:technician_portal/theme/app_theme.dart';

/// The block under Documents on a work order: both languages, on a narrow phone.
Map<String, dynamic> _words(String file) =>
    jsonDecode(File('assets/i18n/$file').readAsStringSync()) as Map<String, dynamic>;

Future<void> _pump(
  WidgetTester tester,
  String language,
  Future<AssetServiceHistory> Function() load,
) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(320, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final localization = FlutterLocalization.instance;
  await localization.ensureInitialized();
  localization.init(
    mapLocales: [MapLocale('en', _words('en.json')), MapLocale('ar', _words('ar.json'))],
    initLanguageCode: language,
  );
  localization.translate(language);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [assetServiceHistoryProvider.overrideWith((ref, id) => load())],
      child: MaterialApp(
        theme: AppTheme.build(rtl: language == 'ar'),
        supportedLocales: localization.supportedLocales,
        localizationsDelegates: localization.localizationsDelegates,
        locale: localization.currentLocale,
        home: const Scaffold(
          body: SingleChildScrollView(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: ServiceHistorySection(workOrderId: 'w1'),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

final _full = AssetServiceHistory(
  hasAsset: true,
  lastPlanned: ServiceVisit(
    kind: 'work-order',
    id: 'w0',
    reference: 'WO-100',
    title: 'Quarterly service of the supply air handling unit on the roof',
    date: DateTime(2026, 9, 1),
    technicianName: 'A technician with a rather long name',
    notes: 'Filters replaced, belt tension checked, drain pan cleaned and flushed. ' * 3,
    checksDone: 11,
    checksTotal: 12,
    checksFailed: 1,
  ),
);

void main() {
  testWidgets('shows the planned service and says when there is no repair', (tester) async {
    await _pump(tester, 'en', () async => _full);
    expect(find.text('Last planned service'), findsOneWidget);
    expect(find.textContaining('WO-100'), findsOneWidget);
    expect(find.text('11 of 12 checks done'), findsOneWidget);
    expect(find.text('1 failed'), findsOneWidget);
    expect(find.text('None recorded'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reads right to left in Arabic without overflowing', (tester) async {
    await _pump(tester, 'ar', () async => _full);
    final title = find.text('آخر صيانة مخططة');
    expect(title, findsOneWidget);
    expect(Directionality.of(tester.element(title)), TextDirection.rtl);
    expect(find.text('11 من 12 فحوصات منجزة'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows nothing when the job names no asset', (tester) async {
    await _pump(tester, 'en', () async => const AssetServiceHistory(hasAsset: false));
    expect(find.text('Service on this asset'), findsNothing);
  });

  testWidgets('says so when the history cannot be loaded', (tester) async {
    await _pump(tester, 'en', () async => throw Exception('offline'));
    expect(find.text("Couldn't load the service history"), findsOneWidget);
  });
}
