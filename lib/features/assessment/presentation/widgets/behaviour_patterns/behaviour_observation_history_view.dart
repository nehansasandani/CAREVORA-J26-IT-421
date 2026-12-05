import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../../../core/theme/app_colors.dart';
import '../../../data/behaviour_patterns_catalog.dart';
import '../../../domain/behaviour_patterns_models.dart';

/// Role-friendly Observation Checklist & History feed supporting
/// quick status filtering, caregiver-recorded observations, and in-place editing.
class BehaviourObservationHistoryView extends StatefulWidget {
  final List<BehaviourObservationRecord> observations;
  final int? selectedResidentId;
  final VoidCallback onAddObservation;
  final ValueChanged<BehaviourObservationRecord> onEditObservation;
  final void Function(BehaviourCategory category, String behaviourId)
      onQuickChecklistTap;
  final bool isDoctorView;
  final bool isSinhala;

  const BehaviourObservationHistoryView({
    super.key,
    required this.observations,
    required this.selectedResidentId,
    required this.onAddObservation,
    required this.onEditObservation,
    required this.onQuickChecklistTap,
    required this.isDoctorView,
    required this.isSinhala,
  });

  @override
  State<BehaviourObservationHistoryView> createState() =>
      _BehaviourObservationHistoryViewState();
}

class _BehaviourObservationHistoryViewState
    extends State<BehaviourObservationHistoryView> {
  BehaviourCategory? _categoryFilter;
  ObservationStatus? _statusFilter;

  String _formatDateTime(DateTime dt) {
    final dd = dt.day.toString().padLeft(2, '0');
    final mm = dt.month.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return '${dt.year}-$mm-$dd  $hh:$min';
  }

  @override
  Widget build(BuildContext context) {
    final si = widget.isSinhala;
    final filtered = widget.observations.where((obs) {
      if (widget.selectedResidentId != null &&
          obs.residentId != widget.selectedResidentId) {
        return false;
      }
      if (_categoryFilter != null && obs.category != _categoryFilter) {
        return false;
      }
      if (_statusFilter != null && obs.status != _statusFilter) {
        return false;
      }
      return true;
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Quick Structured Checklist Card (Fast-tap by category)
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.border, width: 1.4),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.05),
                blurRadius: 16,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                runSpacing: 10,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: AppColors.primarySoft,
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: const Icon(
                          LucideIcons.listChecks,
                          size: 19,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              si
                                  ? 'ව්‍යුහගත නිරීක්ෂණ පිරික්සුම් ලැයිස්තුව (Checklist)'
                                  : 'Interactive Observation Checklist',
                              style: const TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.navy,
                              ),
                            ),
                            Text(
                              widget.isDoctorView
                                  ? (si
                                      ? 'වෛද්‍ය සමාලෝචනය සඳහා සටහන් හා වෙනස්කම් පෙරහන් කරන්න.'
                                      : 'Review category patterns or log a clinical observation note.')
                                  : (si
                                      ? 'ඕනෑම හැසිරීමක් තට්ටු කර ක්ෂණිකව නිරීක්ෂණයක් සටහන් කරන්න.'
                                      : 'Tap any behaviour below for fast shift recording (Normal / Reduced / Increased / Changed / Not Observed).'),
                              style: const TextStyle(
                                fontSize: 11.8,
                                color: AppColors.body,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  ElevatedButton.icon(
                    onPressed: widget.onAddObservation,
                    icon: const Icon(LucideIcons.plus, size: 15),
                    label: Text(
                      si ? 'නව සටහනක් එක් කරන්න' : 'Record Observation',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 11,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 0,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Quick Category Checklist Tabs
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    selected: _categoryFilter == null,
                    label: Text(
                      si ? 'සියල්ල' : 'All Categories',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: _categoryFilter == null
                            ? Colors.white
                            : AppColors.navy,
                      ),
                    ),
                    selectedColor: AppColors.primary,
                    backgroundColor: AppColors.surfaceSecondary,
                    onSelected: (_) => setState(() => _categoryFilter = null),
                  ),
                  ...BehaviourCategory.values.map((cat) {
                    final selected = _categoryFilter == cat;
                    return ChoiceChip(
                      selected: selected,
                      label: Text(
                        '${cat.shortCode()}. ${cat.title}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: selected ? Colors.white : AppColors.navy,
                        ),
                      ),
                      selectedColor: cat.accentColor,
                      backgroundColor: AppColors.surfaceSecondary,
                      onSelected: (_) => setState(() => _categoryFilter = cat),
                    );
                  }),
                ],
              ),
              const SizedBox(height: 10),

              // Quick Behaviour Shortcuts for Active Category (or Posture default)
              Builder(
                builder: (context) {
                  final targetCat =
                      _categoryFilter ?? BehaviourCategory.bodyPosture;
                  final guides = BehaviourPatternsCatalog.guidesFor(targetCat);
                  return Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.lavenderBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.lilac),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          si
                              ? 'ක්ෂණික සටහන් කිරීම (${targetCat.titleFor(true)}):'
                              : 'Quick Log — ${targetCat.title}:',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primaryDeep,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: guides.map((g) {
                            return ActionChip(
                              avatar: const Icon(
                                LucideIcons.plusCircle,
                                size: 14,
                                color: AppColors.primary,
                              ),
                              label: Text(
                                g.title(si),
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.navy,
                                ),
                              ),
                              backgroundColor: Colors.white,
                              side: const BorderSide(color: AppColors.border),
                              onPressed: () =>
                                  widget.onQuickChecklistTap(targetCat, g.id),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 2. Observation History Section with Status Filter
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
                spacing: 10,
                runSpacing: 10,
                children: [
                  Row(
                    children: [
                      const Icon(
                        LucideIcons.history,
                        size: 18,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          si
                              ? 'නිරීක්ෂණ ඉතිහාසය (${filtered.length})'
                              : 'Observation History (${filtered.length})',
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.navy,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      FilterChip(
                        selected: _statusFilter == null,
                        label: Text(
                          si ? 'සියලු තත්ත්ව' : 'All Statuses',
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        onSelected: (_) => setState(() => _statusFilter = null),
                      ),
                      ...ObservationStatus.values.map((st) {
                        final active = _statusFilter == st;
                        return FilterChip(
                          selected: active,
                          selectedColor: st.badgeBackground,
                          label: Text(
                            st.labelFor(si),
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight:
                                  active ? FontWeight.w800 : FontWeight.w600,
                              color: active ? st.badgeColor : AppColors.navy,
                            ),
                          ),
                          onSelected: (_) => setState(
                            () => _statusFilter = active ? null : st,
                          ),
                        );
                      }),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 14),

              if (filtered.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceSecondary,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    children: [
                      const Icon(
                        LucideIcons.clipboardList,
                        size: 30,
                        color: AppColors.muted,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        si
                            ? 'තෝරාගත් පෙරහනට ගැලපෙන සටහන් තවම නොමැත.'
                            : 'No behaviour observations match the active filters yet.',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.body,
                        ),
                      ),
                    ],
                  ),
                )
              else
                ...filtered.map((obs) {
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: obs.status.highlightsChange
                          ? const Color(0xFFFFFBF5)
                          : AppColors.surfaceSecondary,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: obs.status.highlightsChange
                            ? obs.status.badgeColor.withValues(alpha: 0.35)
                            : AppColors.border,
                        width: 1.2,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: obs.category.accentColor
                                    .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                obs.category.icon,
                                size: 17,
                                color: obs.category.accentColor,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        obs.residentName,
                                        style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w800,
                                          color: AppColors.navy,
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 9,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: obs.status.badgeBackground,
                                          borderRadius:
                                              BorderRadius.circular(99),
                                        ),
                                        child: Text(
                                          obs.status.labelFor(si),
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                            color: obs.status.badgeColor,
                                          ),
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: obs.provenance ==
                                                  ObservationProvenance
                                                      .historicalBaseline
                                              ? const Color(0xFFF1F5F9)
                                              : AppColors.lavenderBg,
                                          borderRadius:
                                              BorderRadius.circular(99),
                                        ),
                                        child: Text(
                                          obs.provenance.labelFor(si),
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w700,
                                            color: obs.provenance ==
                                                    ObservationProvenance
                                                        .historicalBaseline
                                                ? AppColors.body
                                                : AppColors.primaryDeep,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${obs.category.titleFor(si)} • ${obs.behaviourTitle}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: obs.category.accentColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: si ? 'සංස්කරණය' : 'Edit Observation',
                              onPressed: () => widget.onEditObservation(obs),
                              icon: const Icon(
                                LucideIcons.pencil,
                                size: 16,
                                color: AppColors.primary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          obs.notes,
                          style: const TextStyle(
                            fontSize: 12.8,
                            color: AppColors.navy,
                            height: 1.4,
                          ),
                        ),
                        if (obs.contextualInfo != null &&
                            obs.contextualInfo!.trim().isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  LucideIcons.info,
                                  size: 13,
                                  color: AppColors.primaryDeep,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    si
                                        ? 'පසුබිම් තොරතුරු: ${obs.contextualInfo}'
                                        : 'Context: ${obs.contextualInfo}',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.body,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            const Icon(
                              LucideIcons.clock,
                              size: 12,
                              color: AppColors.muted,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              _formatDateTime(obs.observedAt),
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppColors.muted,
                              ),
                            ),
                            const SizedBox(width: 12),
                            const Icon(
                              LucideIcons.userCheck,
                              size: 12,
                              color: AppColors.muted,
                            ),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                '${obs.recordedBy} (${obs.recordedByRole})'
                                '${obs.updatedAt != null ? (si ? ' • යාවත්කාලීන කළා' : ' • Edited') : ''}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.muted,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                }),
            ],
          ),
        ),
      ],
    );
  }
}
