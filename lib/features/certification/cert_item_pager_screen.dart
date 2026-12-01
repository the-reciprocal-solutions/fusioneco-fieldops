import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localization/flutter_localization.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/capture/capture_photo.dart';
import '../../core/capture/capture_services.dart';
import '../../core/cert/boc_rules.dart';
import '../../core/network/api_exception.dart' show HttpFailure;
import '../../core/offline/sync_client.dart' show kOfflineQueuedMessage;
import '../../state/cert_controller.dart';
import '../../theme/fe_colors.dart';
import '../../widgets/app_text.dart';
import '../../widgets/common.dart';
import '../../widgets/fe_header.dart';
import '../../widgets/tech_popup.dart';
import 'cert_visuals.dart';

/// Item pager (docs/certification-boc.md): one checklist item per screen,
/// swipe for the next. Large status buttons, a numeric reading field with
/// the unit and an inline out-of-limit warning, stamped photos that wait for
/// signal, finding / recommendation / specialist ref. Each save is one item
/// (`CertRepository.saveItem`), queued when offline. The server raises the
/// defect for a failed item; the "Raise defect" sheet only makes sure the
/// finding is written before the status is sent.
class CertItemPagerScreen extends ConsumerStatefulWidget {
  const CertItemPagerScreen({super.key, required this.inspectionId, this.initialItemId});
  final String inspectionId;
  final String? initialItemId;

  @override
  ConsumerState<CertItemPagerScreen> createState() => _CertItemPagerScreenState();
}

class _CertItemPagerScreenState extends ConsumerState<CertItemPagerScreen> {
  PageController? _pager;
  bool _criticalOnly = false;
  bool _openOnly = false;

  List<BocItem> _items(Map<String, dynamic> data) =>
      (((data['template'] as Map?)?['items'] as List?) ?? const []).whereType<Map>().map((m) => BocItem.fromJson(m.cast<String, dynamic>())).toList();

  Future<void> _submit(Map<String, dynamic> data) async {
    final items = _items(data);
    final results = (data['results'] as Map?)?.cast<String, dynamic>() ?? const {};
    final gaps = [
      for (final it in items)
        if (validateItem(it, (results[it.id] as Map?)?.cast<String, dynamic>(), pendingPhotos: 0).isNotEmpty) it.id,
    ];
    if (gaps.isNotEmpty) {
      showTechPopup(context, message: 'cert.submit_gaps'.getString(context).replaceAll('{n}', '${gaps.length}').replaceAll('{first}', gaps.first), isError: true);
      return;
    }
    try {
      final synced = await ref.read(certRepositoryProvider).submit(widget.inspectionId);
      if (!mounted) return;
      showTechPopup(context, message: synced ? 'cert.submitted'.getString(context) : kOfflineQueuedMessage, queued: !synced);
      ref.invalidate(certInspectionProvider(widget.inspectionId));
      ref.invalidate(certAssignedProvider);
    } on HttpFailure catch (e) {
      if (mounted) showTechPopup(context, message: e.message, isError: true);
    }
  }

  @override
  void dispose() {
    _pager?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(certReplayRefreshProvider); // re-read once queued saves reach the server
    final async = ref.watch(certInspectionProvider(widget.inspectionId));
    return Scaffold(
      backgroundColor: FeColors.page,
      appBar: FeHeader(
        title: async.valueOrNull == null ? 'cert.title'.getString(context) : '${async.value!['templateCode']}',
        actions: [
          if (async.valueOrNull != null && const ['assigned', 'in_progress', 'returned'].contains(async.value!['status']))
            IconButton(tooltip: 'cert.submit'.getString(context), icon: const Icon(LucideIcons.send, size: 20), onPressed: () => _submit(async.value!)),
        ],
      ),
      body: SafeArea(
        child: async.when(
          loading: () => const Center(child: TechSpinner()),
          error: (e, _) => Center(child: TechEmptyState(icon: LucideIcons.cloudOff, title: 'cert.load_error'.getString(context))),
          data: (data) {
            final all = _items(data);
            final results = (data['results'] as Map?)?.cast<String, dynamic>() ?? const {};
            final items = all.where((it) {
              if (_criticalOnly && it.severity != 'Critical') return false;
              if (_openOnly) {
                final s = (results[it.id] as Map?)?['status'];
                if (s == 'satisfactory' || s == 'na') return false;
              }
              return true;
            }).toList();
            if (_pager == null) {
              final start = widget.initialItemId == null ? 0 : items.indexWhere((i) => i.id == widget.initialItemId);
              _pager = PageController(initialPage: start < 0 ? 0 : start);
            }
            final locked = data['status'] == 'reviewed' || data['status'] == 'not_applicable' || const ['issued', 'closed'].contains((data['project'] as Map?)?['status']);
            final safety = (((data['template'] as Map?)?['brief'] as Map?)?['safety'] as List?)?.map((e) => '$e').toList() ?? const [];
            return Column(
              children: [
                if (safety.isNotEmpty) _SafetyBanner(lines: safety),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Row(
                    children: [
                      FilterChip(label: Text('cert.filter_critical'.getString(context)), selected: _criticalOnly, onSelected: (v) => setState(() { _criticalOnly = v; _pager?.jumpToPage(0); })),
                      const SizedBox(width: 8),
                      FilterChip(label: Text('cert.filter_open'.getString(context)), selected: _openOnly, onSelected: (v) => setState(() { _openOnly = v; _pager?.jumpToPage(0); })),
                      const Spacer(),
                      AppText.bodySmall('${all.where((i) => (results[i.id] as Map?)?['status'] != null).length}/${all.length}', color: FeColors.ink2),
                    ],
                  ),
                ),
                Expanded(
                  child: items.isEmpty
                      ? Center(child: TechEmptyState(icon: LucideIcons.listChecks, title: 'cert.no_items'.getString(context)))
                      : PageView.builder(
                          controller: _pager,
                          itemCount: items.length,
                          itemBuilder: (context, i) => _ItemPage(
                            key: ValueKey(items[i].id),
                            inspectionId: widget.inspectionId,
                            item: items[i],
                            result: (results[items[i].id] as Map?)?.cast<String, dynamic>(),
                            index: i,
                            count: items.length,
                            locked: locked,
                            onNext: i < items.length - 1 ? () => _pager?.nextPage(duration: const Duration(milliseconds: 220), curve: Curves.easeOut) : null,
                          ),
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _SafetyBanner extends StatefulWidget {
  const _SafetyBanner({required this.lines});
  final List<String> lines;
  @override
  State<_SafetyBanner> createState() => _SafetyBannerState();
}

class _SafetyBannerState extends State<_SafetyBanner> {
  bool _open = true;
  @override
  Widget build(BuildContext context) {
    if (!_open) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: FeColors.warningSoft, borderRadius: BorderRadius.circular(12)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(LucideIcons.shieldAlert, size: 18, color: FeColors.warning),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppText.bodyMedium('cert.safety'.getString(context), weight: FontWeight.w700, color: FeColors.warning),
                for (final l in widget.lines) dataText(l, AppText.bodySmall('• $l', color: FeColors.ink)),
              ],
            ),
          ),
          IconButton(icon: const Icon(LucideIcons.x, size: 16), onPressed: () => setState(() => _open = false), tooltip: 'cert.hide'.getString(context)),
        ],
      ),
    );
  }
}

class _ItemPage extends ConsumerStatefulWidget {
  const _ItemPage({
    super.key,
    required this.inspectionId,
    required this.item,
    required this.result,
    required this.index,
    required this.count,
    required this.locked,
    this.onNext,
  });
  final String inspectionId;
  final BocItem item;
  final Map<String, dynamic>? result;
  final int index;
  final int count;
  final bool locked;
  final VoidCallback? onNext;

  @override
  ConsumerState<_ItemPage> createState() => _ItemPageState();
}

class _ItemPageState extends ConsumerState<_ItemPage> {
  late final _reading = TextEditingController(text: '${widget.result?['reading'] ?? ''}');
  late final _design = TextEditingController(text: '${widget.result?['designValue'] ?? ''}');
  late final _finding = TextEditingController(text: '${widget.result?['finding'] ?? ''}');
  late final _rec = TextEditingController(text: '${widget.result?['recommendation'] ?? ''}');
  late final _ref = TextEditingController(text: '${widget.result?['supportingRef'] ?? ''}');
  late final _docNo = TextEditingController(text: '${widget.result?['docNo'] ?? ''}');
  late final _expiry = TextEditingController(text: '${widget.result?['expiry'] ?? ''}');
  late final _reason = TextEditingController(text: '${widget.result?['reason'] ?? ''}');
  late String? _status = widget.result?['status'] as String?;
  final List<({Uint8List bytes, String fileName})> _newPhotos = [];
  bool _saving = false;

  List<Map<String, dynamic>> get _kept =>
      ((widget.result?['photos'] as List?) ?? const []).whereType<Map>().map((m) => m.cast<String, dynamic>()).where((p) => p['pending'] != true).toList();
  int get _pendingCount => ((widget.result?['photos'] as List?) ?? const []).whereType<Map>().where((p) => p['pending'] == true).length;

  @override
  void dispose() {
    for (final c in [_reading, _design, _finding, _rec, _ref, _docNo, _expiry, _reason]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _nz(String s) => s.trim().isEmpty ? null : s.trim();

  Future<void> _save({String? status, bool advance = false}) async {
    if (_saving) return;
    setState(() => _saving = true);
    final repo = ref.read(certRepositoryProvider);
    try {
      final r = await repo.saveItem(
        inspectionId: widget.inspectionId,
        itemId: widget.item.id,
        attempt: (widget.result?['attempt'] as num?)?.toInt() ?? 0,
        fields: {
          'status': ?status,
          'finding': _nz(_finding.text),
          'recommendation': _nz(_rec.text),
          if (widget.item.measurement != null) 'reading': _nz(_reading.text),
          if (widget.item.measurement?.design == true) 'designValue': _nz(_design.text),
          if (widget.item.specialist || widget.item.docLevel != null || widget.item.isRegister) 'supportingRef': _nz(_ref.text),
          if (widget.item.isRegister) 'docNo': _nz(_docNo.text),
          if (widget.item.isRegister) 'expiry': _nz(_expiry.text),
          'reason': _nz(_reason.text),
        },
        keptPhotos: _newPhotos.isEmpty ? null : _kept,
        newPhotos: List.of(_newPhotos),
      );
      if (!mounted) return;
      _newPhotos.clear();
      if (!r.synced) showTechPopup(context, message: kOfflineQueuedMessage, queued: true);
      final defect = (r.response?['defect'] as Map?)?['action'];
      if (defect == 'raised') showTechPopup(context, message: 'cert.defect_raised'.getString(context));
      ref.invalidate(certInspectionProvider(widget.inspectionId));
      // The list counts answers too (queued ones included), so re-read it; otherwise it shows the old
      // "2/12" after an offline save until the sync runs (found on the phone 2026-11-16).
      ref.invalidate(certAssignedProvider);
      if (advance) widget.onNext?.call();
    } on HttpFailure catch (e) {
      if (mounted) showTechPopup(context, message: e.message, isError: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickStatus(String s) async {
    setState(() => _status = s);
    if (kDefectStatuses.contains(s) && _finding.text.trim().isEmpty) {
      final ok = await _raiseDefectSheet(s);
      if (ok != true) return;
    }
    if (kReasonRequired.contains(s) && _reason.text.trim().isEmpty) {
      // The reason field appears below; the save waits for it.
      return;
    }
    await _save(status: s);
  }

  /// "Raise defect": pre-filled from the item; the finding is required.
  Future<bool?> _raiseDefectSheet(String status) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: FeColors.panel,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppText.titleMedium('cert.raise_defect'.getString(ctx), weight: FontWeight.w700),
            const SizedBox(height: 4),
            AppText.bodySmall('${widget.item.id} · ${widget.item.check}', color: FeColors.ink2),
            const SizedBox(height: 8),
            AppText.bodySmall('${'cert.acceptance'.getString(ctx)}: ${widget.item.acceptance}', color: FeColors.ink2),
            const SizedBox(height: 12),
            TextField(controller: _finding, maxLines: 3, decoration: InputDecoration(labelText: 'cert.finding'.getString(ctx), border: const OutlineInputBorder())),
            const SizedBox(height: 8),
            TextField(controller: _rec, maxLines: 2, decoration: InputDecoration(labelText: 'cert.recommendation'.getString(ctx), border: const OutlineInputBorder())),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  if (_finding.text.trim().isEmpty) return;
                  Navigator.of(ctx).pop(true);
                },
                child: Text('cert.raise_defect_save'.getString(ctx)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _takePhoto() async {
    final shot = await PhotoCapture().takeJobPhoto();
    if (shot == null) return;
    final stamped = await stampPhoto(
      CapturePhoto(bytes: shot.bytes, fileName: shot.fileName),
      [widget.item.id, DateTime.now().toLocal().toString().substring(0, 16)],
    );
    setState(() => _newPhotos.add((bytes: stamped.bytes, fileName: 'cert-${widget.item.id}-${DateTime.now().millisecondsSinceEpoch}.jpg')));
    await _save();
  }

  @override
  Widget build(BuildContext context) {
    final it = widget.item;
    final m = it.measurement;
    final outcome = checkReading(m, _reading.text, _design.text);
    final have = _kept.length + _pendingCount + _newPhotos.length;
    final need = requiredPhotos(it.photo, _status);
    final reinspect = widget.result?['reinspect'] == true;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        Row(
          children: [
            Container(width: 8, height: 8, decoration: BoxDecoration(color: CertVisuals.severityColor(it.severity), shape: BoxShape.circle)),
            const SizedBox(width: 6),
            AppText.bodySmall('${CertVisuals.severity(context, it.severity)} · ${it.id}', weight: FontWeight.w700, color: CertVisuals.severityColor(it.severity)),
            const Spacer(),
            ltrText(AppText.bodySmall('${widget.index + 1} / ${widget.count}', color: FeColors.ink2)),
          ],
        ),
        const SizedBox(height: 6),
        dataText(it.check, AppText.titleMedium(it.check, weight: FontWeight.w700)),
        dataText(it.section, AppText.bodySmall(it.section, color: FeColors.ink2)),
        if (reinspect) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: FeColors.infoSoft, borderRadius: BorderRadius.circular(10)),
            child: AppText.bodySmall('cert.reinspect_note'.getString(context), color: FeColors.info),
          ),
        ],
        const SizedBox(height: 12),
        TechCard(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppText.bodySmall('cert.how'.getString(context), weight: FontWeight.w700, color: FeColors.ink2),
              for (final (i, s) in it.steps.indexed) Padding(padding: const EdgeInsets.only(top: 4), child: dataText(s, AppText.bodyMedium('${i + 1}. $s'))),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: FeColors.successSoft, borderRadius: BorderRadius.circular(12)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppText.bodySmall('cert.acceptance'.getString(context), weight: FontWeight.w700, color: FeColors.success),
              const SizedBox(height: 4),
              dataText(it.acceptance, AppText.bodyMedium(it.acceptance)),
            ],
          ),
        ),
        if (it.tools.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: AppText.bodySmall('${'cert.tools'.getString(context)}: ${it.tools}', color: FeColors.ink2)),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in kBocStatuses)
              SizedBox(
                width: (MediaQuery.of(context).size.width - 40) / 2,
                height: 48,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    backgroundColor: _status == s ? CertVisuals.statusChip(s).background : FeColors.panel,
                    foregroundColor: _status == s ? CertVisuals.statusColor(s) : FeColors.ink,
                    side: BorderSide(color: _status == s ? CertVisuals.statusColor(s) : FeColors.line, width: _status == s ? 2 : 1),
                  ),
                  onPressed: widget.locked || _saving ? null : () => _pickStatus(s),
                  child: Text(CertVisuals.status(context, s), textAlign: TextAlign.center, maxLines: 2),
                ),
              ),
          ],
        ),
        if (_status == 'na' || _status == 'not_inspected') ...[
          const SizedBox(height: 10),
          TextField(
            controller: _reason,
            enabled: !widget.locked,
            decoration: InputDecoration(labelText: 'cert.reason'.getString(context), border: const OutlineInputBorder()),
            onSubmitted: (_) => _save(status: _status),
          ),
        ],
        if (m != null) ...[
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _reading,
                  enabled: !widget.locked,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[-0-9.,]'))],
                  decoration: InputDecoration(labelText: 'cert.reading'.getString(context), suffixText: m.unit, border: const OutlineInputBorder()),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              if (m.design) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _design,
                    enabled: !widget.locked,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                    decoration: InputDecoration(labelText: 'cert.design_value'.getString(context), suffixText: m.unit, border: const OutlineInputBorder()),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(child: AppText.bodySmall(m.raw.replaceFirst(RegExp(r'^Record in [^;]+;\s*'), ''), color: FeColors.ink2)),
              if (outcome == 'pass') TechChip(label: 'cert.within_limit'.getString(context), style: CertVisuals.statusChip('satisfactory')),
              if (outcome == 'fail') TechChip(label: 'cert.out_of_limit'.getString(context), style: CertVisuals.statusChip('unsatisfactory')),
            ],
          ),
        ],
        const SizedBox(height: 14),
        Row(
          children: [
            AppText.bodySmall('cert.photos'.getString(context), weight: FontWeight.w700, color: have < need ? FeColors.danger : FeColors.ink2),
            const SizedBox(width: 6),
            AppText.bodySmall(need > 0 ? '$have / $need' : '$have', color: have < need ? FeColors.danger : FeColors.ink2),
            const Spacer(),
            if (!widget.locked) TextButton.icon(onPressed: _saving ? null : _takePhoto, icon: const Icon(LucideIcons.camera, size: 18), label: Text('cert.add_photo'.getString(context))),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final p in _kept)
              ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.network('${p['url']}', width: 72, height: 72, fit: BoxFit.cover, errorBuilder: (_, _, _) => const _PhotoTile(icon: LucideIcons.image))),
            for (var i = 0; i < _pendingCount; i++) const _PhotoTile(icon: LucideIcons.cloudUpload),
            for (final p in _newPhotos) ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.memory(p.bytes, width: 72, height: 72, fit: BoxFit.cover)),
          ],
        ),
        const SizedBox(height: 14),
        TextField(controller: _finding, enabled: !widget.locked, maxLines: 3, decoration: InputDecoration(labelText: 'cert.finding'.getString(context), border: const OutlineInputBorder())),
        const SizedBox(height: 8),
        TextField(controller: _rec, enabled: !widget.locked, maxLines: 2, decoration: InputDecoration(labelText: 'cert.recommendation'.getString(context), border: const OutlineInputBorder())),
        if (it.specialist || it.docLevel != null || it.isRegister) ...[
          const SizedBox(height: 8),
          TextField(
            controller: _ref,
            enabled: !widget.locked,
            decoration: InputDecoration(
              labelText: it.specialist ? 'cert.specialist_ref'.getString(context) : 'cert.record_ref'.getString(context),
              helperText: it.supportingRecord.isEmpty ? null : it.supportingRecord,
              border: const OutlineInputBorder(),
            ),
          ),
        ],
        if (it.isRegister) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: TextField(controller: _docNo, enabled: !widget.locked, decoration: InputDecoration(labelText: 'cert.doc_no'.getString(context), border: const OutlineInputBorder()))),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _expiry,
                  enabled: !widget.locked,
                  readOnly: true,
                  decoration: InputDecoration(labelText: 'cert.expiry'.getString(context), border: const OutlineInputBorder()),
                  onTap: () async {
                    final d = await showDatePicker(context: context, firstDate: DateTime(2000), lastDate: DateTime(2100), initialDate: DateTime.tryParse(_expiry.text) ?? DateTime.now());
                    if (d != null) setState(() => _expiry.text = d.toIso8601String().substring(0, 10));
                  },
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: widget.locked || _saving ? null : () => _save(status: _status),
                child: Text('cert.save'.getString(context)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton(
                onPressed: widget.onNext == null ? null : (widget.locked ? widget.onNext : () => _save(status: _status, advance: true)),
                child: Text('cert.save_next'.getString(context)),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({required this.icon});
  final IconData icon;
  @override
  Widget build(BuildContext context) => Container(
    width: 72,
    height: 72,
    decoration: BoxDecoration(color: FeColors.page, borderRadius: BorderRadius.circular(8), border: Border.all(color: FeColors.line)),
    child: Icon(icon, color: FeColors.ink2),
  );
}
