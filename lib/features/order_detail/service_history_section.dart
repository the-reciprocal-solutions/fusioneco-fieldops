import 'package:flutter/material.dart';
import 'package:flutter_localization/flutter_localization.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/router.dart';
import '../../core/utils/dates.dart';
import '../../domain/asset_service_history.dart';
import '../../state/asset_service_history_controller.dart';
import '../../theme/fe_colors.dart';
import '../../widgets/app_text.dart';
import '../../widgets/common.dart';
import '../../widgets/dir_icon.dart';

/// "Last planned service" and "Last repair" on the asset of this work order, a
/// tap away from the record itself. Not the History tab: that is the change log
/// of this one job.
class ServiceHistorySection extends ConsumerWidget {
  const ServiceHistorySection({super.key, required this.workOrderId});

  final String workOrderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(assetServiceHistoryProvider(workOrderId));
    final history = state.valueOrNull;
    // No asset on the job: the Documents block above already says so.
    if (history != null && !history.hasAsset) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 14),
        AppText.bodyMedium(
          'order_detail.service_title'.getString(context),
          weight: FontWeight.w800,
        ),
        const SizedBox(height: 12),
        if (history != null) ...[
          _VisitCard(
            icon: LucideIcons.calendarCheck,
            label: 'order_detail.service_last_planned'.getString(context),
            visit: history.lastPlanned,
          ),
          const SizedBox(height: 12),
          _VisitCard(
            icon: LucideIcons.wrench,
            label: 'order_detail.service_last_repair'.getString(context),
            visit: history.lastRepair,
          ),
        ] else if (state.hasError)
          AppText.caption(
            'order_detail.service_load_failed'.getString(context),
            color: FeColors.ink2,
          )
        else
          const TechSpinner(),
      ],
    );
  }
}

class _VisitCard extends StatelessWidget {
  const _VisitCard({required this.icon, required this.label, required this.visit});

  final IconData icon;
  final String label;
  final ServiceVisit? visit;

  @override
  Widget build(BuildContext context) {
    final v = visit;
    final slug = v?.slug;
    final heading = [
      if (v?.reference != null) v!.reference!,
      if (v?.title != null) v!.title!,
    ].join(' · ');
    final facts = [
      if (v?.date != null) formatDate(v!.date!),
      if (v?.technicianName != null) v!.technicianName!,
    ].join(' · ');

    return TechCard(
      onTap: v == null || slug == null
          ? null
          : () => context.push(Routes.orderDetail(slug, v.id)),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: FeColors.infoSoft,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 18, color: FeColors.info),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppText.caption(label, color: FeColors.ink2, weight: FontWeight.w700),
                const SizedBox(height: 4),
                if (v == null)
                  AppText.caption(
                    'order_detail.service_none'.getString(context),
                    color: FeColors.ink2,
                  )
                else ...[
                  if (heading.isNotEmpty)
                    AppText.bodyMedium(
                      heading,
                      weight: FontWeight.w600,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  if (facts.isNotEmpty) AppText.caption(facts, color: FeColors.ink2),
                  if (v.checksTotal != null)
                    AppText.caption(
                      context.formatString(
                        'order_detail.service_checks'.getString(context),
                        [v.checksDone ?? 0, v.checksTotal],
                      ),
                      color: FeColors.ink2,
                    ),
                  if (v.checksFailed > 0)
                    AppText.caption(
                      context.formatString(
                        'order_detail.service_failed'.getString(context),
                        [v.checksFailed],
                      ),
                      color: FeColors.warning,
                      weight: FontWeight.w600,
                    ),
                  if (v.notes != null)
                    AppText.caption(
                      v.notes!,
                      color: FeColors.ink2,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ],
            ),
          ),
          if (slug != null) ...[
            const SizedBox(width: 8),
            const DirIcon(LucideIcons.chevronRight, size: 16, color: FeColors.ink2),
          ],
        ],
      ),
    );
  }
}
