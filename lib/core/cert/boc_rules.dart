/// BOC readiness rules — the device copy of the server's single source of
/// truth, `fusion-eco-server/src/services/certification/bocRules.ts`
/// (docs/certification-boc.md). CHANGE BOTH: the shared vectors in
/// `test/fixtures/boc_rules_vectors.json` (a copy of the server's
/// `__tests__/bocRulesVectors.json`) run against this file in
/// `test/cert_boc_rules_test.dart`.
///
/// The device uses these for UX only — the live "out of limit" flag while a
/// reading is typed, the photo counter, the "what is still missing" list
/// before Submit, and the offline progress roll-up. The server re-checks
/// every one on save and on submit and its answer wins.
library;

const kBocStatuses = <String>[
  'satisfactory',
  'unsatisfactory',
  'rectification',
  'pending_specialist',
  'pending_docs',
  'na',
  'not_inspected',
];

const kReasonRequired = {'na', 'not_inspected'};
const kDefectStatuses = {'unsatisfactory', 'rectification'};
const kClearStatuses = {'satisfactory', 'na'};

bool isBocStatus(Object? v) => v is String && kBocStatuses.contains(v);

class Measurement {
  const Measurement({
    required this.raw,
    required this.unit,
    required this.op,
    this.limit,
    this.min,
    this.max,
    this.design = false,
  });

  final String raw;
  final String unit;

  /// `>=`, `<=`, `between`, `design`.
  final String op;
  final double? limit;
  final double? min;
  final double? max;
  final bool design;

  static Measurement? fromJson(Object? j) {
    if (j is! Map) return null;
    double? d(Object? v) => v == null ? null : (v is num ? v.toDouble() : double.tryParse('$v'));
    return Measurement(
      raw: '${j['raw'] ?? ''}',
      unit: '${j['unit'] ?? ''}',
      op: '${j['op'] ?? ''}',
      limit: d(j['limit']),
      min: d(j['min']),
      max: d(j['max']),
      design: j['design'] == true,
    );
  }
}

const _num = r'-?\d+(?:\.\d+)?';

/// Same grammar as the server; throws on an unknown wording.
Measurement? parseMeasurement(String? raw) {
  final text = (raw ?? '').trim();
  if (text.isEmpty) return null;
  final m = RegExp(r'^Record in (.+?);\s*(.+)$', caseSensitive: false).firstMatch(text);
  if (m == null) throw FormatException('Unrecognised measurement rule: "$text"');
  final unit = m.group(1)!.trim();
  final rule = m.group(2)!.trim();
  if (RegExp(r'^compare with design value$', caseSensitive: false).hasMatch(rule)) {
    return Measurement(raw: text, unit: unit, op: 'design', design: true);
  }
  RegExpMatch? r;
  if ((r = RegExp('^accept\\s*(?:≥|>=)\\s*($_num)\$', caseSensitive: false).firstMatch(rule)) != null) {
    return Measurement(raw: text, unit: unit, op: '>=', limit: double.parse(r!.group(1)!));
  }
  if ((r = RegExp('^accept\\s*(?:≤|<=)\\s*($_num)\$', caseSensitive: false).firstMatch(rule)) != null) {
    return Measurement(raw: text, unit: unit, op: '<=', limit: double.parse(r!.group(1)!));
  }
  if ((r = RegExp('^accept\\s*($_num)\\s*to\\s*($_num)\$', caseSensitive: false).firstMatch(rule)) != null) {
    return Measurement(raw: text, unit: unit, op: 'between', min: double.parse(r!.group(1)!), max: double.parse(r.group(2)!));
  }
  throw FormatException('Unrecognised measurement rule: "$text"');
}

const kDesignTolerancePct = 10.0;

double? _toNum(Object? v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  final s = '$v'.replaceAll(',', '.').trim();
  if (s.isEmpty) return null;
  return double.tryParse(s);
}

/// 'pass' | 'fail' | 'unknown' — the live flag next to the reading.
String checkReading(Measurement? m, Object? reading, [Object? designValue]) {
  final v = _toNum(reading);
  if (m == null || v == null) return 'unknown';
  switch (m.op) {
    case '>=':
      return v >= m.limit! ? 'pass' : 'fail';
    case '<=':
      return v <= m.limit! ? 'pass' : 'fail';
    case 'between':
      return v >= m.min! && v <= m.max! ? 'pass' : 'fail';
    case 'design':
      final d = _toNum(designValue);
      if (d == null) return 'unknown';
      if (d == 0) return v == 0 ? 'pass' : 'fail';
      final dev = ((v - d) / d.abs()) * 100;
      return dev.abs() <= kDesignTolerancePct ? 'pass' : 'fail';
  }
  return 'unknown';
}

class PhotoRule {
  const PhotoRule({required this.raw, required this.rule, required this.min, this.hint});
  final String raw;

  /// always | if_not_satisfactory | document | optional
  final String rule;
  final int min;
  final String? hint;

  static PhotoRule fromJson(Object? j) {
    if (j is! Map) return const PhotoRule(raw: '', rule: 'optional', min: 0);
    return PhotoRule(
      raw: '${j['raw'] ?? ''}',
      rule: '${j['rule'] ?? 'optional'}',
      min: (j['min'] is num) ? (j['min'] as num).toInt() : int.tryParse('${j['min']}') ?? 0,
      hint: j['hint'] as String?,
    );
  }
}

PhotoRule parsePhotoRule(String? raw) {
  final text = (raw ?? '').trim();
  if (text.isEmpty || RegExp(r'^optional$', caseSensitive: false).hasMatch(text)) {
    return PhotoRule(raw: text, rule: 'optional', min: 0);
  }
  RegExpMatch? r;
  if ((r = RegExp(r'^Always\s*-\s*min\s*(\d+)\s*(?:\((.+)\))?$', caseSensitive: false).firstMatch(text)) != null) {
    return PhotoRule(raw: text, rule: 'always', min: int.parse(r!.group(1)!), hint: r.group(2)?.trim());
  }
  if ((r = RegExp(r'^Only if not satisfactory\s*-\s*min\s*(\d+)\s*(?:\((.+)\))?$', caseSensitive: false).firstMatch(text)) != null) {
    return PhotoRule(raw: text, rule: 'if_not_satisfactory', min: int.parse(r!.group(1)!), hint: r.group(2)?.trim());
  }
  if (RegExp(r'^Photo of ', caseSensitive: false).hasMatch(text)) {
    return PhotoRule(raw: text, rule: 'document', min: 1, hint: text.replaceFirst(RegExp(r'^Photo of ', caseSensitive: false), ''));
  }
  throw FormatException('Unrecognised photo rule: "$text"');
}

int requiredPhotos(PhotoRule p, String? status) {
  if (status == null || status == 'na' || status == 'not_inspected') return 0;
  switch (p.rule) {
    case 'always':
    case 'document':
      return p.min;
    case 'if_not_satisfactory':
      return status == 'satisfactory' ? 0 : p.min;
  }
  return 0;
}

const _conditionPatterns = <(String, String)>[
  (r'suppression / gas', 'cleanAgent|gas'),
  (r'central gas|with gas', 'gas'),
  (r'clean-agent', 'cleanAgent'),
  (r'CO2 systems', 'co2'),
  (r'commercial kitchens', 'kitchen'),
  (r'diesel pumps', 'dieselPumps'),
  (r'EVCS', 'evcs'),
  (r'curtain-wall|clad buildings', 'cladding'),
  (r'buildings with lifts', 'lifts'),
  (r'escalators', 'escalators'),
  (r'where generator', 'generator'),
  (r'UPS installed', 'ups'),
  (r'basements', 'basement'),
  (r'atria', 'atria'),
  (r'district cooling', 'districtCooling'),
  (r'water-cooled', 'waterCooled'),
  (r'pools', 'pools'),
  (r'PV installed', 'pv'),
  (r'EV chargers', 'evChargers'),
  (r'older than 20 years', 'olderThan20'),
];

String? conditionKeyOf(String? appliesWhen) {
  final t = (appliesWhen ?? '').trim();
  if (t.isEmpty || t.toLowerCase() == 'always') return null;
  for (final (pattern, key) in _conditionPatterns) {
    if (RegExp(pattern, caseSensitive: false).hasMatch(t)) return key;
  }
  return null;
}

/// One checklist item, as the server sends it in `template.items`.
class BocItem {
  const BocItem({
    required this.id,
    required this.section,
    required this.check,
    required this.severity,
    required this.how,
    required this.acceptance,
    required this.method,
    required this.measurement,
    required this.photo,
    required this.performedBy,
    required this.specialist,
    required this.tools,
    required this.reference,
    required this.supportingRecord,
    required this.docLevel,
    required this.appliesWhen,
  });

  final String id;
  final String section;
  final String check;

  /// Critical | Major | Minor
  final String severity;
  final String how;
  final String acceptance;
  final List<String> method;
  final Measurement? measurement;
  final PhotoRule photo;
  final String performedBy;
  final bool specialist;
  final String tools;
  final String reference;
  final String supportingRecord;
  final int? docLevel;
  final String appliesWhen;

  bool get isRegister => id.startsWith('TPI-25-');
  List<String> get steps => how
      .split(RegExp(r'\n+'))
      .map((s) => s.replaceFirst(RegExp(r'^\d+\.\s*'), '').trim())
      .where((s) => s.isNotEmpty)
      .toList();

  factory BocItem.fromJson(Map<String, dynamic> j) => BocItem(
    id: '${j['id']}',
    section: '${j['section'] ?? ''}',
    check: '${j['check'] ?? ''}',
    severity: '${j['severity'] ?? 'Minor'}',
    how: '${j['how'] ?? ''}',
    acceptance: '${j['acceptance'] ?? ''}',
    method: (j['method'] as List?)?.map((e) => '$e').toList() ?? const [],
    measurement: Measurement.fromJson(j['measurement']),
    photo: PhotoRule.fromJson(j['photo']),
    performedBy: '${j['performedBy'] ?? ''}',
    specialist: j['specialist'] == true,
    tools: '${j['tools'] ?? ''}',
    reference: '${j['reference'] ?? ''}',
    supportingRecord: '${j['supportingRecord'] ?? ''}',
    docLevel: j['docLevel'] is num ? (j['docLevel'] as num).toInt() : null,
    appliesWhen: '${j['appliesWhen'] ?? ''}',
  );
}

/// Effective status after the documentation rules (server `effectiveStatus`).
String? effectiveStatus(BocItem item, Map<String, dynamic>? r, {DateTime? now}) {
  final s = r?['status'];
  if (!isBocStatus(s)) return null;
  if (s != 'satisfactory') return s as String;
  String str(Object? v) => (v ?? '').toString().trim();
  if (item.specialist && str(r?['supportingRef']).isEmpty) return 'pending_specialist';
  if (item.isRegister) {
    if (str(r?['docNo']).isEmpty && str(r?['attachmentUrl']).isEmpty) return 'pending_docs';
    final exp = DateTime.tryParse(str(r?['expiry']));
    if (exp != null && exp.isBefore(now ?? DateTime.now())) return 'pending_docs';
  }
  return 'satisfactory';
}

/// What is missing before submit (server `validateItem`). Empty = OK.
List<String> validateItem(BocItem item, Map<String, dynamic>? r, {int pendingPhotos = 0}) {
  final s = r?['status'];
  if (!isBocStatus(s)) return const [];
  final status = s as String;
  final errors = <String>[];
  String str(Object? v) => (v ?? '').toString().trim();
  if (kReasonRequired.contains(status) && str(r?['reason']).isEmpty) errors.add('reason');
  final need = requiredPhotos(item.photo, status);
  final have = ((r?['photos'] as List?)?.length ?? 0) + pendingPhotos;
  if (have < need) errors.add('photos:$need');
  final skip = status == 'na' || status == 'not_inspected';
  if (item.measurement != null && !skip && _toNum(r?['reading']) == null) errors.add('reading');
  if (item.measurement?.design == true && !skip && _toNum(r?['designValue']) == null) errors.add('designValue');
  if (kDefectStatuses.contains(status) && str(r?['finding']).isEmpty) errors.add('finding');
  return errors;
}

class BocCounts {
  int total = 0, satisfactory = 0, unsatisfactory = 0, rectification = 0;
  int pendingSpecialist = 0, pendingDocs = 0, na = 0, notInspected = 0, blank = 0;
  int critical = 0, criticalOpen = 0, majorOpen = 0;

  void add(String? s) {
    switch (s) {
      case 'satisfactory':
        satisfactory++;
      case 'unsatisfactory':
        unsatisfactory++;
      case 'rectification':
        rectification++;
      case 'pending_specialist':
        pendingSpecialist++;
      case 'pending_docs':
        pendingDocs++;
      case 'na':
        na++;
      case 'not_inspected':
        notInspected++;
      default:
        blank++;
    }
  }

  double get readinessPct {
    final denom = total - na;
    return denom <= 0 ? 0 : (satisfactory / denom * 1000).round() / 10;
  }
}

/// Same verdict ladder as the server (`verdictOf`).
String verdictOf(BocCounts c, {bool notApplicable = false}) {
  if (notApplicable) return 'not_applicable';
  if (c.total == 0) return 'not_started';
  if (c.blank + c.notInspected == c.total) return 'not_started';
  if (c.criticalOpen > 0) return 'not_ready';
  if (c.blank > 0) return 'in_progress';
  final open = c.unsatisfactory + c.rectification + c.pendingSpecialist + c.pendingDocs + c.notInspected;
  return open > 0 ? 'conditional' : 'ready';
}

BocCounts rollup(List<BocItem> items, Map<String, dynamic> results, {bool notApplicable = false, DateTime? now}) {
  final c = BocCounts();
  for (final item in items) {
    c.total++;
    if (item.severity == 'Critical') c.critical++;
    final s = notApplicable ? 'na' : effectiveStatus(item, results[item.id] as Map<String, dynamic>?, now: now);
    c.add(s);
    final clear = s != null && kClearStatuses.contains(s);
    if (!clear && item.severity == 'Critical') c.criticalOpen++;
    if (!clear && item.severity == 'Major') c.majorOpen++;
  }
  return c;
}
