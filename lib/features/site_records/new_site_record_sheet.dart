import 'package:flutter/material.dart';
import 'package:flutter_localization/flutter_localization.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../admin/core/media/photo_picker.dart';
import '../../core/site/site_errors.dart';
import '../../core/site/site_rules.dart';
import '../../state/site_records_controller.dart';
import '../../theme/fe_colors.dart';
import '../../widgets/app_text.dart';
import '../../widgets/tech_popup.dart';
import 'site_widgets.dart';

/// "New RFI / observation / task / daily log": the four things a phone starts. Works with no signal: the record is
/// saved on the phone as `RFI-DRAFT-9F3A` and sent when the signal is back. Shows the admin's extra fields for the
/// record type (read from the offline cache) and takes up to [siteMaxPhotos] photos.
Future<void> showNewSiteRecordSheet(
  BuildContext context, {
  required String projectId,
  required String type,
  required String label,
  required String prefix,
  String? companyName,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: FeColors.panel,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (_) => _Sheet(projectId: projectId, type: type, label: label, prefix: prefix, companyName: companyName),
  );
}

/// Reopens a refused new record with its saved values; "Send again" queues the edited version as a new write and
/// removes the "Not sent" row. Photos are not kept when a write is refused, so none are offered here.
Future<void> showEditRejectedSheet(
  BuildContext context, {
  required RejectedSiteWork rejected,
  required String label,
  String? companyName,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: FeColors.panel,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (_) => _Sheet(projectId: rejected.projectId, type: rejected.type, label: label, prefix: '', companyName: companyName, rejected: rejected),
  );
}

const _obsKinds = ['quality', 'safety', 'environmental', 'commissioning'];

class _Sheet extends ConsumerStatefulWidget {
  const _Sheet({required this.projectId, required this.type, required this.label, required this.prefix, this.companyName, this.rejected});
  final RejectedSiteWork? rejected;
  final String projectId;
  final String type;
  final String label;
  final String prefix;
  final String? companyName;

  @override
  ConsumerState<_Sheet> createState() => _SheetState();
}

class _SheetState extends ConsumerState<_Sheet> {
  final _title = TextEditingController();
  final _text = TextEditingController();
  final _trade = TextEditingController();
  final _headcount = TextEditingController();
  late String _date = DateTime.now().toIso8601String().substring(0, 10);
  String _kind = 'quality';
  List<PickedPhoto> _photos = const [];
  final Map<String, dynamic> _custom = {};
  Map<String, String> _missing = const {};
  Map<String, String> _serverErrors = const {};
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final r = widget.rejected;
    final saved = r?.body;
    if (r != null && saved != null) {
      final i = inputFromBody(widget.type, saved, companyName: widget.companyName);
      _title.text = i.title;
      _text.text = i.text;
      _trade.text = i.trade;
      _headcount.text = i.headcount;
      if (i.date.isNotEmpty) _date = i.date;
      if (_obsKinds.contains(i.observationKind)) _kind = i.observationKind;
      _custom.addAll(customFieldsFromBody(saved));
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _text.dispose();
    _trade.dispose();
    _headcount.dispose();
    super.dispose();
  }

  NewRecordInput get _input => NewRecordInput(
        title: _title.text,
        text: _text.text,
        observationKind: _kind,
        date: _date,
        trade: _trade.text,
        headcount: _headcount.text,
        companyName: widget.companyName,
      );

  Future<void> _save(List<Map<String, dynamic>> fields) async {
    final missing = missingRequired(fields, _custom);
    if (missing.isNotEmpty) {
      setState(() => _missing = missing);
      return;
    }
    setState(() {
      _busy = true;
      _missing = const {};
      _serverErrors = const {};
    });
    final repo = ref.read(siteRepositoryProvider);
    try {
      final body = newRecordBody(widget.type, _input, diaryTitle: 'site.diary_title'.getString(context));
      final cf = <String, dynamic>{for (final f in fields) if (_custom['${f['key']}'] != null) '${f['key']}': _custom['${f['key']}']};
      final rej = widget.rejected;
      if (rej != null) {
        final saved = rej.body ?? const <String, dynamic>{};
        final w = await repo.resendRejected(rej, body: {...body, 'id': ?saved['id'], if (cf.isNotEmpty) 'customFields': cf});
        ref.invalidate(siteListProvider);
        ref.invalidate(sitePendingProvider);
        ref.invalidate(siteRejectedProvider);
        if (!mounted) return;
        Navigator.of(context).pop();
        showTechPopup(context, message: w.synced ? 'site.saved'.getString(context) : 'site.resent_queued'.getString(context), queued: !w.synced);
        return;
      }
      final r = await repo.create(widget.projectId, widget.type, widget.prefix, body, photos: _photos, customFields: cf);
      ref.invalidate(siteListProvider);
      ref.invalidate(sitePendingProvider);
      if (!mounted) return;
      Navigator.of(context).pop();
      showTechPopup(context, message: r.write.synced ? 'site.saved'.getString(context) : 'site.saved_offline'.getString(context).replaceAll('{label}', r.label), queued: !r.write.synced);
    } catch (e) {
      if (!mounted) return;
      final fe = siteFieldErrors(e);
      setState(() {
        _busy = false;
        _serverErrors = fe;
      });
      if (fe.isEmpty) showTechPopup(context, message: siteErrorText(e, 'site.save_failed'.getString(context)), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final defs = ref.watch(siteFieldDefsProvider).valueOrNull ?? const <Map<String, dynamic>>[];
    final fields = fieldsFor(defs, widget.type);
    final isLog = widget.type == 'daily_log';
    final inset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 14, 16, 16 + inset),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            AppText.titleMedium((widget.rejected != null ? 'site.edit_title' : 'site.new_title').getString(context).replaceAll('{type}', widget.label), weight: FontWeight.w700),
            const SizedBox(height: 12),
            if (isLog) ...[
              _label(context, 'site.date'),
              OutlinedButton(
                onPressed: _busy
                    ? null
                    : () async {
                        final d = await showDatePicker(context: context, initialDate: DateTime.tryParse(_date) ?? DateTime.now(), firstDate: DateTime(2020), lastDate: DateTime.now());
                        if (d != null) setState(() => _date = d.toIso8601String().substring(0, 10));
                      },
                child: Text(_date),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: _field(context, 'site.trade', _trade, hint: 'site.trade_hint')),
                  const SizedBox(width: 8),
                  SizedBox(width: 120, child: _field(context, 'site.headcount', _headcount, number: true)),
                ],
              ),
              _field(context, 'site.notes', _text, lines: 4),
            ] else ...[
              _field(context, 'site.title_field', _title, max: 200),
              if (widget.type == 'observation') ...[
                _label(context, 'site.kind'),
                DropdownButton<String>(
                  isExpanded: true,
                  value: _kind,
                  items: [for (final k in _obsKinds) DropdownMenuItem(value: k, child: Text('site.kind_$k'.getString(context)))],
                  onChanged: _busy ? null : (v) => setState(() => _kind = v ?? _kind),
                ),
              ],
              _field(context, widget.type == 'rfi' ? 'site.question' : 'site.details', _text, lines: 5, hint: widget.type == 'rfi' ? 'site.question_hint' : null),
            ],
            for (final f in fields) _CustomField(def: f, value: _custom['${f['key']}'], error: _missing['${f['key']}'] != null ? 'site.required'.getString(context) : _serverErrors['${f['key']}'], enabled: !_busy, onChanged: (v) => setState(() => _custom['${f['key']}'] = v)),
            const SizedBox(height: 6),
            if (widget.rejected == null) ...[
              SitePhotoPicker(photos: _photos, onChanged: (p) => setState(() => _photos = p), enabled: !_busy),
              const SizedBox(height: 8),
              AppText.bodySmall('site.no_signal_hint'.getString(context), color: FeColors.ink2),
            ] else if (lostPhotoCount(widget.rejected?.body))
              AppText.bodySmall('site.photos_not_kept'.getString(context), color: FeColors.warning),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(), child: Text('common.cancel'.getString(context))),
                const SizedBox(width: 8),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: FeColors.primary),
                  onPressed: _busy || !canSaveNew(widget.type, _input) ? null : () => _save(fields),
                  child: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : Text((widget.rejected != null ? 'site.send_again' : 'site.save').getString(context)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _label(BuildContext context, String key) => Padding(padding: const EdgeInsets.only(bottom: 4, top: 4), child: AppText.bodySmall(key.getString(context), color: FeColors.ink2, weight: FontWeight.w600));

  Widget _field(BuildContext context, String labelKey, TextEditingController c, {int lines = 1, int? max, bool number = false, String? hint}) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: c,
          enabled: !_busy,
          minLines: lines,
          maxLines: lines == 1 ? 1 : lines + 3,
          maxLength: max,
          keyboardType: number ? TextInputType.number : (lines > 1 ? TextInputType.multiline : TextInputType.text),
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(labelText: labelKey.getString(context), hintText: hint?.getString(context), counterText: '', border: const OutlineInputBorder()),
        ),
      );
}

/// One admin-defined field. A phone offers the common types; the server validates every value and its message
/// is shown under the field (`fieldErrors`).
class _CustomField extends StatelessWidget {
  const _CustomField({required this.def, required this.value, required this.error, required this.enabled, required this.onChanged});
  final Map<String, dynamic> def;
  final Object? value;
  final String? error;
  final bool enabled;
  final ValueChanged<Object?> onChanged;

  @override
  Widget build(BuildContext context) {
    final label = '${def['label']}${def['required'] == true ? ' *' : ''}';
    final type = '${def['type']}';
    final options = [for (final o in (def['options'] as List? ?? const [])) if (o is Map) o.cast<String, dynamic>()];
    Widget input;
    if (type == 'boolean') {
      input = SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(label), value: value == true, onChanged: enabled ? onChanged : null);
    } else if (type == 'date') {
      // A calendar, not typing: the value is sent as YYYY-MM-DD, which is what the server validates.
      final text = value == null ? '' : '$value';
      input = InkWell(
        onTap: !enabled
            ? null
            : () async {
                final now = DateTime.now();
                final initial = DateTime.tryParse(text) ?? now;
                final d = await showDatePicker(context: context, initialDate: initial, firstDate: DateTime(2000), lastDate: DateTime(now.year + 20));
                if (d != null) onChanged(d.toIso8601String().substring(0, 10));
              },
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            errorText: error,
            border: const OutlineInputBorder(),
            suffixIcon: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (text.isNotEmpty && enabled) IconButton(icon: const Icon(Icons.clear, size: 18), onPressed: () => onChanged(null)),
                const Icon(Icons.calendar_today, size: 18),
                const SizedBox(width: 8),
              ],
            ),
          ),
          child: Text(text.isEmpty ? ' ' : text),
        ),
      );
    } else if (type == 'select' && options.isNotEmpty) {
      input = DropdownButtonFormField<String>(
        initialValue: options.any((o) => '${o['value']}' == '$value') ? '$value' : null,
        decoration: InputDecoration(labelText: label, errorText: error, border: const OutlineInputBorder()),
        items: [for (final o in options) DropdownMenuItem(value: '${o['value']}', child: Text('${o['label'] ?? o['value']}'))],
        onChanged: enabled ? onChanged : null,
      );
    } else {
      final numeric = type == 'number' || type == 'currency';
      input = TextFormField(
        initialValue: value == null ? '' : '$value',
        enabled: enabled,
        keyboardType: numeric ? const TextInputType.numberWithOptions(decimal: true, signed: true) : (type == 'phone' ? TextInputType.phone : (type == 'email' ? TextInputType.emailAddress : TextInputType.text)),
        minLines: type == 'textarea' ? 3 : 1,
        maxLines: type == 'textarea' ? 6 : 1,
        decoration: InputDecoration(labelText: label, hintText: def['placeholder'] as String?, errorText: error, border: const OutlineInputBorder()),
        onChanged: (t) => onChanged(t.isEmpty ? null : (numeric ? (num.tryParse(t) ?? t) : t)),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          input,
          if (type == 'boolean' && error != null) AppText.bodySmall(error!, color: FeColors.danger),
        ],
      ),
    );
  }
}
