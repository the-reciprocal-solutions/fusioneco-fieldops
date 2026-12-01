import '../core/network/envelope.dart';
import '../core/offline/sync_client.dart';
import '../domain/asset_service_history.dart';

/// Last planned service and last repair for a work order's asset. Read only.
class AssetServiceHistoryRepository {
  AssetServiceHistoryRepository(this._sync);

  final SyncClient _sync;

  /// Through [SyncClient.syncGet] so it reads from cache with no signal. The
  /// sync manifest lists this URL for open work orders, so the offline
  /// prefetch has it before the technician opens the job.
  Future<AssetServiceHistory> forWorkOrder(String workOrderId) async {
    final read = await _sync.syncGet('/api/fm/work-order/$workOrderId/asset-info');
    return AssetServiceHistory.fromJson(unwrapMap(read.data));
  }
}
