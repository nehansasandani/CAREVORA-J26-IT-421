import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../application/loneliness_assessment_service.dart';
import '../../../application/loneliness_intervention_provider.dart';
import '../../../application/loneliness_intervention_service.dart';
import '../../../domain/loneliness_intervention_models.dart';
import 'caregiver_activity_preferences_dialog.dart';
import 'caregiver_daily_loneliness_summary_card.dart';
import 'caregiver_loneliness_theme.dart';

/// Clearly separated Caregiver Activity Management & End-of-Day Care Cycle Hub.
///
/// Appended additively below the existing Selected-Day Detail Card so zero
/// existing Caregiver Loneliness Dashboard monitoring components are altered.
class CaregiverLonelinessInterventionSection extends ConsumerStatefulWidget {
  const CaregiverLonelinessInterventionSection({
    super.key,
    required this.residentId,
    required this.residentName,
    required this.selectedDateKey,
    required this.residentSummary,
    required this.isSinhala,
    this.token,
  });

  final int residentId;
  final String residentName;
  final String selectedDateKey;
  final ResidentLonelinessSummary residentSummary;
  final bool isSinhala;
  final String? token;

  @override
  ConsumerState<CaregiverLonelinessInterventionSection> createState() =>
      _CaregiverLonelinessInterventionSectionState();
}

class _CaregiverLonelinessInterventionSectionState
    extends ConsumerState<CaregiverLonelinessInterventionSection> {
  CaregiverInterventionHubData? _hub;
  bool _loading = true;
  int _activeTab = 0; // 0 = Recommendations, 1 = Scheduled & Feedback, 2 = End-of-Day Summary
  int _lastRevision = -1;

  @override
  void initState() {
    super.initState();
    _loadHub();
  }

  @override
  void didUpdateWidget(
    covariant CaregiverLonelinessInterventionSection oldWidget,
  ) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.residentId != widget.residentId ||
        oldWidget.selectedDateKey != widget.selectedDateKey ||
        oldWidget.residentSummary != widget.residentSummary) {
      _loadHub();
    }
  }

  Future<void> _loadHub() async {
    if (mounted) setState(() => _loading = true);
    final data = await LonelinessInterventionService.fetchCaregiverHub(
      residentId: widget.residentId,
      dateKey: widget.selectedDateKey,
      preloadedSummary: widget.residentSummary,
      token: widget.token,
    );
    if (mounted) {
      setState(() {
        _hub = data;
        _loading = false;
      });
    }
  }

  void _notifyAndReload() {
    ref.read(lonelinessInterventionRevisionProvider).bump();
    _loadHub();
  }

  @override
  Widget build(BuildContext context) {
    final rev = ref.watch(lonelinessInterventionRevisionProvider).revision;
    if (_lastRevision != -1 && rev != _lastRevision && !_loading) {
      _lastRevision = rev;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadHub();
      });
    } else {
      _lastRevision = rev;
    }

    final isSi = widget.isSinhala;
    final hub = _hub;

    return Container(
      decoration: BoxDecoration(
        color: CaregiverLonelinessTheme.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: CaregiverLonelinessTheme.primaryTealBorder,
          width: 1.3,
        ),
        boxShadow: [
          BoxShadow(
            color: CaregiverLonelinessTheme.primaryTeal.withValues(alpha: 0.05),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(21),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1. SECTION HEADER
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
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
                  bottom: BorderSide(color: CaregiverLonelinessTheme.border),
                ),
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final bool isWide = constraints.maxWidth >= 820;
                  final titleBlock = Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: CaregiverLonelinessTheme.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: CaregiverLonelinessTheme.primaryTealBorder,
                          ),
                        ),
                        child: const Icon(
                          LucideIcons.sparkles,
                          size: 20,
                          color: CaregiverLonelinessTheme.primaryTeal,
                        ),
                      ),
                      const SizedBox(width: 13),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isSi
                                  ? 'පුද්ගලීකරණය කළ ක්‍රියාකාරකම් සහ දෛනික සත්කාර කළමනාකරණය'
                                  : 'Personalized Activity Management & Daily Care Cycle',
                              style: const TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w800,
                                color: CaregiverLonelinessTheme.textPrimary,
                                letterSpacing: -0.2,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              isSi
                                  ? '${widget.residentName} • ${widget.selectedDateKey} — නිර්දේශ අනුමත කිරීම, සහභාගීත්වය සහ දවසේ සාරාංශය (තනිකම ලකුණුවලින් ස්වාධීනව)'
                                  : '${widget.residentName} • ${widget.selectedDateKey} — Approve activities, track outcomes & feedback, and review End-of-Day care summary',
                              style: const TextStyle(
                                fontSize: 12,
                                color: CaregiverLonelinessTheme.textSecondary,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );

                  final actions = Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: hub == null
                            ? null
                            : () => showCaregiverActivityPreferencesDialog(
                                context: context,
                                residentId: widget.residentId,
                                residentName: widget.residentName,
                                catalogue: hub.catalogue,
                                existingPreferences: hub.preferences,
                                isSinhala: isSi,
                                token: widget.token,
                                onSaved: _notifyAndReload,
                              ),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: CaregiverLonelinessTheme.primaryTeal,
                          side: const BorderSide(
                            color: CaregiverLonelinessTheme.primaryTealBorder,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                        icon: const Icon(LucideIcons.heart, size: 14),
                        label: Text(
                          isSi
                              ? 'රුචිකත්වයන් (${hub?.preferences.length ?? 0})'
                              : 'Preferences (${hub?.preferences.length ?? 0})',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: hub == null
                            ? null
                            : () => showCaregiverManualScheduleDialog(
                                context: context,
                                residentId: widget.residentId,
                                selectedDateKey: widget.selectedDateKey,
                                catalogue: hub.catalogue,
                                isSinhala: isSi,
                                token: widget.token,
                                onScheduled: _notifyAndReload,
                              ),
                        style: FilledButton.styleFrom(
                          backgroundColor: CaregiverLonelinessTheme.primaryTeal,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                        icon: const Icon(LucideIcons.calendarPlus, size: 14),
                        label: Text(
                          isSi ? 'ක්‍රියාකාරකමක් පවරන්න' : 'Assign Activity',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  );

                  if (isWide) {
                    return Row(
                      children: [
                        Expanded(child: titleBlock),
                        const SizedBox(width: 14),
                        actions,
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [titleBlock, const SizedBox(height: 12), actions],
                  );
                },
              ),
            ),

            // 2. THREE SUB-SECTION TABS
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 16, 22, 0),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _buildTabButton(
                    index: 0,
                    icon: LucideIcons.lightbulb,
                    label: isSi
                        ? 'නිර්දේශිත ක්‍රියාකාරකම් (${hub?.recommendations.length ?? 0})'
                        : 'Recommendations (${hub?.recommendations.length ?? 0})',
                  ),
                  _buildTabButton(
                    index: 1,
                    icon: LucideIcons.calendarCheck,
                    label: isSi
                        ? 'කාලසටහන් සහ ප්‍රතිචාර (${hub?.scheduledActivities.length ?? 0})'
                        : 'Scheduled & Feedback (${hub?.scheduledActivities.length ?? 0})',
                  ),
                  _buildTabButton(
                    index: 2,
                    icon: LucideIcons.fileCheck2,
                    label: isSi
                        ? 'දවසේ සාරාංශය සහ හෙට සැලැස්ම'
                        : 'End-of-Day Summary & Next-Day Plan',
                  ),
                ],
              ),
            ),

            // 3. BODY CONTENT
            Padding(
              padding: const EdgeInsets.all(22),
              child: _loading || hub == null
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: 28),
                      child: Center(
                        child: CircularProgressIndicator(
                          color: CaregiverLonelinessTheme.primaryTeal,
                        ),
                      ),
                    )
                  : _activeTab == 0
                  ? _buildRecommendationsTab(hub, isSi)
                  : (_activeTab == 1
                        ? _buildScheduledTab(hub, isSi)
                        : CaregiverDailyLonelinessSummaryCard(
                            hub: hub,
                            isSinhala: isSi,
                            token: widget.token,
                            onSaved: _notifyAndReload,
                          )),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTabButton({
    required int index,
    required IconData icon,
    required String label,
  }) {
    final selected = _activeTab == index;
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: () => setState(() => _activeTab = index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8.5),
        decoration: BoxDecoration(
          color: selected
              ? CaregiverLonelinessTheme.primaryTeal
              : CaregiverLonelinessTheme.surfaceSubtle,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected
                ? CaregiverLonelinessTheme.primaryTealDark
                : CaregiverLonelinessTheme.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: selected
                  ? Colors.white
                  : CaregiverLonelinessTheme.primaryTeal,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: selected
                      ? Colors.white
                      : CaregiverLonelinessTheme.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRecommendationsTab(CaregiverInterventionHubData hub, bool isSi) {
    if (!hub.isReady || hub.recommendations.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: CaregiverLonelinessTheme.surfaceSubtle,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: CaregiverLonelinessTheme.border),
        ),
        child: Row(
          children: [
            const Icon(
              LucideIcons.info,
              size: 20,
              color: CaregiverLonelinessTheme.primaryTeal,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                hub.readinessMessage(isSinhala: isSi),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: CaregiverLonelinessTheme.textBody,
                  height: 1.45,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (int i = 0; i < hub.recommendations.length; i++) ...[
          if (i > 0) const SizedBox(height: 12),
          _buildRecommendationCard(hub.recommendations[i], isSi),
        ],
      ],
    );
  }

  Widget _buildRecommendationCard(
    CaregiverActivityRecommendationItem rec,
    bool isSi,
  ) {
    final bool isPrompt = rec.priority == 'PROMPT_ATTENTION';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: rec.isApproved
            ? CaregiverLonelinessTheme.surfaceSubtle
            : CaregiverLonelinessTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isPrompt
              ? CaregiverLonelinessTheme.highRiskBorder
              : CaregiverLonelinessTheme.primaryTealBorder,
          width: 1.2,
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final bool wide = constraints.maxWidth >= 700;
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
                      vertical: 3.5,
                    ),
                    decoration: BoxDecoration(
                      color: isPrompt
                          ? CaregiverLonelinessTheme.highRiskBg
                          : CaregiverLonelinessTheme.primaryTealTint,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      isPrompt
                          ? (isSi
                                ? 'කඩිනම් සත්කාර අවධානය'
                                : 'Prompt Caregiver Attention')
                          : rec.domain.caregiverLabel(isSinhala: isSi),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: isPrompt
                            ? CaregiverLonelinessTheme.highRiskFg
                            : CaregiverLonelinessTheme.primaryTealDark,
                      ),
                    ),
                  ),
                  Text(
                    '• ${rec.defaultDurationMinutes} min',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: CaregiverLonelinessTheme.textSecondary,
                    ),
                  ),
                  if (rec.preferenceAlignment == 'ENJOYS')
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3.5,
                      ),
                      decoration: BoxDecoration(
                        color: CaregiverLonelinessTheme.lowRiskBg,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        isSi
                            ? 'වැඩිහිටියා කැමති ක්‍රියාකාරකමකි'
                            : 'Matches Resident Preference',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: CaregiverLonelinessTheme.lowRiskFg,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                rec.title(isSinhala: isSi),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: CaregiverLonelinessTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              // Explainable "Why recommended" box (Caregiver-only)
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: CaregiverLonelinessTheme.primaryTealTint.withValues(
                    alpha: 0.65,
                  ),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      LucideIcons.sparkles,
                      size: 14,
                      color: CaregiverLonelinessTheme.primaryTeal,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        rec.rationale(isSinhala: isSi),
                        style: const TextStyle(
                          fontSize: 12.2,
                          fontWeight: FontWeight.w600,
                          color: CaregiverLonelinessTheme.textPrimary,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Text(
                rec.guidance(isSinhala: isSi),
                style: const TextStyle(
                  fontSize: 12,
                  color: CaregiverLonelinessTheme.textSecondary,
                  height: 1.38,
                ),
              ),
            ],
          );

          final cta = rec.isApproved
              ? Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: CaregiverLonelinessTheme.lowRiskBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: CaregiverLonelinessTheme.lowRiskBorder,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        LucideIcons.circleCheck,
                        size: 15,
                        color: CaregiverLonelinessTheme.lowRiskFg,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          isSi ? 'අනුමත කර යවා ඇත' : 'Approved for Resident',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: CaregiverLonelinessTheme.lowRiskFg,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              : FilledButton.icon(
                  onPressed: () async {
                    final slot = LonelinessTimeSlotX.fromApi(
                      rec.sourceTimeSlot,
                    );
                    await LonelinessInterventionService.caregiverScheduleActivity(
                      residentId: widget.residentId,
                      recommendationId: rec.id,
                      catalogActivityId: rec.catalogActivityId,
                      scheduledDate: widget.selectedDateKey,
                      timeSlot: slot,
                      plannedDurationMinutes: rec.defaultDurationMinutes,
                      elderFriendlyNote: isSi
                          ? rec.elderInvitationSi
                          : rec.elderInvitationEn,
                      token: widget.token,
                    );
                    _notifyAndReload();
                    if (mounted) {
                      setState(() => _activeTab = 1);
                    }
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: CaregiverLonelinessTheme.primaryTeal,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 15,
                      vertical: 11,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(LucideIcons.send, size: 14),
                  label: Text(
                    isSi ? 'වැඩිහිටියාට අනුමත කරන්න' : 'Approve for Resident',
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

  Widget _buildScheduledTab(CaregiverInterventionHubData hub, bool isSi) {
    if (hub.scheduledActivities.isEmpty &&
        hub.nextDayScheduledActivities.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: CaregiverLonelinessTheme.surfaceSubtle,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: CaregiverLonelinessTheme.border),
        ),
        child: Text(
          isSi
              ? 'මෙම දිනය සඳහා තවම ක්‍රියාකාරකම් අනුමත කර හෝ පවරා නොමැත. නිර්දේශිත එකක් අනුමත කරන්න හෝ "ක්‍රියාකාරකමක් පවරන්න" ඔබන්න.'
              : 'No activities approved or scheduled for this date yet. Approve a recommendation or click "Assign Activity".',
          style: const TextStyle(
            fontSize: 13,
            color: CaregiverLonelinessTheme.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (int i = 0; i < hub.scheduledActivities.length; i++) ...[
          if (i > 0) const SizedBox(height: 12),
          _buildScheduledItemTile(hub.scheduledActivities[i], isSi),
        ],
        if (hub.nextDayScheduledActivities.isNotEmpty) ...[
          const SizedBox(height: 18),
          Text(
            isSi
                ? 'හෙට දින සත්කාර සැලැස්ම (${hub.nextDayScheduledActivities.length})'
                : 'Queued Next-Day Care Plan (${hub.nextDayScheduledActivities.length})',
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: CaregiverLonelinessTheme.primaryTealDark,
            ),
          ),
          const SizedBox(height: 8),
          for (int i = 0; i < hub.nextDayScheduledActivities.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            _buildScheduledItemTile(hub.nextDayScheduledActivities[i], isSi),
          ],
        ],
      ],
    );
  }

  Widget _buildScheduledItemTile(
    CaregiverScheduledActivityItem item,
    bool isSi,
  ) {
    final String elderChoiceLabel = item.elderChoiceStatus == 'ACCEPTED'
        ? (isSi ? 'වැඩිහිටියා පිළිගත්තා' : 'Elder Accepted')
        : (item.isDeclinedByElder
              ? (isSi ? 'වැඩිහිටියා ප්‍රතික්ෂේප කළා' : 'Elder Declined')
              : (isSi
                    ? 'වැඩිහිටියාගේ කැමැත්ත අපේක්ෂිතයි'
                    : 'Awaiting Elder Choice'));

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: CaregiverLonelinessTheme.surface,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: CaregiverLonelinessTheme.primaryTealBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: CaregiverLonelinessTheme.primaryTealTint,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${item.timeSlot.label(isSinhala: isSi)}${item.plannedTimeLabel != null ? ' • ${item.plannedTimeLabel}' : ''} • ${item.plannedDurationMinutes} min',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: CaregiverLonelinessTheme.primaryTealDark,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: item.isCompleted
                      ? CaregiverLonelinessTheme.lowRiskBg
                      : (item.isSkipped || item.isDeclinedByElder
                            ? CaregiverLonelinessTheme.moderateRiskBg
                            : CaregiverLonelinessTheme.surfaceSubtle),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${item.activityStatus} • $elderChoiceLabel',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: item.isCompleted
                        ? CaregiverLonelinessTheme.lowRiskFg
                        : (item.isSkipped || item.isDeclinedByElder
                              ? CaregiverLonelinessTheme.moderateRiskFg
                              : CaregiverLonelinessTheme.textSecondary),
                  ),
                ),
              ),
              if (item.elderFeedbackOption != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: CaregiverLonelinessTheme.softSage,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${isSi ? 'ප්‍රතිචාරය: ' : 'Feedback: '}${item.elderFeedbackOption!.label(isSinhala: isSi)}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: CaregiverLonelinessTheme.primaryTealDark,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            item.title(isSinhala: isSi),
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
              color: CaregiverLonelinessTheme.textPrimary,
            ),
          ),
          if (item.completedAt != null || item.skippedReason != null) ...[
            const SizedBox(height: 5),
            Text(
              item.isCompleted
                  ? (isSi
                        ? 'සම්පූර්ණ කළ වේලාව: ${formatLonelinessClockTime(item.completedAt, isSinhala: true)} • කාලය: මිනිත්තු ${item.actualDurationMinutes ?? item.plannedDurationMinutes}'
                        : 'Completed at: ${formatLonelinessClockTime(item.completedAt, isSinhala: false)} • Actual Duration: ${item.actualDurationMinutes ?? item.plannedDurationMinutes} min (${item.participationLevel ?? 'FULL'})')
                  : '${isSi ? 'මඟ හැරීමට හේතුව: ' : 'Skipped Reason: '}${item.skippedReason?.label(isSinhala: isSi) ?? ''}',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: CaregiverLonelinessTheme.textBody,
              ),
            ),
          ],
          if (item.caregiverObservations != null &&
              item.caregiverObservations!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              '${isSi ? 'නිරීක්ෂණය: ' : 'Observation: '}${item.caregiverObservations}',
              style: const TextStyle(
                fontSize: 12,
                color: CaregiverLonelinessTheme.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => showCaregiverRecordOutcomeDialog(
                  context: context,
                  residentId: widget.residentId,
                  activity: item,
                  initialMarkSkipped: false,
                  isSinhala: isSi,
                  token: widget.token,
                  onRecorded: _notifyAndReload,
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: CaregiverLonelinessTheme.primaryTeal,
                  side: const BorderSide(
                    color: CaregiverLonelinessTheme.primaryTealBorder,
                  ),
                ),
                icon: const Icon(LucideIcons.circleCheck, size: 14),
                label: Text(
                  isSi ? 'සම්පූර්ණ කිරීම / ප්‍රතිචාර' : 'Record Completion',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: () => showCaregiverRecordOutcomeDialog(
                  context: context,
                  residentId: widget.residentId,
                  activity: item,
                  initialMarkSkipped: true,
                  isSinhala: isSi,
                  token: widget.token,
                  onRecorded: _notifyAndReload,
                ),
                style: TextButton.styleFrom(
                  foregroundColor: CaregiverLonelinessTheme.textSecondary,
                ),
                icon: const Icon(LucideIcons.skipForward, size: 14),
                label: Text(
                  isSi ? 'මඟ හැරුණු බව සටහන් කරන්න' : 'Record Skipped',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
