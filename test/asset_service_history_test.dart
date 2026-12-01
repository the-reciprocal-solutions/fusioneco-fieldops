import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:technician_portal/domain/asset_document.dart';
import 'package:technician_portal/domain/asset_service_history.dart';

void main() {
  group('service on an asset', () {
    test('reads the server answer', () {
      final history = AssetServiceHistory.fromJson({
        'asset': {'id': 'a1'},
        'lastPlanned': {
          'kind': 'work-order',
          'id': 'w1',
          'reference': 'WO-100',
          'title': 'Quarterly service',
          'date': '2026-09-01T08:00:00.000Z',
          'technicianName': 'Sam',
          'checks': {'total': 12, 'done': 11, 'failed': 1},
        },
        'lastRepair': null,
      });
      expect(history.hasAsset, isTrue);
      expect(history.lastPlanned!.slug, 'work-order');
      expect(history.lastPlanned!.checksDone, 11);
      expect(history.lastPlanned!.checksFailed, 1);
      expect(history.lastRepair, isNull);
    });

    test('has no screen to open for an old maintenance record', () {
      final visit = ServiceVisit.tryParse({'kind': 'maintenance-record', 'id': 'm1'});
      expect(visit!.slug, isNull);
    });

    test('knows when the job names no asset', () {
      expect(AssetServiceHistory.fromJson({'asset': null}).hasAsset, isFalse);
    });
  });

  group('document types', () {
    AssetDocument doc(String id, String category) =>
        AssetDocument.fromJson({'id': id, 'url': '/$id.pdf', 'category': category});

    test('puts the manual, procedure and drawing first and keeps the rest in order', () {
      final sorted = AssetDocument.keyTypesFirst([
        doc('warranty', 'warranty'),
        doc('drawing', 'drawing'),
        doc('other', 'other'),
        doc('manual', 'om-manual'),
        doc('fault', 'fault-finding'),
      ]);
      expect(sorted.map((d) => d.id), ['manual', 'fault', 'drawing', 'warranty', 'other']);
    });

    test('names every type except "other", in English and Arabic', () {
      Map<String, dynamic> words(String file) =>
          jsonDecode(File('assets/i18n/$file').readAsStringSync()) as Map<String, dynamic>;
      final en = words('en.json');
      final ar = words('ar.json');
      for (final category in [
        'om-manual',
        'fault-finding',
        'drawing',
        'warranty',
        'commissioning',
        'datasheet',
        'certificates',
        'photos',
      ]) {
        final key = doc('x', category).typeLabelKey!;
        expect(en[key], isA<String>(), reason: key);
        expect(ar[key], isA<String>(), reason: key);
      }
      expect(doc('x', 'other').typeLabelKey, isNull);
    });
  });
}
