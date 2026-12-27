import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../application/loneliness_assessment_service.dart';
import '../../caregiver_loneliness_dashboard_page.dart';
import 'caregiver_loneliness_theme.dart';

/// Practical, caregiver-focused guidance card tailored to the resident's
/// actual risk level, with a transparent note that assessments are wellbeing
/// indicators rather than a medical diagnosis.
class CaregiverActionGuidanceCard extends StatelessWidget {
  const CaregiverActionGuidanceCard({
    super.key,
    required this.overallRisk,
    required this.isSinhala,
    required this.onOpenEmotionalView,
  });

  final CaregiverLonelinessRisk overallRisk;
  final bool isSinhala;
  final VoidCallback onOpenEmotionalView;

  @override
  Widget build(BuildContext context) {
    final riskVis = LonelinessRiskVisual.of(overallRisk, isSinhala: isSinhala);

    final String guidanceText;
    final List<String> quickSteps;
    switch (overallRisk) {
      case CaregiverLonelinessRisk.high:
        guidanceText = isSinhala
            ? 'ඉහළ තනිකම් සංඥාවක් පවතී — අදම වැඩිහිටියා සමඟ විනාඩි 15ක පෞද්ගලික කතාබහක් පවත්වා පවුලේ ඇමතුමක් හෝ මිතුරු හමුවක් සලසන්න.'
            : 'High loneliness signal detected — arrange a warm 15-minute 1-on-1 conversation today and consider scheduling a family call or small peer activity.';
        quickSteps = isSinhala
            ? const [
                'අදම සුහද 1-on-1 කතාබහක් පවත්වන්න',
                'පවුලේ අය සමඟ කෙටි ඇමතුමකට සහය වන්න',
                'මානසික සුවතා වාර්තාව පරීක්ෂා කරන්න',
              ]
            : const [
                'Hold a calm 15-minute 1-on-1 check-in today',
                'Offer assistance with a family voice or video call',
                'Review the resident’s Emotional Wellness history',
              ];
      case CaregiverLonelinessRisk.moderate:
        guidanceText = isSinhala
            ? 'මධ්‍යම මට්ටමේ තනිකමක් දැනෙන බව පෙනේ — සවස තේ හමුවට හෝ සංගීත/නිර්මාණ ක්‍රියාකාරකමකට ආරාධනා කර සොයා බලන්න.'
            : 'Moderate loneliness signal observed — gently invite the resident to afternoon tea, music lounge, or a friendly peer chat.';
        quickSteps = isSinhala
            ? const [
                'සවස තේ හමුවට හෝ කුඩා කණ්ඩායම් කතාබහට ආරාධනා කරන්න',
                'ප්‍රියතම සංගීතය හෝ කියවීම් කාලයක් සලසන්න',
              ]
            : const [
                'Invite to afternoon tea or a small peer table',
                'Encourage music lounge or quiet shared hobby time',
              ];
      case CaregiverLonelinessRisk.low:
        guidanceText = isSinhala
            ? 'තනිකම් මට්ටම අවම මට්ටමක පවතී — දැනට පවතින සුහද සමාජ ක්‍රියාකාරකම් සහ දෛනික සම්බන්ධතා දිගටම පවත්වාගෙන යන්න.'
            : 'Low loneliness signal — continue encouraging their positive social routines and regular check-ins.';
        quickSteps = isSinhala
            ? const ['ධනාත්මක සමාජ සබඳතා සහ දෛනික රටාව දිගටම පවත්වාගන්න']
            : const ['Maintain positive daily routines and peer connections'];
      case CaregiverLonelinessRisk.pending:
        guidanceText = isSinhala
            ? 'අද දින පරීක්ෂාව තවම සම්පූර්ණ කර නැත — මීළඟ වේලෙහි සුහදව මතක් කර පරීක්ෂාව සිදු කිරීමට සහය වන්න.'
            : 'No completed check-in recorded for this date yet — gently remind or assist the resident during the next check-in window.';
        quickSteps = isSinhala
            ? const ['මීළඟ වේලෙහි පරීක්ෂාව සිදු කිරීමට සුහදව මතක් කරන්න']
            : const ['Gently check in during the next daily slot window'];
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: CaregiverLonelinessTheme.softSageBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: CaregiverLonelinessTheme.softSageBorder),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final bool showEditorialThumb = constraints.maxWidth >= 680;
          final content = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    LucideIcons.heartHandshake,
                    size: 16,
                    color: CaregiverLonelinessTheme.primaryTeal,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isSinhala
                          ? 'භාරකරු සඳහා මඟපෙන්වීම'
                          : 'Caregiver Action Guidance',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: CaregiverLonelinessTheme.textPrimary,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: onOpenEmotionalView,
                    style: TextButton.styleFrom(
                      foregroundColor: CaregiverLonelinessTheme.primaryTeal,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                    ),
                    icon: const Icon(LucideIcons.arrowRight, size: 15),
                    label: Text(
                      isSinhala ? 'මානසික සුවතාව' : 'Emotional View',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                guidanceText,
                style: const TextStyle(
                  fontSize: 13,
                  color: CaregiverLonelinessTheme.textBody,
                  height: 1.48,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: quickSteps.map((step) {
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: CaregiverLonelinessTheme.surface,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: riskVis.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(LucideIcons.check, size: 12, color: riskVis.fg),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            step,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: CaregiverLonelinessTheme.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 8),
              Text(
                isSinhala
                    ? 'සටහන: මෙය සත්කාර සහාය දර්ශකයක් පමණක් වන අතර වෛද්‍ය රෝග විනිශ්චයක් නොවේ.'
                    : 'Note: Wellbeing check-ins support compassionate care planning and are not a medical diagnosis.',
                style: const TextStyle(
                  fontSize: 11,
                  color: CaregiverLonelinessTheme.textSecondary,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
          );

          if (!showEditorialThumb) return content;

          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: 112,
                  height: 92,
                  child: Image.asset(
                    'assets/images/loneliness/social_connection.jpg',
                    fit: BoxFit.cover,
                    cacheWidth: 360,
                    errorBuilder: (_, _, _) => Container(
                      color: CaregiverLonelinessTheme.primaryTealTint,
                      alignment: Alignment.center,
                      child: const Icon(
                        LucideIcons.heartHandshake,
                        size: 28,
                        color: CaregiverLonelinessTheme.primaryTeal,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(child: content),
            ],
          );
        },
      ),
    );
  }
}

/// Expandable Answers & History section showing question-by-question responses
/// for the selected date, Formal UCLA-3 history, and recent Daily Check-in logs.
class LonelinessHistorySection extends StatelessWidget {
  const LonelinessHistorySection({
    super.key,
    required this.entry,
    required this.dateKey,
    required this.isSinhala,
  });

  final CaregiverResidentLonelinessEntry entry;
  final String dateKey;
  final bool isSinhala;

  String _uclaOptionLabel(int? value) {
    switch (value) {
      case 1:
        return isSinhala ? 'කලාතුරකින් (1)' : 'Hardly ever (1)';
      case 2:
        return isSinhala ? 'සමහර විට (2)' : 'Some of the time (2)';
      case 3:
        return isSinhala ? 'නිතරම (3)' : 'Often (3)';
      default:
        return isSinhala ? 'පිළිතුරු නැත' : 'Unanswered';
    }
  }

  @override
  Widget build(BuildContext context) {
    final recentDailyHistory = entry.summary.dailyCheckInHistory
        .take(9)
        .toList();
    final uclaHistory = entry.summary.formalUcla3History.take(5).toList();
    final latestUcla = entry.summary.latestFormalUcla3;

    final bool hasAnyResponsesForDate = LonelinessTimeSlot.values.any((slot) {
      final rec = entry.recordForDateAndSlot(dateKey, slot);
      return rec != null && rec.responses.isNotEmpty;
    });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Selected Date Question-by-Question Responses
        Row(
          children: [
            const Icon(
              LucideIcons.listChecks,
              size: 15,
              color: CaregiverLonelinessTheme.primaryTeal,
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                isSinhala
                    ? 'තෝරාගත් දින පිළිතුරු විස්තරය ($dateKey)'
                    : 'Question-by-Question Responses ($dateKey)',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: CaregiverLonelinessTheme.textPrimary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (!hasAnyResponsesForDate)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: CaregiverLonelinessTheme.surfaceSubtle,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: CaregiverLonelinessTheme.border),
            ),
            child: Text(
              isSinhala
                  ? 'මෙම දිනය සඳහා දෛනික පිළිතුරු තවම සටහන් වී නැත.'
                  : 'No daily check-in responses recorded for this date yet.',
              style: const TextStyle(
                fontSize: 12.5,
                color: CaregiverLonelinessTheme.textSecondary,
              ),
            ),
          )
        else
          ...LonelinessTimeSlot.values.map((slot) {
            final rec = entry.recordForDateAndSlot(dateKey, slot);
            if (rec == null || rec.responses.isEmpty) {
              return const SizedBox.shrink();
            }
            final questions = LonelinessAssessmentService.questionsForSlot(
              slot,
            );
            final qById = {for (final q in questions) q.id: q};

            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: CaregiverLonelinessTheme.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: CaregiverLonelinessTheme.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${slot.label(isSinhala: isSinhala)} • ${rec.totalScore ?? '-'} / 6 • ${formatLonelinessClockTime(rec.updatedAt, isSinhala: isSinhala)}',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: CaregiverLonelinessTheme.primaryTeal,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Divider(
                    height: 1,
                    color: CaregiverLonelinessTheme.border,
                  ),
                  const SizedBox(height: 8),
                  ...rec.responses.map((resp) {
                    final q = qById[resp.questionId];
                    final qText =
                        q?.text(isSinhala: isSinhala) ?? resp.questionId;
                    final optLabel =
                        resp.responseOption?.label(isSinhala: isSinhala) ??
                        (isSinhala ? 'පිළිතුරු නැත' : 'Unanswered');
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 7),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              qText,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: CaregiverLonelinessTheme.textBody,
                                height: 1.4,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3.5,
                            ),
                            decoration: BoxDecoration(
                              color: CaregiverLonelinessTheme.primaryTealTint,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '$optLabel (${resp.itemScore ?? '-'}/2)',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: CaregiverLonelinessTheme.primaryTealDark,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            );
          }),

        // 2. Formal UCLA-3 Question Breakdown & History
        if (latestUcla != null && latestUcla.isCompleted) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(
                LucideIcons.clipboardList,
                size: 15,
                color: CaregiverLonelinessTheme.primaryTeal,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  isSinhala
                      ? 'නවතම Formal UCLA-3 ප්‍රශ්න පිළිතුරු (${latestUcla.assessedDate})'
                      : 'Latest Formal UCLA-3 Item Responses (${latestUcla.assessedDate})',
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: CaregiverLonelinessTheme.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: CaregiverLonelinessTheme.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: CaregiverLonelinessTheme.border),
            ),
            child: Column(
              children: [
                for (
                  int i = 0;
                  i < LonelinessAssessmentService.ucla3Questions.length;
                  i++
                )
                  Padding(
                    padding: EdgeInsets.only(bottom: i == 2 ? 0 : 7),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            '${i + 1}. ${LonelinessAssessmentService.ucla3Questions[i].text(isSinhala: isSinhala)}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: CaregiverLonelinessTheme.textBody,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 3.5,
                          ),
                          decoration: BoxDecoration(
                            color: CaregiverLonelinessTheme.softSageBg,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            _uclaOptionLabel(
                              i == 0
                                  ? latestUcla.q1LackCompanionship
                                  : (i == 1
                                        ? latestUcla.q2FeelLeftOut
                                        : latestUcla.q3FeelIsolated),
                            ),
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: CaregiverLonelinessTheme.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],

        // 3. Recent Daily Check-in History Chips
        if (recentDailyHistory.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(
            isSinhala ? 'මෑත දෛනික ඉතිහාසය' : 'Recent Daily Check-in History',
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: CaregiverLonelinessTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: recentDailyHistory.map((h) {
              final rRisk = CaregiverResidentLonelinessEntry.riskForDailySlot(
                h,
              );
              final rVis = LonelinessRiskVisual.of(rRisk, isSinhala: isSinhala);
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: rVis.bg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: rVis.border),
                ),
                child: Text(
                  '${h.checkInDate} • ${h.timeSlot.label(isSinhala: isSinhala)}: ${h.totalScore ?? '-'}/6 (${formatLonelinessClockTime(h.updatedAt, isSinhala: isSinhala)})',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: rVis.fg,
                  ),
                ),
              );
            }).toList(),
          ),
        ],

        // 4. Historical Formal UCLA-3 Records
        if (uclaHistory.length > 1) ...[
          const SizedBox(height: 14),
          Text(
            isSinhala ? 'UCLA-3 ඇගයීම් ඉතිහාසය' : 'Formal UCLA-3 History',
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: CaregiverLonelinessTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: uclaHistory.map((rec) {
              final bool lonely = rec.category == 'LONELY';
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: lonely
                      ? CaregiverLonelinessTheme.highRiskBg
                      : CaregiverLonelinessTheme.lowRiskBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: lonely
                        ? CaregiverLonelinessTheme.highRiskBorder
                        : CaregiverLonelinessTheme.lowRiskBorder,
                  ),
                ),
                child: Text(
                  '${rec.assessedDate} • ${rec.rawScore ?? '-'}/9 (${rec.normalizedIndicator?.toStringAsFixed(1) ?? '-'}%)',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: lonely
                        ? CaregiverLonelinessTheme.highRiskFg
                        : CaregiverLonelinessTheme.lowRiskFg,
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ],
    );
  }
}
