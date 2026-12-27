import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../caregiver_loneliness_dashboard_page.dart';

/// CAREVORA Royal Violet & Soft Lavender visual design system matching
/// the Caregiver Weekly Emotional Wellness Dashboard theme.
abstract final class CaregiverLonelinessTheme {
  static const Color primaryTeal = Color(0xFF6C3FC5); // CAREVORA Royal Violet
  static const Color primaryTealDark = Color(0xFF5B2FB0); // Deep Violet
  static const Color primaryVioletLight = Color(0xFF7C4DFF);
  static const Color primaryTealTint = Color(0xFFF4F0FF); // Soft Lavender
  static const Color primaryTealBorder = Color(0xFFDCD3F8);

  static const Color softSage = Color(0xFFEDE9FE);
  static const Color softSageBg = Color(0xFFFAF8FF);
  static const Color softSageBorder = Color(0xFFE3D7FC);

  static const Color background = Color(0xFFF8F7FC);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceSubtle = Color(0xFFFAF8FF);
  static const Color border = Color(0xFFE8E1FA);

  static const Color textPrimary = Color(0xFF1E1B4B); // Deep Navy
  static const Color textBody = Color(0xFF475569);
  static const Color textSecondary = Color(0xFF64748B);

  // Accessible clinical risk palette (always paired with icons + labels)
  static const Color highRiskFg = Color(0xFFDC2626);
  static const Color highRiskBg = Color(0xFFFEF2F2);
  static const Color highRiskBorder = Color(0xFFFECACA);

  static const Color moderateRiskFg = Color(0xFFD97706);
  static const Color moderateRiskBg = Color(0xFFFFFBEB);
  static const Color moderateRiskBorder = Color(0xFFFDE68A);

  static const Color lowRiskFg = Color(0xFF15803D);
  static const Color lowRiskBg = Color(0xFFDCFCE7);
  static const Color lowRiskBorder = Color(0xFFA7F3D0);

  static const Color pendingFg = Color(0xFF64748B);
  static const Color pendingBg = Color(0xFFF4F0FF);
  static const Color pendingBorder = Color(0xFFE2D9FA);
}

class LonelinessRiskVisual {
  const LonelinessRiskVisual({
    required this.label,
    required this.icon,
    required this.fg,
    required this.bg,
    required this.border,
  });

  final String label;
  final IconData icon;
  final Color fg;
  final Color bg;
  final Color border;

  static LonelinessRiskVisual of(
    CaregiverLonelinessRisk risk, {
    required bool isSinhala,
  }) {
    switch (risk) {
      case CaregiverLonelinessRisk.high:
        return LonelinessRiskVisual(
          label: isSinhala ? 'ඉහළ අවදානම' : 'High Risk',
          icon: LucideIcons.triangleAlert,
          fg: CaregiverLonelinessTheme.highRiskFg,
          bg: CaregiverLonelinessTheme.highRiskBg,
          border: CaregiverLonelinessTheme.highRiskBorder,
        );
      case CaregiverLonelinessRisk.moderate:
        return LonelinessRiskVisual(
          label: isSinhala ? 'මධ්‍යම අවදානම' : 'Moderate Risk',
          icon: LucideIcons.circleAlert,
          fg: CaregiverLonelinessTheme.moderateRiskFg,
          bg: CaregiverLonelinessTheme.moderateRiskBg,
          border: CaregiverLonelinessTheme.moderateRiskBorder,
        );
      case CaregiverLonelinessRisk.low:
        return LonelinessRiskVisual(
          label: isSinhala ? 'අවම අවදානම' : 'Low Risk',
          icon: LucideIcons.circleCheck,
          fg: CaregiverLonelinessTheme.lowRiskFg,
          bg: CaregiverLonelinessTheme.lowRiskBg,
          border: CaregiverLonelinessTheme.lowRiskBorder,
        );
      case CaregiverLonelinessRisk.pending:
        return LonelinessRiskVisual(
          label: isSinhala ? 'තවම සටහන් නැත' : 'Pending',
          icon: LucideIcons.clock,
          fg: CaregiverLonelinessTheme.pendingFg,
          bg: CaregiverLonelinessTheme.pendingBg,
          border: CaregiverLonelinessTheme.pendingBorder,
        );
    }
  }
}

/// Formats an ISO-8601 timestamp into readable 12-hour clock time.
String formatLonelinessClockTime(String? iso, {required bool isSinhala}) {
  if (iso == null || iso.trim().isEmpty) {
    return isSinhala ? 'වේලාව සටහන් නැත' : 'Time not recorded';
  }
  final parsed = DateTime.tryParse(iso.trim())?.toLocal();
  if (parsed == null) {
    return isSinhala ? 'වේලාව සටහන් නැත' : 'Time not recorded';
  }
  final h12 = parsed.hour % 12 == 0 ? 12 : parsed.hour % 12;
  final mm = parsed.minute.toString().padLeft(2, '0');
  if (isSinhala) {
    final period = parsed.hour >= 12 ? 'ප.ව.' : 'පෙ.ව.';
    return '$period $h12:$mm';
  }
  final ampm = parsed.hour >= 12 ? 'PM' : 'AM';
  return '$h12:$mm $ampm';
}

/// Lightweight, finite fade + slide-up entrance animation that respects
/// reduced-motion accessibility preferences and skips delays in widget tests.
class LonelinessSectionEntrance extends StatefulWidget {
  const LonelinessSectionEntrance({
    super.key,
    required this.child,
    this.delayMs = 0,
  });

  final Widget child;
  final int delayMs;

  @override
  State<LonelinessSectionEntrance> createState() =>
      _LonelinessSectionEntranceState();
}

class _LonelinessSectionEntranceState extends State<LonelinessSectionEntrance>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  Animation<double>? _fade;
  Animation<Offset>? _slide;

  @override
  void initState() {
    super.initState();
    final isTest = WidgetsBinding.instance.runtimeType.toString().contains(
      'Test',
    );
    if (isTest) return;

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
    );
    _fade = CurvedAnimation(parent: _controller!, curve: Curves.easeOut);
    _slide = Tween<Offset>(begin: const Offset(0, 0.025), end: Offset.zero)
        .animate(
          CurvedAnimation(parent: _controller!, curve: Curves.easeOutCubic),
        );

    Future<void>.delayed(Duration(milliseconds: widget.delayMs), () {
      if (mounted) _controller?.forward();
    });
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final disableAnim = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (disableAnim || _controller == null) return widget.child;
    return FadeTransition(
      opacity: _fade!,
      child: SlideTransition(position: _slide!, child: widget.child),
    );
  }
}
