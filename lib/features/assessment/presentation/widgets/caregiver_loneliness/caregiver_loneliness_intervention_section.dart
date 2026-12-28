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
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: CaregiverLonelinessTheme.border, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: CaregiverLonelinessTheme.textPrimary.withValues(alpha: 0.04),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(19),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1. HEADER
            _buildHeader(hub, isSi),

            // 2. SEGMENTED TAB BAR
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: _buildSegmentedTabBar(hub, isSi),
            ),

            // 3. BODY CONTENT
            Padding(
              padding: const EdgeInsets.all(20),
              child: _loading || hub == null
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: 36),
                      child: Center(
                        child: CircularProgressIndicator(
                          strokeWidth: 2.6,
                          color: CaregiverLonelinessTheme.primaryTeal,
                        ),
                      ),
                    )
                  : AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      switchInCurve: Curves.easeOut,
                      switchOutCurve: Curves.easeIn,
                      child: KeyedSubtree(
                        key: ValueKey<String>(
                          'tab_${_activeTab}_${widget.residentId}_${widget.selectedDateKey}',
                        ),
                        child: _activeTab == 0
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
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(CaregiverInterventionHubData? hub, bool isSi) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      decoration: const BoxDecoration(
        color: CaregiverLonelinessTheme.surfaceSubtle,
        border: Border(
          bottom: BorderSide(color: CaregiverLonelinessTheme.border),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final bool isWide = constraints.maxWidth >= 820;

          final titleBlock = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: CaregiverLonelinessTheme.primaryTealTint,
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
              const SizedBox(width: 14),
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
                        letterSpacing: -0.25,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _metaChip(
                          icon: LucideIcons.calendar,
                          label:
                              '${widget.residentName} • ${widget.selectedDateKey}',
                        ),
                        Text(
                          isSi
                              ? 'නිර්දේශ අනුමත කිරීම, ප්‍රතිචාර සහ දෛනික සාරාංශය'
                              : 'Approve activities, track outcomes & review daily summary',
                          style: const TextStyle(
                            fontSize: 12.2,
                            color: CaregiverLonelinessTheme.textSecondary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          );

          final actions = Wrap(
            spacing: 10,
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
                  backgroundColor: CaregiverLonelinessTheme.surface,
                  foregroundColor: CaregiverLonelinessTheme.textPrimary,
                  minimumSize: const Size(0, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  side: const BorderSide(
                    color: CaregiverLonelinessTheme.primaryTealBorder,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11),
                  ),
                ),
                icon: const Icon(
                  LucideIcons.slidersHorizontal,
                  size: 14,
                  color: CaregiverLonelinessTheme.primaryTeal,
                ),
                label: Text(
                  isSi
                      ? 'රුචිකත්වයන් (${hub?.preferences.length ?? 0})'
                      : 'Preferences (${hub?.preferences.length ?? 0})',
                  style: const TextStyle(
                    fontSize: 12.5,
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
                  elevation: 0,
                  minimumSize: const Size(0, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 15),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11),
                  ),
                ),
                icon: const Icon(LucideIcons.calendarPlus, size: 15),
                label: Text(
                  isSi ? 'ක්‍රියාකාරකමක් පවරන්න' : 'Assign Activity',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          );

          if (isWide) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: titleBlock),
                const SizedBox(width: 16),
                actions,
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [titleBlock, const SizedBox(height: 14), actions],
          );
        },
      ),
    );
  }

  Widget _metaChip({required IconData icon, required String label}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8.5, vertical: 3),
      decoration: BoxDecoration(
        color: CaregiverLonelinessTheme.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: CaregiverLonelinessTheme.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11.5, color: CaregiverLonelinessTheme.primaryTeal),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: CaregiverLonelinessTheme.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSegmentedTabBar(CaregiverInterventionHubData? hub, bool isSi) {
    final tabs = [
      (
        index: 0,
        icon: LucideIcons.lightbulb,
        label: isSi
            ? 'නිර්දේශිත ක්‍රියාකාරකම් (${hub?.recommendations.length ?? 0})'
            : 'Recommendations (${hub?.recommendations.length ?? 0})',
      ),
      (
        index: 1,
        icon: LucideIcons.calendarCheck,
        label: isSi
            ? 'කාලසටහන් සහ ප්‍රතිචාර (${hub?.scheduledActivities.length ?? 0})'
            : 'Scheduled & Feedback (${hub?.scheduledActivities.length ?? 0})',
      ),
      (
        index: 2,
        icon: LucideIcons.fileCheck2,
        label: isSi
            ? 'දවසේ සාරාංශය සහ හෙට සැලැස්ම'
            : 'End-of-Day Summary & Next-Day Plan',
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: CaregiverLonelinessTheme.primaryTealTint,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: CaregiverLonelinessTheme.border),
      ),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: tabs
            .map(
              (t) =>
                  _buildTabButton(index: t.index, icon: t.icon, label: t.label),
            )
            .toList(),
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
      borderRadius: BorderRadius.circular(10),
      onTap: () => setState(() => _activeTab = index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
        decoration: BoxDecoration(
          color: selected
              ? CaregiverLonelinessTheme.surface
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected
                ? CaregiverLonelinessTheme.primaryTealBorder
                : Colors.transparent,
          ),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: CaregiverLonelinessTheme.primaryTeal.withValues(
                      alpha: 0.08,
                    ),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : const [],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14.5,
              color: selected
                  ? CaregiverLonelinessTheme.primaryTeal
                  : CaregiverLonelinessTheme.textSecondary,
            ),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.6,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected
                      ? CaregiverLonelinessTheme.textPrimary
                      : CaregiverLonelinessTheme.textBody,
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
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: CaregiverLonelinessTheme.border),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: CaregiverLonelinessTheme.primaryTealTint,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                LucideIcons.info,
                size: 17,
                color: CaregiverLonelinessTheme.primaryTeal,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                hub.readinessMessage(isSinhala: isSi),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: CaregiverLonelinessTheme.textBody,
                  height: 1.48,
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
    final Color accentColor = isPrompt
        ? CaregiverLonelinessTheme.highRiskFg
        : (rec.isApproved
              ? CaregiverLonelinessTheme.lowRiskFg
              : CaregiverLonelinessTheme.primaryTeal);

    return _InteractiveRecommendationCard(
      accentColor: accentColor,
      isApproved: rec.isApproved,
      child: Padding(
        padding: const EdgeInsets.all(16),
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
                    _statusBadge(
                      icon: isPrompt
                          ? LucideIcons.triangleAlert
                          : _iconForKey(rec.iconKey),
                      label: isPrompt
                          ? (isSi
                                ? 'කඩිනම් සත්කාර අවධානය'
                                : 'Prompt Caregiver Attention')
                          : rec.domain.caregiverLabel(isSinhala: isSi),
                      fg: isPrompt
                          ? CaregiverLonelinessTheme.highRiskFg
                          : CaregiverLonelinessTheme.primaryTealDark,
                      bg: isPrompt
                          ? CaregiverLonelinessTheme.highRiskBg
                          : CaregiverLonelinessTheme.primaryTealTint,
                    ),
                    _statusBadge(
                      icon: LucideIcons.clock,
                      label: '${rec.defaultDurationMinutes} min',
                      fg: CaregiverLonelinessTheme.textBody,
                      bg: CaregiverLonelinessTheme.surfaceSubtle,
                      borderColor: CaregiverLonelinessTheme.border,
                    ),
                    if (rec.preferenceAlignment == 'ENJOYS')
                      _statusBadge(
                        icon: LucideIcons.heart,
                        label: isSi
                            ? 'වැඩිහිටියා කැමති ක්‍රියාකාරකමකි'
                            : 'Matches Resident Preference',
                        fg: CaregiverLonelinessTheme.lowRiskFg,
                        bg: CaregiverLonelinessTheme.lowRiskBg,
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  rec.title(isSinhala: isSi),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: CaregiverLonelinessTheme.textPrimary,
                    letterSpacing: -0.15,
                  ),
                ),
                const SizedBox(height: 8),
                // Explainable "Why recommended" box (Caregiver-only)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: CaregiverLonelinessTheme.surfaceSubtle,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: CaregiverLonelinessTheme.border),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 1.5),
                        child: Icon(
                          LucideIcons.sparkles,
                          size: 13.5,
                          color: CaregiverLonelinessTheme.primaryTeal,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          rec.rationale(isSinhala: isSi),
                          style: const TextStyle(
                            fontSize: 12.2,
                            fontWeight: FontWeight.w600,
                            color: CaregiverLonelinessTheme.textPrimary,
                            height: 1.42,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 7),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Icon(
                        LucideIcons.clipboardList,
                        size: 13,
                        color: CaregiverLonelinessTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        rec.guidance(isSinhala: isSi),
                        style: const TextStyle(
                          fontSize: 12,
                          color: CaregiverLonelinessTheme.textSecondary,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            );

            final cta = rec.isApproved
                ? Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: CaregiverLonelinessTheme.lowRiskBg,
                      borderRadius: BorderRadius.circular(11),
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
                      elevation: 0,
                      minimumSize: const Size(0, 42),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 11,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11),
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
                  const SizedBox(width: 18),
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
      ),
    );
  }

  Widget _buildScheduledTab(CaregiverInterventionHubData hub, bool isSi) {
    if (hub.scheduledActivities.isEmpty &&
        hub.nextDayScheduledActivities.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: CaregiverLonelinessTheme.surfaceSubtle,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: CaregiverLonelinessTheme.border),
        ),
        child: Row(
          children: [
            const Icon(
              LucideIcons.calendarClock,
              size: 19,
              color: CaregiverLonelinessTheme.primaryTeal,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                isSi
                    ? 'මෙම දිනය සඳහා තවම ක්‍රියාකාරකම් අනුමත කර හෝ පවරා නොමැත. නිර්දේශිත එකක් අනුමත කරන්න හෝ "ක්‍රියාකාරකමක් පවරන්න" ඔබන්න.'
                    : 'No activities approved or scheduled for this date yet. Approve a recommendation or click "Assign Activity".',
                style: const TextStyle(
                  fontSize: 13,
                  color: CaregiverLonelinessTheme.textBody,
                  fontWeight: FontWeight.w600,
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
        for (int i = 0; i < hub.scheduledActivities.length; i++) ...[
          if (i > 0) const SizedBox(height: 12),
          _buildScheduledItemTile(hub.scheduledActivities[i], isSi),
        ],
        if (hub.nextDayScheduledActivities.isNotEmpty) ...[
          const SizedBox(height: 20),
          Row(
            children: [
              const Icon(
                LucideIcons.calendarArrowUp,
                size: 16,
                color: CaregiverLonelinessTheme.primaryTeal,
              ),
              const SizedBox(width: 8),
              Text(
                isSi
                    ? 'හෙට දින සත්කාර සැලැස්ම (${hub.nextDayScheduledActivities.length})'
                    : 'Queued Next-Day Care Plan (${hub.nextDayScheduledActivities.length})',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: CaregiverLonelinessTheme.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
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

    final Color statusFg = item.isCompleted
        ? CaregiverLonelinessTheme.lowRiskFg
        : (item.isSkipped || item.isDeclinedByElder
              ? CaregiverLonelinessTheme.moderateRiskFg
              : CaregiverLonelinessTheme.primaryTealDark);
    final Color statusBg = item.isCompleted
        ? CaregiverLonelinessTheme.lowRiskBg
        : (item.isSkipped || item.isDeclinedByElder
              ? CaregiverLonelinessTheme.moderateRiskBg
              : CaregiverLonelinessTheme.primaryTealTint);
    final IconData statusIcon = item.isCompleted
        ? LucideIcons.circleCheck
        : (item.isSkipped || item.isDeclinedByElder
              ? LucideIcons.clockAlert
              : LucideIcons.clock);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: CaregiverLonelinessTheme.surface,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: item.isCompleted
              ? CaregiverLonelinessTheme.lowRiskBorder
              : CaregiverLonelinessTheme.border,
          width: 1.15,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _statusBadge(
                icon: LucideIcons.clock,
                label:
                    '${item.timeSlot.label(isSinhala: isSi)}${item.plannedTimeLabel != null ? ' • ${item.plannedTimeLabel}' : ''} • ${item.plannedDurationMinutes} min',
                fg: CaregiverLonelinessTheme.primaryTealDark,
                bg: CaregiverLonelinessTheme.primaryTealTint,
              ),
              _statusBadge(
                icon: statusIcon,
                label: '${item.activityStatus} • $elderChoiceLabel',
                fg: statusFg,
                bg: statusBg,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: CaregiverLonelinessTheme.surfaceSubtle,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: CaregiverLonelinessTheme.border),
                ),
                child: Icon(
                  _iconForKey(item.iconKey),
                  size: 16,
                  color: CaregiverLonelinessTheme.primaryTeal,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  item.title(isSinhala: isSi),
                  style: const TextStyle(
                    fontSize: 14.8,
                    fontWeight: FontWeight.w800,
                    color: CaregiverLonelinessTheme.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          if (item.completedAt != null || item.skippedReason != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
              decoration: BoxDecoration(
                color: CaregiverLonelinessTheme.surfaceSubtle,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: CaregiverLonelinessTheme.border),
              ),
              child: Row(
                children: [
                  Icon(
                    item.isCompleted ? LucideIcons.timer : LucideIcons.info,
                    size: 13.5,
                    color: CaregiverLonelinessTheme.textSecondary,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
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
                  ),
                ],
              ),
            ),
          ],
          if (item.elderFeedbackOption != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
              decoration: BoxDecoration(
                color: CaregiverLonelinessTheme.primaryTealTint,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: CaregiverLonelinessTheme.primaryTealBorder,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    LucideIcons.messageSquareHeart,
                    size: 14,
                    color: CaregiverLonelinessTheme.primaryTeal,
                  ),
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      '${isSi ? 'ප්‍රතිචාරය: ' : 'Feedback: '}${item.elderFeedbackOption!.label(isSinhala: isSi)}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: CaregiverLonelinessTheme.primaryTealDark,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (item.caregiverObservations != null &&
              item.caregiverObservations!.isNotEmpty) ...[
            const SizedBox(height: 7),
            Text(
              '${isSi ? 'නිරීක්ෂණය: ' : 'Observation: '}${item.caregiverObservations}',
              style: const TextStyle(
                fontSize: 12,
                color: CaregiverLonelinessTheme.textSecondary,
                height: 1.4,
              ),
            ),
          ],
          const SizedBox(height: 12),
          const Divider(height: 1, color: CaregiverLonelinessTheme.border),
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
                  backgroundColor: CaregiverLonelinessTheme.surface,
                  foregroundColor: CaregiverLonelinessTheme.primaryTealDark,
                  minimumSize: const Size(0, 38),
                  padding: const EdgeInsets.symmetric(horizontal: 13),
                  side: const BorderSide(
                    color: CaregiverLonelinessTheme.primaryTealBorder,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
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
                  minimumSize: const Size(0, 38),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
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

  Widget _statusBadge({
    required IconData icon,
    required String label,
    required Color fg,
    required Color bg,
    Color? borderColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9.5, vertical: 4.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: borderColor != null ? Border.all(color: borderColor) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: fg),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.2,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InteractiveRecommendationCard extends StatefulWidget {
  const _InteractiveRecommendationCard({
    required this.accentColor,
    required this.isApproved,
    required this.child,
  });

  final Color accentColor;
  final bool isApproved;
  final Widget child;

  @override
  State<_InteractiveRecommendationCard> createState() =>
      _InteractiveRecommendationCardState();
}

class _InteractiveRecommendationCardState
    extends State<_InteractiveRecommendationCard>
    with SingleTickerProviderStateMixin {
  bool _hovered = false;
  bool _pressed = false;
  late final AnimationController _pulseController;
  late final Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    );
    _pulseAnimation = CurvedAnimation(
      parent: _pulseController,
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  void _triggerClickPulse() {
    _pulseController.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final Color accent = widget.accentColor;
    final Color baseSurface = widget.isApproved
        ? const Color(0xFFFCFEFD)
        : CaregiverLonelinessTheme.surface;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: AnimatedBuilder(
        animation: _pulseAnimation,
        builder: (context, child) {
          final double pulse = (1.0 - (_pulseAnimation.value - 0.5).abs() * 2.0)
              .clamp(0.0, 1.0);
          final double activeGlow = _pulseController.isAnimating ? pulse : 0.0;
          final bool elevated = _hovered || _pressed || activeGlow > 0.05;

          final double borderWidth =
              1.6 + (_hovered ? 0.45 : 0.0) + (activeGlow * 0.6);
          final Color borderColor = Color.lerp(
            accent.withValues(alpha: 0.85),
            accent,
            (elevated ? 1.0 : 0.0).clamp(0.0, 1.0),
          )!;
          final Color bgColor = Color.lerp(
            baseSurface,
            accent.withValues(alpha: 0.045),
            _pressed ? 1.0 : (_hovered ? 0.45 : activeGlow * 0.7),
          )!;

          return AnimatedScale(
            scale: _pressed ? 0.99 : (_hovered ? 1.004 : 1.0),
            duration: const Duration(milliseconds: 140),
            curve: Curves.easeOutCubic,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: borderColor, width: borderWidth),
                boxShadow: [
                  BoxShadow(
                    color: accent.withValues(
                      alpha:
                          0.06 + (_hovered ? 0.08 : 0.0) + (activeGlow * 0.12),
                    ),
                    blurRadius: 8 + (_hovered ? 10 : 0) + (activeGlow * 12),
                    spreadRadius: activeGlow * 1.5,
                    offset: Offset(0, _pressed ? 2 : (_hovered ? 5 : 2)),
                  ),
                ],
              ),
              child: child,
            ),
          );
        },
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: _triggerClickPulse,
            onHighlightChanged: (value) {
              if (_pressed != value) {
                setState(() => _pressed = value);
              }
            },
            borderRadius: BorderRadius.circular(14),
            splashColor: accent.withValues(alpha: 0.12),
            highlightColor: accent.withValues(alpha: 0.05),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
