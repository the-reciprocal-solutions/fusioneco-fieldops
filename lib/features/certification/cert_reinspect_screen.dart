import 'package:flutter/material.dart';
import 'package:flutter_localization/flutter_localization.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/router.dart';
import '../../state/cert_controller.dart';
import '../../theme/fe_colors.dart';
import '../../widgets/app_text.dart';
import '../../widgets/common.dart';
import '../../widgets/fe_header.dart';
import 'cert_visuals.dart';

/// Re-inspect queue (docs/certification-boc.md): defects the contractor marked
/// ready, with the before (failed) and after (fixed) photos side by side.
/// Opening one jumps to its item in the pager; a Satisfactory answer there
/// verifies the defect, a failed one sends it back.
class CertReinspectScreen extends ConsumerWidget {
  const CertReinspectScreen({super.key, required this.projectId});
  final String projectId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(certReplayRefreshProvider); // re-read once queued saves reach the server
    final async = ref.watch(certReinspectProvider(projectId));
    return Scaffold(
      backgroundColor: FeColors.page,
      appBar: FeHeader(title: 'cert.reinspect_title'.getString(context)),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(certReinspectProvider(projectId));
            await ref.read(certReinspectProvider(projectId).future);
          },
          child: async.when(
            loading: () => const Center(child: TechSpinner()),
            error: (e, _) => ListView(children: [TechEmptyState(icon: LucideIcons.cloudOff, title: 'cert.load_error'.getString(context))]),
            data: (q) {
              final defects = (q['defects'] as List?)?.whereType<Map>().map((m) => m.cast<String, dynamic>()).toList() ?? const [];
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  if (defects.isEmpty) TechEmptyState(icon: LucideIcons.badgeCheck, title: 'cert.reinspect_empty'.getString(context)),
                  for (final d in defects)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: TechCard(
                        onTap: d['inspectionId'] == null ? null : () => context.push(Routes.certInspection('${d['inspectionId']}', item: '${d['itemId']}')),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AppText.bodySmall('${d['itemId'] ?? ''}', weight: FontWeight.w700, color: FeColors.ink2),
                            dataText('${d['title'] ?? ''}', AppText.bodyMedium('${d['title'] ?? ''}', weight: FontWeight.w600)),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(child: _Shots(label: 'cert.before'.getString(context), urls: (d['before'] as List?)?.map((e) => '$e').toList() ?? const [])),
                                const SizedBox(width: 8),
                                Expanded(child: _Shots(label: 'cert.after'.getString(context), urls: (d['after'] as List?)?.map((e) => '$e').toList() ?? const [])),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Shots extends StatelessWidget {
  const _Shots({required this.label, required this.urls});
  final String label;
  final List<String> urls;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      AppText.bodySmall(label, color: FeColors.ink2),
      const SizedBox(height: 4),
      AspectRatio(
        aspectRatio: 4 / 3,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: urls.isEmpty
              ? Container(color: FeColors.line, child: const Icon(LucideIcons.imageOff, color: FeColors.ink2))
              : Image.network(urls.first, fit: BoxFit.cover, errorBuilder: (_, _, _) => Container(color: FeColors.line, child: const Icon(LucideIcons.image, color: FeColors.ink2))),
        ),
      ),
    ],
  );
}
