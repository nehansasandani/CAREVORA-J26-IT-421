import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../data/mock/mock_carevora_data.dart';
import '../../../../data/models/carevora_models.dart';
import '../../../assessment/application/elder_reason_recommendation_service.dart';

/// Modern, spacious Reason-Based Caregiver Recommendations panel embedded inside
/// Care Plans -> Emotional Wellness, with full marked question prompts, live
/// Elder Start/Finish/Duration tracking, completion toggles, and refresh.
class CarePlanReasonRecommendationsSection extends StatelessWidget {
  final int residentId;
  final String residentName;
  final Map<String, dynamic>? latestSummary;
  final Set<String> completedRecKeys;
  final Map<String, RecommendationActivityLog> activityLogs;
  final bool isLoading;
  final bool isSinhala;
  final Future<void> Function(String summaryKey, String recId) onToggleCompleted;
  final VoidCallback? onRefresh;
  final VoidCallback? onOpenFullRecommendations;

  const CarePlanReasonRecommendationsSection({
    super.key,
    required this.residentId,
    required this.residentName,
    required this.latestSummary,
    required this.completedRecKeys,
    required this.activityLogs,
    required this.isLoading,
    required this.isSinhala,
    required this.onToggleCompleted,
    this.onRefresh,
    this.onOpenFullRecommendations,
  });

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
        return LucideIcons.trees;
      default:
        return LucideIcons.heartHandshake;
    }
  }

  String _formatSessionTimestamp(String? raw, bool isSi) {
    if (raw == null || raw.trim().isEmpty) return '';
    final dt = DateTime.tryParse(raw.trim());
    if (dt == null) return raw.trim();
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final hh = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final mm = dt.minute.toString().padLeft(2, '0');
    final ampm = isSi ? (dt.hour >= 12 ? 'ප.ව.' : 'පෙ.ව.') : (dt.hour >= 12 ? 'PM' : 'AM');
    return isSi
        ? '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} • $ampm $hh:$mm'
        : '${dt.day} ${months[dt.month - 1]} ${dt.year} • $hh:$mm $ampm';
  }

  @override
  Widget build(BuildContext context) {
    final summary = latestSummary;
    final Map<String, dynamic> effectiveReasons = summary != null
        ? ElderReasonRecommendationService.extractEffectiveReasons(
            summary,
            isSinhala: isSinhala,
          )
        : const <String, dynamic>{};

    final List<CaregiverReasonRecommendation> recommendations = summary != null
        ? ElderReasonRecommendationService.generateFromSummary(summary)
        : const <CaregiverReasonRecommendation>[];

    final String summaryKey =
        summary?['summaryKey']?.toString() ?? 'elder_$residentId';

    return ValueListenableBuilder<Set<String>>(
      valueListenable: ElderReasonRecommendationService.approvedKeysNotifier,
      builder: (context, approvedKeys, _) {
        return ValueListenableBuilder<Map<String, RecommendationActivityLog>>(
          valueListenable:
              ElderReasonRecommendationService.activityLogsNotifier,
          builder: (context, liveLogs, _) {
            final mergedLogs = <String, RecommendationActivityLog>{
              ...activityLogs,
              ...liveLogs,
            };

            final int approvedCount = recommendations
                .where((rec) => approvedKeys.contains('$summaryKey::${rec.id}'))
                .length;

            final int completedCount = recommendations.where((rec) {
              final composite = '$summaryKey::${rec.id}';
              return completedRecKeys.contains(composite) ||
                  (mergedLogs[composite]?.isCompleted ?? false);
            }).length;

            final String tsLabel = _formatSessionTimestamp(
              summary?['timestamp']?.toString(),
              isSinhala,
            );

        return TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0.0, end: 1.0),
          duration: const Duration(milliseconds: 420),
          curve: Curves.easeOutCubic,
          builder: (context, t, child) {
            return Opacity(
              opacity: t,
              child: Transform.translate(
                offset: Offset(0, (1.0 - t) * 12.0),
                child: child,
              ),
            );
          },
          child: Container(
            width: double.infinity,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFFAF8FF), Color(0xFFFFFFFF), Color(0xFFF6F3FF)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.9),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.07),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
                BoxShadow(
                  color: AppColors.lilac.withValues(alpha: 0.55),
                  blurRadius: 0,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(21),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Frosted Translucent Liquid-Glass Header
                  ClipRect(
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 18,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.72),
                          border: Border(
                            bottom: BorderSide(
                              color: AppColors.lilac.withValues(alpha: 0.85),
                            ),
                          ),
                        ),
                        child: LayoutBuilder(
                builder: (context, headerBox) {
                  final isCompact = headerBox.maxWidth < 560;
                  final titleBlock = Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: AppColors.lavenderBg,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.lilac),
                        ),
                        child: const Icon(
                          LucideIcons.calendarClock,
                          size: 16,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Text(
                          tsLabel.isNotEmpty
                              ? (isSinhala
                                    ? 'අවසන් මානසික ඇගයීම් සැසිය: $tsLabel'
                                    : 'Latest check-in: $tsLabel')
                              : (isSinhala
                                    ? 'ප්‍රශ්නාවලියේ සටහන් කළ හේතු අනුව සත්කාර පියවර'
                                    : 'Tailored to marked questionnaire reasons'),
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.navy,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  );

                  final actions = Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (recommendations.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: approvedCount > 0
                                ? const Color(0xFFECFDF5)
                                : Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: approvedCount > 0
                                  ? const Color(0xFF6EE7B7)
                                  : const Color(0xFFDDD6FE),
                            ),
                          ),
                          child: Text(
                            isSinhala
                                ? 'අනුමතයි: $approvedCount / ${recommendations.length}'
                                : 'Approved: $approvedCount / ${recommendations.length}',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: approvedCount > 0
                                  ? const Color(0xFF047857)
                                  : const Color(0xFF5B21B6),
                            ),
                          ),
                        ),
                      if (recommendations.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: completedCount == recommendations.length
                                ? const Color(0xFFECFDF5)
                                : Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: completedCount == recommendations.length
                                  ? const Color(0xFF34D399)
                                  : const Color(0xFFDDD6FE),
                            ),
                          ),
                          child: Text(
                            isSinhala
                                ? '$completedCount / ${recommendations.length} සම්පූර්ණයි'
                                : '$completedCount / ${recommendations.length} Done',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: completedCount == recommendations.length
                                  ? const Color(0xFF047857)
                                  : const Color(0xFF5B21B6),
                            ),
                          ),
                        ),
                      if (onRefresh != null)
                        OutlinedButton.icon(
                          onPressed: isLoading ? null : onRefresh,
                          icon: Icon(
                            LucideIcons.refreshCw,
                            size: 13.5,
                            color: isLoading
                                ? AppColors.muted
                                : AppColors.primary,
                          ),
                          label: Text(
                            isSinhala ? 'නැවුම් කරන්න' : 'Refresh',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.primaryDeep,
                            backgroundColor: Colors.white,
                            side: const BorderSide(color: AppColors.lilac),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 8,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(11),
                            ),
                          ),
                        ),
                      if (onOpenFullRecommendations != null)
                        OutlinedButton.icon(
                          onPressed: onOpenFullRecommendations,
                          icon: const Icon(LucideIcons.arrowUpRight, size: 14),
                          label: Text(
                            isSinhala ? 'නිර්දේශ පිටුව' : 'Full View',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.primaryDeep,
                            backgroundColor: Colors.white,
                            side: const BorderSide(color: AppColors.lilac),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 8,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(11),
                            ),
                          ),
                        ),
                    ],
                  );

                  if (isCompact) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        titleBlock,
                        const SizedBox(height: 12),
                        actions,
                      ],
                    );
                  }

                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(child: titleBlock),
                      const SizedBox(width: 12),
                      actions,
                    ],
                  );
                },
              ),
            ),
            ),
            ),

            // Body Content
            Padding(
              padding: const EdgeInsets.all(20),
              child: isLoading && summary == null
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Row(
                        children: [
                          const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.primary,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              isSinhala
                                  ? 'වැඩිහිටියාගේ හේතු සහ භාරකරු නිර්දේශ ලබාගනිමින්...'
                                  : 'Loading reason-based recommendations...',
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AppColors.muted,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  : (summary == null
                      ? Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                LucideIcons.info,
                                size: 18,
                                color: AppColors.muted,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  isSinhala
                                      ? '$residentName සඳහා ප්‍රශ්නාවලි හේතු-පාදක නිර්දේශ තවම වාර්තා වී නොමැත — මානසික සුවතා ඇගයීම සම්පූර්ණ කළ විගස මෙහි ස්වයංක්‍රීයව දිස්වේ.'
                                      : 'No questionnaire reason summary recorded for $residentName yet — once an emotional assessment is submitted, reason-based recommendations appear here automatically.',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: AppColors.muted,
                                    height: 1.45,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // 1. Marked Elder Reasons Strip
                            _buildMarkedReasonsBox(effectiveReasons),
                            const SizedBox(height: 32),

                            // 2. Generated Reason-Based Caregiver Recommendation Cards
                            if (recommendations.isEmpty)
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFECFDF5),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: const Color(0xFFA7F3D0),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.check_circle_rounded,
                                      size: 18,
                                      color: Color(0xFF059669),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        isSinhala
                                            ? 'විශේෂ හදිසි හේතු නිර්දේශ අවශ්‍ය නොවේ — සාමාන්‍ය සතුටු දින චර්යාව පවත්වාගෙන යන්න.'
                                            : 'No urgent reason-specific actions required — continue cheerful daily engagement.',
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFF065F46),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            else
                              Column(
                                children: List.generate(
                                  recommendations.length,
                                  (idx) => Padding(
                                    padding: EdgeInsets.only(
                                      bottom: idx == recommendations.length - 1
                                          ? 0
                                          : 16,
                                    ),
                                    child: _buildRecommendationCard(
                                      rec: recommendations[idx],
                                      slotIndex: idx,
                                      summaryKey: summaryKey,
                                      summary: summary,
                                      mergedLogs: mergedLogs,
                                      isApproved: approvedKeys.contains(
                                        '$summaryKey::${recommendations[idx].id}',
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        )),
            ),
          ],
        ),
      ),
    ),
    );
          },
        );
      },
    );
  }

  Widget _buildMarkedReasonsBox(Map<String, dynamic> effectiveReasons) {
    final sortedEntries = effectiveReasons.entries
        .where((e) => (e.value?.toString().trim() ?? '').isNotEmpty)
        .toList()
      ..sort((a, b) {
        final qA = int.tryParse(a.key.replaceAll(RegExp(r'[^0-9]'), '')) ?? 999;
        final qB = int.tryParse(b.key.replaceAll(RegExp(r'[^0-9]'), '')) ?? 999;
        return qA.compareTo(qB);
      });
    final bool hasReasons = sortedEntries.isNotEmpty;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: hasReasons ? const Color(0xFFFAF8FF) : const Color(0xFFF0FDF4),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: hasReasons ? AppColors.lilac : const Color(0xFFA7F3D0),
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                hasReasons
                    ? LucideIcons.messageSquareHeart
                    : Icons.verified_rounded,
                size: 17,
                color: hasReasons ? AppColors.primary : const Color(0xFF059669),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isSinhala
                      ? '$residentName තෝරාගත් / සටහන් කළ හේතු'
                      : 'Reasons Marked by $residentName',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: hasReasons
                        ? AppColors.navy
                        : const Color(0xFF065F46),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: hasReasons
                        ? AppColors.lilac
                        : const Color(0xFFA7F3D0),
                  ),
                ),
                child: Text(
                  isSinhala
                      ? 'ප්‍රශ්න ${sortedEntries.length}ක්'
                      : '${sortedEntries.length} noted',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: hasReasons
                        ? AppColors.primaryDeep
                        : const Color(0xFF047857),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 11),
          if (!hasReasons)
            Text(
              isSinhala
                  ? 'මෙම සැසියේ වැඩිහිටියා අහිතකර හේතු කිසිවක් තෝරා නොමැත — සුබවාදී ප්‍රතිචාර ලබා දී ඇත.'
                  : 'No adverse reasons were selected in this session — responses were positive.',
              style: const TextStyle(
                fontSize: 12.5,
                color: Color(0xFF065F46),
                fontWeight: FontWeight.w600,
              ),
            )
          else
            LayoutBuilder(
              builder: (context, gridBox) {
                Widget buildReasonItem(MapEntry<String, dynamic> entry) {
                  final cleanId = entry.key.replaceAll(RegExp(r'[^0-9]'), '');
                  final qId = int.tryParse(cleanId);
                  AssessmentQuestion? matchedQ;
                  if (qId != null) {
                    for (final q in MockCarevoraData.emotionalQuestions) {
                      if (q.id == qId) {
                        matchedQ = q;
                        break;
                      }
                    }
                  }
                  final raw = entry.value.toString().trim();
                  final chips =
                      ElderReasonRecommendationService.parseReasonLines(raw);
                  final displayChips = chips.isNotEmpty ? chips : <String>[raw];
                  final promptText = matchedQ != null
                      ? (isSinhala
                            ? (matchedQ.promptSi ?? matchedQ.prompt)
                            : matchedQ.prompt)
                      : '';

                  return Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(13),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(
                        color: AppColors.lilac.withValues(alpha: 0.9),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2.5,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.lavenderBg,
                                borderRadius: BorderRadius.circular(7),
                                border: Border.all(color: AppColors.lilac),
                              ),
                              child: Text(
                                'Q${entry.key}',
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w900,
                                  color: AppColors.primaryDeep,
                                ),
                              ),
                            ),
                            if (promptText.isNotEmpty) ...[
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  promptText,
                                  style: const TextStyle(
                                    fontSize: 12.2,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.navy,
                                    height: 1.38,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: displayChips.map((chipText) {
                            return Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4.5,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.lavenderBg,
                                borderRadius: BorderRadius.circular(99),
                                border: Border.all(
                                  color: AppColors.lilac.withValues(alpha: 0.9),
                                ),
                              ),
                              child: Text(
                                chipText,
                                style: const TextStyle(
                                  fontSize: 11.2,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.primaryDeep,
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  );
                }

                if (gridBox.maxWidth >= 680) {
                  final rows = <Widget>[];
                  for (int i = 0; i < sortedEntries.length; i += 2) {
                    final hasRight = i + 1 < sortedEntries.length;
                    rows.add(
                      Padding(
                        padding: EdgeInsets.only(
                          bottom: i + 2 < sortedEntries.length ? 10 : 0,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: buildReasonItem(sortedEntries[i]),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: hasRight
                                  ? buildReasonItem(sortedEntries[i + 1])
                                  : const SizedBox.shrink(),
                            ),
                          ],
                        ),
                      ),
                    );
                  }
                  return Column(children: rows);
                }

                return Column(
                  children: sortedEntries.asMap().entries.map((item) {
                    return Padding(
                      padding: EdgeInsets.only(
                        bottom: item.key == sortedEntries.length - 1 ? 0 : 10,
                      ),
                      child: buildReasonItem(item.value),
                    );
                  }).toList(),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildRecommendationCard({
    required CaregiverReasonRecommendation rec,
    required int slotIndex,
    required String summaryKey,
    required Map<String, dynamic> summary,
    required Map<String, RecommendationActivityLog> mergedLogs,
    required bool isApproved,
  }) {
    final compositeKey = '$summaryKey::${rec.id}';
    final log = mergedLogs[compositeKey];
    final isDone =
        completedRecKeys.contains(compositeKey) || (log?.isCompleted ?? false);
    final isInProgress = !isDone && (log?.isInProgress ?? false);
    final startedAt = log?.startedAt;
    final completedAt = log?.completedAt;
    final String shapSourceLabel = rec.questionIds.isNotEmpty
        ? (isSinhala
              ? 'SHAP සාධකය: Q${rec.questionIds.join(', Q')}'
              : 'SHAP Driver: Q${rec.questionIds.join(', Q')}')
        : (rec.id == 'feeling_sad' || rec.id == 'anxious'
              ? (isSinhala
                    ? 'SHAP සාධකය: මුහුණ/කටහඬ'
                    : 'SHAP Driver: Face / Voice')
              : (isSinhala
                    ? 'SHAP සාධකය: ඉහළ අවදානම'
                    : 'SHAP Driver: Risk Score'));

    final assessmentTime =
        DateTime.tryParse(summary['timestamp']?.toString() ?? '')?.toLocal() ??
            DateTime.now();
    final deadline = ElderReasonRecommendationService.computeTodayDeadline(
      rec,
      assessmentTime,
      slotIndex: slotIndex,
    );
    final deadlineStr =
        ElderReasonRecommendationService.formatTodayDeadline(deadline, isSinhala);

    final Color priorityAccent =
        rec.priority == RecommendationPriority.urgent
        ? AppColors.riskHigh
        : AppColors.primaryDeep;
    final Color prioritySoftBg =
        rec.priority == RecommendationPriority.urgent
        ? AppColors.riskHighBg
        : AppColors.lavenderBg;

    return _LiquidRecCard(
      delayMs: slotIndex * 75,
      isDone: isDone,
      isApproved: isApproved,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
                  // Top row: Icon + Priority & Category Badges + Done Toggle
                  LayoutBuilder(
                    builder: (context, rowBox) {
                      final isNarrow = rowBox.maxWidth < 460;

                      final headerLeft = Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: isDone
                                  ? const Color(0xFFDCFCE7)
                                  : prioritySoftBg,
                              borderRadius: BorderRadius.circular(13),
                              border: Border.all(
                                color: (isDone
                                        ? const Color(0xFF10B981)
                                        : priorityAccent)
                                    .withValues(alpha: 0.24),
                              ),
                            ),
                            child: Icon(
                              isDone
                                  ? Icons.check_circle_rounded
                                  : _iconForKey(rec.iconKey),
                              size: 19,
                              color: isDone
                                  ? const Color(0xFF059669)
                                  : priorityAccent,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 5,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 9,
                                        vertical: 2.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: prioritySoftBg,
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                        border: Border.all(
                                          color: priorityAccent.withValues(
                                            alpha: 0.26,
                                          ),
                                        ),
                                      ),
                                      child: Text(
                                        rec.priorityLabel(isSinhala),
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w800,
                                          color: priorityAccent,
                                        ),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFF1F5F9),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        isSinhala
                                            ? rec.categorySi
                                            : rec.categoryEn,
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.navy,
                                        ),
                                      ),
                                    ),
                                    if (isInProgress)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 2.5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFE0F2FE),
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          isSinhala
                                              ? 'දැන් ක්‍රියාත්මකයි'
                                              : 'In Progress',
                                          style: const TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w800,
                                            color: Color(0xFF0369A1),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  isSinhala ? rec.titleSi : rec.titleEn,
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.navy,
                                    decoration: isDone
                                        ? TextDecoration.lineThrough
                                        : null,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      );

                      final doneButton = Material(
                        color: isDone
                            ? const Color(0xFF059669)
                            : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(11),
                        child: InkWell(
                          onTap: () => onToggleCompleted(summaryKey, rec.id),
                          borderRadius: BorderRadius.circular(11),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(11),
                              border: Border.all(
                                color: isDone
                                    ? const Color(0xFF059669)
                                    : const Color(0xFFCBD5E1),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  isDone
                                      ? Icons.check_circle_rounded
                                      : Icons.radio_button_unchecked_rounded,
                                  size: 15,
                                  color: isDone
                                      ? Colors.white
                                      : const Color(0xFF475569),
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  isDone
                                      ? (isSinhala ? 'සම්පූර්ණයි' : 'Done')
                                      : (isSinhala ? 'සම්පූර්ණ කරන්න' : 'Mark Done'),
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: isDone
                                        ? Colors.white
                                        : const Color(0xFF334155),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );

                      final approveButton = Material(
                        color: isApproved
                            ? const Color(0xFF047857)
                            : AppColors.lavenderBg,
                        borderRadius: BorderRadius.circular(11),
                        child: InkWell(
                          onTap: () => ElderReasonRecommendationService
                              .toggleApprovedKey(compositeKey),
                          borderRadius: BorderRadius.circular(11),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(11),
                              border: Border.all(
                                color: isApproved
                                    ? const Color(0xFF047857)
                                    : AppColors.primary,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  isApproved
                                      ? LucideIcons.badgeCheck
                                      : LucideIcons.send,
                                  size: 14,
                                  color: isApproved
                                      ? Colors.white
                                      : AppColors.primaryDeep,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  isApproved
                                      ? (isSinhala
                                            ? 'අනුමතයි ✓'
                                            : 'Approved ✓')
                                      : (isSinhala
                                            ? 'වැඩිහිටියාට අනුමත කරන්න'
                                            : 'Approve for Elder'),
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: isApproved
                                        ? Colors.white
                                        : AppColors.primaryDeep,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );

                      final actionButtons = Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [approveButton, doneButton],
                      );

                      if (isNarrow) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            headerLeft,
                            const SizedBox(height: 10),
                            actionButtons,
                          ],
                        );
                      }

                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: headerLeft),
                          const SizedBox(width: 10),
                          actionButtons,
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 14),

                  // Actionable Caregiver Guidance (clean direct surface — no nested border clutter)
                  Text(
                    isSinhala
                        ? 'භාරකරු ගත යුතු පියවර'
                        : 'Recommended Caregiver Action',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primaryDeep,
                      letterSpacing: 0.2,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    isSinhala ? rec.actionSi : rec.actionEn,
                    style: const TextStyle(
                      fontSize: 13.2,
                      color: AppColors.body,
                      height: 1.52,
                      fontWeight: FontWeight.w500,
                    ),
                  ),

                  const SizedBox(height: 14),
                  const Divider(height: 1, color: Color(0xFFEEEAF7)),
                  const SizedBox(height: 12),

                  // Single clean compact footer: SHAP Driver + Deadline + Live Timings (zero duplicated reason text)
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.lavenderBg,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: AppColors.lilac),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              LucideIcons.heartHandshake,
                              size: 12,
                              color: AppColors.primary,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              shapSourceLabel,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: AppColors.primaryDeep,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (!isDone)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                LucideIcons.clock,
                                size: 12,
                                color: AppColors.primary,
                              ),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  deadlineStr,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.body,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (startedAt == null &&
                          completedAt == null &&
                          !isInProgress)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              LucideIcons.play,
                              size: 12,
                              color: AppColors.muted,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              isSinhala ? 'තවම ආරම්භ කර නැත' : 'Not started yet',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                      if (startedAt != null)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              LucideIcons.play,
                              size: 12.5,
                              color: AppColors.primary,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              isSinhala
                                  ? 'ආරම්භය: ${ElderReasonRecommendationService.formatActivityTime(startedAt, true)}'
                                  : 'Started: ${ElderReasonRecommendationService.formatActivityTime(startedAt, false)}',
                              style: const TextStyle(
                                fontSize: 11.2,
                                fontWeight: FontWeight.w700,
                                color: AppColors.primaryDeep,
                              ),
                            ),
                          ],
                        ),
                      if (completedAt != null || isInProgress)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isInProgress
                                  ? LucideIcons.clock
                                  : LucideIcons.circleCheck,
                              size: 12.5,
                              color: completedAt != null
                                  ? const Color(0xFF15803D)
                                  : AppColors.primary,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              completedAt != null
                                  ? (isSinhala
                                        ? 'අවසන් කළ වේලාව: ${ElderReasonRecommendationService.formatActivityTime(completedAt, true)}'
                                        : 'Finished: ${ElderReasonRecommendationService.formatActivityTime(completedAt, false)}')
                                  : (isSinhala
                                        ? 'දැන් සිදු කරමින් පවතී...'
                                        : 'In progress...'),
                              style: TextStyle(
                                fontSize: 11.2,
                                fontWeight: FontWeight.w700,
                                color: completedAt != null
                                    ? const Color(0xFF14532D)
                                    : AppColors.primaryDeep,
                              ),
                            ),
                          ],
                        ),
                      if (startedAt != null && completedAt != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFDCFCE7),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            isSinhala
                                ? 'කාලය: ${ElderReasonRecommendationService.formatActivityDuration(startedAt, completedAt, true)}'
                                : 'Duration: ${ElderReasonRecommendationService.formatActivityDuration(startedAt, completedAt, false)}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF166534),
                            ),
                          ),
                        ),
                    ],
                  ),
          ],
        ),
      ),
    );
  }
}

/// Translucent liquid-glass animated card with gentle staggered entrance and hover lift.
class _LiquidRecCard extends StatefulWidget {
  final int delayMs;
  final bool isDone;
  final bool isApproved;
  final Widget child;

  const _LiquidRecCard({
    required this.delayMs,
    required this.isDone,
    required this.isApproved,
    required this.child,
  });

  @override
  State<_LiquidRecCard> createState() => _LiquidRecCardState();
}

class _LiquidRecCardState extends State<_LiquidRecCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final Color baseBg = widget.isDone
        ? const Color(0xFFF3FDF8).withValues(alpha: 0.90)
        : Colors.white.withValues(alpha: 0.86);
    final Color borderColor = widget.isDone
        ? const Color(0xFFA7F3D0)
        : (_hovered
              ? AppColors.primary.withValues(alpha: 0.55)
              : (widget.isApproved
                    ? AppColors.primary.withValues(alpha: 0.35)
                    : AppColors.lilac));

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: Duration(milliseconds: 360 + widget.delayMs),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) {
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, (1.0 - t) * 10.0),
            child: child,
          ),
        );
      },
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 190),
          curve: Curves.easeOut,
          width: double.infinity,
          transform: Matrix4.translationValues(0, _hovered ? -2.0 : 0.0, 0),
          decoration: BoxDecoration(
            color: baseBg,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: borderColor,
              width: _hovered ? 1.3 : 1.1,
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(
                  alpha: _hovered ? 0.09 : 0.03,
                ),
                blurRadius: _hovered ? 18 : 12,
                offset: Offset(0, _hovered ? 6 : 3),
              ),
            ],
          ),
          child: widget.child,
        ),
      ),
    );
  }
}
