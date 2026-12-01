import 'package:flutter/material.dart';
import 'package:flutter_localization/flutter_localization.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../admin/core/media/photo_picker.dart';
import '../../core/site/site_rules.dart';
import '../../state/site_records_controller.dart';
import '../../theme/fe_colors.dart';
import '../../theme/theme_extensions.dart';
import '../../widgets/app_text.dart';
import 'new_site_record_sheet.dart';

/// Chip colours for the server's status tones (`ok | warn | risk | info | neutral`).
FeChipStyle siteToneChip(String? tone) {
  Color hue;
  switch (tone) {
    case 'ok':
      hue = FeColors.success;
    case 'warn':
      hue = FeColors.warning;
    case 'risk':
      hue = FeColors.danger;
    case 'info':
      hue = FeColors.info;
    default:
      hue = FeColors.ink2;
  }
  return FeChipStyle(background: Color.alphaBlend(hue.withValues(alpha: 0.12), Colors.white), foreground: hue, border: hue.withValues(alpha: 0.28));
}

/// "Showing the last copy saved on this phone": there is no signal and the screen is read from the cache.
class SiteOfflineNote extends StatelessWidget {
  const SiteOfflineNote({super.key, required this.fromCache});
  final bool fromCache;

  @override
  Widget build(BuildContext context) {
    if (!fromCache) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: FeColors.warningSoft, borderRadius: BorderRadius.circular(10)),
      child: Row(
        children: [
          const Icon(LucideIcons.cloudOff, size: 16, color: FeColors.warning),
          const SizedBox(width: 8),
          Expanded(child: AppText.bodySmall('site.offline_note'.getString(context), color: FeColors.ink)),
        ],
      ),
    );
  }
}

/// Work still waiting on this phone (creates show their `RFI-DRAFT-…` label).
class SitePendingList extends ConsumerWidget {
  const SitePendingList({super.key, required this.projectId, this.type});
  final String? projectId;
  final String? type;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = (ref.watch(sitePendingProvider(projectId)).valueOrNull ?? const <PendingSiteWork>[]).where((p) => type == null || p.type == type).toList();
    if (rows.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: FeColors.warningSoft, borderRadius: BorderRadius.circular(10), border: Border.all(color: FeColors.warning.withValues(alpha: 0.3))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppText.bodySmall('${'site.waiting'.getString(context)} · ${rows.length}', weight: FontWeight.w700, color: FeColors.warning),
          const SizedBox(height: 6),
          for (final r in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  const Icon(LucideIcons.send, size: 12, color: FeColors.warning),
                  const SizedBox(width: 6),
                  Expanded(
                    child: AppText.bodySmall(
                      r.kind == 'create' ? (r.label.isEmpty ? r.title : r.label) : '${(r.kind == 'comment' ? 'site.comment' : 'site.update').getString(context)}: ${r.title.isEmpty ? r.label : r.title}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Records the server refused ("There is already a daily log for 2026-11-17."): shown with the server's reason
/// until the person dismisses them, so a refused record never just disappears from "Waiting to be sent".
class SiteRejectedList extends ConsumerWidget {
  const SiteRejectedList({super.key, required this.projectId, this.type});
  final String? projectId;
  final String? type;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = (ref.watch(siteRejectedProvider(projectId)).valueOrNull ?? const <RejectedSiteWork>[]).where((p) => type == null || p.type == type).toList();
    if (rows.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: FeColors.danger.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(10), border: Border.all(color: FeColors.danger.withValues(alpha: 0.3))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppText.bodySmall('${'site.not_sent'.getString(context)} · ${rows.length}', weight: FontWeight.w700, color: FeColors.danger),
          const SizedBox(height: 6),
          for (final r in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(padding: EdgeInsets.only(top: 2), child: Icon(LucideIcons.circleAlert, size: 14, color: FeColors.danger)),
                      const SizedBox(width: 6),
                      Expanded(child: AppText.bodySmall('${r.label}: ${r.reason}')),
                      IconButton(
                        tooltip: 'site.dismiss'.getString(context),
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(LucideIcons.x, size: 16),
                        onPressed: () async {
                          await ref.read(siteRepositoryProvider).dismissRejected(r.conflictId);
                          ref.invalidate(siteRejectedProvider);
                        },
                      ),
                    ],
                  ),
                  if (r.canResend)
                    Wrap(
                      spacing: 8,
                      children: [
                        if (r.canEdit)
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
                            icon: const Icon(LucideIcons.pencil, size: 14),
                            label: Text('site.edit_resend'.getString(context)),
                            onPressed: () async {
                              final types = await ref.read(siteTypesProvider.future).catchError((_) => const <Map<String, dynamic>>[]);
                              final info = types.where((t) => '${t['key']}' == r.type).firstOrNull;
                              if (!context.mounted) return;
                              await showEditRejectedSheet(context, rejected: r, label: '${info?['label'] ?? r.type}');
                            },
                          ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
                          icon: const Icon(LucideIcons.send, size: 14),
                          label: Text('site.resend'.getString(context)),
                          onPressed: () async {
                            try {
                              await ref.read(siteRepositoryProvider).resendRejected(r);
                            } catch (_) {
                              // still refused: the row stays, with its reason, for the person to edit or dismiss
                            }
                            ref.invalidate(siteRejectedProvider);
                            ref.invalidate(sitePendingProvider);
                            ref.invalidate(siteListProvider);
                          },
                        ),
                      ],
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Up to [siteMaxPhotos] pictures to send with a record or comment. They stay in the offline queue until there is signal.
class SitePhotoPicker extends ConsumerWidget {
  const SitePhotoPicker({super.key, required this.photos, required this.onChanged, this.enabled = true});
  final List<PickedPhoto> photos;
  final ValueChanged<List<PickedPhoto>> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Future<void> add() async {
      final picked = await ref.read(photoPickerProvider)(context);
      if (picked != null) onChanged([...photos, picked].take(siteMaxPhotos).toList());
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var i = 0; i < photos.length; i++)
              Stack(
                children: [
                  ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.memory(photos[i].bytes, width: 64, height: 64, fit: BoxFit.cover)),
                  PositionedDirectional(
                    top: 2,
                    end: 2,
                    child: InkWell(
                      onTap: enabled ? () => onChanged([...photos]..removeAt(i)) : null,
                      child: Container(
                        width: 20,
                        height: 20,
                        decoration: const BoxDecoration(color: Color(0x99000000), shape: BoxShape.circle),
                        child: const Icon(LucideIcons.x, size: 12, color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            if (photos.length < siteMaxPhotos)
              OutlinedButton.icon(
                onPressed: enabled ? add : null,
                icon: const Icon(LucideIcons.camera, size: 16),
                label: Text('site.add_photo'.getString(context)),
              ),
          ],
        ),
        const SizedBox(height: 4),
        AppText.bodySmall('site.photos_hint'.getString(context).replaceAll('{n}', '$siteMaxPhotos'), color: FeColors.ink2),
      ],
    );
  }
}
