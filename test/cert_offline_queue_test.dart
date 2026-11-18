// Certification (BOC readiness) airplane-mode walk, end to end on the phone
// side (2026-11-14): a real SyncClient + CertRepository over a fake server,
// DB and a connectivity switch. Covers what the device test (PENDING P-037)
// checks by hand: saves queue per item with no signal, the item pager still
// shows them after a reload, and on reconnect the queue replays in order with
// the photo uploaded first and its placeholder swapped for the real URL.
import 'dart:typed_data';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:technician_portal/admin/cert/admin_cert_sync.dart';
import 'package:technician_portal/core/offline/offline_db.dart';
import 'package:technician_portal/core/offline/queue_bus.dart';
import 'package:technician_portal/core/offline/sync_client.dart';
import 'package:technician_portal/data/cert_repository.dart';
import 'package:technician_portal/state/cert_controller.dart';

import 'snag_test_rig.dart';

/// Airplane mode on/off.
class _Switch implements Connectivity {
  bool online = true;
  @override
  Future<List<ConnectivityResult>> checkConnectivity() async => [online ? ConnectivityResult.wifi : ConnectivityResult.none];
  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged => const Stream.empty();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// RigDb plus the read cache SyncClient.syncGet falls back to when offline.
class _CacheDb extends RigDb {
  final cache = <String, CachedEntity>{};
  @override
  Future<CachedEntity?> readCache(String url) async => cache[url];
  @override
  Future<void> writeCache(String url, dynamic body, Duration ttl) async =>
      cache[url] = CachedEntity(body: body, cachedAt: DateTime.now(), ttlMs: ttl.inMilliseconds);
}

const _insp = 'insp-1';
const _a = 'FAS-03-004';
const _b = 'FAS-03-005';
final _jpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 9, 9, 9]);

void main() {
  late _Switch net;
  late _CacheDb db;
  late RigApi api;
  late SyncClient sync;
  late CertRepository repo;
  late Map<String, Map<String, dynamic>> server; // itemId → stored result
  late List<Map<String, dynamic>> patches;
  var assignedReads = 0;

  setUp(() {
    net = _Switch();
    db = _CacheDb();
    server = {};
    patches = [];
    assignedReads = 0;
    api = RigApi((method, path, data, query) {
      if (method == 'POST' && path == '/api/upload/image') {
        return {'success': true, 'data': {'url': 'https://files.example/after-${patches.length}.jpg'}};
      }
      if (method == 'GET' && path == '/api/certification/technician/assigned') {
        assignedReads++;
        return {
          'success': true,
          'data': [
            {
              'id': 'p1',
              'inspections': [
                {'id': _insp, 'templateCode': 'FAS-03', 'counts': {'total': 31, 'blank': 31 - server.length}},
              ],
            },
          ],
        };
      }
      if (method == 'GET' && path == '/api/certification/inspections/$_insp') {
        return {
          'success': true,
          'data': {'id': _insp, 'templateCode': 'FAS-03', 'results': {for (final e in server.entries) e.key: e.value}},
        };
      }
      final m = RegExp(r'^/api/certification/inspections/([^/]+)/items/(.+)$').firstMatch(path);
      if (method == 'PATCH' && m != null) {
        final body = Map<String, dynamic>.from(data as Map);
        patches.add({'item': Uri.decodeComponent(m.group(2)!), ...body});
        final stored = {...?server[m.group(2)!], ...body..remove('clientSavedAt'), 'at': DateTime.now().toUtc().toIso8601String()};
        server[Uri.decodeComponent(m.group(2)!)] = stored;
        return {'success': true, 'data': {'result': stored, 'replayed': false, 'defect': null}};
      }
      throw StateError('unexpected $method $path');
    });
    sync = SyncClient(api: api, db: db, bus: QueueBus(), connectivity: net);
    repo = CertRepository(sync: sync);
  });

  Future<void> settle() async {
    for (var i = 0; i < 40; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
  }

  test('no signal: every save queues, the pager keeps the answers, reconnect replays in order with the photo', () async {
    // Warm the cache online first (what the manifest prefetch does before the walk).
    await repo.inspection(_insp);
    api.calls.clear();

    net.online = false;
    final s1 = await repo.saveItem(
      inspectionId: _insp,
      itemId: _a,
      fields: {'status': 'unsatisfactory', 'finding': 'Panel shows 2 faults'},
      attempt: 0,
      newPhotos: [(bytes: _jpeg, fileName: 'panel.jpg')],
    );
    final s2 = await repo.saveItem(inspectionId: _insp, itemId: _b, fields: {'status': 'satisfactory'}, attempt: 0);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    final s3 = await repo.saveItem(
      inspectionId: _insp,
      itemId: _a,
      fields: {'status': 'unsatisfactory', 'finding': 'Panel shows 2 faults; loop 3 short'},
      attempt: 0,
    );

    expect([s1.synced, s2.synced, s3.synced], [false, false, false]);
    expect(db.queue, hasLength(3), reason: 'one queued PATCH per save');
    expect(api.calls, isEmpty, reason: 'nothing leaves the phone in airplane mode');
    expect(db.queue.first.attachments, hasLength(1), reason: 'the photo waits in the queue, not uploaded inline');

    // Reload while still offline: cached server copy + local overlay.
    final offlineView = await repo.inspection(_insp);
    expect(offlineView['fromCache'], isTrue);
    final results = offlineView['results'] as Map;
    expect(results[_b]['status'], 'satisfactory');
    expect(results[_a]['finding'], 'Panel shows 2 faults; loop 3 short', reason: 'latest local answer wins');
    final photos = results[_a]['photos'] as List;
    expect(photos, hasLength(1), reason: 'a later save without photos keeps the queued one');
    expect(photos.single['pending'], isTrue);

    // Signal back.
    net.online = true;
    await sync.flushQueue();
    await settle();

    expect(db.queue, isEmpty);
    expect(db.conflicts, isEmpty);
    expect(api.calls, [
      'POST /api/upload/image',
      'PATCH /api/certification/inspections/$_insp/items/$_a',
      'PATCH /api/certification/inspections/$_insp/items/$_b',
      'PATCH /api/certification/inspections/$_insp/items/$_a',
    ], reason: 'photo first, then the saves in the order they were made');
    final firstPhoto = ((patches.first['photos'] as List).single as Map)['url'] as String;
    expect(firstPhoto, startsWith('https://files.example/'), reason: 'placeholder swapped for the uploaded URL');
    expect(patches.every((p) => p['attempt'] == 0 && p['clientSavedAt'] is String), isTrue, reason: 'replay keys for the server guard');
    expect(server[_a]!['finding'], 'Panel shows 2 faults; loop 3 short');

    // Online reload: the server holds everything, so the overlay is dropped.
    final onlineView = await repo.inspection(_insp);
    expect(onlineView['fromCache'], isFalse);
    expect((onlineView['results'] as Map)[_a]['finding'], 'Panel shows 2 faults; loop 3 short');
    expect(db.meta['cert:overlay:$_insp'], '{}', reason: 'local copies cleared once the server caught up');
  });

  test('online save goes straight through and leaves no local copy', () async {
    final s = await repo.saveItem(inspectionId: _insp, itemId: _b, fields: {'status': 'satisfactory'}, attempt: 0);
    expect(s.synced, isTrue);
    expect(db.queue, isEmpty);
    expect(api.calls, ['PATCH /api/certification/inspections/$_insp/items/$_b']);
    expect(db.meta['cert:overlay:$_insp'], '{}');
  });

  test('when queued saves reach the server, the assigned list re-reads (no stale "0/13" after signal returns)', () async {
    final container = ProviderContainer(overrides: [certSyncClientProvider.overrideWithValue(sync)]);
    addTearDown(container.dispose);
    final sub = container.listen(certAssignedProvider, (_, _) {});
    container.read(certReplayRefreshProvider); // what the screens watch
    await container.read(certAssignedProvider.future);
    expect(assignedReads, 1);

    net.online = false;
    await container.read(certRepositoryProvider).saveItem(inspectionId: _insp, itemId: _b, fields: {'status': 'satisfactory'}, attempt: 0);
    net.online = true;
    await sync.flushQueue();
    await settle();
    await container.read(certAssignedProvider.future);
    expect(assignedReads, 2, reason: 'the replay hook invalidated the list');
    sub.close();
  });

  test('the assigned list counts answers still waiting in the queue', () async {
    await repo.assigned(); // warm the cache online
    await repo.inspection(_insp);
    net.online = false;
    await repo.saveItem(inspectionId: _insp, itemId: _a, fields: {'status': 'satisfactory'}, attempt: 0);
    await repo.saveItem(inspectionId: _insp, itemId: _b, fields: {'status': 'na', 'reason': 'not fitted'}, attempt: 0);
    final offline = await repo.assigned();
    final row = ((offline.single['inspections'] as List).single as Map);
    expect(row['counts']['blank'], 29, reason: '31 items, 2 answered on the phone');
    expect(row['queued'], isTrue);

    net.online = true;
    await sync.flushQueue();
    await settle();
    final online = await repo.assigned();
    final after = ((online.single['inspections'] as List).single as Map);
    expect(after['counts']['blank'], 29, reason: 'server numbers once the queue is empty');
    expect(after['queued'], isNull);
  });
}

