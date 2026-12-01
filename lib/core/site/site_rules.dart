/// Site records (RFI, observation, task, daily log…) on the phone — PURE rules, fake-tested in
/// `test/site_rules_test.dart`. Server contract: `../fusion-eco-server/documentation/project-field-output.md` §2
/// (`GET /api/projects/mobile/manifest`, client-minted UUID ids, `X-Client-Mutation-Id`, up to 4 attachments).
///
/// The web partner screens (`fusion-eco-client/app/partner/site`) and `lib/offline/site-records.ts` do the same
/// jobs; keep the three strings below in step with them (the cache key of a read is its URL, so a different
/// string would miss the warmed copy):
///   * [recordListUrl]  == web `recordListUrl` == server `mobileRules.recordListUrl`
///   * [draftLabel]     == web `draftLabel`   == server `draftLabel`
library;

import 'dart:convert';

/// What a phone starts. The other record types are read, answered and commented on, not created here.
const List<String> siteCreateTypes = ['rfi', 'observation', 'task', 'daily_log'];

/// Most pictures on one record or comment (the server keeps 100 on a record, but a queue of big photos is the limit).
const int siteMaxPhotos = 4;

/// The open items of one tool — exactly the string the manifest lists, so a warmed read is found offline.
String recordListUrl(String projectId, String type) => '/api/projects/$projectId/records/$type?open=1&limit=50';

String recordUrl(String projectId, String type, String id) => '/api/projects/$projectId/records/$type/$id';

const String siteManifestUrl = '/api/projects/mobile/manifest';
const String siteTypesUrl = '/api/projects/record-types';
const String siteFieldDefsUrl = '/api/custom-fields/definitions?entityType=projectRecord';

/// `RFI-DRAFT-9F3A`: what a record is called on the phone until the server numbers it.
String draftLabel(String prefix, String clientId) {
  final clean = clientId.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
  final tail = (clean.length > 4 ? clean.substring(0, 4) : clean).toUpperCase();
  return '$prefix-DRAFT-$tail';
}

/// The token a photo carries in the body until the queue swaps in the uploaded address.
String photoPlaceholder(int index) => '__site_photo_${index}__';

class SiteTool {
  const SiteTool({required this.tool, required this.level, required this.canCreate});
  final String tool;
  final String level;
  final bool canCreate;

  factory SiteTool.fromJson(Map<String, dynamic> j) => SiteTool(
        tool: '${j['tool']}',
        level: '${j['level'] ?? 'read'}',
        canCreate: j['canCreate'] == true,
      );

  /// A phone offers "New" only for the four things it starts.
  bool get phoneCanCreate => canCreate && siteCreateTypes.contains(tool);
}

class SiteProject {
  const SiteProject({required this.id, required this.name, required this.code, required this.tools});
  final String id;
  final String name;
  final String? code;
  final List<SiteTool> tools;

  factory SiteProject.fromJson(Map<String, dynamic> j) => SiteProject(
        id: '${j['id']}',
        name: '${j['name'] ?? ''}',
        code: j['projectCode'] as String?,
        tools: [for (final t in (j['tools'] as List? ?? const [])) if (t is Map) SiteTool.fromJson(t.cast<String, dynamic>())],
      );
}

class SiteManifest {
  const SiteManifest({required this.projects, required this.urls, required this.prefixes});
  final List<SiteProject> projects;
  final List<String> urls;
  final Map<String, String> prefixes;

  factory SiteManifest.fromJson(Map<String, dynamic> j) => SiteManifest(
        projects: [for (final p in (j['projects'] as List? ?? const [])) if (p is Map) SiteProject.fromJson(p.cast<String, dynamic>())],
        urls: [for (final u in (j['urls'] as List? ?? const [])) '$u'],
        prefixes: {for (final e in ((j['prefixes'] as Map?) ?? const {}).entries) '${e.key}': '${e.value}'},
      );
}

/// What the new-record form collects. Ported from the web `NewRecordDialog` so the same record looks the same.
class NewRecordInput {
  const NewRecordInput({
    this.title = '',
    this.text = '',
    this.observationKind = 'quality',
    this.date = '',
    this.trade = '',
    this.headcount = '',
    this.companyName,
  });
  final String title;
  final String text;
  final String observationKind;
  final String date;
  final String trade;
  final String headcount;
  final String? companyName;
}

/// Is the form filled enough to save? (The server decides everything else.)
bool canSaveNew(String type, NewRecordInput i) {
  if (type == 'daily_log') return i.date.isNotEmpty;
  final titleOk = i.title.trim().length > 1;
  return type == 'task' ? titleOk : titleOk && i.text.trim().length > 1;
}

/// Request body of a new record (without id, attachments or custom fields).
Map<String, dynamic> newRecordBody(String type, NewRecordInput i, {String diaryTitle = 'Site diary'}) {
  switch (type) {
    case 'rfi':
      return {'title': i.title.trim(), 'data': {'question': i.text.trim()}};
    case 'observation':
      return {'title': i.title.trim(), 'data': {'observationType': i.observationKind, 'description': i.text.trim()}};
    case 'task':
      return {'title': i.title.trim(), 'data': {if (i.text.trim().isNotEmpty) 'description': i.text.trim()}};
    default:
      final n = int.tryParse(i.headcount.trim()) ?? 0;
      return {
        'title': '$diaryTitle ${i.date}',
        'data': {
          'date': i.date,
          if (n > 0)
            'manpower': [
              {
                if ((i.companyName ?? '').isNotEmpty) 'companyName': i.companyName,
                if (i.trade.trim().isNotEmpty) 'trade': i.trade.trim(),
                'headcount': n,
              },
            ],
          if (i.text.trim().isNotEmpty) 'notes': i.text.trim(),
        },
      };
  }
}

/// Mirror of the server's `fieldApplies`: AND across keys, OR within a key; an empty scope applies everywhere.
bool fieldApplies(Map<String, dynamic>? scope, Map<String, String> ctx) {
  final entries = (scope ?? const {}).entries.where((e) => e.value is List && (e.value as List).isNotEmpty);
  if (entries.isEmpty) return true;
  return entries.every((e) {
    final v = ctx[e.key];
    return v != null && v.isNotEmpty && (e.value as List).map((x) => '$x').contains(v);
  });
}

/// The admin-defined fields of site records that apply to [type] and are not archived, in sort order.
List<Map<String, dynamic>> fieldsFor(List<Map<String, dynamic>> defs, String type) {
  final out = defs.where((d) => d['archivedAt'] == null && fieldApplies((d['scope'] as Map?)?.cast<String, dynamic>(), {'type': type})).toList();
  out.sort((a, b) => ((a['sortOrder'] as num?) ?? 0).compareTo((b['sortOrder'] as num?) ?? 0));
  return out;
}

/// Only what a phone can know without the whole rule set: a required field must have a value. Everything else
/// (formats, options) the server checks and answers with `fieldErrors`.
Map<String, String> missingRequired(List<Map<String, dynamic>> fields, Map<String, dynamic> values) {
  final out = <String, String>{};
  for (final f in fields) {
    if (f['required'] != true) continue;
    final v = values['${f['key']}'];
    final empty = v == null || (v is String && v.trim().isEmpty) || (v is List && v.isEmpty);
    if (empty) out['${f['key']}'] = '${f['label']}';
  }
  return out;
}

/// A queued write that belongs to site records, read back from its URL (to show "waiting to be sent").
class PendingSiteWork {
  const PendingSiteWork({required this.kind, required this.projectId, required this.type, required this.recordId, required this.label, required this.title});
  final String kind; // create | move | comment
  final String projectId;
  final String type;
  final String? recordId;
  final String label;
  final String title;
}

final RegExp _recordUrl = RegExp(r'^/api/projects/([^/]+)/records/([^/]+)(?:/([^/]+)(?:/(actions/[^/]+|comments))?)?$');

PendingSiteWork? pendingFromMutation({required String method, required String url, required dynamic body, required String label}) {
  if (method.toLowerCase() != 'post') return null;
  final m = _recordUrl.firstMatch(url.split('?').first);
  if (m == null) return null;
  final id = m.group(3);
  final tail = m.group(4);
  final data = body is Map ? body : const {};
  return PendingSiteWork(
    kind: id == null ? 'create' : (tail == 'comments' ? 'comment' : 'move'),
    projectId: m.group(1)!,
    type: m.group(2)!,
    recordId: id ?? (data['id'] as String?),
    label: label,
    title: '${data['title'] ?? data['body'] ?? ''}'.trim(),
  );
}

/// A site-record write the server refused for good (a 4xx such as 409 `RECORD_DATE_EXISTS`, "There is already a
/// daily log for 2026-11-17."). The offline flush drops it from the queue and logs it in the conflict log; this
/// is that log row read back, so the Site records screens can say "Not sent" instead of letting it vanish.
/// [url] and [body] are the refused request itself (null for rows logged before the phone kept them), so the
/// person can edit and resend it, or send it again unchanged.
class RejectedSiteWork {
  const RejectedSiteWork({
    required this.conflictId,
    required this.projectId,
    required this.type,
    required this.label,
    required this.reason,
    this.url = '',
    this.method = 'post',
    this.body,
    this.isCreate = false,
  });
  final int conflictId;
  final String projectId;
  final String type;
  final String label;
  final String reason;
  final String url;
  final String method;

  /// The saved JSON body (null when it was not kept).
  final Map<String, dynamic>? body;

  /// True for a new record (POST to the register), the only kind with a form to edit.
  final bool isCreate;

  /// Can it go back in the queue as it is?
  bool get canResend => body != null;

  /// Can the original form be reopened with the saved values?
  bool get canEdit => isCreate && body != null;
}

Map<String, dynamic>? _decodeBody(String? raw) {
  if (raw == null || raw.isEmpty) return null;
  try {
    final v = jsonDecode(raw);
    return v is Map ? v.cast<String, dynamic>() : null;
  } catch (_) {
    return null;
  }
}

/// null when the conflict row is not a refused site-record write (informational notices, other modules).
/// [method] / [rawBody] are the saved request (see `SyncConflict`); both may be null on old rows.
RejectedSiteWork? rejectedFromConflict({
  required int id,
  required String url,
  required String label,
  required String reason,
  required bool dropped,
  String? method,
  String? rawBody,
}) {
  if (!dropped) return null;
  final m = _recordUrl.firstMatch(url.split('?').first);
  if (m == null) return null;
  return RejectedSiteWork(
    conflictId: id,
    projectId: m.group(1)!,
    type: m.group(2)!,
    label: label,
    reason: reason,
    url: url,
    method: (method == null || method.isEmpty) ? 'post' : method.toLowerCase(),
    body: _decodeBody(rawBody),
    isCreate: m.group(3) == null && (method == null || method.toLowerCase() == 'post'),
  );
}

/// The body to send again: the saved one without photo references. The photo bytes were deleted from the queue
/// when the write was refused, and their `__site_photo_N__` placeholders would be sent as-is, so they go.
Map<String, dynamic> resendBody(Map<String, dynamic> saved) => {
      for (final e in saved.entries)
        if (e.key != 'attachments') e.key: e.value,
    };

/// Does the saved body mention photos that cannot be sent again?
bool lostPhotoCount(Map<String, dynamic>? saved) => (saved?['attachments'] is List) && (saved!['attachments'] as List).isNotEmpty;

/// The form values behind a saved create body (the reverse of [newRecordBody]), so the sheet opens pre-filled.
NewRecordInput inputFromBody(String type, Map<String, dynamic> body, {String? companyName}) {
  final data = body['data'] is Map ? (body['data'] as Map).cast<String, dynamic>() : const <String, dynamic>{};
  String s(Object? v) => v == null ? '' : '$v';
  switch (type) {
    case 'rfi':
      return NewRecordInput(title: s(body['title']), text: s(data['question']), companyName: companyName);
    case 'observation':
      return NewRecordInput(title: s(body['title']), text: s(data['description']), observationKind: s(data['observationType']).isEmpty ? 'quality' : s(data['observationType']), companyName: companyName);
    case 'task':
      return NewRecordInput(title: s(body['title']), text: s(data['description']), companyName: companyName);
    default:
      final people = data['manpower'] is List && (data['manpower'] as List).isNotEmpty && (data['manpower'] as List).first is Map ? ((data['manpower'] as List).first as Map).cast<String, dynamic>() : const <String, dynamic>{};
      return NewRecordInput(
        date: s(data['date']),
        trade: s(people['trade']),
        headcount: s(people['headcount']),
        text: s(data['notes']),
        companyName: s(people['companyName']).isEmpty ? companyName : s(people['companyName']),
      );
  }
}

/// The admin-defined field values saved with a refused create.
Map<String, dynamic> customFieldsFromBody(Map<String, dynamic> body) => body['customFields'] is Map ? (body['customFields'] as Map).cast<String, dynamic>() : <String, dynamic>{};

