import 'package:flutter/material.dart';
import 'package:flutter_localization/flutter_localization.dart';
import 'package:intl/intl.dart' as intl;

import '../../theme/fe_colors.dart';
import '../../theme/theme_extensions.dart';

/// Certification / BOC readiness: tones and labels shared by the screens.
/// Same mapping as the web `components/certification/cert-ui.tsx`.
class CertVisuals {
  static FeChipStyle _chip(Color fg, Color bg) => FeChipStyle(background: bg, foreground: fg, border: fg.withValues(alpha: 0.28));

  static FeChipStyle statusChip(String? s) => switch (s) {
    'satisfactory' => _chip(FeColors.success, FeColors.successSoft),
    'unsatisfactory' => _chip(FeColors.danger, FeColors.dangerSoft),
    'rectification' || 'not_inspected' => _chip(FeColors.warning, FeColors.warningSoft),
    'pending_specialist' || 'pending_docs' => _chip(FeColors.info, FeColors.infoSoft),
    _ => _chip(FeColors.ink2, FeColors.page),
  };

  static FeChipStyle verdictChip(String? v) => switch (v) {
    'ready' => _chip(FeColors.success, FeColors.successSoft),
    'conditional' => _chip(FeColors.warning, FeColors.warningSoft),
    'not_ready' => _chip(FeColors.danger, FeColors.dangerSoft),
    'in_progress' => _chip(FeColors.info, FeColors.infoSoft),
    _ => _chip(FeColors.ink2, FeColors.page),
  };

  static Color severityColor(String s) => switch (s) {
    'Critical' => FeColors.danger,
    'Major' => FeColors.warning,
    _ => FeColors.ink2,
  };

  static Color statusColor(String s) => statusChip(s).foreground;

  static String status(BuildContext c, String? s) => s == null ? 'cert.status_blank'.getString(c) : 'cert.status_$s'.getString(c);
  static String verdict(BuildContext c, String? v) => 'cert.verdict_${v ?? 'not_started'}'.getString(c);
  static String severity(BuildContext c, String s) => 'cert.severity_${s.toLowerCase()}'.getString(c);
  static String inspection(BuildContext c, String? s) => 'cert.inspection_${s ?? 'assigned'}'.getString(c);
}

/// Library and typed text (the English BOC workbook, findings, names) shown in
/// an Arabic screen: lays it out in its OWN direction, the Flutter version of
/// the web's `dir="auto"`. Without it an English check cut at the wrong end
/// ("…ELV, Security, CC") and its full stop / step number jumped to the front
/// (".MCC-licensed", "for the .1") — seen on a phone in Arabic, 2026-11-14.
Widget dataText(String text, Widget child) => Directionality(
      textDirection: intl.Bidi.detectRtlDirectionality(text) ? TextDirection.rtl : TextDirection.ltr,
      child: child,
    );

/// "3 / 12" stays "3 / 12" in Arabic (a bare slash between numbers is laid out
/// right to left as "12 / 3").
Widget ltrText(Widget child) => Directionality(textDirection: TextDirection.ltr, child: child);

