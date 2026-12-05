import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../../../core/theme/app_colors.dart';
import '../../../domain/ai_behaviour_models.dart';
import 'ai_indicator_cards.dart';

/// Resident-specific AI Behaviour Analysis History & Baseline Progress tab.
class AiBehaviourHistoryTab extends StatefulWidget {
  final AiBehaviourHistoryBundle? historyBundle;
  final bool isLoading;
  final String? errorMessage;
  final Future<void> Function() onRefresh;
  final Future<void> Function(String analysisId) onDeleteAnalysis;
  final bool isSinhala;

  const AiBehaviourHistoryTab({
    super.key,
    required this.historyBundle,
    required this.isLoading,
    this.errorMessage,
    required this.onRefresh,
    required this.onDeleteAnalysis,
    required this.isSinhala,
  });

  @override
  State<AiBehaviourHistoryTab> createState() => _AiBehaviourHistoryTabState();
}

class _AiBehaviourHistoryTabState extends State<AiBehaviourHistoryTab> {
  String? _expandedId;

  @override
  Widget build(BuildContext context) {
    final si = widget.isSinhala;
    final bundle = widget.historyBundle;

    if (widget.isLoading) {
      return const Padding(
        padding: EdgeInsets.all(36),
        child: Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Personal Baseline Progress Header Card
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.border, width: 1.4),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 10,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: AppColors.primarySoft,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          LucideIcons.history,
                          size: 20,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              si
                                  ? 'AI හැසිරීම් විශ්ලේෂණ ඉතිහාසය'
                                  : 'Resident AI Behaviour Analysis History',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: AppColors.navy,
                              ),
                            ),
                            Text(
                              bundle == null
                                  ? (si
                                      ? 'AI සේවාව සමඟ සම්බන්ධ වන්න'
                                      : 'Connect to AI microservice to view saved session trends')
                                  : '${bundle.baselineStatus} • ${bundle.baselineObservationsCount}/3 baseline sessions recorded',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.body,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  OutlinedButton.icon(
                    onPressed: widget.onRefresh,
                    icon: const Icon(LucideIcons.refreshCw, size: 14),
                    label: Text(si ? 'යාවත්කාලීන කරන්න' : 'Refresh'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primaryDeep,
                      side: const BorderSide(color: AppColors.border),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ],
              ),
              if (bundle != null) ...[
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: (bundle.baselineObservationsCount / 3.0)
                        .clamp(0.0, 1.0),
                    minHeight: 7,
                    backgroundColor: AppColors.lavenderBg,
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      AppColors.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  bundle.baselineStatus == 'BASELINE_ESTABLISHING'
                      ? (si
                          ? 'නේවාසිකයාගේ පුද්ගලික මූලික රටාව ගොඩනගමින් පවතී (BASELINE_ESTABLISHING). සෑම කෙනෙකුටම එකම ඉරියව්ව සාමාන්‍ය නොවන බැවින් අවම සැසි 3ක් අවශ්‍යයි.'
                          : 'BASELINE_ESTABLISHING: Collecting >=3 resident-specific sessions before flagging deviations from personal baseline.')
                      : (si
                          ? 'පුද්ගලික මූලික රටාව ස්ථාපිතයි — නව මිනුම් මෙම නේවාසිකයාගේම පෙර දත්ත සමඟ සසඳයි.'
                          : 'Personal resident baseline established—new observations are compared strictly against this resident’s own historical range.'),
                  style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),

        if (widget.errorMessage != null)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFBEB),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFFDE68A)),
            ),
            child: Row(
              children: [
                const Icon(
                  LucideIcons.alertTriangle,
                  size: 16,
                  color: Color(0xFFD97706),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    widget.errorMessage!,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF92400E),
                    ),
                  ),
                ),
              ],
            ),
          )
        else if (bundle == null || bundle.analyses.isEmpty)
          Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              children: [
                const Icon(LucideIcons.video, size: 32, color: AppColors.muted),
                const SizedBox(height: 10),
                Text(
                  si
                      ? 'මෙම නේවාසිකයා සඳහා AI කැමරා/වීඩියෝ වාර්තා තවම නොමැත.'
                      : 'No Camera AI or Uploaded Video analysis sessions recorded for this resident yet.',
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.body,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          )
        else
          ...bundle.analyses.map((rep) {
            final isExpanded = _expandedId == rep.analysisId;
            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.border, width: 1.3),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          color: AppColors.lavenderBg,
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: Icon(
                          rep.sourceType == 'live_camera'
                              ? LucideIcons.camera
                              : LucideIcons.film,
                          size: 18,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              rep.sourceType == 'live_camera'
                                  ? (si
                                      ? 'සජීවී කැමරා විශ්ලේෂණය (Live Camera)'
                                      : 'Live Camera Analysis')
                                  : (si
                                      ? 'උඩුගත කළ වීඩියෝ විශ්ලේෂණය (Uploaded Video)'
                                      : 'Uploaded Video Analysis'),
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.navy,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${rep.timestamp.split("T").first} • ${rep.qualityContext.recordingDurationSec.toStringAsFixed(1)}s • ${rep.baselineStatus}',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppColors.body,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: si ? 'මකන්න' : 'Delete Report',
                        onPressed: () => widget.onDeleteAnalysis(rep.analysisId),
                        icon: const Icon(
                          LucideIcons.trash2,
                          size: 16,
                          color: AppColors.riskHigh,
                        ),
                      ),
                      IconButton(
                        tooltip: si ? 'විස්තර' : 'Toggle Details',
                        onPressed: () => setState(
                          () => _expandedId = isExpanded ? null : rep.analysisId,
                        ),
                        icon: Icon(
                          isExpanded
                              ? LucideIcons.chevronUp
                              : LucideIcons.chevronDown,
                          size: 18,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                  if (isExpanded) ...[
                    const SizedBox(height: 12),
                    AiBehaviourReportView(report: rep, isSinhala: si),
                  ],
                ],
              ),
            );
          }),
      ],
    );
  }
}
