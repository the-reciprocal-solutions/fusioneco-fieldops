import 'dart:async';
import 'dart:math';

import '../admin/core/media/photo_picker.dart' show PickedPhoto;
import '../core/floorplan/floor_plan_image_cache.dart';
import '../core/network/envelope.dart';
import '../core/offline/sync_client.dart';
import '../core/site/site_rules.dart';

/// Site records (RFI, daily log, observation, task…) — data access for the phone.
/// Server: `fusion-eco-server/src/routes/projectRecordRoutes.ts` + `projectMobileRoutes.ts`;
/// contract in `documentation/project-field-output.md` §2.
///
/// **Offline contract.** Reads go through [SyncClient.syncGet] (network with a write-through cache, so a screen
/// opened with no signal shows the last copy). [warm] reads every URL the server's manifest lists, each open
/// record and the custom-field definitions into that cache, so a site with no signal still has them.
/// Writes go through [SyncClient.syncRequest]: a new record carries a **client-minted UUID** as `id` (a replay can
/// never create it twice) and shows as `RFI-DRAFT-9F3A` until the server numbers it; photos ride the queue as
/// [QueuedAttachment]s whose `__site_photo_N__` placeholder in the body is swapped for the uploaded address at
/// flush time (the same mechanism checklist photos use). A move the record already left is refused by the
/// server's state machine (4xx) and lands in the conflict log, so it is shown, never silently lost.
class SiteRecordsRepository {
  // ignore: prefer_initializing_formals — the public `sync:` name matches the other repositories.
  SiteRecordsRepository({required SyncClient sync, FloorPlanImageCache? photos}) : _sync = sync, _photos = photos;

  final SyncClient _sync;

  /// Pictures already on records, kept as files so they can be shown with no signal (null in tests).
  final FloorPlanImageCache? _photos;
  static const _maxPhotosPerRecord = 12;
  static const entityType = 'site_record';
  static const _day = Duration(days: 1);
  static final _rand = Random.secure();

  /// RFC 4122 v4, made here so the record id exists before any network call.
  static String newId() {
    final b = List<int>.generate(16, (_) => _rand.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    String h(int i) => b[i].toRadixString(16).padLeft(2, '0');
    return '${h(0)}${h(1)}${h(2)}${h(3)}-${h(4)}${h(5)}-${h(6)}${h(7)}-${h(8)}${h(9)}-${h(10)}${h(11)}${h(12)}${h(13)}${h(14)}${h(15)}';
  }

  Future<({SiteManifest manifest, bool fromCache})> manifest() async {
    final r = await _sync.syncGet(siteManifestUrl, ttl: _day);
    return (manifest: SiteManifest.fromJson(unwrapMap(r.data)), fromCache: r.fromCache);
  }

  /// Type catalog: label, plural and prefix of every record type.
  Future<List<Map<String, dynamic>>> types() async {
    final r = await _sync.syncGet(siteTypesUrl, ttl: _day);
    final data = unwrapMap(r.data);
    return [for (final t in (data['types'] as List? ?? const [])) if (t is Map) t.cast<String, dynamic>()];
  }

  Future<({List<Map<String, dynamic>> items, bool fromCache})> list(String projectId, String type) async {
    final r = await _sync.syncGet(recordListUrl(projectId, type), ttl: _day);
    final data = unwrapMap(r.data);
    return (items: [for (final i in (data['items'] as List? ?? const [])) if (i is Map) i.cast<String, dynamic>()], fromCache: r.fromCache);
  }

  Future<({Map<String, dynamic> record, bool fromCache})> detail(String projectId, String type, String id) async {
    final r = await _sync.syncGet(recordUrl(projectId, type, id), ttl: _day);
    final record = unwrapMap(r.data);
    // With signal: keep this record's pictures on the phone too, in the background.
    if (!r.fromCache) unawaited(cachePhotos(record));
    return (record: record, fromCache: r.fromCache);
  }

  /// The image addresses on a record and on its comments (files that are not images are left alone).
  static List<String> imageUrls(Map<String, dynamic> record) {
    final out = <String>[];
    void take(Object? list) {
      for (final a in (list as List? ?? const [])) {
        if (a is Map && a['url'] != null && '${a['contentType'] ?? ''}'.startsWith('image/')) out.add('${a['url']}');
      }
    }

    take(record['attachments']);
    for (final c in (record['comments'] as List? ?? const [])) {
      if (c is Map) take(c['attachments']);
    }
    return out.take(_maxPhotosPerRecord).toList();
  }

  /// Downloads the record's pictures into the file cache (each at most once). One that fails is skipped. Never throws.
  Future<void> cachePhotos(Map<String, dynamic> record) async {
    final cache = _photos;
    if (cache == null) return;
    for (final u in imageUrls(record)) {
      try {
        await cache.getOrDownload(u);
      } catch (_) {
        // not available offline yet; the next online open tries again
      }
    }
  }

  /// Admin-defined extra fields of site records (all types; [fieldsFor] picks the ones that apply).
  Future<List<Map<String, dynamic>>> fieldDefinitions() async {
    try {
      final r = await _sync.syncGet(siteFieldDefsUrl, ttl: const Duration(days: 7));
      return unwrapList(r.data).map((d) => Map<String, dynamic>.from(d)).toList();
    } catch (_) {
      return const []; // a form without extra fields is better than no form
    }
  }

  /// Saves what the manifest lists, every open record, and the field definitions, 4 at a time.
  /// A single failure never stops the rest. Needs a connection; returns how many were saved / failed.
  Future<({int ok, int bad, int total})> warm({void Function(int done, int total)? onProgress}) async {
    final m = (await manifest()).manifest;
    final urls = <String>{...m.urls, siteTypesUrl, siteFieldDefsUrl};
    for (final p in m.projects) {
      for (final t in p.tools) {
        try {
          final l = await list(p.id, t.tool);
          for (final it in l.items.take(30)) {
            urls.add(recordUrl(p.id, t.tool, '${it['id']}'));
          }
        } catch (_) {
          // one register that fails must not stop the rest
        }
      }
    }
    final all = urls.toList();
    var done = 0;
    var ok = 0;
    var bad = 0;
    for (var i = 0; i < all.length; i += 4) {
      await Future.wait(all.skip(i).take(4).map((u) async {
        try {
          final r = await _sync.syncGet(u, ttl: _day);
          final body = r.data is Map ? (r.data as Map)['data'] : null;
          if (body is Map && body['attachments'] != null) await cachePhotos(body.cast<String, dynamic>());
          ok++;
        } catch (_) {
          bad++;
        }
        done++;
        onProgress?.call(done, all.length);
      }));
    }
    return (ok: ok, bad: bad, total: all.length);
  }

  List<QueuedAttachment> _attachments(List<PickedPhoto> photos) => [
        for (var i = 0; i < photos.length && i < siteMaxPhotos; i++)
          QueuedAttachment(bytes: photos[i].bytes, fileName: photos[i].name.isEmpty ? 'photo-${i + 1}.jpg' : photos[i].name, placeholder: photoPlaceholder(i)),
      ];

  List<Map<String, dynamic>> _refs(List<QueuedAttachment> a) => [
        for (final x in a) {'key': null, 'url': x.placeholder, 'name': x.fileName, 'contentType': 'image/jpeg'},
      ];

  /// Creates a record: live when online, parked in the queue when not.
  Future<({SyncedWrite write, String clientId, String label})> create(
    String projectId,
    String type,
    String prefix,
    Map<String, dynamic> body, {
    List<PickedPhoto> photos = const [],
    Map<String, dynamic>? customFields,
  }) async {
    final id = newId();
    final label = draftLabel(prefix, id);
    final att = _attachments(photos);
    final payload = {
      ...body,
      'id': id,
      if (att.isNotEmpty) 'attachments': _refs(att),
      if (customFields != null && customFields.isNotEmpty) 'customFields': customFields,
    };
    final w = await _sync.syncRequest(
      'post',
      '/api/projects/$projectId/records/$type',
      data: payload,
      label: '$label ${body['title'] ?? ''}'.trim(),
      attachments: att,
      entityType: entityType,
      entityId: id,
    );
    return (write: w, clientId: id, label: label);
  }

  Future<SyncedWrite> move(String projectId, String type, String id, String action, {String? comment, String? label}) => _sync.syncRequest(
        'post',
        '/api/projects/$projectId/records/$type/$id/actions/$action',
        data: {'comment': ?((comment ?? '').trim().isEmpty ? null : comment!.trim())},
        label: label ?? action,
        entityType: entityType,
        entityId: id,
      );

  Future<SyncedWrite> comment(String projectId, String type, String id, String text, {List<PickedPhoto> photos = const [], String? label}) {
    final att = _attachments(photos);
    return _sync.syncRequest(
      'post',
      '/api/projects/$projectId/records/$type/$id/comments',
      data: {'body': text, if (att.isNotEmpty) 'attachments': _refs(att)},
      label: label ?? 'Comment',
      attachments: att,
      entityType: entityType,
      entityId: id,
    );
  }

  /// Work still waiting on this phone (creates, moves, comments), newest first.
  Future<List<PendingSiteWork>> pending({String? projectId}) async {
    final rows = await _sync.db.listMutations();
    final out = <PendingSiteWork>[];
    for (final m in rows) {
      final p = pendingFromMutation(method: m.method, url: m.url, body: m.body, label: m.label);
      if (p == null || (projectId != null && p.projectId != projectId)) continue;
      out.add(p);
    }
    return out.reversed.toList();
  }

  /// Writes the server refused for good (e.g. a second daily log for a date), still shown until dismissed.
  /// The flush already moved them out of the queue into the conflict log; this reads that log back.
  Future<List<RejectedSiteWork>> rejected({String? projectId}) async {
    final out = <RejectedSiteWork>[];
    for (final c in await _sync.db.listConflicts()) {
      final r = rejectedFromConflict(id: c.id, url: c.url, label: c.label, reason: c.reason, dropped: c.dropped, method: c.method, rawBody: c.body);
      if (r == null || (projectId != null && r.projectId != projectId)) continue;
      out.add(r);
    }
    return out;
  }

  /// Puts a refused write back in the queue as a new write (same URL, saved body or the edited [body]) and removes
  /// it from the "Not sent" list. Photos are not kept when a write is refused, so they are not sent again.
  Future<SyncedWrite> resendRejected(RejectedSiteWork r, {Map<String, dynamic>? body}) async {
    final saved = body ?? r.body;
    if (saved == null) throw StateError('No saved request to send again');
    final payload = resendBody(saved);
    final id = payload['id'] as String?;
    final w = await _sync.syncRequest(
      r.method,
      r.url,
      data: payload,
      label: r.label,
      entityType: entityType,
      entityId: id,
    );
    await _sync.db.deleteConflict(r.conflictId);
    _sync.bus.notify();
    return w;
  }

  Future<void> dismissRejected(int conflictId) async {
    await _sync.db.deleteConflict(conflictId);
    _sync.bus.notify();
  }

  // ── your own morning summary (server: services/records/digestService.ts) ──

  Future<Map<String, dynamic>> digestSettings() async {
    final r = await _sync.syncGet('/api/projects/digest-settings', ttl: const Duration(hours: 1));
    return unwrapMap(r.data);
  }

  Future<SyncedWrite> saveDigestSettings({required bool on, int? hour, List<int>? days}) => _sync.syncRequest(
        'put',
        '/api/projects/digest-settings',
        data: {'on': on, 'hour': ?hour, 'days': ?days},
        label: 'Daily summary',
      );
}
