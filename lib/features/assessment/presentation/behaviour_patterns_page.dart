import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/localization/app_language.dart';
import '../../../core/theme/app_colors.dart';
import '../../auth/application/auth_controller.dart';
import '../application/behaviour_patterns_service.dart';
import '../application/social_audit_service.dart';
import '../data/behaviour_patterns_catalog.dart';
import '../domain/behaviour_patterns_models.dart';
import 'widgets/behaviour_patterns/behaviour_cues_explorer.dart';
import 'widgets/behaviour_patterns/behaviour_observation_dialog.dart';
import 'widgets/behaviour_patterns/behaviour_observation_history_view.dart';
import 'widgets/behaviour_patterns/behaviour_quiz_mastery_view.dart';

/// Independent Carevora Behaviour Patterns module (Option A).
///
/// Serves both Caregivers and Doctors on one shared architecture with
/// role-friendly views, structured non-diagnostic Look-for Care Cues,
/// isolated Observation Checklist & History, and Scenario-Based Mastery Quiz.
class BehaviourPatternsPage extends ConsumerStatefulWidget {
  final String? initialResidentId;

  const BehaviourPatternsPage({super.key, this.initialResidentId});

  @override
  ConsumerState<BehaviourPatternsPage> createState() =>
      _BehaviourPatternsPageState();
}

class _BehaviourPatternsPageState extends ConsumerState<BehaviourPatternsPage> {
  // 0 = Categories & Look-for Cues, 1 = Observation Checklist & History, 2 = Quiz & Mastery
  int _activeTabIndex = 0;
  BehaviourCategory _selectedCategory = BehaviourCategory.bodyPosture;

  List<ResidentAuditDirectoryItem> _residents = [];
  int? _selectedResidentId; // null => All Residents view
  List<BehaviourObservationRecord> _observations = [];
  Map<String, int> _quizAnswers = {};
  ExistingAiReferenceSnapshot? _existingAiSnapshot;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    if (widget.initialResidentId != null) {
      _selectedResidentId = int.tryParse(widget.initialResidentId!);
    }
    _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    final token = ref.read(authProvider).state.token;
    final results = await Future.wait([
      BehaviourPatternsService.fetchResidents(token: token),
      BehaviourPatternsService.loadObservations(),
      BehaviourPatternsService.loadQuizAnswers(),
    ]);

    final residents = results[0] as List<ResidentAuditDirectoryItem>;
    final obs = results[1] as List<BehaviourObservationRecord>;
    final quiz = results[2] as Map<String, int>;

    ExistingAiReferenceSnapshot? aiRef;
    final targetId = _selectedResidentId ??
        (residents.isNotEmpty ? residents.first.residentId : null);
    if (targetId != null) {
      aiRef = await BehaviourPatternsService.fetchReadOnlyExistingAiSnapshot(
        residentId: targetId,
        token: token,
      );
    }

    if (mounted) {
      setState(() {
        _residents = residents;
        _observations = obs;
        _quizAnswers = quiz;
        _existingAiSnapshot = aiRef;
        _isLoading = false;
      });
    }
  }

  Future<void> _onResidentChanged(int? residentId) async {
    setState(() {
      _selectedResidentId = residentId;
      _existingAiSnapshot = null;
    });
    final token = ref.read(authProvider).state.token;
    final lookupId = residentId ??
        (_residents.isNotEmpty ? _residents.first.residentId : null);
    if (lookupId != null) {
      final aiRef =
          await BehaviourPatternsService.fetchReadOnlyExistingAiSnapshot(
        residentId: lookupId,
        token: token,
      );
      if (mounted) {
        setState(() => _existingAiSnapshot = aiRef);
      }
    }
  }

  Future<void> _openObservationDialog({
    BehaviourCategory? category,
    String? behaviourId,
    BehaviourObservationRecord? existing,
  }) async {
    if (_residents.isEmpty) return;
    final auth = ref.read(authProvider).state;
    final isSinhala = ref.read(languageProvider).isSinhala;
    final initialResId = _selectedResidentId ?? _residents.first.residentId;
    final recorderName = (auth.userName != null && auth.userName!.trim().isNotEmpty)
        ? auth.userName!.trim()
        : (auth.isDoctor ? 'Dr. Care Specialist' : 'Caregiver Staff');
    final recorderRole = auth.isDoctor ? 'Doctor' : 'Caregiver';

    final saved = await showDialog<BehaviourObservationRecord>(
      context: context,
      builder: (_) => BehaviourObservationDialog(
        residents: _residents,
        initialResidentId: initialResId,
        initialCategory: category ?? _selectedCategory,
        initialBehaviourId: behaviourId,
        existingRecord: existing,
        recorderName: recorderName,
        recorderRole: recorderRole,
        isSinhala: isSinhala,
      ),
    );

    if (saved != null) {
      final updated = await BehaviourPatternsService.upsertObservation(saved);
      if (mounted) {
        setState(() {
          _observations = updated;
          _activeTabIndex = 1;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppColors.primary,
            content: Text(
              isSinhala
                  ? 'නිරීක්ෂණ සටහන සාර්ථකව සුරකින ලදී.'
                  : 'Behaviour observation saved to isolated care log.',
            ),
          ),
        );
      }
    }
  }

  Future<void> _handleQuizAnswer(String scenarioId, int optionIndex) async {
    final next = Map<String, int>.from(_quizAnswers)
      ..[scenarioId] = optionIndex;
    setState(() => _quizAnswers = next);
    await BehaviourPatternsService.saveQuizAnswers(next);
  }

  Future<void> _resetQuiz() async {
    setState(() => _quizAnswers = {});
    await BehaviourPatternsService.saveQuizAnswers({});
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider).state;
    final isSinhala = ref.watch(languageProvider).isSinhala;

    // Enforce existing Role-Based Access: Caregiver and Doctor accounts only
    if (!authState.isCaregiver && !authState.isDoctor) {
      return _buildRestrictedAccessView(context, isSinhala);
    }

    final isDoctor = authState.isDoctor;
    final scopedObs = _selectedResidentId == null
        ? _observations
        : _observations
            .where((o) => o.residentId == _selectedResidentId)
            .toList();

    return Container(
      color: AppColors.lavenderBg,
      child: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1220),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // 1. Carevora Purple Hero Header + Role Badge + Resident Filter + CTA
                      _buildHeroHeader(isDoctor, isSinhala),
                      const SizedBox(height: 16),

                      // 2. Role-Friendly Summary Strip (Doctor Summary Matrix vs Caregiver Quick Focus)
                      _buildRoleSummarySection(
                        isDoctor: isDoctor,
                        isSinhala: isSinhala,
                        scopedObs: scopedObs,
                      ),
                      const SizedBox(height: 14),

                      // 3. Explicit Data Integrity & Provenance Distinction Banner
                      _buildDataIntegrityCard(isSinhala),
                      const SizedBox(height: 16),

                      // 4. Clean 3-Section Workspace Tab Bar
                      _buildTabSwitcher(isSinhala, scopedObs.length),
                      const SizedBox(height: 16),

                      // 5. Active Workspace Content
                      if (_activeTabIndex == 0)
                        BehaviourCuesExplorer(
                          selectedCategory: _selectedCategory,
                          onCategoryChanged: (cat) =>
                              setState(() => _selectedCategory = cat),
                          onQuickRecord: (cat, behaviourId) =>
                              _openObservationDialog(
                            category: cat,
                            behaviourId: behaviourId,
                          ),
                          isSinhala: isSinhala,
                        )
                      else if (_activeTabIndex == 1)
                        BehaviourObservationHistoryView(
                          observations: _observations,
                          selectedResidentId: _selectedResidentId,
                          onAddObservation: () => _openObservationDialog(),
                          onEditObservation: (rec) =>
                              _openObservationDialog(existing: rec),
                          onQuickChecklistTap: (cat, behaviourId) =>
                              _openObservationDialog(
                            category: cat,
                            behaviourId: behaviourId,
                          ),
                          isDoctorView: isDoctor,
                          isSinhala: isSinhala,
                        )
                      else
                        BehaviourQuizMasteryView(
                          quizAnswers: _quizAnswers,
                          onAnswerSelected: _handleQuizAnswer,
                          onResetQuiz: _resetQuiz,
                          isSinhala: isSinhala,
                        ),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildRestrictedAccessView(BuildContext context, bool isSinhala) {
    return Container(
      color: AppColors.lavenderBg,
      padding: const EdgeInsets.all(24),
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 460),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: const BoxDecoration(
                  color: AppColors.primarySoft,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  LucideIcons.shieldCheck,
                  size: 28,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                isSinhala
                    ? 'භාරකරුවන් සහ වෛද්‍යවරුන් සඳහා පමණි'
                    : 'Caregiver & Doctor Access Only',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                isSinhala
                    ? 'හැසිරීම් රටා නිරීක්ෂණ සහ පුහුණු පිටුව වෙත ප්‍රවේශ විය හැක්කේ සත්කාරක හා වෛද්‍ය ගිණුම් හරහා පමණි.'
                    : 'Behaviour Patterns observation logs and clinical guides are restricted to authenticated Caregiver and Doctor accounts.',
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.body,
                  height: 1.4,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 18),
              ElevatedButton.icon(
                onPressed: () => context.go('/dashboard/elder-home'),
                icon: const Icon(LucideIcons.arrowLeft, size: 16),
                label: Text(isSinhala ? 'මුල් පිටුවට' : 'Return Home'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeroHeader(bool isDoctor, bool si) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primary, AppColors.primaryDeep],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryDeep.withValues(alpha: 0.24),
            blurRadius: 22,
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
          Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.30),
                  ),
                ),
                child: const Icon(
                  LucideIcons.eye,
                  color: Colors.white,
                  size: 26,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 540),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          isDoctor
                              ? (si
                                  ? 'වෛද්‍ය සමාලෝචන දසුන • NON-DIAGNOSTIC'
                                  : 'DOCTOR REVIEW MODE • STRUCTURED CARE SUMMARY')
                              : (si
                                  ? 'සත්කාරක නිරීක්ෂණ සහ පුහුණු මධ්‍යස්ථානය'
                                  : 'CAREGIVER OBSERVATION & TRAINING WORKSPACE'),
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            letterSpacing: 0.3,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        si
                            ? 'හැසිරීම් රටා (Behaviour Patterns)'
                            : 'Behaviour Patterns',
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        si
                            ? 'වැඩිහිටි ඉරියව්, චලන, සමාජ සබඳතා සහ වචන නොමැති හැඟීම් රටා වෙනස්කම් වෛෂයිකව නිරීක්ෂණය කරන්න.'
                            : 'Structured observation guides, caregiver logging, and scenario training across posture, gesture, social & non-verbal cues.',
                        style: TextStyle(
                          fontSize: 12.8,
                          color: Colors.white.withValues(alpha: 0.90),
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              // Resident Filter Dropdown
              Container(
                constraints: const BoxConstraints(maxWidth: 250),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.30),
                  ),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<int?>(
                    isExpanded: true,
                    value: _selectedResidentId,
                    dropdownColor: AppColors.primaryDeep,
                    iconEnabledColor: Colors.white,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                    items: [
                      DropdownMenuItem<int?>(
                        value: null,
                        child: Text(
                          si ? 'සියලු නේවාසිකයින්' : 'All Residents',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      ..._residents.map(
                        (r) => DropdownMenuItem<int?>(
                          value: r.residentId,
                          child: Text(
                            '${r.name} (Rm ${r.roomNumber})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: _onResidentChanged,
                  ),
                ),
              ),
              ElevatedButton.icon(
                onPressed: () => _openObservationDialog(),
                icon: const Icon(LucideIcons.plus, size: 16),
                label: Text(
                  si ? 'නිරීක්ෂණයක් සටහන් කරන්න' : 'Record Observation',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: AppColors.primaryDeep,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 13,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 0,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRoleSummarySection({
    required bool isDoctor,
    required bool isSinhala,
    required List<BehaviourObservationRecord> scopedObs,
  }) {
    final changedObs =
        scopedObs.where((o) => o.status.highlightsChange).toList();
    final caregiverCount = scopedObs
        .where((o) => o.provenance == ObservationProvenance.caregiverRecorded)
        .length;
    final mastery = BehaviourPatternsService.computeCategoryMastery(_quizAnswers);
    final totalCorrect =
        mastery.values.fold<int>(0, (acc, e) => acc + e.correct);
    final totalQuestions = BehaviourPatternsCatalog.quizScenarios.length;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border, width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isDoctor ? LucideIcons.stethoscope : LucideIcons.clipboardCheck,
                size: 18,
                color: AppColors.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isDoctor
                      ? (isSinhala
                          ? 'වෛද්‍ය සමාලෝචන සාරාංශය (Doctor Summary & Category Patterns)'
                          : 'Doctor Observation Summary & Category Patterns')
                      : (isSinhala
                          ? 'සත්කාරක ක්ෂණික සාරාංශය (Caregiver Quick Overview)'
                          : 'Caregiver Quick Summary & Recent Changes'),
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 4 Responsive KPI Cards
          LayoutBuilder(
            builder: (context, c) {
              final kpis = [
                _SummaryStatBox(
                  title: isSinhala
                      ? 'මුළු නිරීක්ෂණ'
                      : 'Total Observations',
                  value: '${scopedObs.length}',
                  subtitle: isSinhala
                      ? 'සත්කාරක සටහන් $caregiverCount'
                      : '$caregiverCount caregiver-logged',
                  color: AppColors.primary,
                ),
                _SummaryStatBox(
                  title: isSinhala
                      ? 'හැසිරීම් වෙනස්කම්'
                      : 'Changes / Shifts Flagged',
                  value: '${changedObs.length}',
                  subtitle: isSinhala
                      ? 'Reduced / Increased / Changed'
                      : 'Reduced / Increased / Changed',
                  color: const Color(0xFFD97706),
                ),
                _SummaryStatBox(
                  title: isSinhala
                      ? 'හැසිරීම් කාණ්ඩ'
                      : 'Active Categories',
                  value: '4 Domains',
                  subtitle: isSinhala
                      ? 'මූලික හැසිරීම් 17'
                      : '17 structured care cues',
                  color: const Color(0xFF0D9488),
                ),
                _SummaryStatBox(
                  title: isSinhala
                      ? 'පුහුණු ප්‍රගතිය'
                      : 'Scenario Mastery',
                  value: '$totalCorrect / $totalQuestions',
                  subtitle: isSinhala
                      ? 'අධ්‍යාපනික ප්‍රශ්නාවලිය'
                      : 'Educational quiz readiness',
                  color: const Color(0xFF4F46E5),
                ),
              ];

              if (c.maxWidth < 700) {
                return Column(
                  children: [
                    Row(
                      children: [
                        Expanded(child: kpis[0]),
                        const SizedBox(width: 10),
                        Expanded(child: kpis[1]),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(child: kpis[2]),
                        const SizedBox(width: 10),
                        Expanded(child: kpis[3]),
                      ],
                    ),
                  ],
                );
              }
              return Row(
                children: [
                  for (int i = 0; i < kpis.length; i++) ...[
                    Expanded(child: kpis[i]),
                    if (i < kpis.length - 1) const SizedBox(width: 12),
                  ],
                ],
              );
            },
          ),

          // Doctor Category-wise Patterns Breakdown OR Caregiver Recent Changes Banner
          if (isDoctor) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: BehaviourCategory.values.map((cat) {
                final catObs =
                    scopedObs.where((o) => o.category == cat).toList();
                final catChanges =
                    catObs.where((o) => o.status.highlightsChange).length;
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceSecondary,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(cat.icon, size: 14, color: cat.accentColor),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: '${cat.shortCode()}. ${cat.title}: ',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.navy,
                                ),
                              ),
                              TextSpan(
                                text: isSinhala
                                    ? '${catObs.length} සටහන් ($catChanges වෙනස්)'
                                    : '${catObs.length} logs ($catChanges changed)',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: catChanges > 0
                                      ? const Color(0xFFD97706)
                                      : const Color(0xFF16A34A),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ] else if (changedObs.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFDE68A)),
              ),
              child: Row(
                children: [
                  const Icon(
                    LucideIcons.alertTriangle,
                    size: 15,
                    color: Color(0xFFD97706),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isSinhala
                          ? 'මෑත වෙනස්කමක්: ${changedObs.first.residentName} — ${changedObs.first.behaviourTitle} (${changedObs.first.status.labelFor(true)})'
                          : 'Latest noted shift: ${changedObs.first.residentName} — ${changedObs.first.behaviourTitle} (${changedObs.first.status.labelFor(false)})',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF92400E),
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _activeTabIndex = 1),
                    child: Text(
                      isSinhala ? 'ඉතිහාසය බලන්න' : 'View History',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                      ),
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

  Widget _buildDataIntegrityCard(bool si) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFDDD6FE)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _ProvenancePill(
                icon: LucideIcons.userCheck,
                color: AppColors.primary,
                text: si
                    ? '1. සත්කාරක නිරීක්ෂණ සටහන් (Human Log)'
                    : '1. Caregiver-Recorded Observations',
              ),
              _ProvenancePill(
                icon: LucideIcons.cpu,
                color: const Color(0xFF0D9488),
                text: _existingAiSnapshot != null
                    ? (si
                        ? '2. පවතින Facial/Vocal AI (Read-Only): ${_existingAiSnapshot!.primaryEmotion}'
                        : '2. Existing Emotional AI (Read-Only): ${_existingAiSnapshot!.primaryEmotion}')
                    : (si
                        ? '2. පවතින Emotional AI: ඉරියව්/අත් චලන හඳුනා නොගනී'
                        : '2. Existing Emotional AI: Facial/Vocal only (No Posture/Gesture ML)'),
              ),
              _ProvenancePill(
                icon: LucideIcons.history,
                color: const Color(0xFF64748B),
                text: si
                    ? '3. ඓතිහාසික මූලික සටහන් (Historical Baseline)'
                    : '3. Historical Baseline Information',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTabSwitcher(bool si, int obsCount) {
    final tabs = [
      (
        icon: LucideIcons.layoutGrid,
        label: si
            ? 'හැසිරීම් කාණ්ඩ 4 සහ Look-for ඉඟි'
            : '4 Categories & Look-for Cues',
      ),
      (
        icon: LucideIcons.clipboardList,
        label: si
            ? 'නිරීක්ෂණ Checklist සහ ඉතිහාසය ($obsCount)'
            : 'Observation Checklist & History ($obsCount)',
      ),
      (
        icon: LucideIcons.graduationCap,
        label: si
            ? 'අවස්ථා පුහුණු ප්‍රශ්නාවලිය සහ ප්‍රගතිය'
            : 'Scenario Quiz & Mastery Tracker',
      ),
    ];

    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: List.generate(tabs.length, (i) {
        final active = _activeTabIndex == i;
        return InkWell(
          onTap: () => setState(() => _activeTabIndex = i),
          borderRadius: BorderRadius.circular(14),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            decoration: BoxDecoration(
              color: active ? AppColors.primary : Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: active ? AppColors.primary : AppColors.border,
                width: 1.4,
              ),
              boxShadow: active
                  ? [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.25),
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
                  tabs[i].icon,
                  size: 16,
                  color: active ? Colors.white : AppColors.primary,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    tabs[i].label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: active ? Colors.white : AppColors.navy,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      }),
    );
  }
}

class _SummaryStatBox extends StatelessWidget {
  final String title;
  final String value;
  final String subtitle;
  final Color color;

  const _SummaryStatBox({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: AppColors.surfaceSecondary,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: AppColors.body,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              color: color,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: AppColors.muted,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProvenancePill extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String text;

  const _ProvenancePill({
    required this.icon,
    required this.color,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
