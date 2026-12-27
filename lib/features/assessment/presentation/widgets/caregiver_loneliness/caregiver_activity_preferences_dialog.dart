import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../application/loneliness_assessment_service.dart';
import '../../../application/loneliness_intervention_service.dart';
import '../../../domain/loneliness_intervention_models.dart';
import 'caregiver_loneliness_theme.dart';

/// Modal dialog allowing caregivers to review and record explicit resident
/// activity preferences without inventing or assuming preferences.
Future<void> showCaregiverActivityPreferencesDialog({
  required BuildContext context,
  required int residentId,
  required String residentName,
  required List<CaregiverActivityCatalogItem> catalogue,
  required List<ResidentActivityPreferenceItem> existingPreferences,
  required bool isSinhala,
  required String? token,
  required VoidCallback onSaved,
}) async {
  final Map<int, ActivityPreferenceLevel> selectedLevels = {
    for (final p in existingPreferences) p.catalogActivityId: p.preferenceLevel,
  };

  await showDialog<void>(
    context: context,
    builder: (dialogContext) {
      bool saving = false;
      return StatefulBuilder(
        builder: (ctx, setDialogState) {
          return Dialog(
            backgroundColor: CaregiverLonelinessTheme.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720, maxHeight: 680),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.fromLTRB(20, 16, 14, 16),
                    decoration: const BoxDecoration(
                      color: CaregiverLonelinessTheme.primaryTealTint,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(20),
                      ),
                      border: Border(
                        bottom: BorderSide(
                          color: CaregiverLonelinessTheme.border,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          LucideIcons.heart,
                          size: 20,
                          color: CaregiverLonelinessTheme.primaryTeal,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isSinhala
                                    ? 'වැඩිහිටියාගේ ක්‍රියාකාරකම් රුචිකත්වයන් — $residentName'
                                    : 'Resident Activity Preferences — $residentName',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: CaregiverLonelinessTheme.textPrimary,
                                ),
                              ),
                              Text(
                                isSinhala
                                    ? 'වැඩිහිටියා ප්‍රකාශ කළ හෝ නිරීක්ෂණය කළ සැබෑ කැමැත්ත පමණක් සටහන් කරන්න'
                                    : 'Record only explicitly observed or resident-stated preferences',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: CaregiverLonelinessTheme.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(dialogContext).pop(),
                          icon: const Icon(LucideIcons.x, size: 18),
                        ),
                      ],
                    ),
                  ),
                  Flexible(
                    child: ListView.separated(
                      padding: const EdgeInsets.all(18),
                      itemCount: catalogue.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (_, idx) {
                        final item = catalogue[idx];
                        final current = selectedLevels[item.id];
                        return Container(
                          padding: const EdgeInsets.all(13),
                          decoration: BoxDecoration(
                            color: CaregiverLonelinessTheme.surfaceSubtle,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: current != null
                                  ? CaregiverLonelinessTheme.primaryTealBorder
                                  : CaregiverLonelinessTheme.border,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.title(isSinhala: isSinhala),
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: CaregiverLonelinessTheme.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                item.domain.caregiverLabel(
                                  isSinhala: isSinhala,
                                ),
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: CaregiverLonelinessTheme.primaryTeal,
                                ),
                              ),
                              const SizedBox(height: 9),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: ActivityPreferenceLevel.values.map((
                                  lvl,
                                ) {
                                  final selected = current == lvl;
                                  return InkWell(
                                    borderRadius: BorderRadius.circular(999),
                                    onTap: saving
                                        ? null
                                        : () async {
                                            setDialogState(() {
                                              selectedLevels[item.id] = lvl;
                                              saving = true;
                                            });
                                            await LonelinessInterventionService.caregiverSavePreference(
                                              residentId: residentId,
                                              catalogActivityId: item.id,
                                              preferenceLevel: lvl,
                                              token: token,
                                            );
                                            if (ctx.mounted) {
                                              setDialogState(
                                                () => saving = false,
                                              );
                                            }
                                            onSaved();
                                          },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 11,
                                        vertical: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: selected
                                            ? CaregiverLonelinessTheme
                                                  .primaryTeal
                                            : Colors.white,
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                        border: Border.all(
                                          color: selected
                                              ? CaregiverLonelinessTheme
                                                    .primaryTealDark
                                              : CaregiverLonelinessTheme.border,
                                        ),
                                      ),
                                      child: Text(
                                        lvl.label(isSinhala: isSinhala),
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: selected
                                              ? Colors.white
                                              : CaregiverLonelinessTheme
                                                    .textPrimary,
                                        ),
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 12,
                    ),
                    decoration: const BoxDecoration(
                      border: Border(
                        top: BorderSide(color: CaregiverLonelinessTheme.border),
                      ),
                    ),
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: FilledButton(
                        onPressed: () => Navigator.of(dialogContext).pop(),
                        style: FilledButton.styleFrom(
                          backgroundColor: CaregiverLonelinessTheme.primaryTeal,
                          foregroundColor: Colors.white,
                        ),
                        child: Text(isSinhala ? 'වසන්න' : 'Done'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

/// Modal dialog allowing caregivers to manually assign/schedule an activity
/// for the selected date or tomorrow's care plan.
Future<void> showCaregiverManualScheduleDialog({
  required BuildContext context,
  required int residentId,
  required String selectedDateKey,
  required List<CaregiverActivityCatalogItem> catalogue,
  required bool isSinhala,
  required String? token,
  required VoidCallback onScheduled,
}) async {
  if (catalogue.isEmpty) return;
  await showDialog<void>(
    context: context,
    builder: (_) => _CaregiverManualScheduleDialog(
      residentId: residentId,
      selectedDateKey: selectedDateKey,
      catalogue: catalogue,
      isSinhala: isSinhala,
      token: token,
      onScheduled: onScheduled,
    ),
  );
}

class _CaregiverManualScheduleDialog extends StatefulWidget {
  const _CaregiverManualScheduleDialog({
    required this.residentId,
    required this.selectedDateKey,
    required this.catalogue,
    required this.isSinhala,
    required this.token,
    required this.onScheduled,
  });

  final int residentId;
  final String selectedDateKey;
  final List<CaregiverActivityCatalogItem> catalogue;
  final bool isSinhala;
  final String? token;
  final VoidCallback onScheduled;

  @override
  State<_CaregiverManualScheduleDialog> createState() =>
      _CaregiverManualScheduleDialogState();
}

class _CaregiverManualScheduleDialogState
    extends State<_CaregiverManualScheduleDialog> {
  late int _selectedCatId;
  LonelinessTimeSlot _selectedSlot = LonelinessTimeSlot.morning;
  bool _forTomorrow = false;
  late int _durationMinutes;
  final TextEditingController _timeLabelCtrl = TextEditingController(
    text: '10:30 AM',
  );
  final TextEditingController _staffNoteCtrl = TextEditingController();
  final TextEditingController _elderNoteCtrl = TextEditingController();
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _selectedCatId = widget.catalogue.first.id;
    _durationMinutes = widget.catalogue.first.defaultDurationMinutes;
  }

  @override
  void dispose() {
    _timeLabelCtrl.dispose();
    _staffNoteCtrl.dispose();
    _elderNoteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isSinhala = widget.isSinhala;
    return Dialog(
      backgroundColor: CaregiverLonelinessTheme.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(
                    LucideIcons.calendarPlus,
                    size: 20,
                    color: CaregiverLonelinessTheme.primaryTeal,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      isSinhala
                          ? 'ක්‍රියාකාරකමක් පවරන්න / කාලසටහන් කරන්න'
                          : 'Assign & Schedule Activity',
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: CaregiverLonelinessTheme.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(LucideIcons.x, size: 18),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<int>(
                initialValue: _selectedCatId,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: isSinhala ? 'ක්‍රියාකාරකම' : 'Activity',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                items: widget.catalogue
                    .map(
                      (c) => DropdownMenuItem<int>(
                        value: c.id,
                        child: Text(
                          c.title(isSinhala: isSinhala),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (val) {
                  if (val == null) return;
                  final cat = widget.catalogue.firstWhere((c) => c.id == val);
                  setState(() {
                    _selectedCatId = val;
                    _durationMinutes = cat.defaultDurationMinutes;
                  });
                },
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: Text(
                      isSinhala
                          ? 'තෝරාගත් දිනය (${widget.selectedDateKey})'
                          : 'Selected Date (${widget.selectedDateKey})',
                    ),
                    selected: !_forTomorrow,
                    onSelected: (_) => setState(() => _forTomorrow = false),
                  ),
                  ChoiceChip(
                    label: Text(
                      isSinhala ? 'ඊළඟ දින සැලැස්ම' : 'Next-Day Care Plan',
                    ),
                    selected: _forTomorrow,
                    onSelected: (_) => setState(() => _forTomorrow = true),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: LonelinessTimeSlot.values.map((slot) {
                  final sel = _selectedSlot == slot;
                  return ChoiceChip(
                    label: Text(slot.label(isSinhala: isSinhala)),
                    selected: sel,
                    onSelected: (_) => setState(() => _selectedSlot = slot),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _timeLabelCtrl,
                      decoration: InputDecoration(
                        labelText: isSinhala
                            ? 'සැලසුම් කළ වේලාව'
                            : 'Planned Time',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      initialValue:
                          const [
                            10,
                            15,
                            20,
                            25,
                            30,
                            45,
                            60,
                          ].contains(_durationMinutes)
                          ? _durationMinutes
                          : 20,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: isSinhala
                            ? 'කාලය (මිනිත්තු)'
                            : 'Duration (min)',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      items: const [10, 15, 20, 25, 30, 45, 60]
                          .map(
                            (m) => DropdownMenuItem<int>(
                              value: m,
                              child: Text(
                                '$m min',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) {
                          setState(() => _durationMinutes = v);
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _elderNoteCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: isSinhala
                      ? 'වැඩිහිටියාට පෙන්වන සුහද පණිවිඩය (වෛද්‍ය වචන රහිතව)'
                      : 'Friendly Note for Resident (non-clinical)',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _staffNoteCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: isSinhala
                      ? 'කාර්ය මණ්ඩල සටහන (Caregiver පමණි)'
                      : 'Caregiver Facilitation Note (Staff Only)',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: _submitting
                        ? null
                        : () => Navigator.of(context).pop(),
                    child: Text(isSinhala ? 'අවලංගු කරන්න' : 'Cancel'),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.icon(
                    onPressed: _submitting
                        ? null
                        : () async {
                            final nav = Navigator.of(context);
                            setState(() => _submitting = true);
                            final baseDt =
                                DateTime.tryParse(widget.selectedDateKey) ??
                                DateTime.now();
                            final targetDateKey = _forTomorrow
                                ? LonelinessAssessmentService.dateKeyFor(
                                    baseDt.add(const Duration(days: 1)),
                                  )
                                : widget.selectedDateKey;
                            await LonelinessInterventionService.caregiverScheduleActivity(
                              residentId: widget.residentId,
                              catalogActivityId: _selectedCatId,
                              scheduledDate: targetDateKey,
                              timeSlot: _selectedSlot,
                              plannedTimeLabel: _timeLabelCtrl.text,
                              plannedDurationMinutes: _durationMinutes,
                              caregiverInstructionNote: _staffNoteCtrl.text,
                              elderFriendlyNote: _elderNoteCtrl.text,
                              token: widget.token,
                            );
                            if (mounted) {
                              nav.pop();
                            }
                            widget.onScheduled();
                          },
                    style: FilledButton.styleFrom(
                      backgroundColor: CaregiverLonelinessTheme.primaryTeal,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(LucideIcons.check, size: 16),
                    label: Text(
                      isSinhala
                          ? 'අනුමත කර කාලසටහන් කරන්න'
                          : 'Approve & Schedule',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Modal dialog for caregivers to record activity completion, actual time &
/// duration, participation level, resident feedback, or skipped reason.
Future<void> showCaregiverRecordOutcomeDialog({
  required BuildContext context,
  required int residentId,
  required CaregiverScheduledActivityItem activity,
  required bool initialMarkSkipped,
  required bool isSinhala,
  required String? token,
  required VoidCallback onRecorded,
}) async {
  await showDialog<void>(
    context: context,
    builder: (_) => _CaregiverRecordOutcomeDialog(
      residentId: residentId,
      activity: activity,
      initialMarkSkipped: initialMarkSkipped,
      isSinhala: isSinhala,
      token: token,
      onRecorded: onRecorded,
    ),
  );
}

class _CaregiverRecordOutcomeDialog extends StatefulWidget {
  const _CaregiverRecordOutcomeDialog({
    required this.residentId,
    required this.activity,
    required this.initialMarkSkipped,
    required this.isSinhala,
    required this.token,
    required this.onRecorded,
  });

  final int residentId;
  final CaregiverScheduledActivityItem activity;
  final bool initialMarkSkipped;
  final bool isSinhala;
  final String? token;
  final VoidCallback onRecorded;

  @override
  State<_CaregiverRecordOutcomeDialog> createState() =>
      _CaregiverRecordOutcomeDialogState();
}

class _CaregiverRecordOutcomeDialogState
    extends State<_CaregiverRecordOutcomeDialog> {
  late bool _markSkipped;
  late int _actualDuration;
  late String _participationLevel;
  late ActivitySkipReason _skipReason;
  ElderActivityFeedbackOption? _feedbackOption;
  late final TextEditingController _skipDetailCtrl;
  late final TextEditingController _obsCtrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final activity = widget.activity;
    _markSkipped = widget.initialMarkSkipped;
    _actualDuration =
        activity.actualDurationMinutes ?? activity.plannedDurationMinutes;
    _participationLevel = activity.participationLevel ?? 'FULL';
    _skipReason = activity.skippedReason ?? ActivitySkipReason.residentResting;
    _feedbackOption = activity.elderFeedbackOption;
    _skipDetailCtrl = TextEditingController(
      text: activity.skippedReasonDetail ?? '',
    );
    _obsCtrl = TextEditingController(
      text: activity.caregiverObservations ?? '',
    );
  }

  @override
  void dispose() {
    _skipDetailCtrl.dispose();
    _obsCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isSinhala = widget.isSinhala;
    return Dialog(
      backgroundColor: CaregiverLonelinessTheme.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(
                    LucideIcons.clipboardCheck,
                    size: 20,
                    color: CaregiverLonelinessTheme.primaryTeal,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      isSinhala
                          ? 'ක්‍රියාකාරකමේ ප්‍රතිඵලය සටහන් කරන්න'
                          : 'Record Activity Outcome & Feedback',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: CaregiverLonelinessTheme.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(LucideIcons.x, size: 18),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                widget.activity.title(isSinhala: isSinhala),
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: CaregiverLonelinessTheme.primaryTealDark,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                children: [
                  ChoiceChip(
                    label: Text(isSinhala ? 'සම්පූර්ණ කළා' : 'Completed'),
                    selected: !_markSkipped,
                    onSelected: (_) => setState(() => _markSkipped = false),
                  ),
                  ChoiceChip(
                    label: Text(isSinhala ? 'මඟ හැරුණා (Skipped)' : 'Skipped'),
                    selected: _markSkipped,
                    onSelected: (_) => setState(() => _markSkipped = true),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (!_markSkipped) ...[
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        initialValue:
                            const [
                              5,
                              10,
                              15,
                              20,
                              25,
                              30,
                              45,
                              60,
                            ].contains(_actualDuration)
                            ? _actualDuration
                            : 20,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: isSinhala
                              ? 'සැබෑ කාලය (මිනිත්තු)'
                              : 'Actual Duration (min)',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        items: const [5, 10, 15, 20, 25, 30, 45, 60]
                            .map(
                              (m) => DropdownMenuItem<int>(
                                value: m,
                                child: Text(
                                  '$m min',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (v) {
                          if (v != null) {
                            setState(() => _actualDuration = v);
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue:
                            const [
                              'FULL',
                              'MODERATE',
                              'BRIEF',
                              'ASSISTED',
                            ].contains(_participationLevel)
                            ? _participationLevel
                            : 'FULL',
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: isSinhala
                              ? 'සහභාගීත්ව මට්ටම'
                              : 'Participation Level',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'FULL',
                            child: Text(
                              'Full Engagement',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'MODERATE',
                            child: Text(
                              'Moderate',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'BRIEF',
                            child: Text(
                              'Brief',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'ASSISTED',
                            child: Text(
                              'Assisted by Staff',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                        onChanged: (v) {
                          if (v != null) {
                            setState(() => _participationLevel = v);
                          }
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<ElderActivityFeedbackOption?>(
                  initialValue: _feedbackOption,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: isSinhala
                        ? 'වැඩිහිටියාගේ ප්‍රතිචාරය (වෙනම සටහන් කෙරේ)'
                        : 'Resident Feedback (Stored Separately from Scores)',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  items: [
                    DropdownMenuItem<ElderActivityFeedbackOption?>(
                      value: null,
                      child: Text(
                        isSinhala ? 'තවම සටහන් කර නැත' : 'Not recorded yet',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    ...ElderActivityFeedbackOption.values.map(
                      (opt) => DropdownMenuItem<ElderActivityFeedbackOption?>(
                        value: opt,
                        child: Text(
                          opt.label(isSinhala: isSinhala),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                  onChanged: (v) => setState(() => _feedbackOption = v),
                ),
              ] else ...[
                DropdownButtonFormField<ActivitySkipReason>(
                  initialValue: _skipReason,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: isSinhala ? 'මඟ හැරීමට හේතුව' : 'Skipped Reason',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  items: ActivitySkipReason.values
                      .map(
                        (r) => DropdownMenuItem<ActivitySkipReason>(
                          value: r,
                          child: Text(
                            r.label(isSinhala: isSinhala),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      setState(() => _skipReason = v);
                    }
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _skipDetailCtrl,
                  decoration: InputDecoration(
                    labelText: isSinhala
                        ? 'අමතර විස්තරය'
                        : 'Skipped Details (Optional)',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: _obsCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: isSinhala
                      ? 'භාරකරුගේ නිරීක්ෂණ (Caregiver පමණි)'
                      : 'Caregiver Observations (Staff Only)',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: _saving
                        ? null
                        : () => Navigator.of(context).pop(),
                    child: Text(isSinhala ? 'අවලංගු කරන්න' : 'Cancel'),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.icon(
                    onPressed: _saving
                        ? null
                        : () async {
                            final nav = Navigator.of(context);
                            setState(() => _saving = true);
                            await LonelinessInterventionService.caregiverRecordOutcome(
                              residentId: widget.residentId,
                              scheduledId: widget.activity.id,
                              activityStatus: _markSkipped
                                  ? 'SKIPPED'
                                  : 'COMPLETED',
                              actualDurationMinutes: _markSkipped
                                  ? null
                                  : _actualDuration,
                              participationLevel: _participationLevel,
                              skippedReason: _markSkipped ? _skipReason : null,
                              skippedReasonDetail: _skipDetailCtrl.text,
                              caregiverObservations: _obsCtrl.text,
                              elderFeedbackOption: _feedbackOption,
                              token: widget.token,
                            );
                            if (mounted) {
                              nav.pop();
                            }
                            widget.onRecorded();
                          },
                    style: FilledButton.styleFrom(
                      backgroundColor: CaregiverLonelinessTheme.primaryTeal,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(LucideIcons.save, size: 16),
                    label: Text(isSinhala ? 'සුරකින්න' : 'Save Outcome'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
