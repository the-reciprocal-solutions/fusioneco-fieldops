import 'package:flutter/material.dart';
import 'package:flutter_localization/flutter_localization.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/router.dart';
import '../../state/site_records_controller.dart';
import '../../theme/fe_colors.dart';
import '../../widgets/app_text.dart';
import '../../widgets/common.dart';
import '../../widgets/fe_header.dart';
import '../certification/cert_visuals.dart';
import 'new_site_record_sheet.dart';
import 'site_widgets.dart';

/// The open items of one tool in one project (RFIs, tasks, daily logs…), with "New" for the four things a phone starts.
class SiteRegisterScreen extends ConsumerWidget {
  const SiteRegisterScreen({super.key, required this.type, this.projectId});
  final String type;
  final String? projectId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(siteReplayRefreshProvider);
    final manifest = ref.watch(siteManifestProvider).valueOrNull?.manifest;
    final pid = projectId ?? ref.watch(siteProjectIdProvider) ?? (manifest?.projects.isNotEmpty == true ? manifest!.projects.first.id : null);
    final types = ref.watch(siteTypesProvider).valueOrNull ?? const <Map<String, dynamic>>[];
    final info = types.cast<Map<String, dynamic>?>().firstWhere((t) => t?['key'] == type, orElse: () => null);
    final plural = '${info?['plural'] ?? type}';
    final tool = manifest?.projects.where((p) => p.id == pid).expand((p) => p.tools).where((t) => t.tool == type).firstOrNull;
    final canCreate = (tool?.phoneCanCreate ?? false) && info != null;

    return Scaffold(
      backgroundColor: FeColors.page,
      appBar: FeHeader(title: plural),
      floatingActionButton: canCreate && pid != null
          ? FloatingActionButton.extended(
              backgroundColor: FeColors.primary,
              foregroundColor: Colors.white,
              onPressed: () => showNewSiteRecordSheet(context, projectId: pid, type: type, label: '${info['label']}', prefix: '${info['prefix'] ?? 'REC'}'),
              icon: const Icon(LucideIcons.plus),
              label: Text('site.new'.getString(context)),
            )
          : null,
      body: SafeArea(
        child: pid == null
            ? const Center(child: TechSpinner())
            : RefreshIndicator(
                onRefresh: () async {
                  ref.invalidate(siteListProvider((projectId: pid, type: type)));
                  await ref.read(siteListProvider((projectId: pid, type: type)).future);
                },
                child: ref.watch(siteListProvider((projectId: pid, type: type))).when(
                      loading: () => const Center(child: TechSpinner()),
                      error: (e, _) => ListView(padding: const EdgeInsets.all(16), children: [TechEmptyState(icon: LucideIcons.cloudOff, title: 'site.load_error'.getString(context))]),
                      data: (l) => ListView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
                        children: [
                          SiteOfflineNote(fromCache: l.fromCache),
                          SitePendingList(projectId: pid, type: type),
                          SiteRejectedList(projectId: pid, type: type),
                          if (l.items.isEmpty)
                            TechEmptyState(
                              icon: LucideIcons.inbox,
                              title: 'site.nothing_open'.getString(context),
                              subtitle: (canCreate ? 'site.nothing_open_new' : 'site.nothing_open_shared').getString(context),
                            ),
                          for (final r in l.items)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: TechCard(
                                onTap: () => context.push(Routes.siteRecord(type, '${r['id']}', pid)),
                                child: Row(
                                  children: [
                                    SizedBox(width: 74, child: AppText.bodySmall('${r['ref'] ?? ''}', weight: FontWeight.w700, color: FeColors.ink2)),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          dataText('${r['title']}', AppText.bodyMedium('${r['title']}', maxLines: 2, overflow: TextOverflow.ellipsis, weight: FontWeight.w600)),
                                          if (r['bicPeople'] is List && (r['bicPeople'] as List).isNotEmpty)
                                            AppText.bodySmall(
                                              'site.with'.getString(context).replaceAll('{name}', (r['bicPeople'] as List).map((p) => p is Map ? '${p['name'] ?? ''}' : '').where((n) => n.isNotEmpty).join(', ')),
                                              color: FeColors.ink2,
                                            ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    if (r['overdue'] == true) ...[TechChip(label: 'site.overdue'.getString(context), style: siteToneChip('risk'), uppercase: false), const SizedBox(width: 4)],
                                    TechChip(label: '${r['statusLabel'] ?? ''}', style: siteToneChip('${r['statusTone']}'), uppercase: false),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
              ),
      ),
    );
  }
}
