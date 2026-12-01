import 'package:flutter/material.dart';
import 'package:flutter_localization/flutter_localization.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/router.dart';
import '../../core/site/site_errors.dart';
import '../../state/site_records_controller.dart';
import '../../theme/fe_colors.dart';
import '../../widgets/app_text.dart';
import '../../widgets/common.dart';
import '../../widgets/fe_header.dart';
import '../../widgets/tech_popup.dart';
import '../certification/cert_visuals.dart';
import 'site_widgets.dart';

/// Site records (docs/site-records.md): the projects you work on, the tools you may use in each one, the work still
/// waiting on this phone, "Make available offline" and your morning summary. Everything is read from the cache when
/// there is no signal.
class SiteHomeScreen extends ConsumerStatefulWidget {
  const SiteHomeScreen({super.key});

  @override
  ConsumerState<SiteHomeScreen> createState() => _SiteHomeScreenState();
}

class _SiteHomeScreenState extends ConsumerState<SiteHomeScreen> {
  ({int done, int total})? _warming;

  Future<void> _warm() async {
    setState(() => _warming = (done: 0, total: 0));
    try {
      final r = await ref.read(siteRepositoryProvider).warm(onProgress: (d, t) {
        if (mounted) setState(() => _warming = (done: d, total: t));
      });
      if (!mounted) return;
      showTechPopup(
        context,
        message: (r.bad > 0 ? 'site.warm_partial' : 'site.warm_done').getString(context).replaceAll('{n}', '${r.ok}').replaceAll('{m}', '${r.bad}'),
        isError: r.bad > 0,
      );
    } catch (e) {
      if (mounted) showTechPopup(context, message: siteErrorText(e, 'site.warm_failed'.getString(context)), isError: true);
    } finally {
      if (mounted) setState(() => _warming = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(siteReplayRefreshProvider);
    final boot = ref.watch(siteManifestProvider);
    final types = ref.watch(siteTypesProvider).valueOrNull ?? const <Map<String, dynamic>>[];
    final chosen = ref.watch(siteProjectIdProvider);
    return Scaffold(
      backgroundColor: FeColors.page,
      appBar: FeHeader(
        title: 'site.title'.getString(context),
        actions: [IconButton(tooltip: 'site.daily_summary'.getString(context), icon: const Icon(LucideIcons.bellRing), onPressed: () => showSiteDigestDialog(context))],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(siteManifestProvider);
            await ref.read(siteManifestProvider.future);
          },
          child: boot.when(
            loading: () => const Center(child: TechSpinner()),
            error: (e, _) => ListView(padding: const EdgeInsets.all(16), children: [TechEmptyState(icon: LucideIcons.cloudOff, title: 'site.load_error'.getString(context))]),
            data: (b) {
              final projects = b.manifest.projects;
              if (projects.isEmpty) {
                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [TechEmptyState(icon: LucideIcons.hardHat, title: 'site.empty_title'.getString(context), subtitle: 'site.empty_subtitle'.getString(context))],
                );
              }
              final project = projects.firstWhere((p) => p.id == chosen, orElse: () => projects.first);
              String labelOf(String k) => '${types.firstWhere((t) => t['key'] == k, orElse: () => {'plural': k})['plural']}';
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  SiteOfflineNote(fromCache: b.fromCache),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButton<String>(
                          isExpanded: true,
                          value: project.id,
                          items: [for (final p in projects) DropdownMenuItem(value: p.id, child: Text(p.code == null || p.code!.isEmpty ? p.name : '${p.name} (${p.code})', overflow: TextOverflow.ellipsis))],
                          onChanged: (v) => ref.read(siteProjectIdProvider.notifier).state = v,
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: FeColors.primary),
                        onPressed: _warming == null ? _warm : null,
                        icon: const Icon(LucideIcons.cloudDownload, size: 16),
                        label: Text(_warming == null ? 'site.make_offline'.getString(context) : (_warming!.total == 0 ? 'site.preparing'.getString(context) : '${_warming!.done}/${_warming!.total}')),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SitePendingList(projectId: project.id),
                  SiteRejectedList(projectId: project.id),
                  for (final t in project.tools)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: TechCard(
                        onTap: () => context.push(Routes.siteRegister(t.tool, project.id)),
                        child: Row(
                          children: [
                            const Icon(LucideIcons.clipboardList, size: 20, color: FeColors.primary),
                            const SizedBox(width: 12),
                            Expanded(child: dataText(labelOf(t.tool), AppText.titleSmall(labelOf(t.tool), weight: FontWeight.w600))),
                            if (t.phoneCanCreate) TechChip(label: 'site.can_create'.getString(context), style: siteToneChip('ok'), uppercase: false),
                            const SizedBox(width: 6),
                            const Icon(LucideIcons.chevronRight, size: 18, color: FeColors.ink2),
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

/// Your own morning summary: on/off and the hour (Dubai time). Server: `GET|PUT /api/projects/digest-settings`.
Future<void> showSiteDigestDialog(BuildContext context) => showDialog<void>(context: context, builder: (_) => const _DigestDialog());

class _DigestDialog extends ConsumerStatefulWidget {
  const _DigestDialog();

  @override
  ConsumerState<_DigestDialog> createState() => _DigestDialogState();
}

class _DigestDialogState extends ConsumerState<_DigestDialog> {
  String? _value; // 'off' | 'on:7'
  List<int>? _days; // ISO weekdays, 1 = Monday
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(siteDigestProvider);
    final current = s.valueOrNull;
    final value = _value ?? (current == null ? null : (current['on'] == false ? 'off' : 'on:${current['hour'] ?? 7}'));
    final days = _days ?? [for (final d in (current?['days'] as List? ?? const [1, 2, 3, 4, 5])) if (d is num) d.toInt()];
    String clock(int h) => '${h.toString().padLeft(2, '0')}:30';
    return AlertDialog(
      title: Text('site.daily_summary'.getString(context)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppText.bodySmall('site.daily_summary_hint'.getString(context), color: FeColors.ink2),
          const SizedBox(height: 12),
          if (s.isLoading) const Center(child: TechSpinner()),
          if (s.hasError) AppText.bodySmall('site.load_error'.getString(context), color: FeColors.danger),
          if (value != null)
            DropdownButton<String>(
              isExpanded: true,
              value: value,
              items: [
                DropdownMenuItem(value: 'off', child: Text('site.summary_off'.getString(context))),
                for (var h = 5; h <= 20; h++) DropdownMenuItem(value: 'on:$h', child: Text('site.summary_at'.getString(context).replaceAll('{time}', clock(h)))),
              ],
              onChanged: _busy ? null : (v) => setState(() => _value = v),
            ),
          if (value != null && value != 'off') ...[
            const SizedBox(height: 8),
            AppText.bodySmall('site.on_days'.getString(context), color: FeColors.ink2, weight: FontWeight.w600),
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              children: [
                for (var d = 1; d <= 7; d++)
                  FilterChip(
                    label: Text('site.day_$d'.getString(context)),
                    selected: days.contains(d),
                    // At least one day must stay on.
                    onSelected: _busy || (days.contains(d) && days.length == 1)
                        ? null
                        : (on) => setState(() => _days = on ? ([...days, d]..sort()) : days.where((x) => x != d).toList()),
                  ),
              ],
            ),
          ],
        ],
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(), child: Text('common.cancel'.getString(context))),
        FilledButton(
          onPressed: _busy || value == null
              ? null
              : () async {
                  setState(() => _busy = true);
                  final nav = Navigator.of(context);
                  try {
                    final off = value == 'off';
                    final w = await ref.read(siteRepositoryProvider).saveDigestSettings(on: !off, hour: off ? null : int.parse(value.split(':')[1]), days: off ? null : days);
                    ref.invalidate(siteDigestProvider);
                    if (!mounted) return;
                    final text = w.synced ? 'site.saved'.getString(this.context) : 'site.saved_offline_short'.getString(this.context);
                    nav.pop();
                    showTechPopup(nav.context, message: text, queued: !w.synced);
                  } catch (e) {
                    if (mounted) {
                      setState(() => _busy = false);
                      showTechPopup(this.context, message: siteErrorText(e, 'site.save_failed'.getString(this.context)), isError: true);
                    }
                  }
                },
          child: Text('site.save'.getString(context)),
        ),
      ],
    );
  }
}
