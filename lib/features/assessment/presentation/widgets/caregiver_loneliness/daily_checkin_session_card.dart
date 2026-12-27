import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../application/loneliness_assessment_service.dart';
import '../../caregiver_loneliness_dashboard_page.dart';
import 'caregiver_loneliness_theme.dart';

/// Refined healthcare monitoring card for an individual Daily Loneliness
/// Check-in session (Morning, Afternoon, or Night) styled strictly in the
/// CAREVORA Royal Violet & Soft Lavender site color theme.
class DailyCheckInSessionCard extends StatefulWidget {
  const DailyCheckInSessionCard({
    super.key,
    required this.slot,
    required this.record,
    required this.isSinhala,
    this.residentName,
    this.dateLabel,
  });

  final LonelinessTimeSlot slot;
  final DailyLonelinessCheckInRecord? record;
  final bool isSinhala;
  final String? residentName;
  final String? dateLabel;

  @override
  State<DailyCheckInSessionCard> createState() =>
      _DailyCheckInSessionCardState();
}

class _DailyCheckInSessionCardState extends State<DailyCheckInSessionCard> {
  bool _hovered = false;

  ({Color fg, Color bg, Color border, IconData icon, String label})
  _statusStyle(CaregiverLonelinessRisk risk, bool isIncomplete) {
    final isSi = widget.isSinhala;
    if (isIncomplete) {
      return (
        fg: CaregiverLonelinessTheme.primaryTealDark,
        bg: CaregiverLonelinessTheme.primaryTealTint,
        border: CaregiverLonelinessTheme.primaryTealBorder,
        icon: LucideIcons.clock,
        label: isSi ? 'අසම්පූර්ණයි' : 'Incomplete',
      );
    }
    switch (risk) {
      case CaregiverLonelinessRisk.high:
        return (
          fg: Colors.white,
          bg: CaregiverLonelinessTheme.primaryTeal,
          border: CaregiverLonelinessTheme.primaryTealDark,
          icon: LucideIcons.triangleAlert,
          label: isSi ? 'ඉහළ අවදානම' : 'High Risk',
        );
      case CaregiverLonelinessRisk.moderate:
        return (
          fg: CaregiverLonelinessTheme.primaryTealDark,
          bg: CaregiverLonelinessTheme.softSage,
          border: CaregiverLonelinessTheme.primaryTealBorder,
          icon: LucideIcons.circleAlert,
          label: isSi ? 'මධ්‍යම අවදානම' : 'Moderate Risk',
        );
      case CaregiverLonelinessRisk.low:
        return (
          fg: CaregiverLonelinessTheme.primaryTeal,
          bg: CaregiverLonelinessTheme.primaryTealTint,
          border: CaregiverLonelinessTheme.border,
          icon: LucideIcons.circleCheck,
          label: isSi ? 'අවම අවදානම' : 'Low Risk',
        );
      case CaregiverLonelinessRisk.pending:
        return (
          fg: CaregiverLonelinessTheme.textSecondary,
          bg: CaregiverLonelinessTheme.background,
          border: CaregiverLonelinessTheme.border,
          icon: LucideIcons.clock,
          label: isSi ? 'තවම සටහන් නැත' : 'Pending',
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool disableAnim =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final record = widget.record;
    final isSinhala = widget.isSinhala;

    final bool isDone =
        record != null && record.isCompleted && record.totalScore != null;
    final bool isIncomplete = record != null && !record.isCompleted;
    final slotRisk = CaregiverResidentLonelinessEntry.riskForDailySlot(record);
    final status = _statusStyle(slotRisk, isIncomplete);

    final IconData slotIcon;
    final String windowHint;

    switch (widget.slot) {
      case LonelinessTimeSlot.morning:
        slotIcon = LucideIcons.sunrise;
        windowHint = isSinhala ? 'පෙ.ව. 12:00 ට පෙර' : 'Before 12:00 PM';
      case LonelinessTimeSlot.afternoon:
        slotIcon = LucideIcons.sun;
        windowHint = isSinhala ? 'ප.ව. 12:00 – 5:00' : '12:00 PM – 5:00 PM';
      case LonelinessTimeSlot.night:
        slotIcon = LucideIcons.moonStar;
        windowHint = isSinhala ? 'ප.ව. 5:00 පසු' : 'After 5:00 PM';
    }

    final double progress = isDone
        ? (record.totalScore! / 6.0).clamp(0.0, 1.0)
        : 0.0;

    final Color borderColor = isDone
        ? (_hovered
              ? CaregiverLonelinessTheme.primaryTealDark
              : CaregiverLonelinessTheme.primaryTeal)
        : (isIncomplete
              ? CaregiverLonelinessTheme.primaryTeal.withValues(
                  alpha: _hovered ? 0.85 : 0.65,
                )
              : (_hovered
                    ? CaregiverLonelinessTheme.primaryTeal.withValues(
                        alpha: 0.55,
                      )
                    : CaregiverLonelinessTheme.primaryTealBorder));

    final double borderWidth = isDone
        ? (_hovered ? 2.6 : 2.2)
        : (_hovered ? 2.0 : 1.6);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: disableAnim
            ? Duration.zero
            : const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        transform: Matrix4.translationValues(
          0,
          (!disableAnim && _hovered) ? -2.5 : 0.0,
          0,
        ),
        decoration: BoxDecoration(
          color: isDone
              ? CaregiverLonelinessTheme.surface
              : CaregiverLonelinessTheme.surfaceSubtle,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor, width: borderWidth),
          boxShadow: [
            BoxShadow(
              color: CaregiverLonelinessTheme.primaryTeal.withValues(
                alpha: _hovered ? 0.10 : 0.035,
              ),
              blurRadius: _hovered ? 18 : 10,
              offset: Offset(0, _hovered ? 6 : 2),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(15),
            hoverColor: Colors.transparent,
            splashColor: CaregiverLonelinessTheme.primaryTeal.withValues(
              alpha: 0.07,
            ),
            highlightColor: CaregiverLonelinessTheme.primaryTealTint.withValues(
              alpha: 0.45,
            ),
            onTap: () => _showSessionAnswersDialog(
              context,
              slotIcon: slotIcon,
              status: status,
              isDone: isDone,
              isIncomplete: isIncomplete,
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 15),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Session Header Row
                  Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: CaregiverLonelinessTheme.primaryTealTint,
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(
                            color: CaregiverLonelinessTheme.primaryTealBorder,
                          ),
                        ),
                        child: Icon(
                          slotIcon,
                          size: 18,
                          color: CaregiverLonelinessTheme.primaryTeal,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.slot.label(isSinhala: isSinhala),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: CaregiverLonelinessTheme.textPrimary,
                                letterSpacing: -0.15,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              windowHint,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: CaregiverLonelinessTheme.textSecondary,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        flex: 0,
                        child: AnimatedSwitcher(
                          duration: disableAnim
                              ? Duration.zero
                              : const Duration(milliseconds: 240),
                          child: Container(
                            key: ValueKey<String>(status.label),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9.5,
                              vertical: 4.5,
                            ),
                            decoration: BoxDecoration(
                              color: status.bg,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: status.border),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(status.icon, size: 12, color: status.fg),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    status.label,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: status.fg,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 16),

                  // Primary Metric Content
                  if (isDone) ...[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Text(
                          '${record.totalScore} / 6',
                          style: const TextStyle(
                            fontSize: 27,
                            fontWeight: FontWeight.w800,
                            color: CaregiverLonelinessTheme.textPrimary,
                            letterSpacing: -0.6,
                            height: 1.05,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(width: 10),
                        if (record.normalizedScore != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8.5,
                              vertical: 3.5,
                            ),
                            decoration: BoxDecoration(
                              color: CaregiverLonelinessTheme.primaryTealTint,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color:
                                    CaregiverLonelinessTheme.primaryTealBorder,
                              ),
                            ),
                            child: Text(
                              '${record.normalizedScore!.toStringAsFixed(1)}%',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: CaregiverLonelinessTheme.primaryTeal,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: TweenAnimationBuilder<double>(
                        tween: Tween<double>(begin: 0, end: progress),
                        duration: disableAnim
                            ? Duration.zero
                            : const Duration(milliseconds: 420),
                        curve: Curves.easeOutCubic,
                        builder: (context, value, _) {
                          return LinearProgressIndicator(
                            value: value,
                            minHeight: 7,
                            backgroundColor:
                                CaregiverLonelinessTheme.primaryTealTint,
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              CaregiverLonelinessTheme.primaryTeal,
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Divider(
                      height: 1,
                      color: CaregiverLonelinessTheme.border,
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const Icon(
                          LucideIcons.clock,
                          size: 13.5,
                          color: CaregiverLonelinessTheme.primaryTeal,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            isSinhala
                                ? 'කළ වේලාව: ${formatLonelinessClockTime(record.updatedAt, isSinhala: true)}'
                                : 'Completed at: ${formatLonelinessClockTime(record.updatedAt, isSinhala: false)}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: CaregiverLonelinessTheme.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ] else if (isIncomplete) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: CaregiverLonelinessTheme.primaryTealTint,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: CaregiverLonelinessTheme.primaryTealBorder,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isSinhala
                                ? 'ප්‍රශ්න ${record.answeredCount} / ${record.totalQuestions} පිළිතුරු දී ඇත'
                                : 'Answered ${record.answeredCount} / ${record.totalQuestions} questions',
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: CaregiverLonelinessTheme.primaryTealDark,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            isSinhala
                                ? 'අවසන් යාවත්කාලීනය: ${formatLonelinessClockTime(record.updatedAt, isSinhala: true)}'
                                : 'Last saved: ${formatLonelinessClockTime(record.updatedAt, isSinhala: false)}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: CaregiverLonelinessTheme.textSecondary,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ] else ...[
                    // Calm, reassuring pending state (never fabricated score)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: CaregiverLonelinessTheme.background,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: CaregiverLonelinessTheme.border,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                LucideIcons.circleDashed,
                                size: 15,
                                color: CaregiverLonelinessTheme.textSecondary,
                              ),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Text(
                                  isSinhala
                                      ? 'තවම සම්පූර්ණ කර නැත'
                                      : 'Not completed yet',
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: CaregiverLonelinessTheme.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Text(
                            isSinhala
                                ? 'වැඩිහිටියා පරීක්ෂාව කළ පසු ලකුණු සහ වේලාව මෙහි දිස්වේ'
                                : 'Score & time appear once resident submits',
                            style: const TextStyle(
                              fontSize: 12,
                              color: CaregiverLonelinessTheme.textSecondary,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showSessionAnswersDialog(
    BuildContext context, {
    required IconData slotIcon,
    required ({Color fg, Color bg, Color border, IconData icon, String label})
    status,
    required bool isDone,
    required bool isIncomplete,
  }) {
    final bool disableAnim =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final record = widget.record;
    final isSinhala = widget.isSinhala;
    final slotLabel = widget.slot.label(isSinhala: isSinhala);
    final questions = LonelinessAssessmentService.questionsForSlot(widget.slot);
    final respByQId = <String, DailyLonelinessItemResponse>{
      if (record != null)
        for (final r in record.responses) r.questionId: r,
    };

    final effectiveDate = (record?.checkInDate.trim().isNotEmpty == true)
        ? record!.checkInDate.trim()
        : (widget.dateLabel?.trim() ?? '');
    final namePart = (widget.residentName?.trim().isNotEmpty == true)
        ? widget.residentName!.trim()
        : null;
    final timePart = record != null && (isDone || isIncomplete)
        ? (isSinhala
              ? 'කළ වේලාව: ${formatLonelinessClockTime(record.updatedAt, isSinhala: true)}'
              : 'Completed at: ${formatLonelinessClockTime(record.updatedAt, isSinhala: false)}')
        : (isSinhala ? 'තවම සම්පූර්ණ කර නැත' : 'Not completed yet');

    final subtitleParts = <String>[
      ?namePart,
      if (effectiveDate.isNotEmpty) effectiveDate,
      timePart,
    ];

    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: isSinhala ? 'වසන්න' : 'Close',
      barrierColor: Colors.black.withValues(alpha: 0.42),
      transitionDuration: disableAnim
          ? Duration.zero
          : const Duration(milliseconds: 220),
      pageBuilder: (dialogContext, _, _) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640, maxHeight: 720),
              child: Material(
                color: CaregiverLonelinessTheme.surface,
                borderRadius: BorderRadius.circular(22),
                elevation: 0,
                child: Container(
                  decoration: BoxDecoration(
                    color: CaregiverLonelinessTheme.surface,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: CaregiverLonelinessTheme.primaryTealBorder,
                      width: 1.6,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: CaregiverLonelinessTheme.primaryTeal.withValues(
                          alpha: 0.14,
                        ),
                        blurRadius: 28,
                        offset: const Offset(0, 12),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20.5),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // 1. Dialog Header
                        Container(
                          padding: const EdgeInsets.fromLTRB(20, 18, 14, 16),
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                CaregiverLonelinessTheme.surfaceSubtle,
                                CaregiverLonelinessTheme.primaryTealTint,
                              ],
                            ),
                            border: Border(
                              bottom: BorderSide(
                                color: CaregiverLonelinessTheme.border,
                              ),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    width: 42,
                                    height: 42,
                                    decoration: BoxDecoration(
                                      color: CaregiverLonelinessTheme.surface,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: CaregiverLonelinessTheme
                                            .primaryTealBorder,
                                      ),
                                    ),
                                    child: Icon(
                                      slotIcon,
                                      size: 20,
                                      color:
                                          CaregiverLonelinessTheme.primaryTeal,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          isSinhala
                                              ? '$slotLabel පරීක්ෂාවේ පිළිතුරු'
                                              : '$slotLabel Check-in Answers',
                                          style: const TextStyle(
                                            fontSize: 17,
                                            fontWeight: FontWeight.w800,
                                            color: CaregiverLonelinessTheme
                                                .textPrimary,
                                            letterSpacing: -0.2,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          subtitleParts.join('  •  '),
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            color: CaregiverLonelinessTheme
                                                .textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: isSinhala ? 'වසන්න' : 'Close',
                                    onPressed: () =>
                                        Navigator.of(dialogContext).pop(),
                                    style: IconButton.styleFrom(
                                      backgroundColor:
                                          CaregiverLonelinessTheme.surface,
                                      foregroundColor:
                                          CaregiverLonelinessTheme.textPrimary,
                                    ),
                                    icon: const Icon(LucideIcons.x, size: 17),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  if (isDone)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 11,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: CaregiverLonelinessTheme.surface,
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                        border: Border.all(
                                          color: CaregiverLonelinessTheme
                                              .primaryTealBorder,
                                        ),
                                      ),
                                      child: Text(
                                        record!.normalizedScore != null
                                            ? (isSinhala
                                                  ? 'මුළු ලකුණු: ${record.totalScore} / 6 (${record.normalizedScore!.toStringAsFixed(1)}%)'
                                                  : 'Total Score: ${record.totalScore} / 6 (${record.normalizedScore!.toStringAsFixed(1)}%)')
                                            : (isSinhala
                                                  ? 'මුළු ලකුණු: ${record.totalScore} / 6'
                                                  : 'Total Score: ${record.totalScore} / 6'),
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                          color: CaregiverLonelinessTheme
                                              .primaryTealDark,
                                        ),
                                      ),
                                    ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10.5,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: status.bg,
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(color: status.border),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          status.icon,
                                          size: 12.5,
                                          color: status.fg,
                                        ),
                                        const SizedBox(width: 5),
                                        Text(
                                          status.label,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                            color: status.fg,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),

                        // 2. Scrollable Question-by-Question Marked Answers
                        Flexible(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (record == null) ...[
                                  Container(
                                    padding: const EdgeInsets.all(13),
                                    margin: const EdgeInsets.only(bottom: 14),
                                    decoration: BoxDecoration(
                                      color:
                                          CaregiverLonelinessTheme.background,
                                      borderRadius: BorderRadius.circular(13),
                                      border: Border.all(
                                        color: CaregiverLonelinessTheme.border,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        const Icon(
                                          LucideIcons.circleDashed,
                                          size: 17,
                                          color: CaregiverLonelinessTheme
                                              .textSecondary,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            isSinhala
                                                ? 'වැඩිහිටියා මෙම වේලෙහි පරීක්ෂාව තවම ලකුණු කර නැත.'
                                                : 'The resident has not marked answers for this session yet.',
                                            style: const TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              color: CaregiverLonelinessTheme
                                                  .textBody,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ] else if (record.responses.isEmpty &&
                                    isDone) ...[
                                  Container(
                                    padding: const EdgeInsets.all(13),
                                    margin: const EdgeInsets.only(bottom: 14),
                                    decoration: BoxDecoration(
                                      color: CaregiverLonelinessTheme
                                          .primaryTealTint,
                                      borderRadius: BorderRadius.circular(13),
                                      border: Border.all(
                                        color: CaregiverLonelinessTheme
                                            .primaryTealBorder,
                                      ),
                                    ),
                                    child: Text(
                                      isSinhala
                                          ? 'මෙම වේලෙහි මුළු ලකුණු (${record.totalScore} / 6) සටහන් වී ඇත; තනි ප්‍රශ්න පිළිතුරු මෙම වාර්තාවේ ගබඩා වී නොමැත.'
                                          : 'Total score (${record.totalScore} / 6) is recorded; individual question selections were not included in this record.',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: CaregiverLonelinessTheme
                                            .primaryTealDark,
                                      ),
                                    ),
                                  ),
                                ],
                                for (int i = 0; i < questions.length; i++) ...[
                                  if (i > 0) const SizedBox(height: 12),
                                  _buildQuestionAnswerTile(
                                    index: i + 1,
                                    question: questions[i],
                                    response: respByQId[questions[i].id],
                                    isSinhala: isSinhala,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),

                        // 3. Dialog Footer
                        Container(
                          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                          decoration: const BoxDecoration(
                            color: CaregiverLonelinessTheme.surfaceSubtle,
                            border: Border(
                              top: BorderSide(
                                color: CaregiverLonelinessTheme.border,
                              ),
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              FilledButton(
                                onPressed: () =>
                                    Navigator.of(dialogContext).pop(),
                                style: FilledButton.styleFrom(
                                  backgroundColor:
                                      CaregiverLonelinessTheme.primaryTeal,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 22,
                                    vertical: 12,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                child: Text(
                                  isSinhala ? 'වසන්න' : 'Close',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
      transitionBuilder: (context, anim, _, child) {
        if (disableAnim) return child;
        final curved = CurvedAnimation(
          parent: anim,
          curve: Curves.easeOutCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.96, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  Widget _buildQuestionAnswerTile({
    required int index,
    required DailyLonelinessQuestion question,
    required DailyLonelinessItemResponse? response,
    required bool isSinhala,
  }) {
    final DailyLonelinessOption? markedOption = response?.responseOption;
    final int? itemScore =
        response?.itemScore ??
        LonelinessAssessmentService.scoreDailyItem(question, markedOption);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: CaregiverLonelinessTheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: markedOption != null
              ? CaregiverLonelinessTheme.primaryTealBorder
              : CaregiverLonelinessTheme.border,
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: CaregiverLonelinessTheme.primaryTealTint,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: CaregiverLonelinessTheme.primaryTealBorder,
                  ),
                ),
                child: Text(
                  '$index',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: CaregiverLonelinessTheme.primaryTeal,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  question.text(isSinhala: isSinhala),
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: CaregiverLonelinessTheme.textPrimary,
                    height: 1.4,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8.5,
                  vertical: 3.5,
                ),
                decoration: BoxDecoration(
                  color: markedOption != null
                      ? CaregiverLonelinessTheme.primaryTealTint
                      : CaregiverLonelinessTheme.background,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: markedOption != null
                        ? CaregiverLonelinessTheme.primaryTealBorder
                        : CaregiverLonelinessTheme.border,
                  ),
                ),
                child: Text(
                  itemScore != null
                      ? (isSinhala
                            ? 'ලකුණු: $itemScore / 2'
                            : 'Score: $itemScore / 2')
                      : (isSinhala ? 'ලකුණු: — / 2' : 'Score: — / 2'),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: markedOption != null
                        ? CaregiverLonelinessTheme.primaryTealDark
                        : CaregiverLonelinessTheme.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 11),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: DailyLonelinessOption.values.map((opt) {
              final bool isSelected = markedOption == opt;
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 6.5,
                ),
                decoration: BoxDecoration(
                  color: isSelected
                      ? CaregiverLonelinessTheme.primaryTeal
                      : CaregiverLonelinessTheme.surfaceSubtle,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: isSelected
                        ? CaregiverLonelinessTheme.primaryTealDark
                        : CaregiverLonelinessTheme.border,
                    width: isSelected ? 1.4 : 1.0,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isSelected
                          ? LucideIcons.circleCheck
                          : LucideIcons.circleDashed,
                      size: 13.5,
                      color: isSelected
                          ? Colors.white
                          : CaregiverLonelinessTheme.textSecondary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      opt.label(isSinhala: isSinhala),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: isSelected
                            ? FontWeight.w800
                            : FontWeight.w600,
                        color: isSelected
                            ? Colors.white
                            : CaregiverLonelinessTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}
