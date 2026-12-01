import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:technician_portal/core/cert/boc_rules.dart';

/// Runs the server's shared vectors (fusion-eco-server
/// src/services/certification/__tests__/bocRulesVectors.json, copied to
/// test/fixtures/) against the device copy of the rules. If one fails, the
/// two rule files have drifted: change both.
void main() {
  final vectors = jsonDecode(File('test/fixtures/boc_rules_vectors.json').readAsStringSync()) as Map<String, dynamic>;

  test('measurement', () {
    for (final v in (vectors['measurement'] as List).cast<Map<String, dynamic>>()) {
      final m = parseMeasurement(v['raw'] as String);
      if (v['null'] == true) {
        expect(m, isNull);
        continue;
      }
      expect(m!.unit, v['unit'], reason: v['raw'] as String);
      expect(m.op, v['op'], reason: v['raw'] as String);
      expect(m.limit, (v['limit'] as num?)?.toDouble(), reason: v['raw'] as String);
      expect(m.min, (v['min'] as num?)?.toDouble(), reason: v['raw'] as String);
      expect(m.max, (v['max'] as num?)?.toDouble(), reason: v['raw'] as String);
      expect(m.design, v['design'], reason: v['raw'] as String);
    }
  });

  test('photo rule', () {
    for (final v in (vectors['photo'] as List).cast<Map<String, dynamic>>()) {
      final p = parsePhotoRule(v['raw'] as String);
      expect(p.rule, v['rule'], reason: v['raw'] as String);
      expect(p.min, v['min'], reason: v['raw'] as String);
    }
  });

  test('required photos', () {
    for (final v in (vectors['requiredPhotos'] as List).cast<Map<String, dynamic>>()) {
      expect(requiredPhotos(parsePhotoRule(v['raw'] as String), v['status'] as String), v['need'], reason: '$v');
    }
  });

  test('reading check', () {
    for (final v in (vectors['reading'] as List).cast<Map<String, dynamic>>()) {
      expect(checkReading(parseMeasurement(v['raw'] as String), v['reading'], v['design']), v['outcome'], reason: '$v');
    }
  });

  test('applies-when condition key', () {
    for (final v in (vectors['condition'] as List).cast<Map<String, dynamic>>()) {
      expect(conditionKeyOf(v['appliesWhen'] as String), v['key'], reason: '$v');
    }
  });

  test('verdict matrix (blank is never a pass)', () {
    for (final v in (vectors['verdict'] as List).cast<Map<String, dynamic>>()) {
      final rows = (v['items'] as List).cast<List<dynamic>>();
      final items = <BocItem>[
        for (var i = 0; i < rows.length; i++)
          BocItem.fromJson({'id': 'X-$i', 'severity': rows[i][0], 'photo': {'rule': 'optional', 'min': 0}}),
      ];
      final results = <String, dynamic>{
        for (var i = 0; i < rows.length; i++)
          if (rows[i][1] != null) 'X-$i': {'status': rows[i][1], 'reason': 'r'},
      };
      final c = rollup(items, results);
      expect(verdictOf(c), v['verdict'], reason: v['name'] as String);
      expect(c.readinessPct, (v['pct'] as num).toDouble(), reason: v['name'] as String);
    }
  });

  test('specialist without report ref is pending specialist; submit lists gaps', () {
    final item = BocItem.fromJson({
      'id': 'ELE-13-001',
      'severity': 'Critical',
      'specialist': true,
      'measurement': {'raw': 'Record in Ω; accept ≤ 10', 'unit': 'Ω', 'op': '<=', 'limit': 10},
      'photo': {'rule': 'always', 'min': 2},
    });
    expect(effectiveStatus(item, {'status': 'satisfactory'}), 'pending_specialist');
    expect(effectiveStatus(item, {'status': 'satisfactory', 'supportingRef': 'TPI-1'}), 'satisfactory');
    expect(validateItem(item, {'status': 'unsatisfactory'})..sort(), ['finding', 'photos:2', 'reading']);
    expect(validateItem(item, {'status': 'unsatisfactory', 'finding': 'x', 'reading': '12'}, pendingPhotos: 2), isEmpty);
  });
}
