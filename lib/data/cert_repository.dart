import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import '../core/network/envelope.dart';
import '../core/offline/sync_client.dart';

/// Certification / BOC readiness data access (docs/certification-boc.md;
/// server `fusion-eco-server/src/routes/certificationRoutes.ts`).
///
/// **Offline contract.** Reads go through [SyncClient.syncGet] (network with
/// a write-through cache; the server's `/api/sync/manifest` lists the
/// assigned inspections so `prefetchOfflineBundle` warms them before the
/// walk). Every item save is ONE `PATCH /inspections/:id/items/:itemId`
/// through [SyncClient.syncRequest] with `queueOnServerError: true`, so a
/// plant-room walk with no signal queues per item and replays in order.
///
/// **Safe to replay.** Each save carries `attempt` and `clientSavedAt`; the
/// server ignores a save for an older attempt, or one older than what it
/// already holds for the same attempt (certInspectionService.saveItem), so a
/// replay after a lost response never rolls an answer back.
///
/// **Photos wait for signal.** Unlike `uploadMedia` (direct upload), item
/// photos ride the queue as [QueuedAttachment]s: the body carries a
/// `__pending_cert_*__` placeholder that the flush swaps for the uploaded URL
/// — the same mechanism the checklist photos use.
///
/// **Local overlay.** A queued save is not on the server yet, so the item
/// pager would show the old answer after a reload. The last answer per item is
/// kept in the offline DB meta table (`cert:overlay:<inspectionId>`) and laid
/// over the server copy until the server holds an answer at least as new.
class CertRepository {
  // ignore: prefer_initializing_formals — the public `sync:` name matches the other repositories.
  CertRepository({required SyncClient sync}) : _sync = sync;

  final SyncClient _sync;
  static const entityType = 'certification';
  static const _base = '/api/certification';
  final _rand = Random();

  String _overlayKey(String inspectionId) => 'cert:overlay:$inspectionId';

  /// My projects and their template runs. A run with saves still waiting in
  /// the queue gets its answered count from the cached run + local overlay,
  /// so the list says 3/13 right after an offline save instead of the server's
  /// 2/13 until the flush (seen on a phone, 2026-11-14). `queued: true` marks it.
  Future<List<Map<String, dynamic>>> assigned() async {
    final read = await _sync.syncGet('$_base/technician/assigned');
    final projects = unwrapList(read.data).map((p) => Map<String, dynamic>.from(p)).toList();
    final pending = await _sync.db.pendingEntityIds(entityType);
    if (pending.isEmpty) return projects;
    for (final project in projects) {
      final rows = (project['inspections'] as List?) ?? const [];
      final next = <Map<String, dynamic>>[];
      for (final r in rows) {
        final row = Map<String, dynamic>.from(r as Map);
        final id = '${row['id']}';
        if (pending.contains(id)) {
          try {
            final run = await inspection(id);
            final results = (run['results'] as Map?) ?? const {};
            final answered = results.values.where((v) => v is Map && '${v['status'] ?? ''}'.isNotEmpty).length;
            final counts = Map<String, dynamic>.from((row['counts'] as Map?) ?? const {});
            final total = asInt(counts['total']) ?? answered;
            counts['blank'] = max(0, total - answered);
            row['counts'] = counts;
            row['queued'] = true;
          } catch (_) {
            // No cached copy of the run: keep the server's numbers.
          }
        }
        next.add(row);
      }
      project['inspections'] = next;
    }
    return projects;
  }

  /// One template run with its items, brief, results (+ local overlay) and defects.
  Future<Map<String, dynamic>> inspection(String id) async {
    final read = await _sync.syncGet('$_base/inspections/$id');
    final data = Map<String, dynamic>.from(unwrapMap(read.data));
    final results = Map<String, dynamic>.from((data['results'] as Map?) ?? const {});
    final overlay = await _readOverlay(id);
    var changed = false;
    overlay.forEach((itemId, local) {
      final server = results[itemId] as Map?;
      final serverAt = DateTime.tryParse('${server?['at'] ?? ''}');
      final localAt = DateTime.tryParse('${(local as Map)['at'] ?? ''}');
      if (server != null && serverAt != null && localAt != null && !serverAt.isBefore(localAt) && read.fromCache == false) {
        changed = true; // the server caught up: drop the local copy below
        return;
      }
      results[itemId] = {...?server?.cast<String, dynamic>(), ...local.cast<String, dynamic>()};
    });
    if (changed) {
      overlay.removeWhere((itemId, local) {
        final server = results[itemId] as Map?;
        final serverAt = DateTime.tryParse('${server?['at'] ?? ''}');
        final localAt = DateTime.tryParse('${(local as Map)['at'] ?? ''}');
        return serverAt != null && localAt != null && !serverAt.isBefore(localAt);
      });
      await _writeOverlay(id, overlay);
    }
    data['results'] = results;
    data['fromCache'] = read.fromCache;
    return data;
  }

  Future<Map<String, dynamic>> reinspect(String projectId) async {
    final read = await _sync.syncGet('$_base/projects/$projectId/reinspect');
    return unwrapMap(read.data);
  }

  /// Saves one item. [newPhotos] are captured bytes not uploaded yet; they are
  /// appended after [keptPhotos] (already-uploaded URLs). Returns true when it
  /// reached the server, false when it was queued.
  Future<({bool synced, Map<String, dynamic>? response})> saveItem({
    required String inspectionId,
    required String itemId,
    required Map<String, dynamic> fields,
    required int attempt,
    List<Map<String, dynamic>>? keptPhotos,
    List<({Uint8List bytes, String fileName})> newPhotos = const [],
  }) async {
    final now = DateTime.now().toUtc().toIso8601String();
    final attachments = <QueuedAttachment>[];
    final body = <String, dynamic>{...fields, 'attempt': attempt, 'clientSavedAt': now};
    if (keptPhotos != null || newPhotos.isNotEmpty) {
      final photos = <Map<String, dynamic>>[...?keptPhotos];
      for (final p in newPhotos) {
        final placeholder = '__pending_cert_${DateTime.now().microsecondsSinceEpoch}_${_rand.nextInt(1 << 30)}__';
        attachments.add(QueuedAttachment(bytes: p.bytes, fileName: p.fileName, placeholder: placeholder, field: 'image'));
        photos.add({'url': placeholder, 'capturedAt': now});
      }
      body['photos'] = photos;
    }
    final write = await _sync.syncRequest(
      'PATCH',
      '$_base/inspections/$inspectionId/items/${Uri.encodeComponent(itemId)}',
      data: body,
      label: 'Certification item $itemId',
      attachments: attachments,
      entityType: entityType,
      entityId: inspectionId,
      queueOnServerError: true,
    );
    // Keep the answer locally until the server holds it (see class comment).
    final overlay = await _readOverlay(inspectionId);
    final local = <String, dynamic>{...fields, 'attempt': attempt, 'at': now};
    if (body['photos'] != null) {
      local['photos'] = (body['photos'] as List).map((p) => {...(p as Map).cast<String, dynamic>(), if ('${p['url']}'.startsWith('__pending_cert_')) 'pending': true}).toList();
    }
    if (write.synced) {
      overlay.remove(itemId);
    } else {
      overlay[itemId] = {...?(overlay[itemId] as Map?)?.cast<String, dynamic>(), ...local};
    }
    await _writeOverlay(inspectionId, overlay);
    final resp = write.synced ? unwrapMap(write.data) : null;
    return (synced: write.synced, response: resp);
  }

  Future<bool> submit(String inspectionId) async {
    final write = await _sync.syncRequest(
      'POST',
      '$_base/inspections/$inspectionId/submit',
      label: 'Submit certification template',
      entityType: entityType,
      entityId: inspectionId,
      queueOnServerError: true,
    );
    return write.synced;
  }

  Future<Map<String, dynamic>> _readOverlay(String id) async {
    final raw = await _sync.db.readMeta(_overlayKey(id));
    if (raw == null || raw.isEmpty) return {};
    try {
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return {};
    }
  }

  Future<void> _writeOverlay(String id, Map<String, dynamic> overlay) =>
      _sync.db.writeMeta(_overlayKey(id), jsonEncode(overlay));
}

