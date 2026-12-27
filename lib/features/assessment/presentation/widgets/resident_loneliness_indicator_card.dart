import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/theme/app_colors.dart';
import '../../application/loneliness_assessment_service.dart';

/// Displays three strictly separated clinical/observational indicators for a resident:
///   1. Overall Emotional Wellness (existing Q1-Q10 + 4-modality fusion — unchanged)
///   2. Formal UCLA-3 Loneliness Assessment + Daily Loneliness Check-in (Option B — separate)
///   3. Social Isolation Score (existing Social-Behavioral Audit 100 - S — unchanged)
///
/// Never fabricates historical loneliness scores when no Formal UCLA-3 record exists.
class ResidentLonelinessIndicatorCard extends StatefulWidget {
  final int residentId;
  final String residentName;
  final String? authToken;
  final bool isSinhala;
  final double? overallWellnessScore;
  final double?
  socialScore; // Existing Social Audit score (0..100); Isolation = 100 - S

  const ResidentLonelinessIndicatorCard({
    super.key,
    required this.residentId,
    required this.residentName,
    this.authToken,
    this.isSinhala = false,
    this.overallWellnessScore,
    this.socialScore,
  });

  @override
  State<ResidentLonelinessIndicatorCard> createState() =>
      _ResidentLonelinessIndicatorCardState();
}

class _ResidentLonelinessIndicatorCardState
    extends State<ResidentLonelinessIndicatorCard> {
  ResidentLonelinessSummary? _summary;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant ResidentLonelinessIndicatorCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.residentId != widget.residentId) {
      _load();
    }
  }

  Future<void> _load() async {
    if (widget.residentId <= 0) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    setState(() => _loading = true);
    final summary = await LonelinessAssessmentService.fetchResidentSummary(
      residentId: widget.residentId,
      token: widget.authToken,
    );
    if (!mounted) return;
    setState(() {
      _summary = summary;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isSi = widget.isSinhala;
    final latestUcla = _summary?.latestFormalUcla3;
    final double? isolationScore = widget.socialScore != null
        ? (100.0 - widget.socialScore!).clamp(0.0, 100.0)
        : null;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFDCD3F8), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.05),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.lavenderBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      LucideIcons.heartHandshake,
                      size: 18,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isSi ? 'වෙන් වෙන්ව මනිනු ලබන සුවතා දර්ශක 3' : 'Separated Clinical Indicators: Wellness • Loneliness • Isolation',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppColors.navy,
                          ),
                        ),
                        Text(
                          isSi
                              ? 'Overall Wellness, UCLA-3 තනිකම සහ Social Isolation එකිනෙක මිශ්‍ර නොවේ'
                              : 'Overall Emotional Wellness, Formal UCLA-3 Loneliness, and Social Isolation are tracked independently',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              OutlinedButton.icon(
                onPressed: () {
                  context.go(
                    '/dashboard/loneliness-assessment?residentId=${widget.residentId}&tab=1',
                  );
                },
                icon: const Icon(LucideIcons.clipboardCheck, size: 15),
                label: Text(
                  isSi ? 'UCLA-3 / දෛනික පරීක්ෂාව' : 'Open Loneliness Check',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  side: const BorderSide(color: Color(0xFFDCD3F8)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          if (_loading)
            const LinearProgressIndicator(
              minHeight: 2.5,
              color: AppColors.primary,
              backgroundColor: AppColors.lavenderBg,
            )
          else ...[
            // 3 Distinct Indicator Columns
            LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 640;
                final cards = [
                  _buildMetricBox(
                    title: isSi
                        ? 'සමස්ත මානසික සුවතාව'
                        : 'Overall Emotional Wellness',
                    value: widget.overallWellnessScore != null
                        ? '${widget.overallWellnessScore!.toStringAsFixed(1)}%'
                        : (isSi ? 'සටහන් නැත' : 'Pending'),
                    statusLabel: isSi
                        ? 'Q1–Q10 + 4-Modality'
                        : 'Q1–Q10 + 4-Modality Fusion',
                    note: isSi
                        ? 'පවතින ගණනය ඒ ආකාරයෙන්ම'
                        : 'Unchanged existing formula',
                    accent: AppColors.primary,
                    bg: const Color(0xFFFAF8FF),
                  ),
                  _buildMetricBox(
                    title: isSi
                        ? 'තනිකම (UCLA-3)'
                        : 'Loneliness (Formal UCLA-3)',
                    value: latestUcla != null && latestUcla.isCompleted
                        ? '${latestUcla.rawScore}/9'
                        : (isSi ? 'අපේක්ෂිතයි' : 'Pending'),
                    statusLabel: latestUcla != null && latestUcla.isCompleted
                        ? '${latestUcla.normalizedIndicator?.toStringAsFixed(1)}% linear • ${latestUcla.assessedDate}'
                        : (isSi
                              ? 'තවම UCLA-3 සම්පූර්ණ කර නැත'
                              : 'Not yet assessed (no fabricated score)'),
                    note: latestUcla != null && latestUcla.isCompleted
                        ? (latestUcla.category == 'LONELY'
                              ? (isSi
                                    ? 'ඉහළ තනිකම් මට්ටම (6–9)'
                                    : 'Elevated / Lonely (6–9)')
                              : (isSi ? 'අවම මට්ටම (3–5)' : 'Not Lonely (3–5)'))
                        : (isSi
                              ? 'සතියකට වරක් නිර්දේශිතයි'
                              : 'Recommended every ${_summary?.ucla3FrequencyDays ?? 7} days'),
                    accent: latestUcla?.category == 'LONELY'
                        ? const Color(0xFFDC2626)
                        : const Color(0xFF0F766E),
                    bg: const Color(0xFFF7FCFA),
                  ),
                  _buildMetricBox(
                    title: isSi ? 'සමාජ හුදකලා බව' : 'Social Isolation',
                    value: isolationScore != null
                        ? '${isolationScore.toStringAsFixed(1)}%'
                        : (isSi ? 'අපේක්ෂිතයි' : 'Pending'),
                    statusLabel: widget.socialScore != null
                        ? (isSi
                              ? 'Social Audit: ${widget.socialScore!.toStringAsFixed(1)}%'
                              : 'From Social Audit (${widget.socialScore!.toStringAsFixed(1)}%)')
                        : (isSi
                              ? 'Social Audit අපේක්ෂිතයි'
                              : 'Awaiting Social Audit'),
                    note: isSi
                        ? 'වෛෂයික සමාජ සබඳතා (100 - S)'
                        : 'Objective behavioral indicator (100 - S)',
                    accent: const Color(0xFF315C49),
                    bg: const Color(0xFFF4F8F5),
                  ),
                ];

                if (!isWide) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      cards[0],
                      const SizedBox(height: 10),
                      cards[1],
                      const SizedBox(height: 10),
                      cards[2],
                    ],
                  );
                }

                return IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: cards[0]),
                      const SizedBox(width: 10),
                      Expanded(child: cards[1]),
                      const SizedBox(width: 10),
                      Expanded(child: cards[2]),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 14),

            // Today's Rotating Daily Loneliness Check-in Strip (Morning / Afternoon / Night)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFAF8FF),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE9E2FB)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isSi
                        ? 'අද දෛනික තනිකම පරීක්ෂාව (Daily Loneliness Check-in — UCLA-3 වලින් වෙන්ව)'
                        : 'Today’s Daily Loneliness Check-in (Morning / Afternoon / Night — Separate from UCLA-3)',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.navy,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: LonelinessTimeSlot.values.map((slot) {
                      final rec = _summary?.todayCheckIns[slot];
                      final done = rec != null && rec.isCompleted;
                      final incomplete = rec != null && !rec.isCompleted;
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: done
                              ? const Color(0xFFECFDF5)
                              : (incomplete
                                    ? const Color(0xFFFEF3C7)
                                    : Colors.white),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: done
                                ? const Color(0xFFA7F3D0)
                                : (incomplete
                                      ? const Color(0xFFFDE68A)
                                      : const Color(0xFFDCD3F8)),
                          ),
                        ),
                        child: Text(
                          done
                              ? '${slot.emoji} ${slot.label(isSinhala: isSi)}: ${rec.totalScore}/6 (${isSi ? 'සම්පූර්ණයි' : 'Done'})'
                              : (incomplete
                                    ? '${slot.emoji} ${slot.label(isSinhala: isSi)}: ${isSi ? 'අසම්පූර්ණයි' : 'Incomplete'} (${rec.answeredCount}/3)'
                                    : '${slot.emoji} ${slot.label(isSinhala: isSi)}: ${isSi ? 'අපේක්ෂිතයි' : 'Pending'}'),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: done
                                ? const Color(0xFF065F46)
                                : (incomplete
                                      ? const Color(0xFF92400E)
                                      : AppColors.muted),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  if ((_summary?.formalUcla3History.length ?? 0) > 1) ...[
                    const SizedBox(height: 8),
                    Text(
                      isSi
                          ? 'UCLA-3 ඉතිහාසය: ${_summary!.formalUcla3History.where((r) => r.isCompleted).take(4).map((r) => '${r.assessedDate}: ${r.rawScore}/9').join(' → ')}'
                          : 'UCLA-3 Trend: ${_summary!.formalUcla3History.where((r) => r.isCompleted).take(4).map((r) => '${r.assessedDate}: ${r.rawScore}/9').join(' → ')}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.body,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMetricBox({
    required String title,
    required String value,
    required String statusLabel,
    required String note,
    required Color accent,
    required Color bg,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.muted,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w900,
              color: accent,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            statusLabel,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: AppColors.navy,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            note,
            style: const TextStyle(fontSize: 11, color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}
