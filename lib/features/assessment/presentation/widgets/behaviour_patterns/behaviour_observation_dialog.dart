import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../../../core/theme/app_colors.dart';
import '../../../application/social_audit_service.dart';
import '../../../data/behaviour_patterns_catalog.dart';
import '../../../domain/behaviour_patterns_models.dart';

/// Modal dialog enabling caregivers and doctors to record a new structured
/// behaviour observation or edit an existing observation record.
class BehaviourObservationDialog extends StatefulWidget {
  final List<ResidentAuditDirectoryItem> residents;
  final int initialResidentId;
  final BehaviourCategory initialCategory;
  final String? initialBehaviourId;
  final BehaviourObservationRecord? existingRecord;
  final String recorderName;
  final String recorderRole;
  final bool isSinhala;

  const BehaviourObservationDialog({
    super.key,
    required this.residents,
    required this.initialResidentId,
    required this.initialCategory,
    this.initialBehaviourId,
    this.existingRecord,
    required this.recorderName,
    required this.recorderRole,
    required this.isSinhala,
  });

  @override
  State<BehaviourObservationDialog> createState() =>
      _BehaviourObservationDialogState();
}

class _BehaviourObservationDialogState
    extends State<BehaviourObservationDialog> {
  late int _residentId;
  late BehaviourCategory _category;
  late String _behaviourId;
  late ObservationStatus _status;
  late DateTime _observedAt;
  late final TextEditingController _notesController;
  late final TextEditingController _contextController;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingRecord;
    if (existing != null) {
      _residentId = existing.residentId;
      _category = existing.category;
      _behaviourId = existing.behaviourId;
      _status = existing.status;
      _observedAt = existing.observedAt;
      _notesController = TextEditingController(text: existing.notes);
      _contextController =
          TextEditingController(text: existing.contextualInfo ?? '');
    } else {
      _residentId = widget.initialResidentId;
      _category = widget.initialCategory;
      final guides = BehaviourPatternsCatalog.guidesFor(_category);
      _behaviourId = widget.initialBehaviourId ?? guides.first.id;
      _status = ObservationStatus.normal;
      _observedAt = DateTime.now();
      _notesController = TextEditingController();
      _contextController = TextEditingController();
    }
  }

  @override
  void dispose() {
    _notesController.dispose();
    _contextController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _observedAt,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked != null && mounted) {
      setState(() {
        _observedAt = DateTime(
          picked.year,
          picked.month,
          picked.day,
          _observedAt.hour,
          _observedAt.minute,
        );
      });
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_observedAt),
    );
    if (picked != null && mounted) {
      setState(() {
        _observedAt = DateTime(
          _observedAt.year,
          _observedAt.month,
          _observedAt.day,
          picked.hour,
          picked.minute,
        );
      });
    }
  }

  String _formatDateTime(DateTime dt) {
    final dd = dt.day.toString().padLeft(2, '0');
    final mm = dt.month.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return '${dt.year}-$mm-$dd  $hh:$min';
  }

  void _appendContextTag(String tag) {
    final current = _contextController.text.trim();
    if (current.contains(tag)) return;
    setState(() {
      _contextController.text = current.isEmpty ? tag : '$current, $tag';
    });
  }

  void _save() {
    final guides = BehaviourPatternsCatalog.guidesFor(_category);
    final selectedGuide = guides.firstWhere(
      (g) => g.id == _behaviourId,
      orElse: () => guides.first,
    );
    final matchedResident = widget.residents.firstWhere(
      (r) => r.residentId == _residentId,
      orElse: () => widget.residents.first,
    );

    final record = BehaviourObservationRecord(
      id: widget.existingRecord?.id ??
          'obs-${DateTime.now().microsecondsSinceEpoch}',
      residentId: matchedResident.residentId,
      residentName: matchedResident.name,
      category: _category,
      behaviourId: selectedGuide.id,
      behaviourTitle: selectedGuide.titleEn,
      status: _status,
      observedAt: _observedAt,
      notes: _notesController.text.trim().isEmpty
          ? (widget.isSinhala
              ? '${selectedGuide.titleSi}: ${_status.labelFor(true)}'
              : '${selectedGuide.titleEn} observed as ${_status.labelFor(false)}.')
          : _notesController.text.trim(),
      contextualInfo: _contextController.text.trim().isEmpty
          ? null
          : _contextController.text.trim(),
      recordedBy: widget.existingRecord?.recordedBy ?? widget.recorderName,
      recordedByRole:
          widget.existingRecord?.recordedByRole ?? widget.recorderRole,
      provenance: widget.existingRecord?.provenance ??
          ObservationProvenance.caregiverRecorded,
      updatedAt: widget.existingRecord != null ? DateTime.now() : null,
    );

    Navigator.of(context).pop(record);
  }

  @override
  Widget build(BuildContext context) {
    final si = widget.isSinhala;
    final guides = BehaviourPatternsCatalog.guidesFor(_category);
    if (!guides.any((g) => g.id == _behaviourId)) {
      _behaviourId = guides.first.id;
    }
    final contextTags = si
        ? BehaviourPatternsCatalog.contextualTagSuggestionsSi
        : BehaviourPatternsCatalog.contextualTagSuggestionsEn;
    final isEdit = widget.existingRecord != null;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      backgroundColor: Colors.white,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 740),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Modal Header
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: AppColors.primarySoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      LucideIcons.clipboardPlus,
                      color: AppColors.primary,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isEdit
                              ? (si
                                  ? 'නිරීක්ෂණ සටහන සංස්කරණය කරන්න'
                                  : 'Edit Behaviour Observation')
                              : (si
                                  ? 'නව හැසිරීම් නිරීක්ෂණයක් සටහන් කරන්න'
                                  : 'Record Behaviour Observation'),
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: AppColors.navy,
                          ),
                        ),
                        Text(
                          si
                              ? 'සත්කාරක නිරීක්ෂණ සටහන (වෛද්‍ය රෝග විනිශ්චයක් නොවේ)'
                              : 'Caregiver-recorded observation log (non-diagnostic)',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.muted,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(LucideIcons.x, color: AppColors.muted),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const Divider(height: 1, color: AppColors.border),
              const SizedBox(height: 14),

              // Scrollable Form Body
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Resident & Date/Time Row
                      LayoutBuilder(
                        builder: (context, c) {
                          final wide = c.maxWidth >= 500;
                          final residentField = DropdownButtonFormField<int>(
                            isExpanded: true,
                            initialValue: widget.residents
                                    .any((r) => r.residentId == _residentId)
                                ? _residentId
                                : widget.residents.first.residentId,
                            decoration: _inputDecoration(
                              si ? 'නේවාසිකයා තෝරන්න' : 'Resident',
                              LucideIcons.user,
                            ),
                            items: widget.residents
                                .map(
                                  (r) => DropdownMenuItem<int>(
                                    value: r.residentId,
                                    child: Text(
                                      '${r.name} (Rm ${r.roomNumber})',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: (val) {
                              if (val != null) setState(() => _residentId = val);
                            },
                          );

                          final dateTimeField = Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                si ? 'දිනය සහ වේලාව' : 'Observation Date & Time',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.navy,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: _pickDate,
                                      icon: const Icon(
                                        LucideIcons.calendar,
                                        size: 14,
                                      ),
                                      label: Text(
                                        _formatDateTime(_observedAt).split('  ')[0],
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                      style: _dateButtonStyle(),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  OutlinedButton.icon(
                                    onPressed: _pickTime,
                                    icon: const Icon(
                                      LucideIcons.clock,
                                      size: 14,
                                    ),
                                    label: Text(
                                      _formatDateTime(_observedAt).split('  ')[1],
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                    style: _dateButtonStyle(),
                                  ),
                                ],
                              ),
                            ],
                          );

                          if (wide) {
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Expanded(child: residentField),
                                const SizedBox(width: 12),
                                Expanded(child: dateTimeField),
                              ],
                            );
                          }
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              residentField,
                              const SizedBox(height: 12),
                              dateTimeField,
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 14),

                      // Behaviour Category Dropdown
                      DropdownButtonFormField<BehaviourCategory>(
                        isExpanded: true,
                        initialValue: _category,
                        decoration: _inputDecoration(
                          si ? 'හැසිරීම් කාණ්ඩය' : 'Behaviour Category',
                          LucideIcons.layers,
                        ),
                        items: BehaviourCategory.values
                            .map(
                              (cat) => DropdownMenuItem<BehaviourCategory>(
                                value: cat,
                                child: Text(
                                  '${cat.shortCode()}. ${cat.titleFor(si)}',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setState(() {
                              _category = val;
                              _behaviourId = BehaviourPatternsCatalog
                                  .guidesFor(val)
                                  .first
                                  .id;
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 14),

                      // Specific Behaviour Selector
                      DropdownButtonFormField<String>(
                        isExpanded: true,
                        initialValue: _behaviourId,
                        decoration: _inputDecoration(
                          si ? 'නිරීක්ෂණය කළ හැසිරීම' : 'Specific Behaviour',
                          LucideIcons.eye,
                        ),
                        items: guides
                            .map(
                              (g) => DropdownMenuItem<String>(
                                value: g.id,
                                child: Text(
                                  g.title(si),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (val) {
                          if (val != null) setState(() => _behaviourId = val);
                        },
                      ),
                      const SizedBox(height: 16),

                      // Status Chips (Normal, Reduced, Increased, Changed, Not Observed)
                      Text(
                        si ? 'නිරීක්ෂණ තත්ත්වය (Status)' : 'Observation Status',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.navy,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: ObservationStatus.values.map((st) {
                          final selected = _status == st;
                          return InkWell(
                            onTap: () => setState(() => _status = st),
                            borderRadius: BorderRadius.circular(12),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: selected
                                    ? st.badgeBackground
                                    : AppColors.surfaceSecondary,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: selected
                                      ? st.badgeColor
                                      : AppColors.border,
                                  width: selected ? 1.8 : 1.1,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    selected
                                        ? LucideIcons.circleCheck
                                        : LucideIcons.circle,
                                    size: 14,
                                    color: selected
                                        ? st.badgeColor
                                        : AppColors.muted,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    st.labelFor(si),
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: selected
                                          ? FontWeight.w800
                                          : FontWeight.w600,
                                      color: selected
                                          ? st.badgeColor
                                          : AppColors.navy,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 16),

                      // Observation Notes
                      TextField(
                        controller: _notesController,
                        maxLines: 3,
                        decoration: _inputDecoration(
                          si
                              ? 'නිරීක්ෂණ සටහන් (දුටු දේ පැහැදිලිව ලියන්න)'
                              : 'Observation Notes (objective description)',
                          LucideIcons.fileText,
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Contextual Info + Quick Tags
                      TextField(
                        controller: _contextController,
                        maxLines: 2,
                        decoration: _inputDecoration(
                          si
                              ? 'අමතර පසුබිම් තොරතුරු (විකල්ප - උදා: නින්ද, වේදනාව, ආහාර)'
                              : 'Optional Contextual Information (e.g., fatigue, noise, pain)',
                          LucideIcons.info,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: contextTags.map((tag) {
                          return ActionChip(
                            label: Text(
                              '+ $tag',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppColors.primaryDeep,
                              ),
                            ),
                            backgroundColor: AppColors.lavenderBg,
                            side: const BorderSide(color: AppColors.lilac),
                            onPressed: () => _appendContextTag(tag),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Footer Actions
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(
                      si ? 'අවලංගු කරන්න' : 'Cancel',
                      style: const TextStyle(
                        color: AppColors.body,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton.icon(
                    onPressed: _save,
                    icon: const Icon(LucideIcons.check, size: 16),
                    label: Text(
                      isEdit
                          ? (si ? 'යාවත්කාලීන කරන්න' : 'Update Observation')
                          : (si ? 'සටහන සුරකින්න' : 'Save Observation'),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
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

  InputDecoration _inputDecoration(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, size: 17, color: AppColors.primary),
      filled: true,
      fillColor: AppColors.surfaceSecondary,
      labelStyle: const TextStyle(fontSize: 13, color: AppColors.body),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
      ),
    );
  }

  ButtonStyle _dateButtonStyle() {
    return OutlinedButton.styleFrom(
      foregroundColor: AppColors.navy,
      backgroundColor: AppColors.surfaceSecondary,
      side: const BorderSide(color: AppColors.border),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    );
  }
}
