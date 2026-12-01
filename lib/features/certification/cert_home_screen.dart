import 'package:flutter/material.dart';
import 'package:flutter_localization/flutter_localization.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/router.dart';
import '../../core/network/envelope.dart';
import '../../state/cert_controller.dart';
import '../../theme/fe_colors.dart';
import '../../widgets/app_text.dart';
import '../../widgets/common.dart';
import '../../widgets/fe_header.dart';
import 'cert_visuals.dart';

/// "My readiness inspections" (docs/certification-boc.md): assigned projects,
/// each with its template runs and progress, plus the re-inspect queue
/// (defects the contractor marked ready). Read from the cache when offline.
class CertHomeScreen extends ConsumerWidget {
  const CertHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(certReplayRefreshProvider); // re-read once queued saves reach the server
    final assigned = ref.watch(certAssignedProvider);
    return Scaffold(
      backgroundColor: FeColors.page,
      appBar: FeHeader(title: 'cert.title'.getString(context)),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(certAssignedProvider);
            await ref.read(certAssignedProvider.future);
          },
          child: assigned.when(
            loading: () => const Center(child: TechSpinner()),
            error: (e, _) => ListView(
              padding: const EdgeInsets.all(16),
              children: [TechEmptyState(icon: LucideIcons.cloudOff, title: 'cert.load_error'.getString(context))],
            ),
            data: (projects) => ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                if (projects.isEmpty)
                  TechEmptyState(
                    icon: LucideIcons.badgeCheck,
                    title: 'cert.empty_title'.getString(context),
                    subtitle: 'cert.empty_subtitle'.getString(context),
                  ),
                for (final p in projects) _ProjectCard(entry: p),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ProjectCard extends StatelessWidget {
  const _ProjectCard({required this.entry});
  final Map<String, dynamic> entry;

  @override
  Widget build(BuildContext context) {
    final project = (entry['project'] as Map?)?.cast<String, dynamic>() ?? const {};
    final inspections = (entry['inspections'] as List?)?.whereType<Map>().map((m) => m.cast<String, dynamic>()).toList() ?? const [];
    final reinspect = asInt(entry['reinspect']) ?? 0;
    final projectId = '${project['id']}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TechCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: dataText('${project['name'] ?? project['projectCode']}', AppText.titleMedium('${project['name'] ?? project['projectCode']}', weight: FontWeight.w700))),
                TechChip(label: CertVisuals.verdict(context, project['verdict'] as String?), style: CertVisuals.verdictChip(project['verdict'] as String?)),
              ],
            ),
            const SizedBox(height: 2),
            AppText.bodySmall('${project['projectCode'] ?? ''} · ${(asDouble(project['readinessPct']) ?? 0).round()}%', color: FeColors.ink2),
            if (reinspect > 0) ...[
              const SizedBox(height: 10),
              InkWell(
                onTap: () => context.push(Routes.certReinspect(projectId)),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(color: FeColors.infoSoft, borderRadius: BorderRadius.circular(12)),
                  child: Row(
                    children: [
                      const Icon(LucideIcons.rotateCcw, size: 18, color: FeColors.info),
                      const SizedBox(width: 8),
                      Expanded(child: AppText.bodyMedium((reinspect == 1 ? 'cert.reinspect_count_one' : 'cert.reinspect_count').getString(context).replaceAll('{n}', '$reinspect'), color: FeColors.info, weight: FontWeight.w600)),
                      const Icon(LucideIcons.chevronRight, size: 18, color: FeColors.info),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 8),
            for (final i in inspections) _InspectionRow(row: i),
          ],
        ),
      ),
    );
  }
}

class _InspectionRow extends StatelessWidget {
  const _InspectionRow({required this.row});
  final Map<String, dynamic> row;

  @override
  Widget build(BuildContext context) {
    final counts = (row['counts'] as Map?)?.cast<String, dynamic>() ?? const {};
    final total = asInt(counts['total']) ?? 0;
    final blank = asInt(counts['blank']) ?? total;
    final done = total - blank;
    final critOpen = asInt(counts['criticalOpen']) ?? 0;
    return InkWell(
      onTap: () => context.push(Routes.certInspection('${row['id']}')),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            SizedBox(width: 62, child: AppText.bodySmall('${row['templateCode']}', weight: FontWeight.w700)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  dataText('${row['templateName']}', AppText.bodyMedium('${row['templateName']}', maxLines: 1, overflow: TextOverflow.ellipsis)),
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: total == 0 ? 0 : done / total,
                      minHeight: 5,
                      backgroundColor: FeColors.line,
                      color: critOpen > 0 && done == total ? FeColors.danger : FeColors.primary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            AppText.bodySmall('$done/$total', color: FeColors.ink2),
            const SizedBox(width: 6),
            TechChip(label: CertVisuals.inspection(context, row['status'] as String?), style: CertVisuals.statusChip(row['status'] == 'reviewed' ? 'satisfactory' : row['status'] == 'returned' ? 'unsatisfactory' : null)),
          ],
        ),
      ),
    );
  }
}
