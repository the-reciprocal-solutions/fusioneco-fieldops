// ignore_for_file: prefer_initializing_formals — named params cannot be private
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';

import '../../app/env.dart';
import '../network/api_client.dart';
import '../network/api_exception.dart';
import 'flush_policy.dart';
import 'offline_db.dart';
import 'queue_bus.dart';
import 'replay_hooks.dart';
import 'replay_notices.dart';
import 'waiting_reasons.dart';

/// The one line shown anywhere a write lands in the offline queue instead of
/// the server — a note, a photo, a voice recording, a session, a close, an
/// invite response. Every call site used to word this slightly differently
/// ("Note saved offline...", "Photo saved offline...", "Session started
/// offline..."); a technician skimming past several of these back to back
/// read them as different things happening, when it is always the same one:
/// the write is queued and will replay automatically once the connection is
/// back.
const kOfflineQueuedMessage =
    "Saved offline. It'll sync automatically once you're back online.";

/// How far the current [SyncClient.flushQueue] run has gotten — the Home
/// screen's progress bar and the Sync Center screen both read this the same
/// way [SyncedWrite] is read: as plain synchronous state on [SyncClient],
/// refreshed through the same [QueueBus] tick every other queue-driven
/// provider already uses.
class SyncProgress {
  const SyncProgress({required this.completed, required this.total});
  final int completed;
  final int total;
}

/// FR-4.6 — a queued write this app session saw reach the server, for the
/// Sync Center's "Sent" list. In memory only: it is a receipt for the
/// technician watching the queue drain, not a record (the server has that).
class SentWrite {
  const SentWrite({required this.label, required this.at});
  final String label;
  final DateTime at;
}

class SyncedRead<T> {
  const SyncedRead({required this.data, required this.fromCache});
  final T data;
  final bool fromCache;
}

class SyncedWrite {
  const SyncedWrite({required this.synced, this.data});

  /// false means the mutation is parked in the queue and will replay on reconnect.
  final bool synced;
  final dynamic data;
}

class QueuedAttachment {
  const QueuedAttachment({
    required this.bytes,
    required this.fileName,
    required this.placeholder,
    this.field = 'file',
  });

  final Uint8List bytes;
  final String fileName;

  /// Token embedded in the mutation body, replaced by the uploaded URL on flush.
  final String placeholder;

  /// `file` → POST /api/upload/file, `image` → POST /api/upload/image.
  final String field;
}

/// Offline-aware transport. Reads fall back to cache on a network failure; writes
/// park in the queue on a network failure and replay in order. A 4xx/5xx always
/// propagates — replaying it could not succeed.
class SyncClient {
  SyncClient({
    required ApiClient api,
    required OfflineDb db,
    required QueueBus bus,
    Connectivity? connectivity,
    void Function()? onEnqueued,
    String? Function()? currentUserId,
  }) : _currentUserId = currentUserId ?? _noUser,
       _api = api,
       _db = db,
       _bus = bus,
       _connectivity = connectivity ?? Connectivity(),
       _onEnqueued = onEnqueued,
       _leaseOwner = api.newMutationId();

  static String? _noUser() => null;

  /// Who is signed in right now. Cached reads/writes are keyed by it and a
  /// queued write is only sent while its owner is signed in. Every production
  /// client passes it (providers.dart, admin_cert_sync.dart, background_sync).
  final String? Function() _currentUserId;

  final ApiClient _api;
  final OfflineDb _db;
  final QueueBus _bus;
  final Connectivity _connectivity;

  /// FR-4.4 — told whenever a write lands in the queue, so the OS can be
  /// asked to drain it as soon as there's signal, even if the app is killed
  /// before then (see `background_sync.dart`).
  final void Function()? _onEnqueued;

  /// This client's identity for the cross-engine flush lease ([SyncLease]).
  final String _leaseOwner;

  /// Follow-ups a repository asked for after its queued writes sync
  /// (P-008 (2): AR progress re-reads the floor). See [onReplayed].
  final _replayHooks = ReplayHooks();

  /// See [onReplayFailed]. One hook per entity type.
  final _failureHooks = <String, ReplayFailureHook>{};

  /// Why each queued write did not go on its last replay, keyed by mutation
  /// id — what the "Waiting to send" sheet explains (2026-10-06, owner: "1
  /// change waiting to sync" sat there for days with no way to see why).
  /// In memory: the next flush (≤ 20 s) rebuilds it after a restart, and a
  /// lost entry only reads as "not sent yet".
  final _lastStatus = <String, ReplayStatus>{};

  /// Read-only view of the last replay outcome per queued mutation id.
  Map<String, ReplayStatus> get lastReplayStatus => Map.unmodifiable(_lastStatus);

  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  Timer? _pollTimer;
  bool _flushing = false;

  /// Set by [queueRequest] when a flush is already running: that run read
  /// its batch before the new write landed, so it runs once more at the end
  /// instead of leaving the write for the next 20 s poll.
  bool _flushAgain = false;

  OfflineDb get db => _db;

  /// Runs [hook] with the entity id of every replayed queued write of
  /// [entityType], once per id, after a flush. One hook per type.
  void onReplayed(String entityType, ReplayHook hook) =>
      _replayHooks.register(entityType, hook);

  /// Runs [hook] with the entity id whenever a queued write of [entityType]
  /// fails on replay (kept for a retry, dropped, or stopping the run), so the
  /// owning screen can say why it has not gone yet. A failing hook is
  /// swallowed — a flush must never throw. One hook per type; registering
  /// again replaces it.
  void onReplayFailed(String entityType, ReplayFailureHook hook) =>
      _failureHooks[entityType] = hook;
  QueueBus get bus => _bus;

  Future<bool> get isOffline async {
    final results = await _connectivity.checkConnectivity();
    return results.every((r) => r == ConnectivityResult.none);
  }

  /// Flush on start, whenever connectivity comes back, and on a 20s poll.
  ///
  /// The connectivity stream alone isn't reliable enough on its own —
  /// confirmed live on device: `onConnectivityChanged` can fail to emit a
  /// clean offline→online transition when a low-capability network (e.g. an
  /// IMS-only mobile radio with no general internet) lingers through the
  /// "offline" window, so the event that's supposed to wake the queue back
  /// up never fires. `flushQueue` is cheap to no-op (an early `isOffline` /
  /// empty-queue return), so polling it is safe to run continuously as a
  /// backstop rather than trusting the stream to be the only trigger.
  void startAutoFlush() {
    _connectivitySub ??= _connectivity.onConnectivityChanged.listen((results) {
      final online = results.any((r) => r != ConnectivityResult.none);
      if (online) unawaited(flushQueue());
    });
    _pollTimer ??= Timer.periodic(
      const Duration(seconds: 20),
      (_) => unawaited(flushQueue()),
    );
    unawaited(flushQueue());
  }

  Future<void> dispose() async {
    await _connectivitySub?.cancel();
    _connectivitySub = null;
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  /// The cache slot for a GET: `u:<userId>|<url>?<query>`. The owner is part
  /// of the key, so two users on one phone never read each other's lists.
  String cacheKey(String url, Map<String, dynamic>? query) =>
      scopedCacheKey(_currentUserId(), url, query);

  @visibleForTesting
  static String scopedCacheKey(String? userId, String url, Map<String, dynamic>? query) {
    final prefix = 'u:${userId ?? ''}|';
    if (query == null || query.isEmpty) return '$prefix$url';
    final keys = query.keys.toList()..sort();
    final qs = keys.map((k) => '$k=${query[k]}').join('&');
    return '$prefix$url?$qs';
  }

  /// The queue as this user may send it: their own writes plus unowned ones
  /// (queued before schema v12). Another user's writes stay on disk, unsent.
  @visibleForTesting
  static List<PendingMutation> sendableFor(String? userId, List<PendingMutation> all) =>
      [for (final m in all) if (m.userId == null || m.userId == userId) m];

  Future<SyncedRead<dynamic>> syncGet(
    String url, {
    Map<String, dynamic>? query,
    Duration ttl = Env.cacheTtl,
  }) async {
    final key = cacheKey(url, query);

    if (await isOffline) {
      final cached = await _db.readCache(key);
      if (cached != null && !cached.isExpired) {
        return SyncedRead(data: cached.body, fromCache: true);
      }
    }

    try {
      final response = await _api.get(url, query: query);
      await _db.writeCache(key, response.data, ttl);
      return SyncedRead(data: response.data, fromCache: false);
    } on NetworkFailure {
      final cached = await _db.readCache(key);
      if (cached != null && !cached.isExpired) {
        return SyncedRead(data: cached.body, fromCache: true);
      }
      rethrow;
    }
  }

  /// [queueOnServerError] also parks the write when the server answers 5xx
  /// right now, instead of throwing. Opt-in, for writes whose evidence must
  /// not be lost to a server-side outage: the Snag Assistant uses it because
  /// the server answers `503 SNAG_ENGINE_NOT_ENABLED` until its one manual
  /// migration has run (docs/snag-assistant.md §7.3), and a surveyor's walk
  /// has to survive that. A queued 5xx replays under the normal flush policy
  /// (retry, then the conflict log after [Env.maxMutationAttempts]).
  Future<SyncedWrite> syncRequest(
    String method,
    String url, {
    dynamic data,
    required String label,
    QueuedAttachment? attachment,
    List<QueuedAttachment> attachments = const [],
    String? entityType,
    String? entityId,
    bool queueOnServerError = false,
  }) async {
    final mutationId = _api.newMutationId();
    final allAttachments = [...attachments, ?attachment];

    if (await isOffline) {
      await _enqueue(
        mutationId,
        method,
        url,
        data,
        label,
        allAttachments,
        entityType,
        entityId,
      );
      return const SyncedWrite(synced: false);
    }

    try {
      var body = data;
      for (final a in allAttachments) {
        final uploadedUrl = await uploadBytes(
          bytes: a.bytes,
          fileName: a.fileName,
          field: a.field,
        );
        body = _substitute(body, a.placeholder, uploadedUrl);
      }
      final response = await _api.request(
        method,
        url,
        data: body,
        mutationId: mutationId,
      );
      // Online, the caller gets the body and shows any refusals itself, so
      // only the informational capture conflict is logged here.
      await _recordReplayNotices(
        response.data,
        label: label,
        url: url,
        includeRefusals: false,
      );
      return SyncedWrite(synced: true, data: response.data);
    } on HttpFailure catch (e) {
      if (!queueOnServerError || e.status < 500) rethrow;
      await _enqueue(
        mutationId,
        method,
        url,
        data,
        label,
        allAttachments,
        entityType,
        entityId,
      );
      return const SyncedWrite(synced: false);
    } on NetworkFailure {
      await _enqueue(
        mutationId,
        method,
        url,
        data,
        label,
        allAttachments,
        entityType,
        entityId,
      );
      return const SyncedWrite(synced: false);
    }
  }

  /// Outbox-first write: parks the request in the queue straight away and
  /// starts a flush in the background, instead of holding the caller while
  /// photos upload over a weak link (the Snag Assistant's save, 2026-10-06:
  /// an online save used to wait on upload + POST, up to 15 s connect + 120 s
  /// upload, and any non-5xx failure on that inline path left the record on
  /// the phone with nothing queued). Replay is the same code path, ordering
  /// and idempotency (`X-Client-Mutation-Id`) as any offline write. Returns
  /// the mutation id. Purely additive: [syncRequest] is unchanged.
  Future<String> queueRequest(
    String method,
    String url, {
    dynamic data,
    required String label,
    List<QueuedAttachment> attachments = const [],
    String? entityType,
    String? entityId,
  }) async {
    final mutationId = _api.newMutationId();
    await _enqueue(
      mutationId,
      method,
      url,
      data,
      label,
      attachments,
      entityType,
      entityId,
    );
    kickFlush();
    return mutationId;
  }

  /// Starts a flush now, or — if one is already running — makes it run once
  /// more when it ends, so a write queued mid-drain is not left for the poll.
  void kickFlush() {
    if (_flushing) {
      _flushAgain = true;
      return;
    }
    unawaited(flushQueue());
  }

  Future<void> _enqueue(
    String mutationId,
    String method,
    String url,
    dynamic data,
    String label,
    List<QueuedAttachment> attachments,
    String? entityType,
    String? entityId,
  ) async {
    await _db.enqueue(
      PendingMutation(
        clientMutationId: mutationId,
        method: method,
        url: url,
        body: data,
        label: label,
        attempts: 0,
        createdAt: DateTime.now(),
        attachments: [
          for (final a in attachments)
            PendingAttachment(
              bytes: a.bytes,
              fileName: a.fileName,
              field: a.field,
              placeholder: a.placeholder,
            ),
        ],
        entityType: entityType,
        entityId: entityId,
        userId: _currentUserId(),
      ),
    );
    _bus.notify();
    _onEnqueued?.call();
  }

  /// Live only while a flush is running, null the rest of the time. [total]
  /// is fixed to the batch this run started with, so an item queued by the
  /// technician mid-flush does not make an in-progress bar's denominator
  /// jump around.
  SyncProgress? _progress;
  SyncProgress? get progress => _progress;

  /// FR-4.6 — the queued write being sent right now, whatever started the
  /// run (the poll, reconnect, "Sync all" or one row's "Sync now"). Before
  /// this only a row whose own button was tapped showed it was sending.
  String? _sendingId;
  String? get sendingId => _sendingId;

  /// FR-4.6 — the newest [_maxRecentlySent] writes sent this session,
  /// newest first. A sent row used to just vanish from the list.
  final _recentlySent = <SentWrite>[];
  static const _maxRecentlySent = 20;
  List<SentWrite> get recentlySent => List.unmodifiable(_recentlySent);

  bool get isSyncing => _progress != null;

  /// Replays oldest-first and stops at the first network failure so ordering
  /// holds. A 4xx (or the attempt cap) drops the mutation into the conflict
  /// log; a 5xx keeps its remaining attempts.
  ///
  /// [stopAfterId] runs only as far as that one mutation — still oldest
  /// first, since anything queued ahead of it has to go first for ordering
  /// to hold — rather than draining the whole queue. That is the entire
  /// difference between a "Sync now" tap on one item and "Sync all": both
  /// call this, one just stops earlier.
  Future<void> flushQueue({String? stopAfterId}) async {
    if (_flushing) return;
    // Claimed before the first await (2026-10-06): two triggers landing
    // together (poll + resume + a [kickFlush]) both used to pass the
    // `isOffline` await with `_flushing` still false, and the lease does not
    // separate them — same owner — so the same photos uploaded twice.
    _flushing = true;
    try {
      // FR-4.4 — the app and a background run are separate engines sharing
      // one queue. Whoever doesn't hold the lease steps aside; the holder
      // drains everything anyway.
      if (await isOffline || !await _db.tryAcquireFlushLease(_leaseOwner)) {
        _flushing = false;
        return;
      }
    } catch (_) {
      _flushing = false;
      rethrow;
    }
    var changed = false;
    var stopped = false;

    // FR-4.4 heartbeat (2026-10-08) — renew the lease while an item is in
    // flight, so it can be short (see [SyncLease.ttl]) without lapsing on a
    // slow upload. If a renewal finds someone else holding it, this run was
    // frozen past its lease and the other engine has taken over: stop
    // before the next item rather than drain alongside it.
    var leaseLost = false;
    final heartbeat = Timer.periodic(SyncLease.heartbeat, (_) async {
      if (!await _renewLease()) leaseLost = true;
    });

    try {
      final pending = sendableFor(_currentUserId(), await _db.listMutations());
      if (pending.isEmpty) return;
      final replayed = <ReplayedWrite>[];

      final stopIndex = stopAfterId == null
          ? -1
          : pending.indexWhere((m) => m.clientMutationId == stopAfterId);
      final total = stopIndex >= 0 ? stopIndex + 1 : pending.length;
      _progress = SyncProgress(completed: 0, total: total);
      _bus.notify();

      for (var i = 0; i < pending.length; i++) {
        if (leaseLost) {
          stopped = true;
          break;
        }
        final mutation = pending[i];
        _sendingId = mutation.clientMutationId;
        _bus.notify();
        try {
          var body = mutation.body;
          if (mutation.hasAttachments) {
            // FR-4.7 — each attachment uploads and resolves independently;
            // one already carrying `uploadedUrl` (a prior partial attempt on
            // this same mutation) is skipped rather than re-sent.
            var current = mutation.attachments;
            for (var j = 0; j < current.length; j++) {
              var a = current[j];
              if (a.uploadedUrl == null) {
                final uploadedUrl = await uploadBytes(
                  bytes: a.bytes,
                  fileName: a.fileName,
                  field: a.field,
                );
                a = a.withUploadedUrl(uploadedUrl);
                current = [
                  for (var k = 0; k < current.length; k++)
                    k == j ? a : current[k],
                ];
                await _db.updateMutationAttachments(
                  mutation.clientMutationId,
                  current,
                );
              }
              body = _substitute(body, a.placeholder, a.uploadedUrl!);
            }
          }
          final response = await _api.request(
            mutation.method,
            mutation.url,
            data: body,
            mutationId: mutation.clientMutationId,
          );
          // Replayed from the queue, nobody is waiting on this body: a
          // per-item refusal inside the 200 (P-008 (2), four-eyes) is logged
          // here or the technician never hears of it.
          await _recordReplayNotices(
            response.data,
            label: mutation.label,
            url: mutation.url,
            includeRefusals: true,
          );
          await _db.deleteMutation(mutation.clientMutationId);
          _lastStatus.remove(mutation.clientMutationId);
          _recentlySent.insert(0, SentWrite(label: mutation.label, at: DateTime.now()));
          if (_recentlySent.length > _maxRecentlySent) _recentlySent.removeLast();
          replayed.add((entityType: mutation.entityType, entityId: mutation.entityId));
          changed = true;
        } on NetworkFailure {
          // Stops the run (ordering). Told apart for the sheet: no signal at
          // all, or signal but no answer for this one (a timeout, a stalled
          // upload) — the second used to look identical and could hold the
          // whole queue with nothing on screen saying why.
          _lastStatus[mutation.clientMutationId] = ReplayStatus(
            await _isOfflineSafe() ? WaitKind.network : WaitKind.noAnswer,
            at: DateTime.now(),
          );
          changed = true;
          break;
        } on ApiFailure catch (e) {
          // An HttpFailure: the 428 location-gate trap: `middleware/auth.ts`
          // refuses every mutating request once the technician's last GPS
          // fix is stale. Every mutation behind this one would fail the exact
          // same way until a fresh fix is captured, so this stops the run —
          // same as a NetworkFailure — rather than dropping a whole shift's
          // queued checks as unrecoverable 4xxs. `ApiClient`'s interceptor
          // already fired `onLocationRequired`, which `LocationCheckInGate`
          // turns into a blocking check-in prompt; `CheckInController.checkIn()`
          // resumes this queue once a fix lands. A 401 (expired session)
          // stops the run for the same reason — see [classifyFlushFailure].
          //
          // Any other ApiFailure is neither a network failure nor an HTTP
          // answer: `uploadBytes` got a 2xx without a URL (UnknownFailure). This used to escape the loop
          // and abort the whole flush on every run, so one such item stuck
          // the entire queue behind it. Now it is a server-side failure like
          // a 5xx: retried, then dropped (or kept, for the entity types in
          // [kKeepOnServerErrorEntityTypes]).
          final status = e is HttpFailure ? e.status : 0;
          final outcome = classifyFlushFailure(
            status: status,
            attemptsSoFar: mutation.attempts,
            maxAttempts: Env.maxMutationAttempts,
            keepOnServerError: kKeepOnServerErrorEntityTypes.contains(mutation.entityType),
          );
          final code = _codeOf(e);
          final failure = ReplayFailure(status: status, outcome: outcome, code: code);
          if (outcome != FlushOutcome.drop) await _reportFailure(mutation, failure);
          switch (outcome) {
            case FlushOutcome.stopRun:
              stopped = true;
              _lastStatus[mutation.clientMutationId] = ReplayStatus(
                status == 428 ? WaitKind.location : WaitKind.signIn,
                status: status,
                at: DateTime.now(),
              );
              changed = true;
            case FlushOutcome.drop:
              await _db.addConflict(
                label: mutation.label,
                url: mutation.url,
                reason: e.message,
                method: mutation.method,
                body: _encodeBodyForConflict(mutation.body),
              );
              await _db.deleteMutation(mutation.clientMutationId);
              _lastStatus.remove(mutation.clientMutationId);
              changed = true;
              // After the delete (2026-10-10): the hook may re-read the
              // record from the server (SnagRepository.afterReplayFailed
              // does, since no delta pull ever restores a refused change),
              // and it must see the queue as it now is — without the write
              // that was just refused.
              await _reportFailure(mutation, failure);
            case FlushOutcome.retryLater:
              await _db.bumpAttempts(
                mutation.clientMutationId,
                mutation.attempts + 1,
              );
              _lastStatus[mutation.clientMutationId] = ReplayStatus(
                code != null ? WaitKind.serverNotReady : WaitKind.serverBusy,
                status: status,
                code: code,
                at: DateTime.now(),
              );
              changed = true;
          }
          if (stopped) break;
        } catch (e) {
          // Anything that is not an ApiFailure — a body that no longer
          // encodes, a local file error, a bug — used to escape the loop and
          // abort the whole flush, on every run, forever: a "poisoned" item
          // that blocked everything queued after it and was never counted or
          // shown. Now it is kept (never dropped automatically: it may be the
          // only copy of field evidence), counted, explained in the sheet
          // ("couldn't be prepared on this phone", Retry / Discard), and the
          // run moves on to the next item.
          _lastStatus[mutation.clientMutationId] = ReplayStatus(
            WaitKind.appError,
            at: DateTime.now(),
          );
          try {
            await _db.bumpAttempts(mutation.clientMutationId, mutation.attempts + 1);
          } catch (_) {}
          changed = true;
        }

        // Renew between items too (the heartbeat covers the item itself).
        if (!await _renewLease()) leaseLost = true;
        _sendingId = null;
        _progress = SyncProgress(completed: i + 1, total: total);
        _bus.notify();
        if (mutation.clientMutationId == stopAfterId) break;
      }
      // After the loop, so a slow re-read never holds up the drain.
      await _replayHooks.runFor(replayed);
    } finally {
      heartbeat.cancel();
      _flushing = false;
      _sendingId = null; // a run that broke off mid-item
      await _db.releaseFlushLease(_leaseOwner);
      if (_progress != null) {
        _progress = null;
        _bus.notify();
      } else if (changed) {
        _bus.notify();
      }
      if (_flushAgain && !stopped) {
        _flushAgain = false;
        unawaited(flushQueue());
      }
      _flushAgain = false;
    }
  }

  /// Renews this client's lease. False only when another engine holds it —
  /// a database hiccup is not a lost lease, so it reads as still held.
  Future<bool> _renewLease() async {
    try {
      return await _db.tryAcquireFlushLease(_leaseOwner);
    } catch (_) {
      return true;
    }
  }

  Future<bool> _isOfflineSafe() async {
    try {
      return await isOffline;
    } catch (_) {
      return false;
    }
  }

  /// "Retry" on one item in the "Waiting to send" sheet: the normal flush,
  /// oldest first, up to that item — the only replay path (LEARNINGS
  /// "Retrying one queued item must reuse the normal flush logic"). If a run
  /// is already going, it runs once more when it ends.
  Future<void> retryMutation(String clientMutationId) async {
    if (_flushing) {
      _flushAgain = true;
      return;
    }
    await flushQueue(stopAfterId: clientMutationId);
  }

  /// "Discard" in the sheet, after the technician confirmed: the write is
  /// deleted from this phone and never sent. Not logged as a conflict — it
  /// was the technician's own choice, not a refusal.
  Future<void> discardMutation(String clientMutationId) async {
    await _db.deleteMutation(clientMutationId);
    _lastStatus.remove(clientMutationId);
    _bus.notify();
  }

  static String? _codeOf(ApiFailure e) {
    if (e is! HttpFailure) return null;
    final body = e.body;
    final code = body is Map ? body['code'] : null;
    return code is String && code.isNotEmpty ? code : null;
  }

  Future<void> _reportFailure(PendingMutation m, ReplayFailure failure) async {
    final type = m.entityType;
    final id = m.entityId;
    if (type == null || id == null) return;
    final hook = _failureHooks[type];
    if (hook == null) return;
    try {
      await hook(id, failure);
    } catch (_) {
      // Display-only bookkeeping; never let it break the drain.
    }
  }

  Future<String> uploadBytes({
    required Uint8List bytes,
    required String fileName,
    String field = 'file',
    String? entityType,
    String? entityId,
  }) async {
    final path = field == 'image' ? '/api/upload/image' : '/api/upload/file';
    final form = FormData.fromMap({
      field: MultipartFile.fromBytes(bytes, filename: fileName),
      'entityType': ?entityType,
      'entityId': ?entityId,
    });
    final response = await _api.post(
      path,
      data: form,
      receiveTimeout: Env.uploadTimeout,
    );
    final body = response.data;
    final url = body is Map
        ? (body['data'] is Map ? body['data']['url'] : body['url'])
        : null;
    if (url is! String || url.isEmpty) {
      throw const UnknownFailure(
        "The upload didn't complete. Please try again.",
      );
    }
    return url;
  }

  /// What a successful response still has to tell the technician, logged in
  /// the local conflict log the Sync Center shows (`replay_notices.dart`):
  /// FR-4.8 `captureConflict` (the register moved while the write was queued;
  /// informational, `dropped: false`) and, with [includeRefusals], per-item
  /// refusals in `rejected[]` (P-008 (2); `dropped: true`).
  Future<void> _recordReplayNotices(
    dynamic responseData, {
    required String label,
    required String url,
    required bool includeRefusals,
  }) async {
    final notices = [
      for (final n in replayNoticesFrom(responseData))
        if (includeRefusals || !n.dropped) n,
    ];
    if (notices.isEmpty) return;
    for (final n in notices) {
      await _db.addConflict(
        label: label,
        url: url,
        reason: n.reason,
        dropped: n.dropped,
      );
    }
    _bus.notify();
  }

  /// The refused request body as JSON text for the conflict log (null when there is none or it cannot be encoded).
  static String? _encodeBodyForConflict(dynamic body) {
    if (body == null) return null;
    try {
      return jsonEncode(body);
    } catch (_) {
      return null;
    }
  }

  dynamic _substitute(dynamic body, String? placeholder, String url) {
    if (placeholder == null || body == null) return body;
    final encoded = jsonEncode(body).replaceAll(placeholder, url);
    return jsonDecode(encoded);
  }
}
