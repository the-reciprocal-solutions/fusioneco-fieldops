import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localization/flutter_localization.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../admin/core/media/photo_picker.dart';
import '../../core/site/site_errors.dart';
import '../../state/site_records_controller.dart';
import '../../theme/fe_colors.dart';
import '../../widgets/app_text.dart';
import '../../widgets/common.dart';
import '../../widgets/fe_header.dart';
import '../../widgets/tech_popup.dart';
import '../certification/cert_visuals.dart';
import 'site_widgets.dart';

/// One site record: what it says, its photos, the conversation, and the moves you may make (answer an RFI, mark an
/// observation fixed…). Moves and comments are queued with no signal; if the record moved on meanwhile the server
/// refuses the stale move and the sync panel shows it. The server decides which moves are `allowed`.
class SiteRecordScreen extends ConsumerStatefulWidget {
  const SiteRecordScreen({super.key, required this.type, required this.id, this.projectId});
  final String type;
  final String id;
  final String? projectId;

  @override
  ConsumerState<SiteRecordScreen> createState() => _SiteRecordScreenState();
}

const _shown = <(String, String)>[
  ('question', 'site.f_question'),
  ('suggestedAnswer', 'site.f_suggested'),
  ('description', 'site.details'),
  ('notes', 'site.notes'),
  ('safetyNotes', 'site.f_safety'),
  ('hazard', 'site.f_hazard'),
  ('correctiveAction', 'site.f_corrective'),
];

class _SiteRecordScreenState extends ConsumerState<SiteRecordScreen> {
  final _note = TextEditingController();
  List<PickedPhoto> _photos = const [];
  String? _busy;
  bool _needNote = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  String? get _pid {
    final m = ref.read(siteManifestProvider).valueOrNull?.manifest;
    return widget.projectId ?? ref.read(siteProjectIdProvider) ?? (m != null && m.projects.isNotEmpty ? m.projects.first.id : null);
  }

  void _done(bool synced, String message) {
    showTechPopup(context, message: synced ? message : 'site.saved_offline_short'.getString(context), queued: !synced);
    _note.clear();
    setState(() {
      _photos = const [];
      _needNote = false;
    });
    ref.invalidate(sitePendingProvider);
    if (synced) ref.invalidate(siteDetailProvider);
  }

  Future<void> _move(Map<String, dynamic> m, String ref_) async {
    final pid = _pid;
    if (pid == null) return;
    if (m['requiresComment'] == true && _note.text.trim().isEmpty) {
      setState(() => _needNote = true);
      return;
    }
    setState(() => _busy = '${m['key']}');
    try {
      final w = await ref.read(siteRepositoryProvider).move(pid, widget.type, widget.id, '${m['key']}', comment: _note.text, label: '$ref_ ${m['label']}'.trim());
      if (mounted) _done(w.synced, 'site.done_action'.getString(context).replaceAll('{action}', '${m['label']}'.toLowerCase()));
    } catch (e) {
      if (mounted) showTechPopup(context, message: siteErrorText(e, 'site.action_failed'.getString(context)), isError: true);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _comment(String ref_) async {
    final pid = _pid;
    if (pid == null || _note.text.trim().isEmpty) return;
    setState(() => _busy = 'comment');
    try {
      final w = await ref.read(siteRepositoryProvider).comment(pid, widget.type, widget.id, _note.text.trim(), photos: _photos, label: '$ref_ comment'.trim());
      if (mounted) _done(w.synced, 'site.comment_added'.getString(context));
    } catch (e) {
      if (mounted) showTechPopup(context, message: siteErrorText(e, 'site.action_failed'.getString(context)), isError: true);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(siteReplayRefreshProvider);
    final pid = _pid;
    final detail = pid == null ? null : ref.watch(siteDetailProvider((projectId: pid, type: widget.type, id: widget.id)));
    return Scaffold(
      backgroundColor: FeColors.page,
      appBar: FeHeader(title: detail?.valueOrNull?.record['ref'] == null ? 'site.record'.getString(context) : '${detail!.valueOrNull!.record['ref']}'),
      body: SafeArea(
        child: detail == null
            ? const Center(child: TechSpinner())
            : detail.when(
                loading: () => const Center(child: TechSpinner()),
                error: (e, _) => ListView(padding: const EdgeInsets.all(16), children: [TechEmptyState(icon: LucideIcons.cloudOff, title: 'site.load_error'.getString(context))]),
                data: (d) {
                  final r = d.record;
                  final data = (r['data'] as Map?)?.cast<String, dynamic>() ?? const {};
                  final comments = [for (final c in (r['comments'] as List? ?? const [])) if (c is Map) c.cast<String, dynamic>()];
                  final moves = [for (final m in (r['moves'] as List? ?? const [])) if (m is Map && m['allowed'] == true) m.cast<String, dynamic>()];
                  final level = '${(r['access'] as Map?)?['level'] ?? 'read'}';
                  final ref_ = '${r['ref'] ?? ''}';
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    children: [
                      SiteOfflineNote(fromCache: d.fromCache),
                      TechCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(child: dataText('${r['title']}', AppText.titleMedium('${r['title']}', weight: FontWeight.w700))),
                                TechChip(label: '${r['statusLabel'] ?? ''}', style: siteToneChip('${r['statusTone']}'), uppercase: false),
                              ],
                            ),
                            const SizedBox(height: 4),
                            AppText.bodySmall(
                              [
                                'site.raised_by'.getString(context).replaceAll('{name}', '${(r['creator'] as Map?)?['name'] ?? '—'}'),
                                if (r['dueAt'] != null) 'site.due'.getString(context).replaceAll('{date}', '${r['dueAt']}'.substring(0, 10)),
                              ].join(' · '),
                              color: FeColors.ink2,
                            ),
                            for (final (k, label) in _shown)
                              if ('${data[k] ?? ''}'.isNotEmpty) ...[
                                const SizedBox(height: 10),
                                AppText.bodySmall(label.getString(context).toUpperCase(), color: FeColors.ink2, weight: FontWeight.w600),
                                dataText('${data[k]}', AppText.bodyMedium('${data[k]}')),
                              ],
                            if (widget.type == 'daily_log' && data['manpower'] is List)
                              for (final m in (data['manpower'] as List).whereType<Map>())
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: AppText.bodySmall('${[m['companyName'], m['trade']].where((x) => x != null && '$x'.isNotEmpty).join(' · ')}: ${m['headcount']}'),
                                ),
                            _Photos(items: r['attachments']),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      AppText.titleSmall('${'site.conversation'.getString(context)} · ${comments.length}', weight: FontWeight.w700),
                      const SizedBox(height: 6),
                      if (comments.isEmpty) AppText.bodySmall('site.no_comments'.getString(context), color: FeColors.ink2),
                      for (final c in comments)
                        Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsetsDirectional.only(start: 10),
                          decoration: BoxDecoration(border: BorderDirectional(start: BorderSide(color: c['isOfficial'] == true ? FeColors.success : FeColors.line, width: 3))),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AppText.bodySmall(
                                '${(c['author'] as Map?)?['name'] ?? c['authorName'] ?? 'site.system'.getString(context)}${c['createdAt'] != null ? ' · ${'${c['createdAt']}'.substring(0, 10)}' : ''}${c['isOfficial'] == true ? ' · ${'site.official'.getString(context)}' : ''}',
                                color: FeColors.ink2,
                              ),
                              dataText('${c['body']}', AppText.bodyMedium('${c['body']}')),
                              _Photos(items: c['attachments']),
                            ],
                          ),
                        ),
                      if (level != 'read') ...[
                        const SizedBox(height: 6),
                        TextField(
                          controller: _note,
                          minLines: 2,
                          maxLines: 6,
                          enabled: _busy == null,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            labelText: 'site.your_note'.getString(context),
                            hintText: _needNote ? 'site.note_needed'.getString(context) : null,
                            enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: _needNote ? FeColors.danger : FeColors.line)),
                            border: const OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 8),
                        SitePhotoPicker(photos: _photos, onChanged: (p) => setState(() => _photos = p), enabled: _busy == null),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            OutlinedButton(onPressed: _busy != null || _note.text.trim().isEmpty ? null : () => _comment(ref_), child: Text(_busy == 'comment' ? '…' : 'site.add_comment'.getString(context))),
                            for (final m in moves)
                              // A move that needs a signature / starts an approval chain is done on the desk, not on a phone.
                              FilledButton(
                                style: FilledButton.styleFrom(backgroundColor: m['tone'] == 'danger' ? FeColors.danger : FeColors.primary),
                                onPressed: _busy != null || m['requiresSignature'] == true || m['startsApproval'] == true ? null : () => _move(m, ref_),
                                child: Text(_busy == '${m['key']}' ? '…' : '${m['label']}'),
                              ),
                          ],
                        ),
                      ],
                    ],
                  );
                },
              ),
      ),
    );
  }
}

/// Pictures / files already on a record or comment. A picture saved on the phone (by "Make available offline" or an
/// earlier online open) shows with no signal; otherwise it loads from its address.
class _Photos extends ConsumerWidget {
  const _Photos({required this.items});
  final Object? items;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cache = ref.watch(sitePhotoCacheProvider);
    final list = [for (final a in (items as List? ?? const [])) if (a is Map && a['url'] != null) a.cast<String, dynamic>()];
    if (list.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final a in list)
            if ('${a['contentType'] ?? ''}'.startsWith('image/'))
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: FutureBuilder<File?>(
                  future: cache.cached('${a['url']}'),
                  builder: (context, snap) {
                    Widget broken() => Container(width: 72, height: 72, color: FeColors.line, child: const Icon(LucideIcons.imageOff, size: 18));
                    if (snap.connectionState != ConnectionState.done) return const SizedBox(width: 72, height: 72);
                    final f = snap.data;
                    if (f != null) return Image.file(f, width: 72, height: 72, fit: BoxFit.cover, errorBuilder: (_, _, _) => broken());
                    return Image.network('${a['url']}', width: 72, height: 72, fit: BoxFit.cover, errorBuilder: (_, _, _) => broken());
                  },
                ),
              )
            else
              Chip(label: Text('${a['name']}')),
        ],
      ),
    );
  }
}
