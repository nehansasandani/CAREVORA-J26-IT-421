import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/theme/app_colors.dart';
import '../../application/elder_reason_recommendation_service.dart';

/// Caregiver-facing Emotional Wellness Recommendations Approval Card.
///
/// Reads ONLY the selected day's Emotional Wellness assessments (marked reasons,
/// facial expression cues, and voice cues) via [ElderReasonRecommendationService]
/// and lets the Caregiver approve recommendations before they appear to the Elder.
class CaregiverEmotionalRecommendationsCard extends StatefulWidget {
  const CaregiverEmotionalRecommendationsCard({
    super.key,
    required this.residentName,
    required this.selectedDateLabel,
    required this.daySummaries,
    required this.isSinhala,
  });

  final String residentName;
  final String selectedDateLabel;
  final List<Map<String, dynamic>> daySummaries;
  final bool isSinhala;

  @override
  State<CaregiverEmotionalRecommendationsCard> createState() =>
      _CaregiverEmotionalRecommendationsCardState();
}

class _CaregiverEmotionalRecommendationsCardState
    extends State<CaregiverEmotionalRecommendationsCard> {
  @override
  void initState() {
    super.initState();
    ElderReasonRecommendationService.loadApprovedKeys();
    ElderReasonRecommendationService.loadActivityLogs();
  }

  Future<void> _toggleApproved(String summaryKey, String recId) async {
    await ElderReasonRecommendationService.toggleApprovedKey(
      '$summaryKey::$recId',
    );
  }

  IconData _iconForKey(String key) {
    switch (key) {
      case 'medical':
        return LucideIcons.stethoscope;
      case 'family_call':
        return LucideIcons.phoneCall;
      case 'companion':
        return LucideIcons.users;
      case 'music':
        return LucideIcons.music;
      case 'calm':
        return LucideIcons.wind;
      case 'hearing':
        return LucideIcons.ear;
      case 'peace':
        return LucideIcons.bookOpen;
      case 'garden':
        return LucideIcons.flower2;
      default:
        return LucideIcons.sparkles;
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isSi = widget.isSinhala;
    final Map<String, dynamic>? latestDaySummary =
        widget.daySummaries.isNotEmpty ? widget.daySummaries.first : null;

    final List<CaregiverReasonRecommendation> recs = latestDaySummary != null
        ? ElderReasonRecommendationService.generateFromSummary(latestDaySummary)
        : const <CaregiverReasonRecommendation>[];

    final String summaryKey =
        latestDaySummary?['summaryKey']?.toString() ??
        'elder_${latestDaySummary?['residentId'] ?? widget.residentName}';

    return ValueListenableBuilder<Set<String>>(
      valueListenable: ElderReasonRecommendationService.approvedKeysNotifier,
      builder: (context, approvedKeys, _) {
        return ValueListenableBuilder<Map<String, RecommendationActivityLog>>(
          valueListenable:
              ElderReasonRecommendationService.activityLogsNotifier,
          builder: (context, activityLogs, _) {
            final int approvedCount = recs
                .where((r) => approvedKeys.contains('$summaryKey::${r.id}'))
                .length;

            return Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.lilac, width: 1.25),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.navy.withValues(alpha: 0.04),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Header
                  Wrap(
                    spacing: 14,
                    runSpacing: 12,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: AppColors.lavenderBg,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppColors.lilac),
                            ),
                            child: const Icon(
                              LucideIcons.sparkles,
                              color: AppColors.primary,
                              size: 21,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Flexible(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  isSi
                                      ? 'චිත්තවේගීය සුවතා නිර්දේශ අනුමත කිරීම'
                                      : 'Emotional Wellness Recommendations & Approval',
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.navy,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 9,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.lavenderBg,
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                        border: Border.all(
                                          color: AppColors.lilac,
                                        ),
                                      ),
                                      child: Text(
                                        '${widget.residentName} • ${widget.selectedDateLabel}',
                                        style: const TextStyle(
                                          fontSize: 11.8,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.primaryDeep,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      isSi
                                          ? 'ප්‍රශ්න, මුහුණ සහ කටහඬ විශ්ලේෂණයෙන් හැදුණු නිර්දේශ අනුමත කරන්න'
                                          : 'Review & approve recommendations generated from questions, face & voice',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: AppColors.body,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (recs.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: approvedCount > 0
                                ? const Color(0xFFECFDF5)
                                : AppColors.lavenderBg,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: approvedCount > 0
                                  ? const Color(0xFFA7F3D0)
                                  : AppColors.lilac,
                            ),
                          ),
                          child: Text(
                            isSi
                                ? 'අනුමතයි: $approvedCount / ${recs.length}'
                                : 'Approved: $approvedCount / ${recs.length}',
                            style: TextStyle(
                              fontSize: 12.2,
                              fontWeight: FontWeight.w800,
                              color: approvedCount > 0
                                  ? const Color(0xFF15803D)
                                  : AppColors.primaryDeep,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Body
                  if (latestDaySummary == null)
                    _buildEmptyBox(
                      icon: LucideIcons.info,
                      message: isSi
                          ? '${widget.selectedDateLabel} දින සඳහා Emotional Wellness තක්සේරුවක් තවම සිදු කර නොමැත — වැඩිහිටියා තක්සේරුව (ප්‍රශ්න, මුහුණ සහ කටහඬ) සම්පූර්ණ කළ පසු නිර්දේශ මෙහි ස්වයංක්‍රීයව දිස්වනු ඇත.'
                          : 'No Emotional Wellness assessment recorded on ${widget.selectedDateLabel} yet — recommendations will appear automatically once the resident completes their assessment (questions, face & voice).',
                    )
                  else if (recs.isEmpty)
                    _buildEmptyBox(
                      icon: LucideIcons.circleCheck,
                      message: isSi
                          ? '${widget.selectedDateLabel} දින Emotional Wellness තක්සේරුව අනුව විශේෂ අමතර නිර්දේශයක් අවශ්‍ය නොවේ — වැඩිහිටියා හොඳ මානසික තත්ත්වයකින් පසුවේ.'
                          : 'Based on the Emotional Wellness assessment on ${widget.selectedDateLabel}, no extra interventions are needed — the resident is doing well.',
                    )
                  else
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (int i = 0; i < recs.length; i++) ...[
                          if (i > 0) const SizedBox(height: 12),
                          _buildRecTile(
                            rec: recs[i],
                            summaryKey: summaryKey,
                            isApproved: approvedKeys.contains(
                              '$summaryKey::${recs[i].id}',
                            ),
                            log: activityLogs['$summaryKey::${recs[i].id}'],
                            isSi: isSi,
                          ),
                        ],
                      ],
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildEmptyBox({required IconData icon, required String message}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceSecondary,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: AppColors.lavenderBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 17, color: AppColors.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 13.2,
                color: AppColors.body,
                fontWeight: FontWeight.w600,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecTile({
    required CaregiverReasonRecommendation rec,
    required String summaryKey,
    required bool isApproved,
    required RecommendationActivityLog? log,
    required bool isSi,
  }) {
    final bool isDone = log?.isCompleted == true;
    final bool isInProgress = !isDone && log?.startedAt != null;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isApproved ? const Color(0xFFFAFFFC) : Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: isApproved ? const Color(0xFF86EFAC) : AppColors.lilac,
          width: 1.4,
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final bool wide = constraints.maxWidth >= 680;
          final details = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.lavenderBg,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _iconForKey(rec.iconKey),
                          size: 12.5,
                          color: AppColors.primaryDeep,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          isSi ? rec.categorySi : rec.categoryEn,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primaryDeep,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: rec.accentColor.withValues(alpha: 0.13),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      rec.priorityLabel(isSi),
                      style: TextStyle(
                        fontSize: 11.2,
                        fontWeight: FontWeight.w800,
                        color: rec.accentColor,
                      ),
                    ),
                  ),
                  if (isDone || isInProgress)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: isDone
                            ? const Color(0xFFDCFCE7)
                            : const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        isDone
                            ? (isSi ? 'වැඩිහිටියා සම්පූර්ණ කළා ✓' : 'Completed by Elder ✓')
                            : (isSi ? 'දැන් සිදු වෙමින් පවතී' : 'In Progress'),
                        style: TextStyle(
                          fontSize: 11.2,
                          fontWeight: FontWeight.w700,
                          color: isDone
                              ? const Color(0xFF15803D)
                              : const Color(0xFF1D4ED8),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                isSi ? rec.titleSi : rec.titleEn,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                isSi ? rec.actionSi : rec.actionEn,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.body,
                  height: 1.42,
                ),
              ),
            ],
          );

          final cta = FilledButton.icon(
            onPressed: () => _toggleApproved(summaryKey, rec.id),
            style: FilledButton.styleFrom(
              backgroundColor: isApproved
                  ? const Color(0xFF15803D)
                  : AppColors.primary,
              foregroundColor: Colors.white,
              elevation: 0,
              minimumSize: const Size(0, 42),
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(11),
              ),
            ),
            icon: Icon(
              isApproved ? LucideIcons.circleCheck : LucideIcons.send,
              size: 14.5,
            ),
            label: Text(
              isApproved
                  ? (isSi ? 'අනුමත කර යවා ඇත ✓' : 'Approved for Elder ✓')
                  : (isSi ? 'වැඩිහිටියාට අනුමත කරන්න' : 'Approve for Elder'),
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          );

          if (wide) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: details),
                const SizedBox(width: 16),
                cta,
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [details, const SizedBox(height: 12), cta],
          );
        },
      ),
    );
  }
}
