import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/asset_service_history_repository.dart';
import '../domain/asset_service_history.dart';
import 'providers.dart';

final assetServiceHistoryRepositoryProvider =
    Provider<AssetServiceHistoryRepository>(
      (ref) => AssetServiceHistoryRepository(ref.watch(syncClientProvider)),
    );

/// Keyed by work order id. autoDispose: a job closed since the last look must
/// show up the next time the screen opens.
final assetServiceHistoryProvider = FutureProvider.autoDispose
    .family<AssetServiceHistory, String>(
      (ref, workOrderId) => ref
          .read(assetServiceHistoryRepositoryProvider)
          .forWorkOrder(workOrderId),
    );
