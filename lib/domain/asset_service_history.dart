import '../core/network/envelope.dart';

/// One finished maintenance visit on an asset, from
/// `GET /api/fm/work-order/:id/asset-info` (server
/// `documentation/work-order-asset-info.md`). The server decides which visit is
/// the last planned one and which the last repair; the app only shows them.
class ServiceVisit {
  const ServiceVisit({
    required this.kind,
    required this.id,
    this.reference,
    this.title,
    this.date,
    this.technicianName,
    this.notes,
    this.checksDone,
    this.checksTotal,
    this.checksFailed = 0,
  });

  /// `work-order | preventive | reactive | annual | maintenance-record`.
  final String kind;
  final String id;
  final String? reference;
  final String? title;
  final DateTime? date;
  final String? technicianName;
  final String? notes;
  final int? checksDone;
  final int? checksTotal;
  final int checksFailed;

  static const _screens = {'work-order', 'preventive', 'reactive', 'annual'};

  /// Route segment of the order screen that opens this record; null when the
  /// app has no screen for it (an old maintenance record).
  String? get slug => _screens.contains(kind) ? kind : null;

  static ServiceVisit? tryParse(dynamic json) {
    if (json is! Map) return null;
    final id = firstNonEmpty([json['id']]);
    if (id == null) return null;
    final checks = json['checks'] is Map ? json['checks'] as Map : null;
    return ServiceVisit(
      kind: firstNonEmpty([json['kind']]) ?? '',
      id: id,
      reference: firstNonEmpty([json['reference']]),
      title: firstNonEmpty([json['title']]),
      date: asDate(json['date']),
      technicianName: firstNonEmpty([json['technicianName']]),
      notes: firstNonEmpty([json['notes']]),
      checksDone: asInt(checks?['done']),
      checksTotal: asInt(checks?['total']),
      checksFailed: asInt(checks?['failed']) ?? 0,
    );
  }
}

class AssetServiceHistory {
  const AssetServiceHistory({
    required this.hasAsset,
    this.lastPlanned,
    this.lastRepair,
  });

  /// False when the work order names no asset: there is nothing to show.
  final bool hasAsset;
  final ServiceVisit? lastPlanned;
  final ServiceVisit? lastRepair;

  factory AssetServiceHistory.fromJson(Map<String, dynamic> json) =>
      AssetServiceHistory(
        hasAsset: json['asset'] is Map,
        lastPlanned: ServiceVisit.tryParse(json['lastPlanned']),
        lastRepair: ServiceVisit.tryParse(json['lastRepair']),
      );
}
