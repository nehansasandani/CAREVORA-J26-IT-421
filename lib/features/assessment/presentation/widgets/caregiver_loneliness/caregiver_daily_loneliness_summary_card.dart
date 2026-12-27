import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../application/loneliness_intervention_service.dart';
import '../../../domain/loneliness_intervention_models.dart';
import 'caregiver_loneliness_theme.dart';

/// End-of-Day Caregiver Daily Care Summary & Next-Day Care Plan Builder.
///
/// Clearly separates read-only Loneliness Assessment Trajectory from Activity
/// Participation & Feedback outcomes, using strictly non-causal observational phrasing.
class CaregiverDailyLonelinessSummaryCard extends StatefulWidget {
  const CaregiverDailyLonelinessSummaryCard({
    super.key,
    required this.hub,
    required this.isSinhala,
    required this.token,
    required this.onSaved,
  });

  final CaregiverInterventionHubData hub;
  final bool isSinhala;
  final String? token;
  final VoidCallback onSaved;

  @override
  State<CaregiverDailyLonelinessSummaryCard> createState() =>
      _CaregiverDailyLonelinessSummaryCardState();
}

class _CaregiverDailyLonelinessSummaryCardState
    extends State<CaregiverDailyLonelinessSummaryCard> {
  late final TextEditingController _notesCtrl;
  late final TextEditingController _followUpCtrl;
  late final TextEditingController _nextDayNotesCtrl;
  final Set<int> _selectedNextDayCatIds = <int>{};
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final s = widget.hub.dailySummary;
    _notesCtrl = TextEditingController(text: s.caregiverNotes ?? '');
    _followUpCtrl = TextEditingController(text: s.suggestedFollowUp ?? '');
    _nextDayNotesCtrl = TextEditingController(text: s.nextDayPlanNotes ?? '');
  }

  @override
  void didUpdateWidget(
    covariant CaregiverDailyLonelinessSummaryCard oldWidget,
  ) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.hub.residentId != widget.hub.residentId ||
        oldWidget.hub.date != widget.hub.date) {
      final s = widget.hub.dailySummary;
      _notesCtrl.text = s.caregiverNotes ?? '';
      _followUpCtrl.text = s.suggestedFollowUp ?? '';
      _nextDayNotesCtrl.text = s.nextDayPlanNotes ?? '';
      _selectedNextDayCatIds.clear();
    }
  }

  @override
  void dispose() {
    _notesCtrl.dispose();
    _followUpCtrl.dispose();
    _nextDayNotesCtrl.dispose();
    super.dispose();
  }

  Widget _metricPill(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: CaregiverLonelinessTheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: CaregiverLonelinessTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: CaregiverLonelinessTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
              color: CaregiverLonelinessTheme.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isSi = widget.isSinhala;
    final s = widget.hub.dailySummary;

    String fmtSlot(int? score, String tier) {
      if (score == null) return isSi ? 'තවම නැත' : 'Pending';
      return '$score / 6 ($tier)';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. TWO CLEARLY SEPARATED PANELS: ASSESSMENT RESULTS vs ACTIVITY OUTCOMES
        LayoutBuilder(
          builder: (context, constraints) {
            final bool twoCol = constraints.maxWidth >= 760;

            final assessmentBox = Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: CaregiverLonelinessTheme.surfaceSubtle,
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: CaregiverLonelinessTheme.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        LucideIcons.activity,
                        size: 16,
                        color: CaregiverLonelinessTheme.primaryTeal,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          isSi
                              ? '1. දෛනික තනිකම ඇගයීම් ප්‍රතිඵල (Read-Only)'
                              : '1. Loneliness Assessment Results (Read-Only)',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: CaregiverLonelinessTheme.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 11),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _metricPill(
                        isSi ? 'උදෑසන' : 'Morning',
                        fmtSlot(s.morningScore, s.morningRiskTier),
                      ),
                      _metricPill(
                        isSi ? 'දහවල්' : 'Afternoon',
                        fmtSlot(s.afternoonScore, s.afternoonRiskTier),
                      ),
                      _metricPill(
                        isSi ? 'රාත්‍රී' : 'Night',
                        fmtSlot(s.nightScore, s.nightRiskTier),
                      ),
                      _metricPill(
                        isSi ? 'දෛනික සාමාන්‍යය' : 'Daily Avg',
                        s.dailyAvgPercent != null
                            ? '${s.dailyAvgPercent!.toStringAsFixed(1)}% (${s.dailyRiskTier})'
                            : (isSi ? 'තවම නැත' : 'Pending'),
                      ),
                      _metricPill(
                        'Formal UCLA-3',
                        s.ucla3RawScore != null
                            ? '${s.ucla3RawScore} / 9 (${s.ucla3Category})'
                            : (isSi ? 'තවම නැත' : 'Not Assessed'),
                      ),
                    ],
                  ),
                ],
              ),
            );

            final activityOutcomeBox = Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: CaregiverLonelinessTheme.surfaceSubtle,
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: CaregiverLonelinessTheme.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        LucideIcons.heartHandshake,
                        size: 16,
                        color: CaregiverLonelinessTheme.primaryTeal,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          isSi
                              ? '2. ක්‍රියාකාරකම් සහ ප්‍රතිචාර සාරාංශය (වෙනම සටහන)'
                              : '2. Activity & Feedback Outcomes (Separate)',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: CaregiverLonelinessTheme.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 11),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _metricPill(
                        isSi ? 'නිර්දේශිත' : 'Recommended',
                        '${s.activitiesRecommendedCount}',
                      ),
                      _metricPill(
                        isSi ? 'වැඩිහිටියා පිළිගත්' : 'Accepted',
                        '${s.activitiesAcceptedCount}',
                      ),
                      _metricPill(
                        isSi ? 'සම්පූර්ණ කළ' : 'Completed',
                        '${s.activitiesCompletedCount}',
                      ),
                      _metricPill(
                        isSi ? 'ප්‍රතික්ෂේප කළ' : 'Declined',
                        '${s.activitiesDeclinedCount}',
                      ),
                      _metricPill(
                        isSi ? 'මඟ හැරුණු' : 'Skipped',
                        '${s.activitiesSkippedCount}',
                      ),
                    ],
                  ),
                ],
              ),
            );

            if (twoCol) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: assessmentBox),
                  const SizedBox(width: 14),
                  Expanded(child: activityOutcomeBox),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                assessmentBox,
                const SizedBox(height: 12),
                activityOutcomeBox,
              ],
            );
          },
        ),

        const SizedBox(height: 14),

        // 2. NON-CAUSAL OBSERVATIONAL SUMMARY BANNER
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: CaregiverLonelinessTheme.primaryTealTint,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: CaregiverLonelinessTheme.primaryTealBorder,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                LucideIcons.info,
                size: 17,
                color: CaregiverLonelinessTheme.primaryTealDark,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  s.narrative(isSinhala: isSi),
                  style: const TextStyle(
                    fontSize: 12.8,
                    fontWeight: FontWeight.w600,
                    color: CaregiverLonelinessTheme.textPrimary,
                    height: 1.45,
                  ),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // 3. CAREGIVER REVIEW NOTES, FOLLOW-UP & NEXT-DAY CARE PLAN BUILDER
        TextField(
          controller: _notesCtrl,
          maxLines: 2,
          decoration: InputDecoration(
            labelText: isSi
                ? 'භාරකරුගේ දෛනික නිරීක්ෂණ සටහන්'
                : 'Caregiver Daily Review Notes',
            filled: true,
            fillColor: CaregiverLonelinessTheme.surface,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final bool wide = constraints.maxWidth >= 680;
            final followField = TextField(
              controller: _followUpCtrl,
              decoration: InputDecoration(
                labelText: isSi
                    ? 'යෝජිත පසු විපරම (Suggested Follow-up)'
                    : 'Suggested Follow-up Action',
                filled: true,
                fillColor: CaregiverLonelinessTheme.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            );
            final nextNotesField = TextField(
              controller: _nextDayNotesCtrl,
              decoration: InputDecoration(
                labelText: isSi
                    ? 'හෙට දින සත්කාර සැලසුම් සටහන'
                    : 'Next-Day Care Plan Note',
                filled: true,
                fillColor: CaregiverLonelinessTheme.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            );
            if (wide) {
              return Row(
                children: [
                  Expanded(child: followField),
                  const SizedBox(width: 12),
                  Expanded(child: nextNotesField),
                ],
              );
            }
            return Column(
              children: [
                followField,
                const SizedBox(height: 12),
                nextNotesField,
              ],
            );
          },
        ),

        const SizedBox(height: 14),
        Text(
          isSi
              ? 'හෙට දින සත්කාර සැලැස්මට එක් කිරීමට ක්‍රියාකාරකම් තෝරන්න (විකල්ප):'
              : 'Prepare Next-Day Care Plan Activities (Optional):',
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: CaregiverLonelinessTheme.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: widget.hub.catalogue.take(6).map((cat) {
            final alreadyTomorrow = widget.hub.nextDayScheduledActivities.any(
              (n) => n.catalogActivityId == cat.id,
            );
            final selected =
                alreadyTomorrow || _selectedNextDayCatIds.contains(cat.id);
            return FilterChip(
              selected: selected,
              onSelected: alreadyTomorrow
                  ? null
                  : (v) {
                      setState(() {
                        if (v) {
                          _selectedNextDayCatIds.add(cat.id);
                        } else {
                          _selectedNextDayCatIds.remove(cat.id);
                        }
                      });
                    },
              selectedColor: CaregiverLonelinessTheme.primaryTealTint,
              checkmarkColor: CaregiverLonelinessTheme.primaryTeal,
              label: Text(
                cat.title(isSinhala: isSi),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.icon(
            onPressed: _saving
                ? null
                : () async {
                    final messenger = ScaffoldMessenger.maybeOf(context);
                    setState(() => _saving = true);
                    await LonelinessInterventionService.caregiverSaveDailySummary(
                      residentId: widget.hub.residentId,
                      summaryDate: widget.hub.date,
                      caregiverNotes: _notesCtrl.text,
                      suggestedFollowUp: _followUpCtrl.text,
                      nextDayPlanNotes: _nextDayNotesCtrl.text,
                      nextDayCatalogActivityIds: _selectedNextDayCatIds
                          .toList(),
                      token: widget.token,
                    );
                    if (mounted) {
                      setState(() {
                        _saving = false;
                        _selectedNextDayCatIds.clear();
                      });
                      messenger?.showSnackBar(
                        SnackBar(
                          content: Text(
                            isSi
                                ? 'දෛනික සත්කාර සාරාංශය සහ හෙට දින සැලැස්ම සුරැකිණි.'
                                : 'End-of-Day Care Summary & Next-Day Plan saved.',
                          ),
                        ),
                      );
                    }
                    widget.onSaved();
                  },
            style: FilledButton.styleFrom(
              backgroundColor: CaregiverLonelinessTheme.primaryTeal,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: const Icon(LucideIcons.save, size: 16),
            label: Text(
              isSi
                  ? 'දෛනික සාරාංශය සහ හෙට සැලැස්ම සුරකින්න'
                  : 'Save Daily Summary & Next-Day Plan',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    );
  }
}
