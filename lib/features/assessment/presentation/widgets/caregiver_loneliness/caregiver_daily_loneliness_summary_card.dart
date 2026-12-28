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

  IconData _iconForKey(String key) {
    switch (key) {
      case 'games':
        return LucideIcons.gamepad2;
      case 'group':
        return LucideIcons.users;
      case 'caregiver':
        return LucideIcons.heartHandshake;
      case 'phone':
        return LucideIcons.phoneCall;
      case 'video':
        return LucideIcons.video;
      case 'memories':
        return LucideIcons.bookHeart;
      case 'garden':
        return LucideIcons.flower2;
      case 'music':
        return LucideIcons.music;
      case 'creative':
        return LucideIcons.palette;
      case 'reading':
        return LucideIcons.bookOpen;
      default:
        return LucideIcons.sparkles;
    }
  }

  ({Color fg, Color bg, Color border}) _tierColors(String tier) {
    switch (tier.toUpperCase()) {
      case 'HIGH':
      case 'LONELY':
        return (
          fg: CaregiverLonelinessTheme.highRiskFg,
          bg: CaregiverLonelinessTheme.highRiskBg,
          border: CaregiverLonelinessTheme.highRiskBorder,
        );
      case 'MODERATE':
        return (
          fg: CaregiverLonelinessTheme.moderateRiskFg,
          bg: CaregiverLonelinessTheme.moderateRiskBg,
          border: CaregiverLonelinessTheme.moderateRiskBorder,
        );
      case 'LOW':
      case 'NOT_LONELY':
        return (
          fg: CaregiverLonelinessTheme.lowRiskFg,
          bg: CaregiverLonelinessTheme.lowRiskBg,
          border: CaregiverLonelinessTheme.lowRiskBorder,
        );
      default:
        return (
          fg: CaregiverLonelinessTheme.pendingFg,
          bg: CaregiverLonelinessTheme.surface,
          border: CaregiverLonelinessTheme.border,
        );
    }
  }

  Widget _assessmentKpiTile({
    required String label,
    required String value,
    String? badgeText,
    required String tier,
  }) {
    final palette = _tierColors(tier);
    final bool isPending = tier.toUpperCase() == 'PENDING';
    return Container(
      constraints: const BoxConstraints(minWidth: 108),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: CaregiverLonelinessTheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isPending ? CaregiverLonelinessTheme.border : palette.border,
        ),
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
          const SizedBox(height: 5),
          Text(
            value,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: isPending
                  ? CaregiverLonelinessTheme.textSecondary
                  : CaregiverLonelinessTheme.textPrimary,
            ),
          ),
          if (badgeText != null) ...[
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: palette.bg,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                badgeText,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: palette.fg,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _outcomeKpiTile({
    required String label,
    required int count,
    required Color valueColor,
  }) {
    return Container(
      constraints: const BoxConstraints(minWidth: 92),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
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
          const SizedBox(height: 5),
          Text(
            '$count',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: valueColor,
              height: 1.05,
            ),
          ),
        ],
      ),
    );
  }

  Widget _labeledField({
    required String label,
    required TextEditingController controller,
    required String hint,
    int maxLines = 1,
    int minLines = 1,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12.2,
            fontWeight: FontWeight.w700,
            color: CaregiverLonelinessTheme.textPrimary,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          maxLines: maxLines,
          minLines: minLines,
          style: const TextStyle(
            fontSize: 13,
            color: CaregiverLonelinessTheme.textPrimary,
            height: 1.4,
          ),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(
              fontSize: 12.5,
              color: CaregiverLonelinessTheme.textSecondary,
            ),
            filled: true,
            fillColor: CaregiverLonelinessTheme.surfaceSubtle,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 13,
              vertical: 11,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(11),
              borderSide: const BorderSide(
                color: CaregiverLonelinessTheme.border,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(11),
              borderSide: const BorderSide(
                color: CaregiverLonelinessTheme.primaryTeal,
                width: 1.5,
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isSi = widget.isSinhala;
    final s = widget.hub.dailySummary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // A & B. TWO CLEARLY SEPARATED PANELS: ASSESSMENT RESULTS vs ACTIVITY OUTCOMES
        LayoutBuilder(
          builder: (context, constraints) {
            final bool twoCol = constraints.maxWidth >= 820;

            final assessmentBox = Container(
              padding: const EdgeInsets.all(16),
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
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: CaregiverLonelinessTheme.primaryTealTint,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(
                          LucideIcons.activity,
                          size: 15,
                          color: CaregiverLonelinessTheme.primaryTeal,
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          isSi
                              ? '1. දෛනික තනිකම ඇගයීම් ප්‍රතිඵල (Read-Only)'
                              : '1. Loneliness Assessment Results (Read-Only)',
                          style: const TextStyle(
                            fontSize: 13.2,
                            fontWeight: FontWeight.w800,
                            color: CaregiverLonelinessTheme.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 9,
                    runSpacing: 9,
                    children: [
                      _assessmentKpiTile(
                        label: isSi ? 'උදෑසන' : 'Morning',
                        value: s.morningScore != null
                            ? '${s.morningScore} / 6'
                            : (isSi ? 'තවම නැත' : 'Pending'),
                        badgeText: s.morningScore != null
                            ? s.morningRiskTier
                            : null,
                        tier: s.morningRiskTier,
                      ),
                      _assessmentKpiTile(
                        label: isSi ? 'දහවල්' : 'Afternoon',
                        value: s.afternoonScore != null
                            ? '${s.afternoonScore} / 6'
                            : (isSi ? 'තවම නැත' : 'Pending'),
                        badgeText: s.afternoonScore != null
                            ? s.afternoonRiskTier
                            : null,
                        tier: s.afternoonRiskTier,
                      ),
                      _assessmentKpiTile(
                        label: isSi ? 'රාත්‍රී' : 'Night',
                        value: s.nightScore != null
                            ? '${s.nightScore} / 6'
                            : (isSi ? 'තවම නැත' : 'Pending'),
                        badgeText: s.nightScore != null
                            ? s.nightRiskTier
                            : null,
                        tier: s.nightRiskTier,
                      ),
                      _assessmentKpiTile(
                        label: isSi ? 'දෛනික සාමාන්‍යය' : 'Daily Avg',
                        value: s.dailyAvgPercent != null
                            ? '${s.dailyAvgPercent!.toStringAsFixed(1)}%'
                            : (isSi ? 'තවම නැත' : 'Pending'),
                        badgeText: s.dailyAvgPercent != null
                            ? s.dailyRiskTier
                            : null,
                        tier: s.dailyRiskTier,
                      ),
                      _assessmentKpiTile(
                        label: 'Formal UCLA-3',
                        value: s.ucla3RawScore != null
                            ? '${s.ucla3RawScore} / 9'
                            : (isSi ? 'තවම නැත' : 'Not Assessed'),
                        badgeText: s.ucla3RawScore != null
                            ? s.ucla3Category
                            : null,
                        tier: s.ucla3RawScore != null
                            ? s.ucla3Category
                            : 'PENDING',
                      ),
                    ],
                  ),
                ],
              ),
            );

            final activityOutcomeBox = Container(
              padding: const EdgeInsets.all(16),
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
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: CaregiverLonelinessTheme.primaryTealTint,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(
                          LucideIcons.heartHandshake,
                          size: 15,
                          color: CaregiverLonelinessTheme.primaryTeal,
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          isSi
                              ? '2. ක්‍රියාකාරකම් සහ ප්‍රතිචාර සාරාංශය (වෙනම සටහන)'
                              : '2. Activity & Feedback Outcomes (Separate)',
                          style: const TextStyle(
                            fontSize: 13.2,
                            fontWeight: FontWeight.w800,
                            color: CaregiverLonelinessTheme.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 9,
                    runSpacing: 9,
                    children: [
                      _outcomeKpiTile(
                        label: isSi ? 'නිර්දේශිත' : 'Recommended',
                        count: s.activitiesRecommendedCount,
                        valueColor: CaregiverLonelinessTheme.textPrimary,
                      ),
                      _outcomeKpiTile(
                        label: isSi ? 'වැඩිහිටියා පිළිගත්' : 'Accepted',
                        count: s.activitiesAcceptedCount,
                        valueColor: CaregiverLonelinessTheme.primaryTeal,
                      ),
                      _outcomeKpiTile(
                        label: isSi ? 'සම්පූර්ණ කළ' : 'Completed',
                        count: s.activitiesCompletedCount,
                        valueColor: CaregiverLonelinessTheme.lowRiskFg,
                      ),
                      _outcomeKpiTile(
                        label: isSi ? 'ප්‍රතික්ෂේප කළ' : 'Declined',
                        count: s.activitiesDeclinedCount,
                        valueColor: CaregiverLonelinessTheme.moderateRiskFg,
                      ),
                      _outcomeKpiTile(
                        label: isSi ? 'මඟ හැරුණු' : 'Skipped',
                        count: s.activitiesSkippedCount,
                        valueColor: CaregiverLonelinessTheme.textSecondary,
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
                  Expanded(flex: 6, child: assessmentBox),
                  const SizedBox(width: 14),
                  Expanded(flex: 5, child: activityOutcomeBox),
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

        // C. DAILY CARE INSIGHT (NON-CAUSAL OBSERVATIONAL BANNER)
        Container(
          decoration: BoxDecoration(
            color: CaregiverLonelinessTheme.primaryTealTint,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(
              color: CaregiverLonelinessTheme.primaryTealBorder,
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    width: 4,
                    color: CaregiverLonelinessTheme.primaryTeal,
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 1),
                            child: Icon(
                              LucideIcons.info,
                              size: 16,
                              color: CaregiverLonelinessTheme.primaryTealDark,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              s.narrative(isSinhala: isSi),
                              style: const TextStyle(
                                fontSize: 12.6,
                                fontWeight: FontWeight.w600,
                                color: CaregiverLonelinessTheme.textPrimary,
                                height: 1.48,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        const SizedBox(height: 16),

        // D & E. CAREGIVER DAILY REVIEW FORM & NEXT-DAY CARE PLAN
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: CaregiverLonelinessTheme.surface,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: CaregiverLonelinessTheme.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(
                    LucideIcons.notebookPen,
                    size: 16,
                    color: CaregiverLonelinessTheme.primaryTeal,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    isSi
                        ? 'දෛනික සත්කාර සටහන් සහ හෙට දින සැලැස්ම'
                        : 'Caregiver Daily Review & Next-Day Plan',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: CaregiverLonelinessTheme.textPrimary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _labeledField(
                label: isSi
                    ? 'භාරකරුගේ දෛනික නිරීක්ෂණ සටහන්'
                    : 'Caregiver Daily Review Notes',
                controller: _notesCtrl,
                hint: isSi
                    ? 'අද දවසේ වැඩිහිටියාගේ මනෝභාවය සහ ක්‍රියාකාරකම් පිළිබඳ කෙටි සටහනක්...'
                    : 'Summarize mood observations, participation highlights, or comfort notes...',
                minLines: 2,
                maxLines: 3,
              ),
              const SizedBox(height: 13),
              LayoutBuilder(
                builder: (context, constraints) {
                  final bool wide = constraints.maxWidth >= 680;
                  final followField = _labeledField(
                    label: isSi
                        ? 'යෝජිත පසු විපරම (Suggested Follow-up)'
                        : 'Suggested Follow-up Action',
                    controller: _followUpCtrl,
                    hint: isSi
                        ? 'උදා: හෙට උදෑසන සුහද කතාබහක්...'
                        : 'e.g., Check in tomorrow morning before tea...',
                  );
                  final nextNotesField = _labeledField(
                    label: isSi
                        ? 'හෙට දින සත්කාර සැලසුම් සටහන'
                        : 'Next-Day Care Plan Note',
                    controller: _nextDayNotesCtrl,
                    hint: isSi
                        ? 'හෙට දිනට වැදගත් උපදෙසක්...'
                        : 'e.g., Arrange video call with family after lunch...',
                  );
                  if (wide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: followField),
                        const SizedBox(width: 14),
                        Expanded(child: nextNotesField),
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      followField,
                      const SizedBox(height: 12),
                      nextNotesField,
                    ],
                  );
                },
              ),
              const SizedBox(height: 16),
              const Divider(height: 1, color: CaregiverLonelinessTheme.border),
              const SizedBox(height: 14),
              Text(
                isSi
                    ? 'හෙට දින සත්කාර සැලැස්මට එක් කිරීමට ක්‍රියාකාරකම් තෝරන්න (විකල්ප):'
                    : 'Prepare Next-Day Care Plan Activities (Optional):',
                style: const TextStyle(
                  fontSize: 12.6,
                  fontWeight: FontWeight.w700,
                  color: CaregiverLonelinessTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: widget.hub.catalogue.take(6).map((cat) {
                  final alreadyTomorrow = widget.hub.nextDayScheduledActivities
                      .any((n) => n.catalogActivityId == cat.id);
                  final selected =
                      alreadyTomorrow ||
                      _selectedNextDayCatIds.contains(cat.id);
                  return InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: alreadyTomorrow
                        ? null
                        : () {
                            setState(() {
                              if (selected) {
                                _selectedNextDayCatIds.remove(cat.id);
                              } else {
                                _selectedNextDayCatIds.add(cat.id);
                              }
                            });
                          },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? CaregiverLonelinessTheme.primaryTealTint
                            : CaregiverLonelinessTheme.surface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: selected
                              ? CaregiverLonelinessTheme.primaryTeal
                              : CaregiverLonelinessTheme.border,
                          width: selected ? 1.3 : 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            selected
                                ? LucideIcons.circleCheck
                                : _iconForKey(cat.iconKey),
                            size: 14,
                            color: selected
                                ? CaregiverLonelinessTheme.primaryTeal
                                : CaregiverLonelinessTheme.textSecondary,
                          ),
                          const SizedBox(width: 7),
                          Flexible(
                            child: Text(
                              cat.title(isSinhala: isSi),
                              style: TextStyle(
                                fontSize: 12.1,
                                fontWeight: selected
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                                color: selected
                                    ? CaregiverLonelinessTheme.primaryTealDark
                                    : CaregiverLonelinessTheme.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                runSpacing: 10,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    _selectedNextDayCatIds.isEmpty
                        ? (isSi
                              ? 'හෙට දින සැලැස්මට අලුතින් තේරීම් කර නැත'
                              : 'No new activities selected for tomorrow')
                        : (isSi
                              ? 'හෙට දිනට ක්‍රියාකාරකම් ${_selectedNextDayCatIds.length}ක් තෝරා ඇත'
                              : '${_selectedNextDayCatIds.length} activity item(s) selected for tomorrow'),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: CaregiverLonelinessTheme.textSecondary,
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: _saving
                        ? null
                        : () async {
                            final messenger = ScaffoldMessenger.maybeOf(
                              context,
                            );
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
                      elevation: 0,
                      minimumSize: const Size(0, 42),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 11,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11),
                      ),
                    ),
                    icon: _saving
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(LucideIcons.save, size: 15),
                    label: Text(
                      isSi
                          ? 'දෛනික සාරාංශය සහ හෙට සැලැස්ම සුරකින්න'
                          : 'Save Daily Summary & Next-Day Plan',
                      style: const TextStyle(
                        fontSize: 12.8,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
