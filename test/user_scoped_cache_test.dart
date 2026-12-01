// Two users on one phone: cached lists and queued writes belong to whoever
// saved them. Plain SQLite (sqflite_common_ffi) stands in for SQLCipher.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:technician_portal/core/offline/offline_db.dart';
import 'package:technician_portal/core/offline/sync_client.dart';

PendingMutation _m(String id, String? user) => PendingMutation(
  clientMutationId: id,
  method: 'post',
  url: '/x',
  body: null,
  label: id,
  attempts: 0,
  createdAt: DateTime(2026, 11, 20),
  userId: user,
);

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  test('cache keys carry the owner, so users never share a slot', () {
    const url = '/api/projects/p/records/rfi';
    final a = SyncClient.scopedCacheKey('user-a', url, {'page': 1});
    final b = SyncClient.scopedCacheKey('user-b', url, {'page': 1});
    expect(a, 'u:user-a|$url?page=1');
    expect(a, isNot(b));
    expect(SyncClient.scopedCacheKey('user-a', url, null), 'u:user-a|$url');
  });

  test('user B cannot read the list user A cached; A still can', () async {
    final dir = await Directory.systemTemp.createTemp('scoped_cache');
    final raw = await databaseFactoryFfi.openDatabase(
      '${dir.path}/c.db',
      options: OpenDatabaseOptions(version: OfflineDb.schemaVersion, onCreate: (db, _) => OfflineDb.createSchema(db)),
    );
    final db = OfflineDb.wrap(raw);
    const url = '/api/projects/p/records/rfi';
    await db.writeCache(SyncClient.scopedCacheKey('user-a', url, null), [
      {'title': 'A secret RFI'},
    ], const Duration(days: 1));
    expect(await db.readCache(SyncClient.scopedCacheKey('user-b', url, null)), isNull);
    expect((await db.readCache(SyncClient.scopedCacheKey('user-a', url, null)))!.body, isNotEmpty);
    await raw.close();
    await dir.delete(recursive: true);
  });

  test('a queued write is only sendable by its owner (unowned legacy rows stay sendable)', () {
    final all = [_m('a1', 'user-a'), _m('b1', 'user-b'), _m('old', null)];
    expect(SyncClient.sendableFor('user-a', all).map((m) => m.clientMutationId), ['a1', 'old']);
    expect(SyncClient.sendableFor('user-b', all).map((m) => m.clientMutationId), ['b1', 'old']);
    expect(SyncClient.sendableFor(null, all).map((m) => m.clientMutationId), ['old']);
  });

  test('the owner survives a trip through the database', () async {
    final dir = await Directory.systemTemp.createTemp('scoped_queue');
    final raw = await databaseFactoryFfi.openDatabase(
      '${dir.path}/q.db',
      options: OpenDatabaseOptions(version: OfflineDb.schemaVersion, onCreate: (db, _) => OfflineDb.createSchema(db)),
    );
    final db = OfflineDb.wrap(raw);
    await db.enqueue(_m('a1', 'user-a'));
    expect((await db.listMutations()).single.userId, 'user-a');
    await raw.close();
    await dir.delete(recursive: true);
  });
}
