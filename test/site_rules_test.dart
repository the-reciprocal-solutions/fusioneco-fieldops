import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:technician_portal/core/network/api_exception.dart';
import 'package:technician_portal/core/site/site_errors.dart';
import 'package:technician_portal/core/site/site_rules.dart';
import 'package:technician_portal/data/site_records_repository.dart';

void main() {
  siteImageUrlsTests();
  group('strings that must match the web and the server', () {
    test('open register url is the one the manifest lists', () {
      expect(recordListUrl('p1', 'rfi'), '/api/projects/p1/records/rfi?open=1&limit=50');
      expect(recordUrl('p1', 'rfi', 'r9'), '/api/projects/p1/records/rfi/r9');
    });

    test('draft label: first 4 letters/digits of the client id, upper case', () {
      expect(draftLabel('RFI', '9f3a1c22-0000-4000-8000-000000000000'), 'RFI-DRAFT-9F3A');
      expect(draftLabel('TSK', 'a-b'), 'TSK-DRAFT-AB');
    });

    test('client ids are RFC 4122 v4 and differ', () {
      final a = SiteRecordsRepository.newId();
      final b = SiteRecordsRepository.newId();
      expect(a, matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));
      expect(a, isNot(b));
    });
  });

  group('manifest', () {
    final json = {
      'projects': [
        {
          'id': 'p1',
          'name': 'Tower A',
          'projectCode': 'TA-01',
          'tools': [
            {'tool': 'rfi', 'level': 'standard', 'canCreate': true},
            {'tool': 'submittal', 'level': 'standard', 'canCreate': true},
            {'tool': 'daily_log', 'level': 'read', 'canCreate': false},
          ],
        },
      ],
      'urls': ['/api/projects/p1/access'],
      'prefixes': {'rfi': 'RFI'},
    };

    test('reads projects, tools and prefixes', () {
      final m = SiteManifest.fromJson(json);
      expect(m.projects.single.name, 'Tower A');
      expect(m.projects.single.tools.map((t) => t.tool), ['rfi', 'submittal', 'daily_log']);
      expect(m.urls, ['/api/projects/p1/access']);
      expect(m.prefixes['rfi'], 'RFI');
    });

    test('a phone offers New only for the four things it starts, and only with create rights', () {
      final tools = SiteManifest.fromJson(json).projects.single.tools;
      expect(tools[0].phoneCanCreate, isTrue); // rfi
      expect(tools[1].phoneCanCreate, isFalse); // submittal: not started on a phone
      expect(tools[2].phoneCanCreate, isFalse); // read only
    });

    test('tolerates an empty / odd body', () {
      final m = SiteManifest.fromJson({});
      expect(m.projects, isEmpty);
      expect(SiteManifest.fromJson({'projects': [1, null], 'urls': null}).projects, isEmpty);
    });
  });

  group('new record form', () {
    test('what is needed before Save', () {
      expect(canSaveNew('rfi', const NewRecordInput(title: 'Beam clash', text: 'Can we core?')), isTrue);
      expect(canSaveNew('rfi', const NewRecordInput(title: 'Beam clash')), isFalse);
      expect(canSaveNew('rfi', const NewRecordInput(title: 'B', text: 'Can we core?')), isFalse);
      expect(canSaveNew('task', const NewRecordInput(title: 'Fix door')), isTrue);
      expect(canSaveNew('daily_log', const NewRecordInput(date: '2026-11-19')), isTrue);
      expect(canSaveNew('daily_log', const NewRecordInput()), isFalse);
    });

    test('RFI body', () {
      expect(newRecordBody('rfi', const NewRecordInput(title: ' Beam ', text: ' Can we core? ')), {
        'title': 'Beam',
        'data': {'question': 'Can we core?'},
      });
    });

    test('observation carries its kind', () {
      final b = newRecordBody('observation', const NewRecordInput(title: 'Open shaft', text: 'No barrier', observationKind: 'safety'));
      expect(b['data'], {'observationType': 'safety', 'description': 'No barrier'});
    });

    test('task description is left out when empty', () {
      expect((newRecordBody('task', const NewRecordInput(title: 'Fix door'))['data'] as Map).containsKey('description'), isFalse);
    });

    test('daily log: manpower only with a head count, own company named', () {
      final b = newRecordBody('daily_log', const NewRecordInput(date: '2026-11-19', trade: ' HVAC ', headcount: '12', text: 'Ducts', companyName: 'Acme MEP'), diaryTitle: 'Site diary');
      expect(b['title'], 'Site diary 2026-11-19');
      final d = b['data'] as Map;
      expect(d['manpower'], [
        {'companyName': 'Acme MEP', 'trade': 'HVAC', 'headcount': 12},
      ]);
      expect(d['notes'], 'Ducts');
      final none = newRecordBody('daily_log', const NewRecordInput(date: '2026-11-19', headcount: '0'))['data'] as Map;
      expect(none.containsKey('manpower'), isFalse);
      expect(none.containsKey('notes'), isFalse);
    });
  });

  group('custom fields', () {
    final defs = <Map<String, dynamic>>[
      {'key': 'zone', 'label': 'Zone', 'type': 'text', 'required': true, 'sortOrder': 2, 'archivedAt': null, 'scope': null},
      {'key': 'trade', 'label': 'Trade', 'type': 'select', 'required': false, 'sortOrder': 1, 'archivedAt': null, 'scope': {'type': ['rfi']}},
      {'key': 'old', 'label': 'Old', 'type': 'text', 'required': true, 'sortOrder': 0, 'archivedAt': '2026-01-01', 'scope': null},
      {'key': 'obs_only', 'label': 'Obs', 'type': 'text', 'required': false, 'sortOrder': 3, 'archivedAt': null, 'scope': {'type': ['observation']}},
    ];

    test('scope: empty applies everywhere, otherwise the type must be listed', () {
      expect(fieldApplies(null, {'type': 'rfi'}), isTrue);
      expect(fieldApplies({'type': <String>[]}, {'type': 'rfi'}), isTrue);
      expect(fieldApplies({'type': ['rfi', 'task']}, {'type': 'task'}), isTrue);
      expect(fieldApplies({'type': ['rfi']}, {'type': 'task'}), isFalse);
      expect(fieldApplies({'type': ['rfi']}, {}), isFalse);
    });

    test('fields for a type: applicable, not archived, in sort order', () {
      expect(fieldsFor(defs, 'rfi').map((d) => d['key']), ['trade', 'zone']);
      expect(fieldsFor(defs, 'task').map((d) => d['key']), ['zone']);
    });

    test('only "required" is checked on the phone', () {
      final fields = fieldsFor(defs, 'rfi');
      expect(missingRequired(fields, {}), {'zone': 'Zone'});
      expect(missingRequired(fields, {'zone': '  '}), {'zone': 'Zone'});
      expect(missingRequired(fields, {'zone': 'L3'}), isEmpty);
    });
  });

  group('queue → "waiting to be sent"', () {
    test('a create, a move and a comment are recognised; other writes are not', () {
      final c = pendingFromMutation(method: 'POST', url: '/api/projects/p1/records/rfi', body: {'id': 'abc', 'title': 'Beam'}, label: 'RFI-DRAFT-ABC1 Beam')!;
      expect((c.kind, c.projectId, c.type, c.recordId, c.title), ('create', 'p1', 'rfi', 'abc', 'Beam'));
      final m = pendingFromMutation(method: 'post', url: '/api/projects/p1/records/rfi/r9/actions/answer', body: {'comment': 'ok'}, label: 'x')!;
      expect((m.kind, m.recordId), ('move', 'r9'));
      final k = pendingFromMutation(method: 'post', url: '/api/projects/p1/records/rfi/r9/comments', body: {'body': 'Hello'}, label: 'x')!;
      expect((k.kind, k.title), ('comment', 'Hello'));
      expect(pendingFromMutation(method: 'patch', url: '/api/projects/p1/records/rfi/r9', body: {}, label: 'x'), isNull);
      expect(pendingFromMutation(method: 'post', url: '/api/work-orders/5', body: {}, label: 'x'), isNull);
    });
  });

  group('server refusals', () {
    test('plain message and per-field errors', () {
      const e = HttpFailure(status: 400, message: 'Zone is required.', body: {'fieldErrors': {'zone': 'Zone is required.'}});
      expect(siteErrorText(e, 'fallback'), 'Zone is required.');
      expect(siteFieldErrors(e), {'zone': 'Zone is required.'});
      expect(siteErrorText(const NetworkFailure(), 'fallback'), 'fallback');
      expect(siteFieldErrors(const NetworkFailure()), isEmpty);
      expect(siteFieldErrors(const HttpFailure(status: 400, message: 'x', body: 'html')), isEmpty);
    });
  });
}

void siteImageUrlsTests() {
  group('pictures already on a record', () {
    test('image addresses of the record and its comments, files that are not images left out, capped', () {
      final record = <String, dynamic>{
        'attachments': [
          {'url': 'https://m/a.jpg', 'contentType': 'image/jpeg'},
          {'url': 'https://m/doc.pdf', 'contentType': 'application/pdf'},
          {'url': null, 'contentType': 'image/png'},
        ],
        'comments': [
          {'attachments': [{'url': 'https://m/b.png', 'contentType': 'image/png'}]},
          {'body': 'no attachments'},
        ],
      };
      expect(SiteRecordsRepository.imageUrls(record), ['https://m/a.jpg', 'https://m/b.png']);
      expect(SiteRecordsRepository.imageUrls({}), isEmpty);
      final many = {'attachments': [for (var i = 0; i < 20; i++) {'url': 'https://m/$i.jpg', 'contentType': 'image/jpeg'}]};
      expect(SiteRecordsRepository.imageUrls(many), hasLength(12));
    });
  });

  group('refused writes (conflict log) read back for the Site records screens', () {
    test('a dropped daily-log create (409 RECORD_DATE_EXISTS) is shown with the server reason', () {
      final r = rejectedFromConflict(
        id: 7,
        url: '/api/projects/p1/records/daily_log',
        label: 'DL-DRAFT-9F3A Daily log',
        reason: 'There is already a daily log for 2026-11-17.',
        dropped: true,
      );
      expect(r, isNotNull);
      expect(r!.projectId, 'p1');
      expect(r.type, 'daily_log');
      expect(r.conflictId, 7);
      expect(r.reason, contains('2026-11-17'));
    });

    test('moves and comments are matched too', () {
      expect(rejectedFromConflict(id: 1, url: '/api/projects/p1/records/rfi/r9/actions/close', label: 'x', reason: 'r', dropped: true), isNotNull);
      expect(rejectedFromConflict(id: 2, url: '/api/projects/p1/records/rfi/r9/comments', label: 'x', reason: 'r', dropped: true), isNotNull);
    });

    test('informational notices and other modules are ignored', () {
      expect(rejectedFromConflict(id: 1, url: '/api/projects/p1/records/rfi', label: 'x', reason: 'r', dropped: false), isNull);
      expect(rejectedFromConflict(id: 1, url: '/api/orders/o1/checks', label: 'x', reason: 'r', dropped: true), isNull);
    });

  group('refused writes keep their request so they can be edited and resent', () {
    const url = '/api/projects/p1/records/daily_log';
    final dailyBody = jsonEncode({
      'id': 'abc',
      'title': 'Site diary 2026-11-17',
      'data': {
        'date': '2026-11-17',
        'manpower': [
          {'companyName': 'ACME', 'trade': 'Electrical', 'headcount': 6},
        ],
        'notes': 'Cable tray done',
      },
      'attachments': [
        {'url': '__site_photo_0__', 'name': 'a.jpg'},
      ],
      'customFields': {'zone': 'B'},
    });

    test('the saved body is read back and a create is editable', () {
      final r = rejectedFromConflict(id: 1, url: url, label: 'x', reason: 'r', dropped: true, method: 'post', rawBody: dailyBody)!;
      expect(r.isCreate, isTrue);
      expect(r.canEdit, isTrue);
      expect(r.canResend, isTrue);
      expect(r.body!['id'], 'abc');
    });

    test('old rows without a saved body cannot be edited or resent, but still show', () {
      final r = rejectedFromConflict(id: 1, url: url, label: 'x', reason: 'r', dropped: true)!;
      expect(r.canEdit, isFalse);
      expect(r.canResend, isFalse);
      expect(rejectedFromConflict(id: 2, url: url, label: 'x', reason: 'r', dropped: true, rawBody: 'not json')!.body, isNull);
    });

    test('a move can be resent but has no form to edit', () {
      final r = rejectedFromConflict(id: 1, url: '/api/projects/p1/records/rfi/r9/actions/close', label: 'x', reason: 'r', dropped: true, method: 'post', rawBody: '{}')!;
      expect(r.isCreate, isFalse);
      expect(r.canEdit, isFalse);
      expect(r.canResend, isTrue);
    });

    test('resendBody drops photo references and keeps the rest', () {
      final b = resendBody(jsonDecode(dailyBody) as Map<String, dynamic>);
      expect(b.containsKey('attachments'), isFalse);
      expect(b['id'], 'abc');
      expect(b['customFields'], {'zone': 'B'});
      expect(lostPhotoCount(jsonDecode(dailyBody) as Map<String, dynamic>), isTrue);
      expect(lostPhotoCount(b), isFalse);
    });

    test('daily log form values come back from the saved body', () {
      final i = inputFromBody('daily_log', jsonDecode(dailyBody) as Map<String, dynamic>);
      expect(i.date, '2026-11-17');
      expect(i.trade, 'Electrical');
      expect(i.headcount, '6');
      expect(i.text, 'Cable tray done');
      expect(i.companyName, 'ACME');
    });

    test('inputFromBody undoes newRecordBody for every type', () {
      for (final type in ['rfi', 'observation', 'task', 'daily_log']) {
        final input = NewRecordInput(title: 'T one', text: 'Body text', observationKind: 'safety', date: '2026-11-01', trade: 'HVAC', headcount: '3', companyName: 'Co');
        final body = newRecordBody(type, input);
        final back = inputFromBody(type, body);
        expect(newRecordBody(type, back), body, reason: type);
      }
      expect(inputFromBody('observation', {'title': 'x', 'data': {'observationType': 'safety', 'description': 'd'}}).observationKind, 'safety');
    });

    test('customFieldsFromBody is empty when there are none', () {
      expect(customFieldsFromBody({'title': 'x'}), isEmpty);
    });
  });
  });
}
