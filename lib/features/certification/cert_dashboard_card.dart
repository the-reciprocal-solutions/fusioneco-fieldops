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

/// The dashboard's door into BOC readiness inspections (docs/certification-boc.md).
/// Hidden until something is assigned, so technicians who never do
/// certification work see no new card. Same doorway pattern as
/// `PermitDashboardCard`.
class CertDashboardCard extends ConsumerWidget {
  const CertDashboardCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final projects = ref.watch(certAssignedProvider).valueOrNull ?? const [];
    if (projects.isEmpty) return const SizedBox.shrink();
    final templates = projects.fold<int>(0, (n, p) => n + ((p['inspections'] as List?)?.length ?? 0));
    final reinspect = projects.fold<int>(0, (n, p) => n + ((p['reinspect'] as num?)?.toInt() ?? 0));
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TechCard(
        onTap: () => context.push(Routes.certification),
        child: Row(
          children: [
            const Icon(LucideIcons.badgeCheck, color: FeColors.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppText.titleMedium('cert.title'.getString(context), weight: FontWeight.w700),
                  AppText.bodySmall(
                    'cert.card_sub'.getString(context).replaceAll('{t}', '$templates').replaceAll('{r}', '$reinspect'),
                    color: FeColors.ink2,
                  ),
                ],
              ),
            ),
            const Icon(LucideIcons.chevronRight, color: FeColors.ink2),
          ],
        ),
      ),
    );
  }
}
