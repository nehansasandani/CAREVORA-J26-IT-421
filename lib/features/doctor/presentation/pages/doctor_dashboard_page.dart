import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../../core/localization/app_language.dart';
import '../../../../core/localization/sinhala_name_transliterator.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../shared/widgets/carevora_avatar.dart';
import '../../../auth/application/auth_controller.dart';
import '../../application/doctor_providers.dart';
import '../../domain/models.dart';
import '../widgets/allergy_warning_dialog.dart';

class DoctorDashboardPage extends ConsumerStatefulWidget {
  const DoctorDashboardPage({super.key});

  @override
  ConsumerState<DoctorDashboardPage> createState() => _DoctorDashboardPageState();
}

class _DoctorDashboardPageState extends ConsumerState<DoctorDashboardPage> {
  int _selectedTabIndex = 0; // 0: Record Prescription, 1: Active Prescriptions

  // Form State (Start blank/unselected until user chooses)
  Resident? _selectedResident;
  String _residentSearchQuery = '';
  String? _selectedDoctorName;
  bool _useCustomDoctor = false;
  final _customDoctorController = TextEditingController();
  final _medNameController = TextEditingController();
  final _strengthController = TextEditingController();
  final _doseAmountController = TextEditingController();
  final _durationDaysController = TextEditingController();
  final _instructionsController = TextEditingController();

  PrescriptionForm? _selectedForm;
  DosePattern _pattern = const DosePattern();
  MealTiming? _mealTiming;
  PrescriptionType _rxType = PrescriptionType.regular;
  DateTime _startDate = DateTime.now();

  // Active Prescriptions Tab Filters
  String _rxSearchQuery = '';
  PrescriptionStatus? _statusFilter;
  ScrollController? _residentScrollCtrl;
  ScrollController get _residentScroll => _residentScrollCtrl ??= ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncLiveData());
  }

  Future<void> _syncLiveData({bool force = false}) async {
    final auth = ref.read(authProvider).state;
    if (auth.isDoctor && (auth.userName ?? '').trim().isNotEmpty) {
      setState(() => _selectedDoctorName = auth.userName!.trim());
    }
    await ref.read(mockDataRepositoryProvider).syncFromBackend(
          token: auth.token,
          force: force,
        );
    if (mounted) {
      final residents = ref.read(residentsProvider);
      if (_selectedResident != null) {
        final match = residents.where((r) => r.id == _selectedResident!.id).toList();
        if (match.isNotEmpty) {
          setState(() => _selectedResident = match.first);
        }
      }
    }
  }

  @override
  void dispose() {
    _customDoctorController.dispose();
    _medNameController.dispose();
    _strengthController.dispose();
    _doseAmountController.dispose();
    _durationDaysController.dispose();
    _instructionsController.dispose();
    _residentScrollCtrl?.dispose();
    super.dispose();
  }

  String _displayResidentName(Resident r, bool isSi) {
    final clean = r.name.trim();
    if (clean.isEmpty || clean == '-') return isSi ? 'නේවාසිකයා #${r.id}' : 'Resident #${r.id}';
    return isSi ? SinhalaNameTransliterator.toSinhala(clean) : clean;
  }

  String _formLabel(PrescriptionForm form, bool isSi) {
    if (!isSi) return form.name[0].toUpperCase() + form.name.substring(1);
    return switch (form) {
      PrescriptionForm.tablet => 'පෙති (Tablet)',
      PrescriptionForm.capsule => 'කරල් (Capsule)',
      PrescriptionForm.syrup => 'සිරප් (Syrup)',
      PrescriptionForm.injection => 'එන්නත් (Injection)',
      PrescriptionForm.drops => 'බිංදු (Drops)',
      PrescriptionForm.other => 'වෙනත්',
    };
  }

  String _mealLabel(MealTiming m, bool isSi) {
    return switch (m) {
      MealTiming.beforeMeal => isSi ? 'කෑමට පෙර' : 'Before Meal',
      MealTiming.afterMeal => isSi ? 'කෑමට පසු' : 'After Meal',
      MealTiming.withMeal => isSi ? 'කෑම සමඟ' : 'With Meal',
      MealTiming.emptyStomach => isSi ? 'හිස් බඩට' : 'Empty Stomach',
      MealTiming.anyTime => isSi ? 'ඕනෑම වේලාවක' : 'Any Time',
    };
  }

  Future<void> _handlePrescribeSubmit(bool isSi) async {
    if (_selectedResident == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isSi ? 'කරුණාකර පළමුව නේවාසිකයෙකු තෝරන්න.' : 'Please select a resident first.'),
        ),
      );
      return;
    }
    final authState = ref.read(authProvider).state;
    final String? doctorName = authState.isDoctor
        ? (authState.userName?.trim().isNotEmpty == true ? authState.userName!.trim() : 'Doctor')
        : (_useCustomDoctor
            ? (_customDoctorController.text.trim().isEmpty ? null : _customDoctorController.text.trim())
            : _selectedDoctorName);

    if (doctorName == null || doctorName.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isSi ? 'කරුණාකර නියම කළ වෛද්‍යවරයා තෝරන්න.' : 'Please select the prescribing doctor.'),
        ),
      );
      return;
    }

    final medName = _medNameController.text.trim();
    if (medName.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isSi ? 'කරුණාකර බෙහෙතේ නම ඇතුළත් කරන්න.' : 'Medicine name is required.'),
        ),
      );
      return;
    }
    if (_selectedForm == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isSi ? 'කරුණාකර බෙහෙත් වර්ගය තෝරන්න.' : 'Please select a medicine form.'),
        ),
      );
      return;
    }
    if (_mealTiming == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isSi ? 'කරුණාකර ආහාර වේලාව තෝරන්න.' : 'Please select meal timing.'),
        ),
      );
      return;
    }
    if (!_pattern.hasAnyDose) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isSi
                ? 'අවම වශයෙන් එක් වේලාවකට හෝ මාත්‍රාවක් තෝරන්න.'
                : 'Please set at least one dose (Morning, Afternoon, Evening, or Night).',
          ),
        ),
      );
      return;
    }
    final parsedDuration = int.tryParse(_durationDaysController.text.trim());
    if (parsedDuration == null || parsedDuration <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isSi ? 'කරුණාකර දින ගණන තෝරන්න හෝ ඇතුළත් කරන්න.' : 'Please select or enter the duration in days.'),
        ),
      );
      return;
    }

    final resident = _selectedResident!;

    // 1. Allergy Check
    final matchingAllergy = resident.allergies.firstWhere(
      (a) => medName.toLowerCase().contains(a.toLowerCase()) || a.toLowerCase().contains(medName.toLowerCase()),
      orElse: () => '',
    );
    if (matchingAllergy.isNotEmpty) {
      final approved = await showDialog<bool>(
        context: context,
        builder: (ctx) => AllergyWarningDialog(
          residentName: resident.name,
          medicineName: medName,
          allergyMatched: matchingAllergy,
          onOverrideApproved: (_) {},
        ),
      );
      if (approved != true) return;
    }

    // 2. Duplicate Active Prescription Warning
    final existingRx = ref
        .read(prescriptionsProvider)
        .where(
          (rx) =>
              rx.residentId == resident.id &&
              rx.status == PrescriptionStatus.active &&
              rx.medicineName.toLowerCase() == medName.toLowerCase(),
        )
        .toList();

    if (existingRx.isNotEmpty && mounted) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Text(
            isSi ? 'දැනටමත් ඇති බෙහෙතකි' : 'Duplicate Prescription Warning',
            style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.riskModerate),
          ),
          content: Text(
            isSi
                ? '${_displayResidentName(resident, true)} හට දැනටමත් $medName (${existingRx.first.strength}) සක්‍රීයව ඇත. නැවතත් එකතු කරන්නද?'
                : '${resident.name} already has an active prescription for $medName (${existingRx.first.strength}). Add another anyway?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(isSi ? 'අවලංගු කරන්න' : 'Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF4F46E5)),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(
                isSi ? 'එකතු කරන්න' : 'Add Anyway',
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ],
        ),
      );
      if (proceed != true) return;
    }

    final duration = parsedDuration.clamp(1, 365);
    final newRx = Prescription(
      id: 'TEMP-${DateTime.now().millisecondsSinceEpoch}',
      residentId: resident.id,
      doctorId: doctorName,
      medicineName: medName,
      strength: _strengthController.text.trim().isEmpty ? '500mg' : _strengthController.text.trim(),
      form: _selectedForm!,
      doseAmount: _doseAmountController.text.trim().isEmpty ? '1 tablet' : _doseAmountController.text.trim(),
      pattern: _pattern,
      mealTiming: _mealTiming!,
      startDate: _startDate,
      durationDays: duration,
      endDate: DateTime(_startDate.year, _startDate.month, _startDate.day).add(Duration(days: duration - 1)),
      instructions: _instructionsController.text.trim(),
      type: _rxType,
      status: PrescriptionStatus.active,
      createdAt: DateTime.now(),
    );

    final repo = ref.read(mockDataRepositoryProvider);
    final saved = await repo.createPrescriptionInDb(
      rx: newRx,
      enteredBy: authState.userName ?? 'Caregiver',
      token: authState.token,
    );

    if (!mounted) return;
    if (saved) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF059669),
          content: Text(
            isSi
                ? '$medName දත්ත ගබඩාවට සුරැකි අතර දිනපතා බෙහෙත් පුවරුවට එක් කළා!'
                : '$medName saved to database and scheduled on the Live Medicine Board!',
          ),
        ),
      );
      setState(() {
        _medNameController.clear();
        _strengthController.clear();
        _doseAmountController.clear();
        _durationDaysController.clear();
        _instructionsController.clear();
        _selectedForm = null;
        _mealTiming = null;
        _pattern = const DosePattern();
        if (!authState.isDoctor) {
          _selectedDoctorName = null;
          _useCustomDoctor = false;
          _customDoctorController.clear();
        }
        _selectedTabIndex = 1;
      });
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFFDC2626),
          content: Text(
            repo.lastError ??
                (isSi
                    ? 'සුරැකීම අසාර්ථකයි. කරුණාකර backend සේවාව ක්‍රියාත්මකදැයි බලන්න.'
                    : 'Could not save prescription to database. Please verify backend is running.'),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider).state;
    final isSi = ref.watch(languageProvider).isSinhala;
    final repo = ref.watch(mockDataRepositoryProvider);
    final prescriptions = repo.prescriptions;
    final activeCount = prescriptions.where((p) => p.status == PrescriptionStatus.active).length;

    return Stack(
      children: [
        const Positioned.fill(
          child: IgnorePointer(
            child: _DoctorPrescribingAmbientBackdrop(),
          ),
        ),
        SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 22, 24, 36),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1240),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildAuroraHeader(auth, activeCount, repo.isLoading, isSi),
                  const SizedBox(height: 18),

                  // Error Banner if backend wasn't restarted yet
                  if (repo.lastError != null) ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFFECACA)),
                      ),
                      child: Row(
                        children: [
                          const Icon(LucideIcons.alertTriangle, color: Color(0xFFDC2626), size: 18),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              repo.lastError!,
                              style: const TextStyle(fontSize: 12.5, color: Color(0xFF991B1B), fontWeight: FontWeight.w600),
                            ),
                          ),
                          TextButton(
                            onPressed: () => _syncLiveData(force: true),
                            child: Text(isSi ? 'නැවත උත්සාහ කරන්න' : 'Retry'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // Modern Segmented Tab Bar
                  _buildTabBar(activeCount, prescriptions.length, auth.isDoctor, isSi),
                  const SizedBox(height: 18),

                  if (repo.isLoading && repo.residents.isEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 64),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        children: [
                          const CircularProgressIndicator(color: Color(0xFF4F46E5)),
                          const SizedBox(height: 14),
                          Text(
                            isSi ? 'නේවාසිකයින් සහ බෙහෙත් වට්ටෝරු ලබාගනිමින්...' : 'Loading residents & prescriptions from database...',
                            style: const TextStyle(fontSize: 13, color: AppColors.muted),
                          ),
                        ],
                      ),
                    )
                  else if (_selectedTabIndex == 0)
                    _buildPrescribeStudio(auth, repo, isSi)
                  else
                    _buildPrescriptionsListTab(auth, repo, isSi),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAuroraHeader(AuthState auth, int activeCount, bool isLoading, bool isSi) {
    final homeName = (auth.elderHomeName ?? '').trim().isNotEmpty
        ? auth.elderHomeName!.trim()
        : 'Serenity Elder Home';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF312E81),
            Color(0xFF6D28D9),
            Color(0xFF0D9488),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF4F46E5).withValues(alpha: 0.22),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 16,
        runSpacing: 14,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 660),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.26)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(LucideIcons.stethoscope, size: 13, color: Colors.white),
                      const SizedBox(width: 6),
                      Text(
                        auth.isDoctor
                            ? (isSi ? 'වෛද්‍ය නිර්දේශ • $homeName' : 'DOCTOR PRESCRIBING • $homeName')
                            : (isSi ? 'වෛද්‍ය බෙහෙත් සටහන් • $homeName' : 'PRESCRIPTION LOGGING • $homeName'),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.26)),
                      ),
                      child: const Icon(LucideIcons.filePlus2, color: Colors.white, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        isSi ? 'වෛද්‍ය බෙහෙත් වට්ටෝරු' : 'Doctor Prescribing',
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          letterSpacing: -0.4,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  auth.isDoctor
                      ? (isSi
                          ? 'නේවාසිකයින් සඳහා බෙහෙත් වට්ටෝරු නියම කර දිනපතා බෙහෙත් පුවරුවට ස්වයංක්‍රීයව එක් කරන්න.'
                          : 'Prescribe resident medications directly to the database and auto-schedule daily doses.')
                      : (isSi
                          ? 'වෛද්‍යවරයා ලබා දුන් බෙහෙත් වට්ටෝරු දත්ත ගබඩාවට ඇතුළත් කර දිනපතා බෙහෙත් පුවරුවේ කාලසටහන් කරන්න.'
                          : 'Record doctor-authorized prescriptions into the database and auto-schedule doses on the Live Medicine Board.'),
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.white.withValues(alpha: 0.88),
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ElevatedButton.icon(
                onPressed: () => context.go('/dashboard/medicine'),
                icon: const Icon(LucideIcons.pill, size: 15),
                label: Text(isSi ? 'දිනපතා බෙහෙත් පුවරුව' : 'Live Medicine Board'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: const Color(0xFF4F46E5),
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                  textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                ),
              ),
              OutlinedButton.icon(
                onPressed: isLoading ? null : () => _syncLiveData(force: true),
                icon: isLoading
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.refresh_rounded, size: 16),
                label: Text(isSi ? 'නැවුම් කරන්න' : 'Refresh'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: BorderSide(color: Colors.white.withValues(alpha: 0.35)),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                  textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTabBar(int activeCount, int totalCount, bool isDoctor, bool isSi) {
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF4F46E5).withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: _buildSegmentTab(
              index: 0,
              icon: LucideIcons.filePlus2,
              label: isDoctor
                  ? (isSi ? 'නව බෙහෙත් නියම කරන්න' : 'Prescribe Medicine')
                  : (isSi ? 'වෛද්‍ය බෙහෙත් ඇතුළත් කරන්න' : 'Record Doctor Prescription'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _buildSegmentTab(
              index: 1,
              icon: LucideIcons.clipboardList,
              label: isSi
                  ? 'බෙහෙත් වට්ටෝරු ($activeCount සක්‍රීය)'
                  : 'Prescriptions ($activeCount Active / $totalCount Total)',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSegmentTab({
    required int index,
    required IconData icon,
    required String label,
  }) {
    final selected = _selectedTabIndex == index;
    return InkWell(
      onTap: () => setState(() => _selectedTabIndex = index),
      borderRadius: BorderRadius.circular(13),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF4F46E5) : Colors.transparent,
          borderRadius: BorderRadius.circular(13),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: const Color(0xFF4F46E5).withValues(alpha: 0.25),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18, color: selected ? Colors.white : const Color(0xFF4F46E5)),
            const SizedBox(width: 9),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: selected ? Colors.white : AppColors.navy,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================================
  // TAB 0: 2-COLUMN PRESCRIPTION STUDIO
  // ============================================================================
  Widget _buildPrescribeStudio(AuthState auth, dynamic repo, bool isSi) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 920;
        final formCard = _buildPrescriptionFormCard(auth, repo, isSi);
        final rightColumn = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildLivePreviewCard(auth, isSi),
            const SizedBox(height: 18),
            _buildSafetyChecklistCard(auth, isSi),
            const SizedBox(height: 18),
            _buildResidentActiveMedsCard(isSi),
            const SizedBox(height: 18),
            _buildShiftScheduleGuideCard(isSi),
          ],
        );

        if (isWide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 7, child: formCard),
              const SizedBox(width: 18),
              Expanded(flex: 4, child: rightColumn),
            ],
          );
        }
        return Column(
          children: [
            formCard,
            const SizedBox(height: 18),
            rightColumn,
          ],
        );
      },
    );
  }

  InputDecoration _styledInputDecoration({
    required String hint,
    IconData? prefixIcon,
    String? suffixText,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(fontSize: 14, color: Color(0xFF94A3B8), fontWeight: FontWeight.w500),
      prefixIcon: prefixIcon != null ? Icon(prefixIcon, size: 18, color: const Color(0xFF4F46E5)) : null,
      suffixText: suffixText,
      suffixStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Color(0xFF4F46E5)),
      filled: true,
      fillColor: const Color(0xFFF8F7FF),
      contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFDDD6FE), width: 1.2),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFDDD6FE), width: 1.2),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFF4F46E5), width: 1.8),
      ),
    );
  }

  Widget _buildFieldLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w800,
          color: Color(0xFF1E1B4B),
        ),
      ),
    );
  }

  Widget _buildSectionBox({
    required String stepNum,
    required String title,
    required String subtitle,
    required Color accent,
    required List<Color> gradientColors,
    required Color borderColor,
    required Widget child,
    Widget? trailing,
  }) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: gradientColors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor, width: 1.25),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: [
                    BoxShadow(
                      color: accent.withValues(alpha: 0.28),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Center(
                  child: Text(
                    stepNum,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Colors.white),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.navy),
                    ),
                    Text(
                      subtitle,
                      style: const TextStyle(fontSize: 12, color: AppColors.muted, fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 15),
          child,
        ],
      ),
    );
  }

  IconData _formIcon(PrescriptionForm form) {
    return switch (form) {
      PrescriptionForm.tablet => LucideIcons.pill,
      PrescriptionForm.capsule => LucideIcons.circleDot,
      PrescriptionForm.syrup => LucideIcons.flaskConical,
      PrescriptionForm.injection => LucideIcons.syringe,
      PrescriptionForm.drops => LucideIcons.droplets,
      PrescriptionForm.other => LucideIcons.package,
    };
  }

  Widget _buildPrescriptionFormCard(AuthState auth, dynamic repo, bool isSi) {
    final residents = ref.watch(residentsProvider);
    final doctors = ref.watch(doctorsProvider);
    final q = _residentSearchQuery.trim().toLowerCase();
    final filteredResidents = residents.where((r) {
      if (q.isEmpty) return true;
      final siName = SinhalaNameTransliterator.toSinhala(r.name).toLowerCase();
      return r.name.toLowerCase().contains(q) ||
          siName.contains(q) ||
          r.roomNo.toLowerCase().contains(q) ||
          r.id.contains(q);
    }).toList();

    final quickMeds = [
      (name: 'Metformin', strength: '500mg', form: PrescriptionForm.tablet, dose: '1 tablet'),
      (name: 'Donepezil', strength: '10mg', form: PrescriptionForm.tablet, dose: '1 tablet'),
      (name: 'Amlodipine', strength: '5mg', form: PrescriptionForm.tablet, dose: '1 tablet'),
      (name: 'Atorvastatin', strength: '20mg', form: PrescriptionForm.tablet, dose: '1 tablet'),
      (name: 'Vitamin D3', strength: '1000 IU', form: PrescriptionForm.capsule, dose: '1 capsule'),
    ];

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFE2E0F8), width: 1.3),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF4F46E5).withValues(alpha: 0.06),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!auth.isDoctor) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Color(0xFFF5F3FF), Color(0xFFEEF2FF)]),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFC7D2FE)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
                    child: const Icon(LucideIcons.shieldCheck, size: 19, color: Color(0xFF4F46E5)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      isSi
                          ? 'වෛද්‍යවරයා ලබා දුන් බෙහෙත් වට්ටෝරුව මෙහි ඇතුළත් කරන්න. වෛද්‍යවරයාගේ නම සහ ඔබේ නම ස්වයංක්‍රීයව සුරැකේ.'
                          : 'Enter prescriptions authorized by the doctor. Both the prescribing doctor and your name are saved automatically.',
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: Color(0xFF312E81),
                        fontWeight: FontWeight.w600,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
          ],

          // ===============================================================
          // STEP 1 CARD: SCROLLABLE RESIDENT PICKER (Scales to 50+ Elders!)
          // ===============================================================
          _buildSectionBox(
            stepNum: '1',
            title: isSi ? 'නේවාසිකයා තෝරන්න' : 'Select Resident',
            subtitle: isSi
                ? 'සොයන්න හෝ පහළට scroll කර නේවාසිකයෙකු තෝරන්න'
                : 'Search or scroll to pick any resident (supports 50+ residents)',
            accent: const Color(0xFF4F46E5),
            gradientColors: const [Color(0xFFFAF9FF), Color(0xFFFFFFFF)],
            borderColor: const Color(0xFFDDD6FE),
            trailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xFFEDE9FE),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                isSi
                    ? '${filteredResidents.length} / ${residents.length}'
                    : '${filteredResidents.length} of ${residents.length}',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF4F46E5)),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  onChanged: (v) => setState(() => _residentSearchQuery = v),
                  style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: AppColors.navy),
                  decoration: _styledInputDecoration(
                    hint: isSi ? 'නම හෝ කාමර අංකය අනුව සොයන්න...' : 'Search resident by name or room number...',
                    prefixIcon: LucideIcons.search,
                  ),
                ),
                const SizedBox(height: 12),
                // Fixed-height scrollable resident box with always-visible scrollbar
                Container(
                  height: 204,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE2E0F8)),
                  ),
                  child: filteredResidents.isEmpty
                      ? Center(
                          child: Text(
                            isSi ? 'නේවාසිකයින් හමු නොවීය' : 'No residents found',
                            style: const TextStyle(fontSize: 14, color: AppColors.muted, fontWeight: FontWeight.w600),
                          ),
                        )
                      : Scrollbar(
                          controller: _residentScroll,
                          thumbVisibility: true,
                          radius: const Radius.circular(8),
                          child: ListView.separated(
                            controller: _residentScroll,
                            padding: const EdgeInsets.all(10),
                            itemCount: (filteredResidents.length / 2).ceil(),
                            separatorBuilder: (_, _) => const SizedBox(height: 8),
                            itemBuilder: (ctx, rowIdx) {
                              final firstIdx = rowIdx * 2;
                              final secondIdx = firstIdx + 1;
                              return Row(
                                children: [
                                  Expanded(
                                    child: _buildScrollResidentTile(filteredResidents[firstIdx], isSi),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: secondIdx < filteredResidents.length
                                        ? _buildScrollResidentTile(filteredResidents[secondIdx], isSi)
                                        : const SizedBox.shrink(),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                ),
                if (_selectedResident != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEEF2FF),
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(color: const Color(0xFF818CF8)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.check_circle_rounded, size: 17, color: Color(0xFF4F46E5)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            isSi
                                ? 'තෝරාගත් නේවාසිකයා: ${_displayResidentName(_selectedResident!, true)} (කාමරය ${_selectedResident!.roomNo})'
                                : 'Selected: ${_displayResidentName(_selectedResident!, false)} (Room ${_selectedResident!.roomNo})',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF312E81),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 18),

          // ===============================================================
          // STEP 2 CARD: PRESCRIBING DOCTOR
          // ===============================================================
          _buildSectionBox(
            stepNum: '2',
            title: isSi ? 'නියම කළ වෛද්‍යවරයා' : 'Prescribing Doctor',
            subtitle: isSi ? 'බෙහෙත් වට්ටෝරුව අනුමත කළ වෛද්‍යවරයා තෝරන්න' : 'Choose the doctor who authorized this prescription',
            accent: const Color(0xFF0D9488),
            gradientColors: const [Color(0xFFF0FDFA), Color(0xFFFFFFFF)],
            borderColor: const Color(0xFF99F6E4),
            child: auth.isDoctor
                ? Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFF5EEAD4)),
                    ),
                    child: Row(
                      children: [
                        const Icon(LucideIcons.stethoscope, size: 20, color: Color(0xFF0D9488)),
                        const SizedBox(width: 10),
                        Text(
                          '${auth.userName ?? 'Doctor'} (${isSi ? 'ඔබේ නමින් ස්වයංක්‍රීයව' : 'Signed as logged-in Doctor'})',
                          style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: Color(0xFF0F766E)),
                        ),
                      ],
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          ...doctors.map((d) {
                            final sel = !_useCustomDoctor && _selectedDoctorName == d.name;
                            return InkWell(
                              onTap: () => setState(() {
                                _useCustomDoctor = false;
                                _selectedDoctorName = d.name;
                              }),
                              borderRadius: BorderRadius.circular(14),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 160),
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                decoration: BoxDecoration(
                                  color: sel ? const Color(0xFF0D9488) : Colors.white,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: sel ? const Color(0xFF0D9488) : const Color(0xFF99F6E4),
                                    width: sel ? 1.8 : 1.2,
                                  ),
                                  boxShadow: sel
                                      ? [
                                          BoxShadow(
                                            color: const Color(0xFF0D9488).withValues(alpha: 0.22),
                                            blurRadius: 10,
                                            offset: const Offset(0, 3),
                                          ),
                                        ]
                                      : null,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      LucideIcons.stethoscope,
                                      size: 16,
                                      color: sel ? Colors.white : const Color(0xFF0D9488),
                                    ),
                                    const SizedBox(width: 8),
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          d.name,
                                          style: TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w800,
                                            color: sel ? Colors.white : AppColors.navy,
                                          ),
                                        ),
                                        Text(
                                          d.specialty,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w500,
                                            color: sel ? Colors.white.withValues(alpha: 0.85) : AppColors.muted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }),
                          InkWell(
                            onTap: () => setState(() => _useCustomDoctor = true),
                            borderRadius: BorderRadius.circular(14),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              decoration: BoxDecoration(
                                color: _useCustomDoctor ? const Color(0xFF4F46E5) : Colors.white,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: _useCustomDoctor ? const Color(0xFF4F46E5) : const Color(0xFFDDD6FE),
                                  width: 1.3,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    LucideIcons.userPlus,
                                    size: 16,
                                    color: _useCustomDoctor ? Colors.white : const Color(0xFF4F46E5),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    isSi ? 'වෙනත් වෛද්‍යවරයෙක්' : 'Other Doctor',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                      color: _useCustomDoctor ? Colors.white : const Color(0xFF4F46E5),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (_useCustomDoctor) ...[
                        const SizedBox(height: 12),
                        TextField(
                          controller: _customDoctorController,
                          onChanged: (_) => setState(() {}),
                          style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: AppColors.navy),
                          decoration: _styledInputDecoration(
                            hint: isSi ? 'වෛද්‍යවරයාගේ නම (උදා: Dr. Ruwan Silva)' : 'Enter doctor name (e.g. Dr. Ruwan Silva)',
                            prefixIcon: LucideIcons.stethoscope,
                          ),
                        ),
                      ],
                    ],
                  ),
          ),

          const SizedBox(height: 18),

          // ===============================================================
          // STEP 3 CARD: MEDICINE DETAILS + QUICK TEMPLATES + VISUAL PILLS
          // ===============================================================
          _buildSectionBox(
            stepNum: '3',
            title: isSi ? 'බෙහෙත් විස්තර' : 'Medicine Details',
            subtitle: isSi ? 'බහුලව භාවිතා වන බෙහෙත් තෝරන්න හෝ අලුතින් ටයිප් කරන්න' : 'Tap a quick template or enter custom medicine details',
            accent: const Color(0xFF6D28D9),
            gradientColors: const [Color(0xFFF8F7FF), Color(0xFFFFFFFF)],
            borderColor: const Color(0xFFE9D5FF),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Quick-fill medicine pills
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      isSi ? 'ඉක්මන් තේරීම්:' : 'Quick Fill:',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF6D28D9)),
                    ),
                    ...quickMeds.map((qm) {
                      return ActionChip(
                        avatar: const Icon(LucideIcons.sparkles, size: 13, color: Color(0xFF6D28D9)),
                        label: Text(
                          '${qm.name} ${qm.strength}',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.navy),
                        ),
                        backgroundColor: Colors.white,
                        side: const BorderSide(color: Color(0xFFDDD6FE)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        onPressed: () {
                          setState(() {
                            _medNameController.text = qm.name;
                            _strengthController.text = qm.strength;
                            _selectedForm = qm.form;
                            _doseAmountController.text = qm.dose;
                          });
                        },
                      );
                    }),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 3,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildFieldLabel(isSi ? 'බෙහෙතේ නම *' : 'Medicine Name *'),
                          TextField(
                            controller: _medNameController,
                            onChanged: (_) => setState(() {}),
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.navy),
                            decoration: _styledInputDecoration(
                              hint: 'e.g. Metformin, Donepezil, Amlodipine',
                              prefixIcon: LucideIcons.pill,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildFieldLabel(isSi ? 'මාත්‍රා ශක්තිය' : 'Strength'),
                          TextField(
                            controller: _strengthController,
                            onChanged: (_) => setState(() {}),
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.navy),
                            decoration: _styledInputDecoration(hint: 'e.g. 500mg'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildFieldLabel(isSi ? 'එක් වරකට ප්‍රමාණය' : 'Dose Amount'),
                          TextField(
                            controller: _doseAmountController,
                            onChanged: (_) => setState(() {}),
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.navy),
                            decoration: _styledInputDecoration(hint: '1 tablet'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _buildFieldLabel(isSi ? 'බෙහෙත් වර්ගය' : 'Medicine Form'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: PrescriptionForm.values.map((f) {
                    final sel = _selectedForm == f;
                    return InkWell(
                      onTap: () => setState(() => _selectedForm = f),
                      borderRadius: BorderRadius.circular(12),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
                        decoration: BoxDecoration(
                          color: sel ? const Color(0xFF6D28D9) : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: sel ? const Color(0xFF6D28D9) : const Color(0xFFDDD6FE),
                            width: 1.2,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(_formIcon(f), size: 15, color: sel ? Colors.white : const Color(0xFF6D28D9)),
                            const SizedBox(width: 6),
                            Text(
                              _formLabel(f, isSi),
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: sel ? Colors.white : AppColors.navy,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                _buildFieldLabel(isSi ? 'ආහාර වේලාව' : 'Meal Timing'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: MealTiming.values.map((m) {
                    final sel = _mealTiming == m;
                    return InkWell(
                      onTap: () => setState(() => _mealTiming = m),
                      borderRadius: BorderRadius.circular(12),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
                        decoration: BoxDecoration(
                          color: sel ? const Color(0xFF4F46E5) : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: sel ? const Color(0xFF4F46E5) : const Color(0xFFDDD6FE),
                            width: 1.2,
                          ),
                        ),
                        child: Text(
                          _mealLabel(m, isSi),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: sel ? Colors.white : AppColors.navy,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),

          // ===============================================================
          // STEP 4 CARD: VISUAL TIME-OF-DAY SCHEDULE + DURATION
          // ===============================================================
          _buildSectionBox(
            stepNum: '4',
            title: isSi ? 'දෛනික බෙහෙත් කාලසටහන' : 'Daily Dose Schedule & Duration',
            subtitle: isSi ? 'උදෑසන, දහවල්, සවස සහ රාත්‍රී මාත්‍රා සකසන්න' : 'Set Morning, Afternoon, Evening & Night doses with one tap',
            accent: const Color(0xFF4F46E5),
            gradientColors: const [Color(0xFFEEF2FF), Color(0xFFFFFFFF)],
            borderColor: const Color(0xFFC7D2FE),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LayoutBuilder(
                  builder: (ctx, c) {
                    final cols = c.maxWidth >= 560 ? 4 : 2;
                    final w = (c.maxWidth - (cols - 1) * 10) / cols;
                    return Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        SizedBox(
                          width: w,
                          child: _buildVisualDoseSlotCard(
                            label: isSi ? 'උදෑසන' : 'Morning',
                            timeHint: '6 - 11 AM',
                            icon: LucideIcons.sunrise,
                            color: const Color(0xFFD97706),
                            value: _pattern.morning,
                            onChanged: (v) => setState(() => _pattern = DosePattern(
                                  morning: v,
                                  afternoon: _pattern.afternoon,
                                  evening: _pattern.evening,
                                  night: _pattern.night,
                                )),
                          ),
                        ),
                        SizedBox(
                          width: w,
                          child: _buildVisualDoseSlotCard(
                            label: isSi ? 'දහවල්' : 'Afternoon',
                            timeHint: '12 - 3 PM',
                            icon: LucideIcons.sun,
                            color: const Color(0xFF0284C7),
                            value: _pattern.afternoon,
                            onChanged: (v) => setState(() => _pattern = DosePattern(
                                  morning: _pattern.morning,
                                  afternoon: v,
                                  evening: _pattern.evening,
                                  night: _pattern.night,
                                )),
                          ),
                        ),
                        SizedBox(
                          width: w,
                          child: _buildVisualDoseSlotCard(
                            label: isSi ? 'සවස' : 'Evening',
                            timeHint: '4 - 7 PM',
                            icon: LucideIcons.sunset,
                            color: const Color(0xFF7C3AED),
                            value: _pattern.evening,
                            onChanged: (v) => setState(() => _pattern = DosePattern(
                                  morning: _pattern.morning,
                                  afternoon: _pattern.afternoon,
                                  evening: v,
                                  night: _pattern.night,
                                )),
                          ),
                        ),
                        SizedBox(
                          width: w,
                          child: _buildVisualDoseSlotCard(
                            label: isSi ? 'රාත්‍රී' : 'Night',
                            timeHint: '8 - 11 PM',
                            icon: LucideIcons.moon,
                            color: const Color(0xFF0D9488),
                            value: _pattern.night,
                            onChanged: (v) => setState(() => _pattern = DosePattern(
                                  morning: _pattern.morning,
                                  afternoon: _pattern.afternoon,
                                  evening: _pattern.evening,
                                  night: v,
                                )),
                          ),
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 16),
                // Quick Duration Preset Chips
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      isSi ? 'කාලසීමාව:' : 'Quick Duration:',
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppColors.navy),
                    ),
                    ...[3, 5, 7, 14, 30].map((d) {
                      final isCur = _durationDaysController.text.trim() == '$d';
                      return ChoiceChip(
                        selected: isCur,
                        showCheckmark: false,
                        label: Text(
                          isSi ? 'දින $d' : '$d days',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: isCur ? Colors.white : AppColors.navy,
                          ),
                        ),
                        selectedColor: const Color(0xFF4F46E5),
                        backgroundColor: Colors.white,
                        side: const BorderSide(color: Color(0xFFDDD6FE)),
                        onSelected: (_) => setState(() => _durationDaysController.text = '$d'),
                      );
                    }),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildFieldLabel(isSi ? 'ආරම්භක දිනය' : 'Start Date'),
                          InkWell(
                            onTap: () async {
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: _startDate,
                                firstDate: DateTime.now().subtract(const Duration(days: 7)),
                                lastDate: DateTime.now().add(const Duration(days: 90)),
                              );
                              if (picked != null) setState(() => _startDate = picked);
                            },
                            borderRadius: BorderRadius.circular(14),
                            child: InputDecorator(
                              decoration: _styledInputDecoration(hint: '', prefixIcon: LucideIcons.calendar),
                              child: Text(
                                '${_startDate.day}/${_startDate.month}/${_startDate.year}',
                                style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: AppColors.navy),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildFieldLabel(isSi ? 'දින ගණන' : 'Duration'),
                          TextField(
                            controller: _durationDaysController,
                            keyboardType: TextInputType.number,
                            onChanged: (_) => setState(() {}),
                            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: AppColors.navy),
                            decoration: _styledInputDecoration(hint: '7', suffixText: isSi ? 'දින' : 'days'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildFieldLabel(isSi ? 'ක්‍රමය' : 'Type'),
                          DropdownButtonFormField<PrescriptionType>(
                            initialValue: _rxType,
                            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: AppColors.navy),
                            decoration: _styledInputDecoration(hint: ''),
                            items: [
                              DropdownMenuItem(value: PrescriptionType.regular, child: Text(isSi ? 'නිතිපතා' : 'Regular')),
                              DropdownMenuItem(value: PrescriptionType.prn, child: Text(isSi ? 'අවශ්‍ය විට' : 'PRN')),
                              DropdownMenuItem(value: PrescriptionType.once, child: Text(isSi ? 'එක් වරක්' : 'One-Time')),
                            ],
                            onChanged: (v) {
                              if (v != null) setState(() => _rxType = v);
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _buildFieldLabel(isSi ? 'විශේෂ උපදෙස් (විකල්ප)' : 'Special Instructions (Optional)'),
                TextField(
                  controller: _instructionsController,
                  maxLines: 2,
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: AppColors.navy),
                  decoration: _styledInputDecoration(
                    hint: isSi ? 'උදා: වතුර වීදුරුවක් සමඟ කෑමට පසු ලබා දෙන්න' : 'e.g. Take with plenty of water after meals',
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 22),

          // Submit CTA Button
          SizedBox(
            width: double.infinity,
            height: 54,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF312E81), Color(0xFF6D28D9), Color(0xFF0D9488)],
                ),
                borderRadius: BorderRadius.circular(15),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF4F46E5).withValues(alpha: 0.28),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: ElevatedButton.icon(
                onPressed: repo.isSaving ? null : () => _handlePrescribeSubmit(isSi),
                icon: repo.isSaving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                      )
                    : const Icon(LucideIcons.checkCircle2, size: 20),
                label: Text(
                  repo.isSaving
                      ? (isSi ? 'දත්ත ගබඩාවට සුරකිමින්...' : 'Saving to Database...')
                      : (isSi
                          ? 'සුරැක දිනපතා බෙහෙත් පුවරුවට එක් කරන්න'
                          : 'Save Prescription & Schedule on Live Board'),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  shadowColor: Colors.transparent,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                  textStyle: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScrollResidentTile(Resident r, bool isSi) {
    final selected = _selectedResident?.id == r.id;
    final dName = _displayResidentName(r, isSi);
    return InkWell(
      onTap: () => setState(() => _selectedResident = r),
      borderRadius: BorderRadius.circular(13),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
        decoration: BoxDecoration(
          gradient: selected
              ? const LinearGradient(colors: [Color(0xFFEEF2FF), Color(0xFFF5F3FF)])
              : null,
          color: selected ? null : const Color(0xFFFAF9FF),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: selected ? const Color(0xFF4F46E5) : const Color(0xFFE2E0F8),
            width: selected ? 1.8 : 1.0,
          ),
        ),
        child: Row(
          children: [
            CarevoraAvatar(
              avatarUrl: r.avatarUrl,
              radius: 18,
              initials: dName
                  .split(' ')
                  .where((p) => p.isNotEmpty)
                  .take(2)
                  .map((p) => p[0])
                  .join()
                  .toUpperCase(),
              backgroundColor: selected ? const Color(0xFF4F46E5) : const Color(0xFFEDE9FE),
              foregroundColor: selected ? Colors.white : const Color(0xFF4F46E5),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    dName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: selected ? const Color(0xFF312E81) : AppColors.navy,
                    ),
                  ),
                  Text(
                    isSi ? 'කාමරය ${r.roomNo} • #${r.id}' : 'Room ${r.roomNo} • #${r.id}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, color: AppColors.muted, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
            if (selected)
              const Icon(Icons.check_circle_rounded, size: 18, color: Color(0xFF4F46E5)),
          ],
        ),
      ),
    );
  }

  Widget _buildVisualDoseSlotCard({
    required String label,
    required String timeHint,
    required IconData icon,
    required Color color,
    required num value,
    required ValueChanged<num> onChanged,
  }) {
    final active = value > 0;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: active ? color.withValues(alpha: 0.09) : Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: active ? color : const Color(0xFFE2E8F0),
          width: active ? 1.8 : 1.1,
        ),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 16, color: active ? color : AppColors.muted),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: active ? color : AppColors.navy,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            timeHint,
            style: const TextStyle(fontSize: 10.5, color: AppColors.muted, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              InkWell(
                onTap: () {
                  if (value > 0) {
                    onChanged(value > 1 ? value - 1 : (value == 1 ? 0.5 : 0));
                  }
                },
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: active ? color.withValues(alpha: 0.16) : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(Icons.remove_rounded, size: 16, color: active ? color : AppColors.muted),
                ),
              ),
              SizedBox(
                width: 38,
                child: Center(
                  child: Text(
                    value.toString(),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      color: active ? color : const Color(0xFF94A3B8),
                    ),
                  ),
                ),
              ),
              InkWell(
                onTap: () => onChanged(value == 0 ? 0.5 : (value == 0.5 ? 1 : value + 1)),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: active ? color : const Color(0xFFEDE9FE),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    Icons.add_rounded,
                    size: 16,
                    color: active ? Colors.white : const Color(0xFF4F46E5),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLivePreviewCard(AuthState auth, bool isSi) {
    final res = _selectedResident;
    final med = _medNameController.text.trim();
    final str = _strengthController.text.trim();
    final dur = int.tryParse(_durationDaysController.text.trim());
    final String? docName = auth.isDoctor
        ? (auth.userName?.trim().isNotEmpty == true ? auth.userName!.trim() : 'Doctor')
        : (_useCustomDoctor
            ? (_customDoctorController.text.trim().isEmpty ? null : _customDoctorController.text.trim())
            : _selectedDoctorName);
    final slotsPerDay = [
      _pattern.morning > 0,
      _pattern.afternoon > 0,
      _pattern.evening > 0,
      _pattern.night > 0,
    ].where((b) => b).length;

    final String medDisplay = med.isEmpty
        ? '--'
        : [
            med,
            if (str.isNotEmpty) str,
            if (_selectedForm != null) '(${_formLabel(_selectedForm!, isSi)})',
          ].join(' ');

    final String durationDisplay = dur == null || dur <= 0
        ? (isSi ? 'තෝරා නැත' : 'Not selected yet')
        : (slotsPerDay > 0
            ? (isSi
                ? 'දින $dur (මුළු වාර ${slotsPerDay * dur.clamp(1, 30)})'
                : '$dur days (${slotsPerDay * dur.clamp(1, 30)} scheduled doses)')
            : (isSi ? 'දින $dur' : '$dur days'));

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFF5F3FF), Color(0xFFFFFFFF), Color(0xFFF0FDFA)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFDDD6FE), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF4F46E5).withValues(alpha: 0.08),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF4F46E5), Color(0xFF0D9488)],
                  ),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(LucideIcons.fileCheck2, size: 20, color: Colors.white),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isSi ? 'බෙහෙත් වට්ටෝරු පෙරදසුන' : 'Live Prescription Preview',
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: AppColors.navy),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isSi ? 'දිනපතා බෙහෙත් පුවරුවට ස්වයංක්‍රීයව එක් වේ' : 'Auto-syncs to Live Medicine Board',
                      style: const TextStyle(fontSize: 12.5, color: AppColors.muted, fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          const Divider(height: 1, color: Color(0xFFDDD6FE)),
          const SizedBox(height: 16),
          _buildPreviewRow(
            LucideIcons.user,
            isSi ? 'නේවාසිකයා' : 'Resident',
            res != null
                ? '${_displayResidentName(res, isSi)} (${isSi ? 'කාමරය' : 'Room'} ${res.roomNo})'
                : (isSi ? 'තෝරා නැත' : 'Not selected yet'),
          ),
          _buildPreviewRow(
            LucideIcons.stethoscope,
            isSi ? 'වෛද්‍යවරයා' : 'Doctor',
            docName ?? (isSi ? 'තෝරා නැත' : 'Not selected yet'),
          ),
          _buildPreviewRow(
            LucideIcons.pill,
            isSi ? 'බෙහෙත' : 'Medicine',
            medDisplay,
          ),
          _buildPreviewRow(
            LucideIcons.utensils,
            isSi ? 'ආහාර වේලාව' : 'Meal Timing',
            _mealTiming != null ? _mealLabel(_mealTiming!, isSi) : (isSi ? 'තෝරා නැත' : 'Not selected yet'),
          ),
          _buildPreviewRow(
            LucideIcons.calendarDays,
            isSi ? 'කාලසීමාව' : 'Duration',
            durationDisplay,
          ),
          const SizedBox(height: 16),
          Text(
            isSi ? 'සක්‍රීය දෛනික වේලාවන්' : 'Active Daily Slots',
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppColors.navy),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildSlotPreviewBadge(isSi ? 'උදෑසන' : 'Morning', _pattern.morning, const Color(0xFFD97706)),
              _buildSlotPreviewBadge(isSi ? 'දහවල්' : 'Afternoon', _pattern.afternoon, const Color(0xFF0284C7)),
              _buildSlotPreviewBadge(isSi ? 'සවස' : 'Evening', _pattern.evening, const Color(0xFF7C3AED)),
              _buildSlotPreviewBadge(isSi ? 'රාත්‍රී' : 'Night', _pattern.night, const Color(0xFF0D9488)),
            ],
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFECFDF5),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFA7F3D0)),
            ),
            child: Row(
              children: [
                const Icon(LucideIcons.database, size: 18, color: Color(0xFF059669)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    isSi
                        ? 'සුරැකි විගස දත්ත ගබඩාවේ ස්ථිරව ගබඩා වී දිනපතා බෙහෙත් පුවරුවේ දිස්වේ.'
                        : 'Saved permanently to the database and immediately live on the Medicine Board.',
                    style: const TextStyle(fontSize: 12.5, color: Color(0xFF065F46), fontWeight: FontWeight.w600, height: 1.35),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPreviewRow(IconData icon, String label, String value) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFEDE9FE)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: const Color(0xFF6D28D9)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(fontSize: 11.5, color: AppColors.muted, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.navy),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSlotPreviewBadge(String label, num dose, Color color) {
    final active = dose > 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: active ? color.withValues(alpha: 0.13) : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: active ? color.withValues(alpha: 0.45) : const Color(0xFFE2E8F0)),
      ),
      child: Text(
        '$label: ${active ? dose : '-'}',
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w800,
          color: active ? color : const Color(0xFF94A3B8),
        ),
      ),
    );
  }

  /// Right-column Card 2: Live Step-by-Step Safety Checklist & Readiness Bar
  Widget _buildSafetyChecklistCard(AuthState auth, bool isSi) {
    final hasResident = _selectedResident != null;
    final hasDoctor = auth.isDoctor ||
        (_useCustomDoctor
            ? _customDoctorController.text.trim().isNotEmpty
            : (_selectedDoctorName != null && _selectedDoctorName!.isNotEmpty));
    final hasMed = _medNameController.text.trim().isNotEmpty &&
        _selectedForm != null &&
        _mealTiming != null;
    final durVal = int.tryParse(_durationDaysController.text.trim());
    final hasSchedule = _pattern.hasAnyDose && durVal != null && durVal > 0;

    final medLower = _medNameController.text.trim().toLowerCase();
    final hasDuplicate = hasResident &&
        medLower.isNotEmpty &&
        ref.watch(prescriptionsProvider).any(
              (rx) =>
                  rx.residentId == _selectedResident!.id &&
                  rx.status == PrescriptionStatus.active &&
                  rx.medicineName.toLowerCase() == medLower,
            );

    final completedSteps = [hasResident, hasDoctor, hasMed, hasSchedule].where((b) => b).length;
    final pct = completedSteps / 4.0;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E0F8), width: 1.3),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF4F46E5).withValues(alpha: 0.05),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: const Color(0xFFEDE9FE),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(LucideIcons.shieldCheck, size: 18, color: Color(0xFF4F46E5)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isSi ? 'සායනික ආරක්ෂණ පරීක්ෂාව' : 'Prescription Safety Check',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.navy),
                    ),
                    Text(
                      isSi ? 'සම්පූර්ණ කළ පියවර: $completedSteps / 4' : '$completedSteps of 4 steps ready',
                      style: const TextStyle(fontSize: 12, color: AppColors.muted, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: completedSteps == 4 ? const Color(0xFFDCFCE7) : const Color(0xFFEEF2FF),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${(pct * 100).round()}%',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    color: completedSteps == 4 ? const Color(0xFF047857) : const Color(0xFF4F46E5),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: pct,
              minHeight: 7,
              backgroundColor: const Color(0xFFEDE9FE),
              valueColor: AlwaysStoppedAnimation<Color>(
                completedSteps == 4 ? const Color(0xFF059669) : const Color(0xFF4F46E5),
              ),
            ),
          ),
          const SizedBox(height: 14),
          _buildCheckItem(isSi ? 'නේවාසිකයා තෝරා ඇත' : 'Resident selected', hasResident),
          _buildCheckItem(isSi ? 'නියම කළ වෛද්‍යවරයා තෝරා ඇත' : 'Prescribing doctor assigned', hasDoctor),
          _buildCheckItem(isSi ? 'බෙහෙත, වර්ගය සහ ආහාර වේලාව' : 'Medicine, form & meal timing', hasMed),
          _buildCheckItem(isSi ? 'දෛනික මාත්‍රාව සහ දින ගණන' : 'Daily dose slots & duration', hasSchedule),
          if (hasDuplicate) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFFCD34D)),
              ),
              child: Row(
                children: [
                  const Icon(LucideIcons.alertTriangle, size: 15, color: Color(0xFFB45309)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isSi
                          ? 'අවවාදයයි: මෙම බෙහෙත දැනටමත් මෙම නේවාසිකයාට සක්‍රීයයි!'
                          : 'Notice: Resident already has an active prescription for this medicine.',
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF92400E)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCheckItem(String text, bool done) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(
            done ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
            size: 17,
            color: done ? const Color(0xFF059669) : const Color(0xFFCBD5E1),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                fontWeight: done ? FontWeight.w700 : FontWeight.w500,
                color: done ? AppColors.navy : AppColors.muted,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Right-column Card 3: Selected Resident's Active Medicines OR Recent DB Prescriptions
  Widget _buildResidentActiveMedsCard(bool isSi) {
    final allRx = ref.watch(prescriptionsProvider);
    final residents = ref.watch(residentsProvider);
    final sel = _selectedResident;

    final list = sel != null
        ? allRx.where((r) => r.residentId == sel.id && r.status == PrescriptionStatus.active).toList()
        : allRx.where((r) => r.status == PrescriptionStatus.active).take(4).toList();

    final title = sel != null
        ? (isSi
            ? '${_displayResidentName(sel, true)} ගේ දැනට ඇති බෙහෙත්'
            : '${_displayResidentName(sel, false)}\'s Active Medicines')
        : (isSi ? 'මෑතදී එක් කළ බෙහෙත් වට්ටෝරු' : 'Recent Active Prescriptions');

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E0F8), width: 1.3),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF4F46E5).withValues(alpha: 0.05),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0FDFA),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(LucideIcons.pill, size: 18, color: Color(0xFF0D9488)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.navy),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFCCFBF1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${list.length}',
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: Color(0xFF0F766E)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (list.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Text(
                sel != null
                    ? (isSi
                        ? 'මෙම නේවාසිකයාට දැනට සක්‍රීය බෙහෙත් වට්ටෝරු කිසිවක් නැත.'
                        : 'No active prescriptions recorded for this resident yet.')
                    : (isSi
                        ? 'තවම සක්‍රීය බෙහෙත් වට්ටෝරු කිසිවක් නොමැත.'
                        : 'No active prescriptions recorded yet.'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
              ),
            )
          else
            Column(
              children: list.take(4).map((rx) {
                final r = residents.where((item) => item.id == rx.residentId).firstOrNull;
                final rLabel = r != null ? _displayResidentName(r, isSi) : '#${rx.residentId}';
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFAF9FF),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFEDE9FE)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${rx.medicineName} ${rx.strength}'.trim(),
                              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppColors.navy),
                            ),
                            Text(
                              sel != null
                                  ? '${rx.doctorId} • ${_mealLabel(rx.mealTiming, isSi)}'
                                  : '$rLabel • ${rx.doctorId}',
                              style: const TextStyle(fontSize: 11.5, color: AppColors.muted, fontWeight: FontWeight.w500),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEDE9FE),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          rx.pattern.summary,
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF4F46E5)),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }

  /// Right-column Card 4: Live Board Time Windows Reference Guide
  Widget _buildShiftScheduleGuideCard(bool isSi) {
    final slots = [
      (icon: LucideIcons.sunrise, name: isSi ? 'උදෑසන' : 'Morning', time: '6:00 AM – 11:00 AM', color: const Color(0xFFD97706)),
      (icon: LucideIcons.sun, name: isSi ? 'දහවල්' : 'Afternoon', time: '12:00 PM – 3:00 PM', color: const Color(0xFF0284C7)),
      (icon: LucideIcons.sunset, name: isSi ? 'සවස' : 'Evening', time: '4:00 PM – 7:00 PM', color: const Color(0xFF7C3AED)),
      (icon: LucideIcons.moon, name: isSi ? 'රාත්‍රී' : 'Night', time: '8:00 PM – 11:00 PM', color: const Color(0xFF0D9488)),
    ];

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFF8F7FF), Color(0xFFF0FDFA)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFDDD6FE), width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.clock, size: 18, color: Color(0xFF4F46E5)),
              const SizedBox(width: 8),
              Text(
                isSi ? 'බෙහෙත් පුවරුවේ වේලාවන්' : 'Medicine Board Shift Windows',
                style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w900, color: AppColors.navy),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...slots.map((s) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: s.color.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(s.icon, size: 14, color: s.color),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      s.name,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.navy),
                    ),
                  ),
                  Text(
                    s.time,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.muted),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  // ============================================================================
  // TAB 1: PERSISTED PRESCRIPTIONS LIST
  // ============================================================================
  Widget _buildPrescriptionsListTab(AuthState auth, dynamic repo, bool isSi) {
    final residents = ref.watch(residentsProvider);
    final prescriptions = ref.watch(prescriptionsProvider);

    final filtered = prescriptions.where((rx) {
      if (_statusFilter != null && rx.status != _statusFilter) return false;
      if (_rxSearchQuery.trim().isEmpty) return true;
      final q = _rxSearchQuery.trim().toLowerCase();
      final res = residents.where((r) => r.id == rx.residentId).firstOrNull;
      final resName = res?.name.toLowerCase() ?? '';
      return rx.medicineName.toLowerCase().contains(q) ||
          rx.doctorId.toLowerCase().contains(q) ||
          resName.contains(q);
    }).toList();

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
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
              SizedBox(
                width: 300,
                child: TextField(
                  onChanged: (v) => setState(() => _rxSearchQuery = v),
                  decoration: InputDecoration(
                    hintText: isSi ? 'බෙහෙත, නේවාසිකයා හෝ වෛද්‍යවරයා...' : 'Search medicine, resident, or doctor...',
                    prefixIcon: const Icon(LucideIcons.search, size: 16),
                    isDense: true,
                    filled: true,
                    fillColor: const Color(0xFFF8F7FF),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: Text(isSi ? 'සියල්ල' : 'All'),
                    selected: _statusFilter == null,
                    selectedColor: const Color(0xFF4F46E5),
                    labelStyle: TextStyle(
                      color: _statusFilter == null ? Colors.white : AppColors.navy,
                      fontWeight: FontWeight.w700,
                    ),
                    onSelected: (_) => setState(() => _statusFilter = null),
                  ),
                  ChoiceChip(
                    label: Text(isSi ? 'සක්‍රීය' : 'Active'),
                    selected: _statusFilter == PrescriptionStatus.active,
                    selectedColor: const Color(0xFF059669),
                    labelStyle: TextStyle(
                      color: _statusFilter == PrescriptionStatus.active ? Colors.white : AppColors.navy,
                      fontWeight: FontWeight.w700,
                    ),
                    onSelected: (_) => setState(() => _statusFilter = PrescriptionStatus.active),
                  ),
                  ChoiceChip(
                    label: Text(isSi ? 'නවතා දැමූ' : 'Stopped'),
                    selected: _statusFilter == PrescriptionStatus.stopped,
                    selectedColor: const Color(0xFFDC2626),
                    labelStyle: TextStyle(
                      color: _statusFilter == PrescriptionStatus.stopped ? Colors.white : AppColors.navy,
                      fontWeight: FontWeight.w700,
                    ),
                    onSelected: (_) => setState(() => _statusFilter = PrescriptionStatus.stopped),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (filtered.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 44),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                children: [
                  const Icon(LucideIcons.pill, size: 34, color: AppColors.muted),
                  const SizedBox(height: 10),
                  Text(
                    isSi ? 'බෙහෙත් වට්ටෝරු තවම නොමැත' : 'No Prescriptions Recorded Yet',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.navy),
                  ),
                  const SizedBox(height: 6),
                  ElevatedButton.icon(
                    onPressed: () => setState(() => _selectedTabIndex = 0),
                    icon: const Icon(LucideIcons.plus, size: 15),
                    label: Text(isSi ? 'පළමු බෙහෙත් වට්ටෝරුව එක් කරන්න' : 'Record First Prescription'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF4F46E5),
                      foregroundColor: Colors.white,
                    ),
                  ),
                ],
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: filtered.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (ctx, i) {
                final rx = filtered[i];
                final res = residents.where((r) => r.id == rx.residentId).firstOrNull;
                final isActive = rx.status == PrescriptionStatus.active;
                final resDisplay = res != null
                    ? '${_displayResidentName(res, isSi)} (${isSi ? 'කාමරය' : 'Room'} ${res.roomNo})'
                    : (isSi ? 'නේවාසිකයා #${rx.residentId}' : 'Resident #${rx.residentId}');

                return Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isActive ? const Color(0xFFFAF9FF) : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isActive ? const Color(0xFFDDD6FE) : AppColors.border,
                    ),
                  ),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 14,
                    runSpacing: 12,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CarevoraAvatar(
                            avatarUrl: res?.avatarUrl,
                            radius: 22,
                            initials: (res?.name ?? 'R').split(' ').where((p) => p.isNotEmpty).take(2).map((p) => p[0]).join().toUpperCase(),
                            backgroundColor: const Color(0xFFEDE9FE),
                            foregroundColor: const Color(0xFF4F46E5),
                          ),
                          const SizedBox(width: 12),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '${rx.medicineName} ${rx.strength}',
                                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.navy),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: isActive ? const Color(0xFFDCFCE7) : const Color(0xFFFEE2E2),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      isActive
                                          ? (isSi ? 'සක්‍රීය' : 'ACTIVE')
                                          : (isSi ? 'නවතා දැමූ' : 'STOPPED'),
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                        color: isActive ? const Color(0xFF047857) : const Color(0xFFDC2626),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '$resDisplay • ${rx.doctorId}',
                                style: const TextStyle(fontSize: 12, color: AppColors.body, fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                children: [
                                  _buildMiniPill('${isSi ? 'රටාව' : 'Pattern'}: ${rx.pattern.summary}', const Color(0xFF4F46E5)),
                                  _buildMiniPill(_mealLabel(rx.mealTiming, isSi), const Color(0xFF0D9488)),
                                  _buildMiniPill('${rx.durationDays} ${isSi ? 'දින' : 'days'}', const Color(0xFF64748B)),
                                ],
                              ),
                            ],
                          ),
                        ],
                      ),
                      if (isActive)
                        OutlinedButton.icon(
                          onPressed: () => _confirmStopPrescription(rx, auth, isSi),
                          icon: const Icon(LucideIcons.stopCircle, size: 15),
                          label: Text(isSi ? 'නවතන්න' : 'Stop'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFFDC2626),
                            side: const BorderSide(color: Color(0xFFFCA5A5)),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildMiniPill(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color),
      ),
    );
  }

  Future<void> _confirmStopPrescription(Prescription rx, AuthState auth, bool isSi) async {
    final reasonCtrl = TextEditingController();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          isSi ? 'බෙහෙත නවතන්නද?' : 'Stop Prescription?',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isSi
                  ? '${rx.medicineName} (${rx.strength}) සක්‍රීය බෙහෙත් පුවරුවෙන් ඉවත් වේ.'
                  : 'Stop ${rx.medicineName} (${rx.strength}) and remove upcoming pending doses?',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonCtrl,
              decoration: InputDecoration(
                labelText: isSi ? 'හේතුව (විකල්ප)' : 'Reason (Optional)',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(isSi ? 'නැත' : 'Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFDC2626), foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(isSi ? 'නවතන්න' : 'Stop Medicine'),
          ),
        ],
      ),
    );

    if (confirm == true && mounted) {
      final ok = await ref.read(mockDataRepositoryProvider).stopPrescriptionInDb(
            rxId: rx.id,
            reason: reasonCtrl.text.trim().isEmpty ? 'Stopped by care team' : reasonCtrl.text.trim(),
            userId: auth.userName ?? 'Caregiver',
            token: auth.token,
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: ok ? const Color(0xFF059669) : const Color(0xFFDC2626),
            content: Text(
              ok
                  ? (isSi ? 'බෙහෙත සාර්ථකව නවතා දැමුවා.' : 'Prescription stopped and updated in database.')
                  : (isSi ? 'යාවත්කාලීන කිරීම අසාර්ථකයි.' : 'Failed to stop prescription.'),
            ),
          ),
        );
      }
    }
    reasonCtrl.dispose();
  }
}

/// Unique Doctor Prescribing Ambient Animation:
/// Gentle flowing ECG clinical heartbeat waveforms, floating translucent Rx medical shields,
/// and soft orbiting stethoscope/care halos along the page margins.
class _DoctorPrescribingAmbientBackdrop extends StatefulWidget {
  const _DoctorPrescribingAmbientBackdrop();

  @override
  State<_DoctorPrescribingAmbientBackdrop> createState() =>
      _DoctorPrescribingAmbientBackdropState();
}

class _DoctorPrescribingAmbientBackdropState
    extends State<_DoctorPrescribingAmbientBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 22),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, _) => CustomPaint(
          painter: _DoctorPrescribingAmbientPainter(t: _ctrl.value),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _DoctorPrescribingAmbientPainter extends CustomPainter {
  final double t;

  const _DoctorPrescribingAmbientPainter({required this.t});

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final angle = t * 2 * math.pi;

    // 1. Soft pastel clinical corner washes (indigo, violet, mint-teal)
    _drawGlow(
      canvas,
      Offset(size.width * 0.05 + math.sin(angle) * 20, size.height * 0.14),
      210,
      const Color(0xFF4F46E5).withValues(alpha: 0.095),
    );
    _drawGlow(
      canvas,
      Offset(size.width * 0.95 + math.cos(angle) * 20, size.height * 0.20),
      220,
      const Color(0xFF0D9488).withValues(alpha: 0.095),
    );
    _drawGlow(
      canvas,
      Offset(size.width * 0.94, size.height * 0.84 + math.sin(angle * 0.8) * 18),
      220,
      const Color(0xFF7C3AED).withValues(alpha: 0.085),
    );
    _drawGlow(
      canvas,
      Offset(size.width * 0.06, size.height * 0.82 + math.cos(angle * 0.85) * 18),
      200,
      const Color(0xFF0EA5E9).withValues(alpha: 0.08),
    );

    // 2. Flowing clinical ECG Heartbeat Wave ribbons on upper & lower edges
    _drawEcgLine(
      canvas,
      size,
      baseY: size.height * 0.30,
      shift: t,
      color: const Color(0xFF6D28D9).withValues(alpha: 0.13),
    );
    _drawEcgLine(
      canvas,
      size,
      baseY: size.height * 0.72,
      shift: (t + 0.45) % 1.0,
      color: const Color(0xFF0D9488).withValues(alpha: 0.13),
    );

    // 3. Floating translucent Medical Shield & Prescription Checklist motifs in side gutters
    const shields = [
      (0.022, 0.24, 0.00, Color(0xFF4F46E5)),
      (0.978, 0.36, 0.25, Color(0xFF0D9488)),
      (0.025, 0.64, 0.50, Color(0xFF7C3AED)),
      (0.975, 0.74, 0.75, Color(0xFF0EA5E9)),
    ];

    for (final s in shields) {
      final (rx, startY, offset, color) = s;
      final lt = (t + offset) % 1.0;
      final yPos = ((startY - lt * 0.24) % 1.0 + 1.0) % 1.0;
      final sway = math.sin(lt * 2 * math.pi + rx * 5.0) * 8.0;
      final pulse = 0.5 + 0.5 * math.sin(lt * 4 * math.pi);
      final c = Offset(size.width * rx + sway, size.height * yPos);
      _drawMedicalShield(
        canvas,
        c,
        13.0 + pulse * 2.0,
        color.withValues(alpha: 0.16 + pulse * 0.10),
      );
    }
  }

  void _drawGlow(Canvas canvas, Offset c, double r, Color color) {
    final p = Paint()
      ..shader = RadialGradient(
        colors: [color, color.withValues(alpha: 0.0)],
      ).createShader(Rect.fromCircle(center: c, radius: r));
    canvas.drawCircle(c, r, p);
  }

  void _drawEcgLine(
    Canvas canvas,
    Size size, {
    required double baseY,
    required double shift,
    required Color color,
  }) {
    final path = Path();
    const double segmentWidth = 220.0;
    final double startX = -segmentWidth + (shift * segmentWidth);

    bool first = true;
    for (double x = startX; x < size.width + segmentWidth; x += segmentWidth) {
      final pts = [
        Offset(x, baseY),
        Offset(x + 70, baseY),
        Offset(x + 84, baseY - 7),
        Offset(x + 94, baseY + 6),
        Offset(x + 106, baseY - 26),
        Offset(x + 118, baseY + 14),
        Offset(x + 130, baseY - 4),
        Offset(x + 148, baseY),
        Offset(x + segmentWidth, baseY),
      ];
      for (final pt in pts) {
        if (first) {
          path.moveTo(pt.dx, pt.dy);
          first = false;
        } else {
          path.lineTo(pt.dx, pt.dy);
        }
      }
    }

    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeJoin = StrokeJoin.round,
    );
  }

  void _drawMedicalShield(Canvas canvas, Offset c, double r, Color color) {
    final path = Path()
      ..moveTo(c.dx, c.dy - r)
      ..lineTo(c.dx + r * 0.82, c.dy - r * 0.55)
      ..lineTo(c.dx + r * 0.72, c.dy + r * 0.25)
      ..quadraticBezierTo(c.dx, c.dy + r * 1.05, c.dx, c.dy + r * 1.05)
      ..quadraticBezierTo(c.dx, c.dy + r * 1.05, c.dx - r * 0.72, c.dy + r * 0.25)
      ..lineTo(c.dx - r * 0.82, c.dy - r * 0.55)
      ..close();

    canvas.drawPath(path, Paint()..color = color.withValues(alpha: color.a * 0.45));
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = color,
    );

    // Subtle mini medical cross inside shield
    final arm = r * 0.34;
    final p = Paint()
      ..color = color
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(c.dx - arm, c.dy), Offset(c.dx + arm, c.dy), p);
    canvas.drawLine(Offset(c.dx, c.dy - arm), Offset(c.dx, c.dy + arm), p);
  }

  @override
  bool shouldRepaint(covariant _DoctorPrescribingAmbientPainter oldDelegate) =>
      oldDelegate.t != t;
}
