import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/localization/app_language.dart';
import '../../../core/localization/sinhala_name_transliterator.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/carevora_avatar.dart';
import '../../../shared/widgets/cognitive_shap_explanation_card.dart';
import '../../../shared/widgets/emotional_shap_explanation_card.dart';
import '../../assessment/application/care_plans_service.dart';
import '../../assessment/application/cognitive_assessment_service.dart';
import '../../assessment/application/elder_reason_recommendation_service.dart';
import '../../assessment/application/emotional_assessment_service.dart';
import '../../assessment/application/loneliness_assessment_service.dart';
import '../../assessment/application/memory_game_service.dart';
import '../../assessment/presentation/widgets/caregiver_loneliness/caregiver_loneliness_intervention_section.dart';
import '../../auth/application/auth_controller.dart';
import 'widgets/care_plan_reason_recommendations_section.dart';

class CarePlansPage extends ConsumerStatefulWidget {
  final int? initialResidentId;
  final int? initialDomain;

  const CarePlansPage({super.key, this.initialResidentId, this.initialDomain});

  @override
  ConsumerState<CarePlansPage> createState() => _CarePlansPageState();
}

class _CarePlansPageState extends ConsumerState<CarePlansPage> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String? _riskFilter;
  String get _activeRiskFilter => _riskFilter ?? 'All';

  List<CarePlanResident> _allResidents = [];
  bool _isLoadingResidents = false;
  String? _residentLoadError;

  CarePlanResident? _selectedResident;

  // Wellness Data State
  CarePlanCognitiveData? _cognitiveData;
  CarePlanEmotionalData? _emotionalData;
  CarePlanMetabolicData? _metabolicData;
  MemoryGameProgressSummary? _memoryGameProgress;
  bool _isLoadingWellness = false;
  String? _wellnessError;

  // Reason-Based Caregiver Recommendations state (synced with Recommendations page)
  Set<String>? _completedReasonRecKeys;
  Map<String, RecommendationActivityLog>? _reasonActivityLogs;
  bool _isLoadingReasonRecs = false;

  // Loneliness Wellness state (real live data via LonelinessAssessmentService)
  ResidentLonelinessSummary? _lonelinessSummary;
  bool _isLoadingLoneliness = false;

  // Active domain selector: 0 = Cognitive, 1 = Emotional, 2 = Metabolic, 3 = Loneliness
  int _selectedDomainIndex = 0;

  // Cognitive history view state
  bool _showCognitiveHistory = false;
  bool _showSessionHistory = false;
  Set<String>? _checkedCognitivePlanActions;
  bool? _checklistLoadedFromPrefs;

  String _cognitiveChecklistPrefsKey() {
    final now = DateTime.now();
    final y = now.year.toString();
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    return 'carevora_cog_plan_checked_$y-$m-$d';
  }

  Future<void> _loadCheckedCognitiveActions() async {
    _checklistLoadedFromPrefs = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved =
          prefs.getStringList(_cognitiveChecklistPrefsKey()) ?? const [];
      if (!mounted) return;
      setState(() {
        final merged = <String>{...?_checkedCognitivePlanActions, ...saved};
        _checkedCognitivePlanActions = merged;
      });
    } catch (_) {}
  }

  Future<void> _saveCheckedCognitiveActions() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = (_checkedCognitivePlanActions ?? const <String>{}).toList();
      await prefs.setStringList(_cognitiveChecklistPrefsKey(), list);
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    if (widget.initialDomain != null) {
      _selectedDomainIndex = widget.initialDomain!;
    }
    _searchController.addListener(() {
      setState(() {
        _searchQuery = _searchController.text;
      });
    });
    _loadCheckedCognitiveActions();
    _loadInitialData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    final auth = ref.read(authProvider).state;

    // 1. If Elder role: directly load own profile
    if (auth.isElder) {
      final elderId = auth.residentId ?? 1;
      final elderResident = CarePlanResident(
        id: elderId,
        name: auth.userName ?? 'Sarah Jenkins',
        roomNumber: 'Room 204',
        elderHomeName: auth.elderHomeName ?? 'Serene Valley Senior Living',
        elderHomeId: auth.elderHomeId ?? 1,
        avatarUrl: auth.avatarUrl,
      );
      setState(() {
        _selectedResident = elderResident;
        if (widget.initialDomain != null) {
          _selectedDomainIndex = widget.initialDomain!;
        }
      });
      await _loadResidentWellness(elderResident);
      return;
    }

    // 2. Caregiver / Doctor: fetch residents list
    setState(() {
      _isLoadingResidents = true;
      _residentLoadError = null;
    });

    try {
      final token = auth.token;
      final facilityId = auth.isCaregiver ? auth.elderHomeId : null;
      final residents = await CarePlansService.fetchResidents(
        token: token,
        facilityId: facilityId,
      );

      if (mounted) {
        setState(() {
          _allResidents = residents;
          _isLoadingResidents = false;
        });

        // Check if an initial residentId was provided
        if (widget.initialResidentId != null) {
          final target = residents.firstWhere(
            (r) => r.id == widget.initialResidentId,
            orElse: () => CarePlanResident(
              id: widget.initialResidentId!,
              name: 'Resident #${widget.initialResidentId}',
              roomNumber: 'Room',
              elderHomeName: auth.elderHomeName ?? 'Assigned Facility',
              elderHomeId: auth.elderHomeId ?? 1,
            ),
          );
          await _selectResident(target, domainIndex: widget.initialDomain);
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoadingResidents = false;
          _residentLoadError =
              'Failed to load residents. Please check connection.';
        });
      }
    }
  }

  Future<void> _selectResident(
    CarePlanResident resident, {
    int? domainIndex,
  }) async {
    setState(() {
      _selectedResident = resident;
      _selectedDomainIndex = domainIndex ?? (widget.initialDomain ?? 0);
      _showCognitiveHistory = false;
      _showSessionHistory = false;
    });
    await _loadResidentWellness(resident);
  }

  Future<void> _loadResidentWellness(CarePlanResident resident) async {
    setState(() {
      _isLoadingWellness = true;
      _isLoadingReasonRecs = true;
      _wellnessError = null;
    });

    final token = ref.read(authProvider).state.token;

    // Kick off reason-based caregiver recommendations sync in parallel so
    // Emotional Wellness reflects the exact same latest reasons & completions
    // as the Recommendations page without delaying Cognitive/Metabolic loads.
    _loadReasonRecommendationsForResident(resident, token);
    _loadLonelinessForResident(resident, token);

    try {
      final cognitiveFuture = CarePlansService.loadCognitiveData(
        resident.id,
        token: token,
      );
      final emotionalFuture = CarePlansService.loadEmotionalData(
        resident.id,
        residentName: resident.name,
        token: token,
      );
      final metabolicFuture = CarePlansService.loadMetabolicData(
        resident.id,
        token: token,
      );

      final results = await Future.wait([
        cognitiveFuture,
        emotionalFuture,
        metabolicFuture,
      ]);

      MemoryGameProgressSummary? memoryGames;
      try {
        memoryGames = await MemoryGameService.fetchResidentProgress(
          resident.id,
          token: token,
        );
      } catch (_) {
        memoryGames = MemoryGameProgressSummary.empty(
          resident.id,
          resident.name,
        );
      }

      if (mounted && _selectedResident?.id == resident.id) {
        setState(() {
          _cognitiveData = results[0] as CarePlanCognitiveData;
          _emotionalData = results[1] as CarePlanEmotionalData;
          _metabolicData = results[2] as CarePlanMetabolicData;
          _memoryGameProgress = memoryGames;
          _isLoadingWellness = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoadingWellness = false;
          _wellnessError = 'Failed to load resident care plan records: $e';
        });
      }
    }
  }

  Future<void> _loadReasonRecommendationsForResident(
    CarePlanResident resident,
    String? token,
  ) async {
    try {
      await EmotionalAssessmentService.loadElderAssessmentSummaries();
      await ElderReasonRecommendationService.loadApprovedKeys();
      final completed =
          await ElderReasonRecommendationService.loadCompletedKeys();
      final logs = await ElderReasonRecommendationService.loadActivityLogs();

      final fallbackNames = <int, String>{
        for (final r in _allResidents) r.id: r.name,
        resident.id: resident.name,
      };
      await EmotionalAssessmentService.syncRecentBackendElderSummaries(
        token: token,
        fallbackResidents: fallbackNames,
      );

      if (!mounted || _selectedResident?.id != resident.id) return;
      setState(() {
        _completedReasonRecKeys = completed;
        _reasonActivityLogs = logs;
        _isLoadingReasonRecs = false;
      });
    } catch (_) {
      if (!mounted || _selectedResident?.id != resident.id) return;
      setState(() {
        _isLoadingReasonRecs = false;
      });
    }
  }

  Map<String, dynamic>? _findLatestReasonSummaryForResident(
    List<Map<String, dynamic>> rawSummaries,
    CarePlanResident resident,
  ) {
    final normalized = rawSummaries
        .map((e) => EmotionalAssessmentService.applyFixedMultimodalFormula(e))
        .toList();

    final targetId = resident.id.toString();
    final targetName = resident.name.trim().toLowerCase();

    final matches = normalized.where((s) {
      final sId = s['residentId']?.toString().trim() ?? '';
      if (sId.isNotEmpty && sId != '-' && sId == targetId) return true;
      final sName = (s['residentName']?.toString() ?? '').trim().toLowerCase();
      return sName.isNotEmpty && sName == targetName;
    }).toList();

    if (matches.isEmpty) return null;

    matches.sort((a, b) {
      final ta =
          DateTime.tryParse(a['timestamp']?.toString().trim() ?? '')
              ?.toLocal() ??
          DateTime(2000);
      final tb =
          DateTime.tryParse(b['timestamp']?.toString().trim() ?? '')
              ?.toLocal() ??
          DateTime(2000);
      return tb.compareTo(ta);
    });
    return matches.first;
  }

  Future<void> _toggleReasonRecommendationCompleted(
    String summaryKey,
    String recId,
  ) async {
    final composite = '$summaryKey::$recId';
    final updatedKeys =
        await ElderReasonRecommendationService.toggleCompletedKey(composite);
    final updatedLogs =
        await ElderReasonRecommendationService.loadActivityLogs();
    if (!mounted) return;
    setState(() {
      _completedReasonRecKeys = updatedKeys;
      _reasonActivityLogs = updatedLogs;
    });
  }

  String _localizeEmotionLabel(String raw, bool isSi) {
    final lower = raw.trim().toLowerCase();
    if (lower.isEmpty) return isSi ? 'හඳුනාගත් හැඟීම' : 'Detected Affect';
    if (!isSi) return raw.trim();
    if (lower.contains('sad')) return 'දුක්බර';
    if (lower.contains('fear') || lower.contains('anxious')) {
      return 'කලබල/බිය';
    }
    if (lower.contains('angry')) return 'කෝපය';
    if (lower.contains('happy') || lower.contains('joy')) return 'සතුටු';
    if (lower.contains('calm') || lower.contains('neutral')) return 'සන්සුන්';
    if (lower.contains('acoustic')) return 'හඬ තරංග';
    return raw.trim();
  }

  List<ShapFeatureDriver>? _buildEmotionalShapDriversFromSummary(
    Map<String, dynamic>? summary,
    bool isSi,
  ) {
    if (summary == null) return null;
    final List<ShapFeatureDriver> drivers = [];

    final double? qWellness =
        (summary['questionnaireWellness'] as num?)?.toDouble();
    final bool hasFacial = summary['hasFacialActivity'] == true;
    final double? facialScore = hasFacial
        ? (summary['facialScore'] as num?)?.toDouble()
        : null;
    final bool hasVoice = summary['hasVoiceSession'] == true;
    final double? voiceScore = hasVoice
        ? (summary['voiceScore'] as num?)?.toDouble()
        : null;
    final bool hasSocial =
        summary['hasSocialAudit'] == true && summary['socialScore'] != null;
    final double? socialScore = hasSocial
        ? (summary['socialScore'] as num?)?.toDouble()
        : null;

    // 1. Marked adverse reasons / questionnaire items from the real session
    final effectiveReasons = ElderReasonRecommendationService
        .extractEffectiveReasons(summary, isSinhala: isSi);
    final sortedReasonEntries = effectiveReasons.entries
        .where((e) => (e.value?.toString().trim() ?? '').isNotEmpty)
        .toList()
      ..sort((a, b) {
        final qA =
            int.tryParse(a.key.replaceAll(RegExp(r'[^0-9]'), '')) ?? 999;
        final qB =
            int.tryParse(b.key.replaceAll(RegExp(r'[^0-9]'), '')) ?? 999;
        return qA.compareTo(qB);
      });

    final int adverseCount = sortedReasonEntries.length;
    for (int i = 0; i < sortedReasonEntries.length && i < 2; i++) {
      final entry = sortedReasonEntries[i];
      final cleanId = entry.key.replaceAll(RegExp(r'[^0-9]'), '');
      final lines = ElderReasonRecommendationService.parseReasonLines(
        entry.value.toString(),
      );
      final snippet = lines.isNotEmpty
          ? lines.take(2).join(' • ')
          : entry.value.toString().trim();
      final double baseWeight = (0.30 - (i * 0.05)).clamp(0.16, 0.34);
      final int pct = (baseWeight * 100).round();
      drivers.add(
        ShapFeatureDriver(
          featureName: isSi
              ? 'ප්‍රශ්නාවලි හේතුව (Q$cleanId)'
              : 'Questionnaire Driver (Q$cleanId)',
          impactLabel: isSi
              ? '+$pct% අවදානම් සාධකය'
              : '+$pct% Risk Driver',
          weight: baseWeight,
          isRiskDriver: true,
          description: snippet,
        ),
      );
    }

    // 2. Overall Questionnaire Wellness score when no adverse reason list took both slots
    if (qWellness != null && adverseCount == 0) {
      final bool isRisk = qWellness < 65.0;
      final double weight =
          (isRisk ? (100.0 - qWellness) / 100.0 : qWellness / 100.0)
              .clamp(0.05, 1.0);
      drivers.add(
        ShapFeatureDriver(
          featureName: isSi
              ? 'මානසික ප්‍රශ්නාවලි ප්‍රතිචාර (${qWellness.round()}%)'
              : 'Questionnaire Wellness (${qWellness.round()}%)',
          impactLabel: isRisk
              ? (isSi
                    ? '+${(weight * 100).round()}% අවදානම් සාධකය'
                    : '+${(weight * 100).round()}% Risk Driver')
              : (isSi
                    ? 'ආරක්ෂිතයි (${qWellness.round()}%)'
                    : 'Protective (${qWellness.round()}%)'),
          weight: weight,
          isRiskDriver: isRisk,
          description: isSi
              ? 'වැඩිහිටියා ලබා දුන් ප්‍රශ්නාවලි පිළිතුරු මත පදනම් වූ SHAP බලපෑම.'
              : 'SHAP contribution computed from the resident’s recorded questionnaire answers.',
        ),
      );
    }

    // 3. Facial Expression Telemetry
    if (facialScore != null) {
      final emoLabel = _localizeEmotionLabel(
        summary['dominantFaceEmotion']?.toString() ?? '',
        isSi,
      );
      final bool isRisk = facialScore < 65.0;
      final double weight =
          (isRisk ? (100.0 - facialScore) / 100.0 : facialScore / 100.0)
              .clamp(0.05, 1.0);
      drivers.add(
        ShapFeatureDriver(
          featureName: isSi
              ? 'මුහුණේ හැඟීම් විශ්ලේෂණය ($emoLabel)'
              : 'Facial Affect Telemetry ($emoLabel)',
          impactLabel: isRisk
              ? (isSi
                    ? '+${(weight * 100).round()}% අවදානම් සාධකය'
                    : '+${(weight * 100).round()}% Risk Driver')
              : (isSi
                    ? 'ආරක්ෂිතයි (${facialScore.round()}%)'
                    : 'Protective (${facialScore.round()}%)'),
          weight: weight,
          isRiskDriver: isRisk,
          description: isSi
              ? 'කැමරා මුහුණේ ඉරියව් සුවතා අගය: ${facialScore.toStringAsFixed(0)}%'
              : 'Recorded facial affect wellness score: ${facialScore.toStringAsFixed(0)}%',
        ),
      );
    }

    // 4. Voice Tone Telemetry
    if (voiceScore != null) {
      final emoLabel = _localizeEmotionLabel(
        summary['voiceEmotion']?.toString() ?? '',
        isSi,
      );
      final bool isRisk = voiceScore < 65.0;
      final double weight =
          (isRisk ? (100.0 - voiceScore) / 100.0 : voiceScore / 100.0)
              .clamp(0.05, 1.0);
      drivers.add(
        ShapFeatureDriver(
          featureName: isSi
              ? 'කටහඬ හැඟීම් විශ්ලේෂණය ($emoLabel)'
              : 'Vocal Affect Telemetry ($emoLabel)',
          impactLabel: isRisk
              ? (isSi
                    ? '+${(weight * 100).round()}% අවදානම් සාධකය'
                    : '+${(weight * 100).round()}% Risk Driver')
              : (isSi
                    ? 'ආරක්ෂිතයි (${voiceScore.round()}%)'
                    : 'Protective (${voiceScore.round()}%)'),
          weight: weight,
          isRiskDriver: isRisk,
          description: isSi
              ? 'හඬ තරංග සුවතා අගය: ${voiceScore.toStringAsFixed(0)}%'
              : 'Recorded vocal prosody wellness score: ${voiceScore.toStringAsFixed(0)}%',
        ),
      );
    }

    // 5. Social Audit Connection Score
    if (socialScore != null) {
      final bool isRisk = socialScore < 65.0;
      final double weight =
          (isRisk ? (100.0 - socialScore) / 100.0 : socialScore / 100.0)
              .clamp(0.05, 1.0);
      drivers.add(
        ShapFeatureDriver(
          featureName: isSi
              ? 'සමාජ සම්බන්ධතා විගණනය (${socialScore.round()}%)'
              : 'Social Connection Audit (${socialScore.round()}%)',
          impactLabel: isRisk
              ? (isSi
                    ? '+${(weight * 100).round()}% අවදානම් සාධකය'
                    : '+${(weight * 100).round()}% Risk Driver')
              : (isSi
                    ? 'ආරක්ෂිතයි (${socialScore.round()}%)'
                    : 'Protective (${socialScore.round()}%)'),
          weight: weight,
          isRiskDriver: isRisk,
          description: isSi
              ? 'සමාජ හමුවීම් සහ සන්නිවේදන සුවතා අගය: ${socialScore.toStringAsFixed(0)}%'
              : 'Measured social connectedness score: ${socialScore.toStringAsFixed(0)}%',
        ),
      );
    }

    if (drivers.isEmpty) return null;

    final String riskTier =
        (summary['riskTier']?.toString() ?? _emotionalData?.riskLevel ?? 'LOW')
            .toLowerCase();
    final bool prioritizeRisk =
        riskTier.contains('high') ||
        riskTier.contains('mod') ||
        riskTier.contains('med');
    drivers.sort((a, b) {
      final aP = a.isRiskDriver == prioritizeRisk ? 0 : 1;
      final bP = b.isRiskDriver == prioritizeRisk ? 0 : 1;
      if (aP != bP) return aP.compareTo(bP);
      return b.weight.compareTo(a.weight);
    });
    return drivers.take(5).toList();
  }

  Future<void> _loadLonelinessForResident(
    CarePlanResident resident,
    String? token,
  ) async {
    if (mounted) {
      setState(() => _isLoadingLoneliness = true);
    }
    try {
      final summary = await LonelinessAssessmentService.fetchResidentSummary(
        residentId: resident.id,
        token: token,
      );
      if (!mounted || _selectedResident?.id != resident.id) return;
      setState(() {
        _lonelinessSummary = summary;
        _isLoadingLoneliness = false;
      });
    } catch (_) {
      if (!mounted || _selectedResident?.id != resident.id) return;
      setState(() {
        _lonelinessSummary = null;
        _isLoadingLoneliness = false;
      });
    }
  }

  void _clearSelectedResident() {
    setState(() {
      _selectedResident = null;
      _selectedDomainIndex = 0;
      _cognitiveData = null;
      _emotionalData = null;
      _metabolicData = null;
      _memoryGameProgress = null;
      _lonelinessSummary = null;
      _isLoadingLoneliness = false;
      _isLoadingReasonRecs = false;
      _showCognitiveHistory = false;
      _showSessionHistory = false;
    });
  }

  String _localizeResidentName(String name, bool isSi) {
    if (!isSi) return name;
    return SinhalaNameTransliterator.toSinhala(name, fallback: name);
  }

  String _localizeGender(String? gender, bool isSi) {
    final raw = (gender ?? '').trim();
    if (!isSi) return raw.isNotEmpty ? raw : 'Senior Resident';
    final lower = raw.toLowerCase();
    if (lower == 'female' || lower == 'f') return 'ස්ත්‍රී';
    if (lower == 'male' || lower == 'm') return 'පුරුෂ';
    return 'වැඩිහිටි';
  }

  String _classifyResidentRisk(CarePlanResident r) {
    final rl = (r.riskLevel ?? '').trim().toUpperCase();
    if (rl.contains('HIGH')) return 'High';
    if (rl.contains('MOD') || rl.contains('MED') || rl.contains('WATCH')) {
      return 'Moderate';
    }
    if (rl.contains('LOW') || rl.contains('STABLE')) return 'Stable';

    final cs = (r.currentStatus ?? '').trim().toUpperCase();
    if (cs.contains('CHECK_IN') ||
        cs.contains('HIGH') ||
        cs.contains('URGENT')) {
      return 'High';
    }
    if (cs.contains('ATTENTION') || cs.contains('MOD')) {
      return 'Moderate';
    }
    return 'Stable';
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider).state;
    final isSi = ref.watch(languageProvider).isSinhala;

    return Scaffold(
      backgroundColor: AppColors.page,
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader(auth, isSi),
            const SizedBox(height: 20),

            // Content body: Selected Resident Plan OR Resident Directory-Style Cards Grid
            if (_selectedResident != null) ...[
              _buildSelectedResidentPlan(),
            ] else if (_isLoadingResidents) ...[
              const Center(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 48),
                  child: CircularProgressIndicator(
                    color: AppColors.primary,
                  ),
                ),
              ),
            ] else if (_residentLoadError != null) ...[
              _buildErrorBanner(
                _residentLoadError!,
                () => _loadInitialData(),
              ),
            ] else ...[
              _buildCarePlansDirectorySection(auth, isSi),
            ],
          ],
        ),
      ),
    );
  }

  // ----------------------------------------------------
  // EDITORIAL HEADER (Matching Resident Directory & Alerts UI)
  // ----------------------------------------------------
  Widget _buildHeader(AuthState auth, bool isSi) {
    final homeName =
        auth.elderHomeName ?? (isSi ? 'ඔබේ සත්කාර නිවස' : 'Assigned Facility');

    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 235),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFDCD3F8), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.05),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(19),
        child: Stack(
          alignment: Alignment.centerLeft,
          children: [
            Positioned.fill(
              child: Align(
                alignment: Alignment.centerRight,
                child: FractionallySizedBox(
                  widthFactor: 0.50,
                  heightFactor: 1.0,
                  child: Image.asset(
                    'assets/images/care_plans_hero.jpg',
                    fit: BoxFit.cover,
                    alignment: const Alignment(0.20, 0.28),
                    filterQuality: FilterQuality.high,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      stops: const [0.0, 0.50, 0.57, 0.64, 1.0],
                      colors: [
                        const Color(0xFFF6F2FF),
                        const Color(0xFFFAF8FF),
                        Colors.white.withValues(alpha: 0.68),
                        Colors.transparent,
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 540),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.lavenderBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFE4DCF9)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            LucideIcons.sparkles,
                            size: 13,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              isSi
                                  ? 'සායනික සත්කාර මඟපෙන්වීම • $homeName'
                                  : 'MULTIMODAL CLINICAL GUIDANCE • $homeName',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: AppColors.primary,
                                letterSpacing: 0.2,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: AppColors.lavenderBg,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFE4DCF9)),
                          ),
                          child: const Icon(
                            LucideIcons.clipboardList,
                            color: AppColors.primary,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            isSi ? 'සත්කාර සැලසුම්' : 'Care Plans Management',
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              color: AppColors.navy,
                              letterSpacing: -0.3,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      auth.isElder
                          ? (isSi
                                ? 'ඔබේ දෛනික සුවතා සැලසුම සහ සෞඛ්‍ය නිර්දේශ මෙහිදී බලන්න.'
                                : 'Your personalized holistic wellness plan and daily care recommendations.')
                          : (isSi
                                ? 'නේවාසිකයෙකු තෝරා මතක, මානසික සහ ශරීර සෞඛ්‍ය සඳහා සැකසූ සත්කාර සැලසුම් පරීක්ෂා කරන්න.'
                                : 'Select a resident to review structured, risk-based care plans across Cognitive, Emotional, and Metabolic wellness domains.'),
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                        color: AppColors.body,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (!auth.isElder)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 9,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFECFDF5),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: const Color(0xFFA7F3D0),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  LucideIcons.users,
                                  size: 15,
                                  color: Color(0xFF059669),
                                ),
                                const SizedBox(width: 7),
                                Text(
                                  isSi
                                      ? 'නේවාසිකයින් ${_allResidents.length}'
                                      : '${_allResidents.length} Residents',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF047857),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        OutlinedButton.icon(
                          onPressed: _isLoadingResidents
                              ? null
                              : _loadInitialData,
                          icon: _isLoadingResidents
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppColors.primary,
                                  ),
                                )
                              : const Icon(LucideIcons.refreshCw, size: 14),
                          label: Text(isSi ? 'නැවුම් කරන්න' : 'Refresh'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.primary,
                            backgroundColor: AppColors.lavenderBg.withValues(
                              alpha: 0.92,
                            ),
                            side: const BorderSide(color: Color(0xFFE4DCF9)),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 11,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            textStyle: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ----------------------------------------------------
  // RESIDENT DIRECTORY-STYLE CARE PLANS SELECTOR (KPI + SEARCH + FILTERS + FLOATING CARDS)
  // ----------------------------------------------------
  Widget _buildCarePlansDirectorySection(AuthState auth, bool isSi) {
    int highCount = 0;
    int moderateCount = 0;
    int stableCount = 0;
    for (final r in _allResidents) {
      final tier = _classifyResidentRisk(r);
      if (tier == 'High') {
        highCount++;
      } else if (tier == 'Moderate') {
        moderateCount++;
      } else {
        stableCount++;
      }
    }

    final activeFilter = _activeRiskFilter;
    final q = _searchQuery.trim().toLowerCase();
    final filteredResidents = _allResidents.where((r) {
      if (activeFilter != 'All' && _classifyResidentRisk(r) != activeFilter) {
        return false;
      }
      if (q.isEmpty) return true;
      final enName = r.name.toLowerCase();
      final siName = SinhalaNameTransliterator.toSinhala(
        r.name,
        fallback: r.name,
      ).toLowerCase();
      final idStr = r.id.toString();
      final roomStr = r.roomNumber.toLowerCase();
      return enName.contains(q) ||
          siName.contains(q) ||
          idStr == q ||
          idStr.contains(q) ||
          roomStr.contains(q);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Live KPI Summary Strip
        _buildCarePlanKpiStrip(
          total: _allResidents.length,
          highCount: highCount,
          moderateCount: moderateCount,
          stableCount: stableCount,
          facilityName:
              auth.elderHomeName ??
              (isSi ? 'ඔබේ සත්කාර නිවස' : 'Assigned Facility'),
          isSi: isSi,
        ),
        const SizedBox(height: 18),

        // 2. Search Bar + Quick Risk Filter Pills
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFE5E0F3), width: 1.0),
            boxShadow: [
              BoxShadow(
                color: AppColors.navy.withValues(alpha: 0.03),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: AppColors.page,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _searchQuery.isNotEmpty
                        ? AppColors.primary.withValues(alpha: 0.45)
                        : const Color(0xFFE5E0F3),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: AppColors.lavenderBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFE9E1FF)),
                      ),
                      child: const Icon(
                        LucideIcons.search,
                        size: 16,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        style: const TextStyle(
                          fontSize: 14,
                          color: AppColors.navy,
                          fontWeight: FontWeight.w500,
                        ),
                        decoration: InputDecoration(
                          hintText: isSi
                              ? 'නම, කාමර අංකය හෝ හැඳුනුම්පත අනුව සොයන්න...'
                              : 'Search residents by name, room number, or ID...',
                          hintStyle: const TextStyle(
                            fontSize: 13.5,
                            color: AppColors.muted,
                          ),
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 12,
                          ),
                        ),
                      ),
                    ),
                    if (_searchQuery.isNotEmpty)
                      IconButton(
                        icon: const Icon(
                          LucideIcons.x,
                          size: 17,
                          color: AppColors.muted,
                        ),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                        tooltip: isSi ? 'මකන්න' : 'Clear search',
                      ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.lavenderBg,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: const Color(0xFFE9E1FF)),
                      ),
                      child: Text(
                        isSi
                            ? '${filteredResidents.length} / ${_allResidents.length}'
                            : '${filteredResidents.length} of ${_allResidents.length}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _buildRiskFilterPill(
                    filterKey: 'All',
                    label: isSi ? 'සියල්ල' : 'All Residents',
                    count: _allResidents.length,
                    activeColor: AppColors.primary,
                    activeBg: AppColors.primary,
                  ),
                  _buildRiskFilterPill(
                    filterKey: 'High',
                    label: isSi ? 'ඉහළ අවදානම්' : 'High Risk',
                    count: highCount,
                    activeColor: const Color(0xFFDC2626),
                    activeBg: const Color(0xFFDC2626),
                  ),
                  _buildRiskFilterPill(
                    filterKey: 'Moderate',
                    label: isSi ? 'මධ්‍යම අවධානය' : 'Moderate',
                    count: moderateCount,
                    activeColor: const Color(0xFFD97706),
                    activeBg: const Color(0xFFD97706),
                  ),
                  _buildRiskFilterPill(
                    filterKey: 'Stable',
                    label: isSi ? 'ස්ථාවරයි' : 'Stable',
                    count: stableCount,
                    activeColor: const Color(0xFF059669),
                    activeBg: const Color(0xFF059669),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // 3. Responsive Floating Resident Cards Grid
        _buildResidentsGrid(filteredResidents, isSi),
      ],
    );
  }

  Widget _buildCarePlanKpiStrip({
    required int total,
    required int highCount,
    required int moderateCount,
    required int stableCount,
    required String facilityName,
    required bool isSi,
  }) {
    final attentionCount = highCount + moderateCount;
    final attentionSubtitle = attentionCount == 0
        ? (isSi ? 'සියලු දෙනා ස්ථාවරයි' : 'All residents stable')
        : (isSi
              ? 'ඉහළ $highCount • මධ්‍යම $moderateCount'
              : '$highCount High • $moderateCount Moderate');

    final card1 = _buildKpiCard(
      title: isSi ? 'මුළු නේවාසිකයින්' : 'Total Residents',
      value: '$total',
      subtitle: facilityName,
      icon: Icons.groups_rounded,
      accentColor: AppColors.primary,
      gradientColors: const [Colors.white, Colors.white],
      borderColor: const Color(0xFFE5E0F3),
      isActive: _activeRiskFilter == 'All',
      onTap: () => setState(() => _riskFilter = 'All'),
    );

    final card2 = _buildKpiCard(
      title: isSi ? 'අවධානය අවශ්‍යයි' : 'Needs Attention',
      value: '$attentionCount',
      subtitle: attentionSubtitle,
      icon: attentionCount > 0
          ? Icons.warning_amber_rounded
          : Icons.verified_user_rounded,
      accentColor: attentionCount > 0
          ? const Color(0xFFD97706)
          : const Color(0xFF059669),
      gradientColors: const [Colors.white, Colors.white],
      borderColor: const Color(0xFFE5E0F3),
      isActive: _activeRiskFilter == 'High' || _activeRiskFilter == 'Moderate',
      onTap: () => setState(() {
        if (highCount > 0) {
          _riskFilter = 'High';
        } else if (moderateCount > 0) {
          _riskFilter = 'Moderate';
        } else {
          _riskFilter = 'All';
        }
      }),
    );

    final card3 = _buildKpiCard(
      title: isSi ? 'ස්ථාවර මට්ටමේ' : 'Stable Residents',
      value: '$stableCount',
      subtitle: isSi
          ? 'සත්කාර සැලසුම් ක්‍රියාත්මකයි'
          : 'Active care plans on track',
      icon: Icons.favorite_rounded,
      accentColor: const Color(0xFF059669),
      gradientColors: const [Colors.white, Colors.white],
      borderColor: const Color(0xFFE5E0F3),
      isActive: _activeRiskFilter == 'Stable',
      onTap: () => setState(() => _riskFilter = 'Stable'),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 720) {
          return Column(
            children: [
              card1,
              const SizedBox(height: 12),
              card2,
              const SizedBox(height: 12),
              card3,
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: card1),
            const SizedBox(width: 14),
            Expanded(child: card2),
            const SizedBox(width: 14),
            Expanded(child: card3),
          ],
        );
      },
    );
  }

  Widget _buildKpiCard({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color accentColor,
    required List<Color> gradientColors,
    required Color borderColor,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isActive ? AppColors.primary : borderColor,
              width: isActive ? 1.5 : 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.navy.withValues(alpha: 0.03),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: AppColors.lavenderBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE9E1FF)),
                ),
                child: Icon(icon, size: 22, color: accentColor),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.body,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      value,
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: accentColor,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.muted,
                        fontWeight: FontWeight.w500,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRiskFilterPill({
    required String filterKey,
    required String label,
    required int count,
    required Color activeColor,
    required Color activeBg,
  }) {
    final isSelected = _activeRiskFilter == filterKey;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        onTap: () => setState(() => _riskFilter = filterKey),
        borderRadius: BorderRadius.circular(24),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
          decoration: BoxDecoration(
            color: isSelected ? activeBg : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: isSelected ? activeBg : AppColors.border),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: activeBg.withValues(alpha: 0.22),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: isSelected ? Colors.white : AppColors.navy,
                ),
              ),
              const SizedBox(width: 7),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: isSelected
                      ? Colors.white.withValues(alpha: 0.24)
                      : activeColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: isSelected ? Colors.white : activeColor,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildResidentsGrid(List<CarePlanResident> residents, bool isSi) {
    if (residents.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 44, horizontal: 24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppColors.border, width: 1.2),
        ),
        child: Column(
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: const Color(0xFFF5F3FF),
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.lilac),
              ),
              child: const Icon(
                LucideIcons.search,
                size: 28,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              _allResidents.isEmpty
                  ? (isSi
                        ? 'තවම නේවාසිකයින් ලියාපදිංචි වී නැත'
                        : 'No Residents Available Yet')
                  : (isSi
                        ? 'ගැලපෙන නේවාසිකයින් හමු නොවීය'
                        : 'No Matching Residents Found'),
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: AppColors.navy,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              _allResidents.isEmpty
                  ? (isSi
                        ? 'ඔබේ සත්කාර නිවසේ නේවාසිකයින් මෙහි දිස්වනු ඇත.'
                        : 'Residents assigned to your care home will appear here automatically.')
                  : (isSi
                        ? 'වෙනත් නමක් හෝ කාමර අංකයක් සොයා බලන්න, නැතහොත් පෙරහන් ඉවත් කරන්න.'
                        : 'Try another name, room number, or clear your active filters.'),
              style: const TextStyle(fontSize: 13, color: AppColors.muted),
              textAlign: TextAlign.center,
            ),
            if (_searchQuery.isNotEmpty || _activeRiskFilter != 'All') ...[
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () {
                  _searchController.clear();
                  setState(() {
                    _searchQuery = '';
                    _riskFilter = 'All';
                  });
                },
                icon: const Icon(Icons.filter_alt_off_rounded, size: 16),
                label: Text(isSi ? 'පෙරහන් ඉවත් කරන්න' : 'Clear Filters'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primaryDeep,
                  side: const BorderSide(color: AppColors.primary),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final int cols = constraints.maxWidth >= 1060
            ? 3
            : (constraints.maxWidth >= 660 ? 2 : 1);

        final List<Widget> rows = [];
        for (int i = 0; i < residents.length; i += cols) {
          final rowChildren = <Widget>[];
          for (int j = 0; j < cols; j++) {
            final idx = i + j;
            if (j > 0) rowChildren.add(const SizedBox(width: 16));
            if (idx < residents.length) {
              final rItem = residents[idx];
              final tier = _classifyResidentRisk(rItem);
              final glowColor = tier == 'High'
                  ? const Color(0xFFEF4444)
                  : (tier == 'Moderate'
                        ? const Color(0xFFF59E0B)
                        : const Color(0xFF0D9488));
              rowChildren.add(
                Expanded(
                  child: _FloatingCarePlanCardWrapper(
                    key: ValueKey('care_plan_elder_card_${rItem.id}'),
                    index: idx,
                    glowColor: glowColor,
                    child: _buildResidentCarePlanCard(rItem, isSi),
                  ),
                ),
              );
            } else {
              rowChildren.add(const Expanded(child: SizedBox.shrink()));
            }
          }
          if (i > 0) rows.add(const SizedBox(height: 18));
          rows.add(
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: rowChildren,
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: rows,
          ),
        );
      },
    );
  }

  Widget _buildResidentCarePlanCard(CarePlanResident r, bool isSi) {
    final riskTier = _classifyResidentRisk(r);
    final Color riskColor;
    final Color riskBg;
    final Color riskBorder;
    final String riskLabel;
    final Color avatarRingColor;

    if (riskTier == 'High') {
      riskColor = const Color(0xFFDC2626);
      riskBg = const Color(0xFFFEF2F2);
      riskBorder = const Color(0xFFFECACA);
      riskLabel = isSi ? 'ඉහළ අවදානම්' : 'High Risk';
      avatarRingColor = const Color(0xFFFCA5A5);
    } else if (riskTier == 'Moderate') {
      riskColor = const Color(0xFFD97706);
      riskBg = const Color(0xFFFFFBEB);
      riskBorder = const Color(0xFFFDE68A);
      riskLabel = isSi ? 'මධ්‍යම අවධානය' : 'Moderate';
      avatarRingColor = const Color(0xFFFCD34D);
    } else {
      riskColor = const Color(0xFF059669);
      riskBg = const Color(0xFFECFDF5);
      riskBorder = const Color(0xFFA7F3D0);
      riskLabel = isSi ? 'ස්ථාවරයි' : 'Stable';
      avatarRingColor = const Color(0xFF6EE7B7);
    }

    final displayName = _localizeResidentName(r.name, isSi);
    final genderText = _localizeGender(r.gender, isSi);
    final cleanRoom = r.roomNumber
        .replaceFirst(RegExp(r'^Room\s*', caseSensitive: false), '')
        .trim();
    final roomDisplay = isSi
        ? 'කාමරය ${cleanRoom.isNotEmpty ? cleanRoom : r.roomNumber}'
        : 'Room ${cleanRoom.isNotEmpty ? cleanRoom : r.roomNumber}';

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE5E0F3), width: 1.0),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _selectResident(r),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header: Avatar + Name + Risk Badge (Clean white card)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(2.5),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: avatarRingColor,
                      ),
                      child: Container(
                        padding: const EdgeInsets.all(1.5),
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                        child: CarevoraAvatar(
                          avatarUrl: r.avatarUrl,
                          radius: 25,
                          initials: r.name,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            displayName,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: AppColors.navy,
                              height: 1.25,
                              letterSpacing: -0.2,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 5),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: riskBg,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(color: riskBorder),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 6,
                                      height: 6,
                                      decoration: BoxDecoration(
                                        color: riskColor,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      riskLabel,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: riskColor,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.lavenderBg,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: const Color(0xFFE9E1FF),
                                  ),
                                ),
                                child: Text(
                                  '#${r.id}',
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Info Chips (Room, Age, Gender)
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: [
                    _buildCardMetaChip(
                      icon: Icons.meeting_room_outlined,
                      label: roomDisplay,
                      bg: AppColors.lavenderBg,
                      fg: AppColors.primary,
                    ),
                    if (r.age != null)
                      _buildCardMetaChip(
                        icon: Icons.cake_outlined,
                        label: isSi ? 'වයස ${r.age}' : 'Age ${r.age}',
                        bg: AppColors.page,
                        fg: AppColors.body,
                      ),
                    _buildCardMetaChip(
                      icon: Icons.person_outline_rounded,
                      label: genderText,
                      bg: AppColors.page,
                      fg: AppColors.body,
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Care Plan Domain Preview Chips
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _buildCardMetaChip(
                      icon: LucideIcons.brain,
                      label: isSi ? 'මතකය' : 'Cognitive',
                      bg: AppColors.lavenderBg,
                      fg: AppColors.primary,
                    ),
                    _buildCardMetaChip(
                      icon: LucideIcons.heartHandshake,
                      label: isSi ? 'මානසික' : 'Emotional',
                      bg: const Color(0xFFFDF2F8),
                      fg: const Color(0xFFBE185D),
                    ),
                    _buildCardMetaChip(
                      icon: LucideIcons.activity,
                      label: isSi ? 'ශරීර සෞඛ්‍යය' : 'Metabolic',
                      bg: const Color(0xFFECFDF5),
                      fg: const Color(0xFF047857),
                    ),
                  ],
                ),

                const SizedBox(height: 14),
                const Divider(height: 1, color: Color(0xFFECE8F7)),
                const SizedBox(height: 11),

                // Footer: Facility / Last check + Open Care Plan CTA
                Row(
                  children: [
                    Icon(
                      r.lastAssessmentDate != null &&
                              r.lastAssessmentDate!.trim().isNotEmpty
                          ? Icons.schedule_rounded
                          : Icons.home_work_outlined,
                      size: 13.5,
                      color: AppColors.muted,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        r.lastAssessmentDate != null &&
                                r.lastAssessmentDate!.trim().isNotEmpty
                            ? (isSi
                                  ? 'අවසන් පරීක්ෂාව: ${_formatDate(r.lastAssessmentDate)}'
                                  : 'Last check: ${_formatDate(r.lastAssessmentDate)}')
                            : r.elderHomeName,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.muted,
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 7.5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            isSi ? 'සත්කාර සැලසුම' : 'Care Plan',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(
                            LucideIcons.arrowRight,
                            size: 13,
                            color: Colors.white,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCardMetaChip({
    required IconData icon,
    required String label,
    required Color bg,
    required Color fg,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: fg.withValues(alpha: 0.14)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12.5, color: fg),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }

  // ----------------------------------------------------
  // SELECTED RESIDENT CARE PLAN VIEW
  // ----------------------------------------------------
  Widget _buildSelectedResidentPlan() {
    final resident = _selectedResident!;
    final auth = ref.watch(authProvider).state;
    final isSi = ref.watch(languageProvider).isSinhala;
    final displayName = _localizeResidentName(resident.name, isSi);
    final genderText = _localizeGender(resident.gender, isSi);
    final riskTier = _classifyResidentRisk(resident);
    final List<Color> ribbonColors = riskTier == 'High'
        ? const [Color(0xFFEF4444), Color(0xFFF97316)]
        : (riskTier == 'Moderate'
              ? const [Color(0xFFF59E0B), Color(0xFFFB923C)]
              : const [Color(0xFF4F46E5), Color(0xFF0D9488)]);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Upgraded Resident Profile Header Banner
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Colors.white, Color(0xFFFAF8FF)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFDCD3F8), width: 1.25),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.06),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFFDCD3F8),
                      width: 1.5,
                    ),
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(1.5),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                    child: CarevoraAvatar(
                      avatarUrl:
                          resident.avatarUrl ??
                          (auth.isElder ? auth.avatarUrl : null),
                      radius: 26,
                      initials: resident.name,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            displayName,
                            style: const TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              color: AppColors.navy,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.primarySoft,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              isSi
                                  ? 'හැඳුනුම්පත: #${resident.id}'
                                  : 'ID: #${resident.id}',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: AppColors.primaryDeep,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 7,
                        runSpacing: 6,
                        children: [
                          _buildCardMetaChip(
                            icon: Icons.meeting_room_outlined,
                            label: isSi
                                ? 'කාමරය ${resident.roomNumber.replaceFirst(RegExp(r'^Room\s*', caseSensitive: false), '').trim()}'
                                : 'Room ${resident.roomNumber.replaceFirst(RegExp(r'^Room\s*', caseSensitive: false), '').trim()}',
                            bg: const Color(0xFFEEF2FF),
                            fg: const Color(0xFF4338CA),
                          ),
                          if (resident.age != null)
                            _buildCardMetaChip(
                              icon: Icons.cake_outlined,
                              label: isSi
                                  ? 'වයස ${resident.age}'
                                  : 'Age ${resident.age}',
                              bg: const Color(0xFFF0FDFA),
                              fg: const Color(0xFF0F766E),
                            ),
                          if (resident.educationYears != null)
                            _buildCardMetaChip(
                              icon: Icons.school_outlined,
                              label: isSi
                                  ? 'අධ්‍යාපනය: වසර ${resident.educationYears}'
                                  : 'Edu: ${resident.educationYears} yrs',
                              bg: const Color(0xFFF5F3FF),
                              fg: const Color(0xFF6D28D9),
                            ),
                          _buildCardMetaChip(
                            icon: Icons.person_outline_rounded,
                            label: genderText,
                            bg: const Color(0xFFF8FAFC),
                            fg: AppColors.body,
                          ),
                          _buildCardMetaChip(
                            icon: Icons.home_work_outlined,
                            label: resident.elderHomeName,
                            bg: const Color(0xFFFDF2F8),
                            fg: const Color(0xFF9D174D),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (!auth.isElder) ...[
                  const SizedBox(width: 12),
                  OutlinedButton.icon(
                    onPressed: _selectedDomainIndex == 1
                        ? () => context.go(
                            '/dashboard/emotional?residentId=${resident.id}',
                          )
                        : (_selectedDomainIndex == 3
                              ? () => context.go(
                                  '/dashboard/loneliness-assessment?residentId=${resident.id}',
                                )
                              : _clearSelectedResident),
                    icon: const Icon(LucideIcons.arrowLeft, size: 15),
                    label: Text(
                      _selectedDomainIndex == 1
                          ? (isSi
                                ? 'මානසික සුවතාවයට'
                                : 'Back to Emotional Wellness')
                          : (_selectedDomainIndex == 3
                                ? (isSi
                                      ? 'තනිකම පරීක්ෂාවට'
                                      : 'Back to Loneliness Check-in')
                                : (isSi
                                      ? 'නේවාසික ලැයිස්තුවට'
                                      : 'Back to Residents')),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primaryDeep,
                      backgroundColor: Colors.white,
                      side: const BorderSide(color: AppColors.primary),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Clinical Support Guidance Notice
        _buildClinicalNoticeBanner(),
        const SizedBox(height: 20),

        if (_isLoadingWellness) ...[
          const Center(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: CircularProgressIndicator(color: AppColors.primary),
            ),
          ),
        ] else if (_wellnessError != null) ...[
          _buildErrorBanner(
            _wellnessError!,
            () => _loadResidentWellness(resident),
          ),
        ] else ...[
          // THREE/FOUR INTERACTIVE DOMAIN SELECTOR CARDS
          _buildDomainSelectorCards(resident),
          const SizedBox(height: 18),

          // ACTIVE DOMAIN DETAIL CARD (IndexedStack preserves state & tests)
          IndexedStack(
            index: _selectedDomainIndex,
            children: [
              _buildCognitiveWellnessCard(resident),
              _buildEmotionalWellnessCard(),
              _buildMetabolicWellnessCard(),
              _buildLonelinessWellnessCard(resident),
            ],
          ),
        ],
      ],
    );
  }

  String _localizeRiskLabel(String raw, bool isSi) {
    if (!isSi) return raw;
    final up = raw.toUpperCase();
    if (up.contains('HIGH')) return 'ඉහළ අවදානම්';
    if (up.contains('MOD')) return 'මධ්‍යම අවදානම්';
    if (up.contains('LOW')) return 'අඩු අවදානම්';
    if (up.contains('NEEDS_ATTENTION') || up.contains('NEEDS ATTENTION')) {
      return 'අවධානය අවශ්‍යයි';
    }
    if (up.contains('LOOKING_GOOD') || up.contains('LOOKING GOOD')) {
      return 'යහපත් තත්ත්වයේ';
    }
    if (up.contains('STABLE')) return 'ස්ථාවරයි';
    if (up.contains('AWAITING') ||
        up.contains('NONE') ||
        up.contains('PENDING')) {
      return 'පරීක්ෂාවට ඇත';
    }
    if (up.contains('UNAVAILABLE') || up.contains('UNKNOWN'))
      return 'ලබා ගත නොහැක';
    return raw;
  }

  String _localizeTrajectory(String? raw, bool isSi) {
    if (!isSi) return raw ?? 'Stable';
    final up = (raw ?? '').toUpperCase();
    if (up.contains('IMPROV')) return 'දියුණු වෙමින්';
    if (up.contains('DECLIN') || up.contains('WORS')) return 'පහළ යමින්';
    return 'ස්ථාවරයි';
  }

  // ----------------------------------------------------
  // INTERACTIVE DOMAIN SELECTOR CARDS
  // ----------------------------------------------------
  Widget _buildDomainSelectorCards(CarePlanResident resident) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 1120) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _buildCognitiveDomainCard(resident)),
              const SizedBox(width: 12),
              Expanded(child: _buildEmotionalDomainCard()),
              const SizedBox(width: 12),
              Expanded(child: _buildMetabolicDomainCard()),
              const SizedBox(width: 12),
              Expanded(child: _buildLonelinessDomainCard()),
            ],
          );
        } else if (constraints.maxWidth >= 560) {
          return Column(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _buildCognitiveDomainCard(resident)),
                  const SizedBox(width: 12),
                  Expanded(child: _buildEmotionalDomainCard()),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _buildMetabolicDomainCard()),
                  const SizedBox(width: 12),
                  Expanded(child: _buildLonelinessDomainCard()),
                ],
              ),
            ],
          );
        } else {
          return Column(
            children: [
              _buildCognitiveDomainCard(resident),
              const SizedBox(height: 12),
              _buildEmotionalDomainCard(),
              const SizedBox(height: 12),
              _buildMetabolicDomainCard(),
              const SizedBox(height: 12),
              _buildLonelinessDomainCard(),
            ],
          );
        }
      },
    );
  }

  Widget _buildLonelinessDomainCard() {
    final isSi = ref.watch(languageProvider).isSinhala;
    final isSelected = _selectedDomainIndex == 3;
    final s = _lonelinessSummary;

    final int completedToday = s == null
        ? 0
        : s.todayCheckIns.values
              .where((r) => r.isCompleted && r.totalScore != null)
              .length;
    final List<double> todayPcts = s == null
        ? const []
        : s.todayCheckIns.values
              .where((r) => r.isCompleted && r.totalScore != null)
              .map((r) => ((r.totalScore! / 6.0) * 100.0).clamp(0.0, 100.0))
              .toList();
    final double? todayAvg = todayPcts.isEmpty
        ? null
        : todayPcts.reduce((a, b) => a + b) / todayPcts.length;

    final bool uclaDone = s?.latestFormalUcla3?.isCompleted == true;
    final int? uclaScore = uclaDone ? s!.latestFormalUcla3!.rawScore : null;

    final String badgeLabel;
    final Color badgeColor;
    final Color badgeBg;
    if (_isLoadingLoneliness && s == null) {
      badgeLabel = isSi ? 'පූරණය වෙමින්...' : 'Loading...';
      badgeColor = AppColors.muted;
      badgeBg = const Color(0xFFF3F4F6);
    } else if (todayAvg != null) {
      if (todayAvg > 65.0) {
        badgeLabel = isSi ? 'ඉහළ අවදානම්' : 'HIGH RISK';
        badgeColor = const Color(0xFFDC2626);
        badgeBg = const Color(0xFFFEF2F2);
      } else if (todayAvg > 35.0) {
        badgeLabel = isSi ? 'මධ්‍යම අවදානම්' : 'MODERATE';
        badgeColor = const Color(0xFFD97706);
        badgeBg = const Color(0xFFFFFBEB);
      } else {
        badgeLabel = isSi ? 'අවම අවදානම්' : 'LOW RISK';
        badgeColor = const Color(0xFF15803D);
        badgeBg = const Color(0xFFECFDF5);
      }
    } else if (uclaScore != null) {
      final bool lonely = uclaScore >= 6;
      badgeLabel = lonely
          ? (isSi ? 'තනිකම ඉහළයි' : 'UCLA LONELY')
          : (isSi ? 'සාමාන්‍යයි' : 'NOT LONELY');
      badgeColor = lonely ? const Color(0xFFDC2626) : const Color(0xFF15803D);
      badgeBg = lonely ? const Color(0xFFFEF2F2) : const Color(0xFFECFDF5);
    } else {
      badgeLabel = isSi ? 'පරීක්ෂාවට ඇත' : 'AWAITING CHECK';
      badgeColor = AppColors.muted;
      badgeBg = const Color(0xFFF3F4F6);
    }

    final String subtitleText;
    if (completedToday > 0) {
      subtitleText = isSi
          ? 'අද පරීක්ෂණ: $completedToday/3 • ${todayAvg!.toStringAsFixed(0)}%'
          : 'Today: $completedToday/3 check-ins • ${todayAvg!.toStringAsFixed(0)}%';
    } else if (uclaScore != null) {
      subtitleText = isSi
          ? 'UCLA-3: $uclaScore / 9 • ${s!.latestFormalUcla3!.assessedDate}'
          : 'UCLA-3: $uclaScore / 9 • ${s!.latestFormalUcla3!.assessedDate}';
    } else {
      subtitleText = isSi
          ? 'දෛනික වේල් 3, UCLA-3 සහ ක්‍රියාකාරකම්'
          : 'Daily 3 check-ins, UCLA-3 & activities';
    }

    return _buildDomainCardContainer(
      index: 3,
      isSelected: isSelected,
      isSi: isSi,
      accentColor: const Color(0xFF0F766E),
      selectedBgColor: const Color(0xFFF0FDFA),
      iconBgColor: const Color(0xFFCCFBF1),
      iconColor: const Color(0xFF0F766E),
      icon: LucideIcons.users,
      title: isSi ? 'තනිකම සුවතාවය' : 'Loneliness Wellness',
      badgeLabel: badgeLabel,
      badgeBg: badgeBg,
      badgeColor: badgeColor,
      subtitle: subtitleText,
      tagText: isSi ? 'දෛනික පරීක්ෂාව සහ සත්කාර' : 'Check-ins & Activities',
    );
  }

  Widget _buildCognitiveDomainCard(CarePlanResident resident) {
    final isSi = ref.watch(languageProvider).isSinhala;
    final isSelected = _selectedDomainIndex == 0;
    final cog = _cognitiveData;
    final hasCog = cog != null && cog.hasAssessment;
    final rec = cog?.recommendation;
    final accuracyStr = hasCog
        ? CarePlansService.formatTaskAccuracyScore(cog.taskAccuracyScore)
        : null;
    final dateStr = hasCog ? _formatDate(cog.assessmentDate) : null;

    final badgeLabel = hasCog && rec != null
        ? _localizeRiskLabel(rec.categoryLabel, isSi)
        : (isSi ? 'පරීක්ෂාවට ඇත' : 'AWAITING EVAL');
    final badgeBg = hasCog && rec != null
        ? rec.badgeBg
        : const Color(0xFFF3F4F6);
    final badgeColor = hasCog && rec != null ? rec.badgeColor : AppColors.muted;

    return _buildDomainCardContainer(
      index: 0,
      isSelected: isSelected,
      isSi: isSi,
      accentColor: AppColors.primary,
      selectedBgColor: const Color(0xFFFAF7FF),
      iconBgColor: AppColors.primarySoft,
      iconColor: AppColors.primary,
      icon: LucideIcons.brain,
      title: isSi ? 'මතක පරීක්ෂාව' : 'Cognitive Wellness',
      badgeLabel: badgeLabel,
      badgeBg: badgeBg,
      badgeColor: badgeColor,
      subtitle: hasCog
          ? (isSi
                ? 'මතක නිරවද්‍යතාව: $accuracyStr • $dateStr'
                : 'Task Accuracy: $accuracyStr • $dateStr')
          : (isSi
                ? 'මූලික මතක පරීක්ෂාව සිදු කිරීමට ඇත'
                : 'Baseline clinical assessment pending'),
      tagText: isSi ? 'මතක පුහුණුව සහ ක්‍රීඩා' : 'Practice & Memory Games',
    );
  }

  Widget _buildEmotionalDomainCard() {
    final isSi = ref.watch(languageProvider).isSinhala;
    final isSelected = _selectedDomainIndex == 1;
    final emo = _emotionalData;
    final hasEmo = emo != null && emo.hasData;

    final String badgeLabel;
    final Color badgeBg;
    final Color badgeColor;

    if (hasEmo && emo.riskLevel != null) {
      badgeLabel = _localizeRiskLabel('${emo.riskLevel} RISK', isSi);
      badgeColor = _getRiskBadgeColor(emo.riskLevel!);
      badgeBg = badgeColor.withValues(alpha: 0.12);
    } else {
      badgeLabel = isSi ? 'ස්ථාවරයි' : 'STABLE';
      badgeColor = const Color(0xFF059669);
      badgeBg = const Color(0xFFECFDF5);
    }

    return _buildDomainCardContainer(
      index: 1,
      isSelected: isSelected,
      isSi: isSi,
      accentColor: AppColors.primary,
      selectedBgColor: const Color(0xFFFAF8FF),
      iconBgColor: AppColors.primarySoft,
      iconColor: AppColors.primary,
      icon: LucideIcons.heartHandshake,
      title: isSi ? 'මානසික සුවතාවය' : 'Emotional Wellness',
      badgeLabel: badgeLabel,
      badgeBg: badgeBg,
      badgeColor: badgeColor,
      subtitle: hasEmo && emo.socialScore != null
          ? (isSi
                ? 'සමාජ ලකුණු: ${emo.socialScore!.toStringAsFixed(0)}% • ${_localizeTrajectory(emo.trajectory, true)}'
                : 'Social Score: ${emo.socialScore!.toStringAsFixed(0)}% • ${emo.trajectory ?? 'Stable'}')
          : (isSi
                ? 'සමාජ සබඳතා සහ හැඟීම් නිරීක්ෂණය'
                : 'Social connectedness & affect monitoring'),
      tagText: isSi
          ? 'සංගීත හා ක්‍රියාකාරකම් සැලසුම්'
          : 'Music & Activity Plans',
    );
  }

  Widget _buildMetabolicDomainCard() {
    final isSi = ref.watch(languageProvider).isSinhala;
    final isSelected = _selectedDomainIndex == 2;

    return _buildDomainCardContainer(
      index: 2,
      isSelected: isSelected,
      isSi: isSi,
      accentColor: const Color(0xFFD97706),
      selectedBgColor: const Color(0xFFFFFBEB),
      iconBgColor: const Color(0xFFFEF3C7),
      iconColor: const Color(0xFFD97706),
      icon: LucideIcons.activity,
      title: isSi ? 'ශරීර සෞඛ්‍යය' : 'Metabolic Wellness',
      badgeLabel: isSi ? 'සම්බන්ධ වීමට ඇත' : 'Sync Pending',
      badgeBg: const Color(0xFFFEF3C7),
      badgeColor: const Color(0xFFD97706),
      subtitle: isSi
          ? 'ජීව දත්ත, රුධිර සීනි සහ නින්ද නිරීක්ෂණය'
          : 'Vitals tracking, glucose & sleep telemetry',
      tagText: isSi ? 'සංවේදක සම්බන්ධතාව' : 'Non-invasive Sync',
    );
  }

  Widget _buildDomainCardContainer({
    required int index,
    required bool isSelected,
    required bool isSi,
    required Color accentColor,
    required Color selectedBgColor,
    required Color iconBgColor,
    required Color iconColor,
    required IconData icon,
    required String title,
    required String badgeLabel,
    required Color badgeBg,
    required Color badgeColor,
    required String subtitle,
    required String tagText,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          setState(() {
            _selectedDomainIndex = index;
          });
        },
        borderRadius: BorderRadius.circular(16),
        hoverColor: accentColor.withValues(alpha: 0.04),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isSelected ? const Color(0xFFFAF8FF) : Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isSelected ? AppColors.primary : const Color(0xFFDCD3F8),
              width: isSelected ? 1.8 : 1.1,
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(
                  alpha: isSelected ? 0.10 : 0.04,
                ),
                blurRadius: isSelected ? 14 : 8,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: iconBgColor,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, color: iconColor, size: 20),
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: badgeBg,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: badgeColor.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Text(
                      badgeLabel,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: badgeColor,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.navy,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: AppColors.muted),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.04),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        tagText,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: AppColors.body,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (isSelected)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: accentColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(LucideIcons.check, size: 11, color: accentColor),
                          const SizedBox(width: 4),
                          Text(
                            isSi ? 'දැනට පෙන්වන' : 'Active View',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: accentColor,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          isSi ? 'බලන්න' : 'View',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.muted,
                          ),
                        ),
                        const SizedBox(width: 2),
                        const Icon(
                          LucideIcons.arrowRight,
                          size: 12,
                          color: AppColors.muted,
                        ),
                      ],
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ----------------------------------------------------
  // CLINICAL NOTICE BANNER
  // ----------------------------------------------------
  Widget _buildClinicalNoticeBanner() {
    final isSi = ref.watch(languageProvider).isSinhala;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.lavenderBg.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFDCD3F8)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(LucideIcons.info, size: 18, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              isSi
                  ? 'සත්කාර උපදෙස් දැන්වීම: පහත සඳහන් සත්කාර සැලසුම් උපදෙස් දෛනික සුවතා සහාය සඳහා පමණි. මේවා වෛද්‍ය රෝග විනිශ්චයන් හෝ බෙහෙත් නියම කිරීම් නොවේ. සෞඛ්‍ය සැලසුම් වෙනස් කිරීමට පෙර වෛද්‍යවරයාගේ උපදෙස් ලබා ගන්න.'
                  : 'Caregiver Guidance Notice: Care plan recommendations provided below are supportive wellness suggestions and non-pharmacological interventions. They are not diagnoses or medical prescriptions. Consult the attending physician or clinical lead before modifying clinical protocols.',
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.navy,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ----------------------------------------------------
  // 1. COGNITIVE WELLNESS CARD
  // ----------------------------------------------------
  Widget _buildCognitiveWellnessCard(CarePlanResident resident) {
    final isSi = ref.watch(languageProvider).isSinhala;
    final cog = _cognitiveData;
    if (cog == null || !cog.hasAssessment) {
      return _buildEmptyCognitiveCard(resident);
    }

    final latest = cog.latestAssessment!;
    final rec = cog.recommendation;
    final accuracyStr = CarePlansService.formatTaskAccuracyScore(
      cog.taskAccuracyScore,
    );
    final dateStr = _formatDate(cog.assessmentDate);

    // Localized care recommendation content
    final String recTitle;
    final String recSummary;
    final List<String> recActions;
    if (isSi) {
      switch (rec.category) {
        case CognitiveRiskCategory.high:
          recTitle = 'ඉහළ මතක අවදානම් සත්කාර සැලසුම';
          recSummary = 'නේවාසිකයාට වැඩි සත්කාර සහායක් අවශ්‍ය බව පෙනේ. දෛනික කටයුතු පහසු කිරීමට සෙමින් මඟපෙන්වන්න සහ වෛද්‍ය උපදෙස් ලබා ගන්න.';
          recActions = const [
            'දිනය, වේලාව සහ අවට පරිසරය සෙමින් සිහිපත් කර දෙන්න.',
            'දෛනික ඖෂධ සහ ආහාර වේල් සඳහා සමීපව උදව් කරන්න.',
            'මතක තත්ත්වය පිළිබඳව වෛද්‍යවරයා දැනුවත් කර නැවත පරීක්ෂාවක් සැලසුම් කරන්න.',
            'සැහැල්ලු හා සන්සුන් පරිසරයක් පවත්වා ගන්න.',
          ];
          break;
        case CognitiveRiskCategory.moderate:
          recTitle = 'මධ්‍යම මතක අවදානම් සත්කාර සැලසුම';
          recSummary = 'සුළු මතක වෙනස්කම් දක්නට ලැබේ. මොළය සක්‍රීයව තබා ගැනීමට දිනපතා මතක ක්‍රීඩා සහ නිතිපතා නිරීක්ෂණය නිර්දේශ කරයි.';
          recActions = const [
            'දිනපතා මිනිත්තු 10–15ක් සැහැල්ලු මතක ක්‍රීඩා සහ කතාබහ සිදු කරන්න.',
            'දෛනික කාලසටහන පිළිවෙළකට පවත්වා ගෙන යන්න.',
            'සති 2කින් නැවත මතක පරීක්ෂාවක් සිදු කර ප්‍රගතිය සසඳන්න.',
            'ප්‍රමාණවත් නින්ද සහ ජලය පානය තහවුරු කරන්න.',
          ];
          break;
        case CognitiveRiskCategory.low:
        default:
          recTitle = 'ස්ථාවර මතක සුවතා සැලසුම';
          recSummary = 'නේවාසිකයාගේ මතක ශක්තිය යහපත් මට්ටමක පවතී! මෙම ශක්තිය දිගටම පවත්වා ගැනීමට දෛනික ක්‍රියාකාරකම් දිරිමත් කරන්න.';
          recActions = const [
            'දිනපතා කියවීම, සංගීතය සහ මිතුරන් සමඟ කතාබහ දිගටම කරගෙන යන්න.',
            'සතියකට කිහිප වතාවක් මතක ක්‍රීඩා සඳහා එක් කරන්න.',
            'මාසිකව නිතිපතා මතක පරීක්ෂා කර සුවතාවය සටහන් කරන්න.',
          ];
          break;
      }
    } else {
      recTitle = rec.title;
      recSummary = rec.summary;
      recActions = rec.actionItems;
    }

    // Identify weakest cognitive skill for targeted brain activity recommendation
    double? normPct(double? raw) {
      if (raw == null) return null;
      return (raw <= 1.0 && raw > 0.0)
          ? (raw * 100.0).clamp(0.0, 100.0)
          : raw.clamp(0.0, 100.0);
    }

    final skillCandidates = <(String key, String label, double score)>[
      if (normPct(latest.orientation) != null)
        (
          'orientation',
          isSi ? 'දිශානතිය' : 'Orientation',
          normPct(latest.orientation)!,
        ),
      if (normPct(latest.memory) != null)
        ('memory', isSi ? 'මතකය' : 'Memory', normPct(latest.memory)!),
      if (normPct(latest.attention) != null)
        (
          'attention',
          isSi ? 'අවධානය' : 'Attention',
          normPct(latest.attention)!,
        ),
      if (normPct(latest.recall) != null)
        ('recall', isSi ? 'සිහිපත් කිරීම' : 'Recall', normPct(latest.recall)!),
      if (normPct(latest.reasoning) != null)
        (
          'reasoning',
          isSi ? 'තර්කනය' : 'Reasoning',
          normPct(latest.reasoning)!,
        ),
    ];

    (String key, String label, double score)? focusSkill;
    if (skillCandidates.isNotEmpty) {
      focusSkill = skillCandidates.reduce((a, b) => a.$3 <= b.$3 ? a : b);
    }

    String recommendedGame;
    String gameReason;
    switch (focusSkill?.$1) {
      case 'attention':
        recommendedGame = isSi
            ? 'අනුපිළිවෙල මතක ක්‍රීඩාව'
            : 'Remember Sequence';
        gameReason = isSi
            ? 'අවධානය සහ පිළිවෙළ මතක තබා ගැනීම ශක්තිමත් කිරීමට සුදුසුයි.'
            : 'Strengthens sustained focus and step-by-step pattern tracking.';
        break;
      case 'recall':
        recommendedGame = isSi ? 'භාණ්ඩ මතක තබා ගැනීම' : 'Remember Items';
        gameReason = isSi
            ? 'දෛනික භාණ්ඩ හා සිහිපත් කිරීමේ හැකියාව දියුණු කරයි.'
            : 'Builds everyday object recognition and delayed recall.';
        break;
      case 'memory':
        recommendedGame = isSi ? 'යුගල ගැලපීම' : 'Matching Pairs';
        gameReason = isSi
            ? 'කෙටි කාලීන දෘශ්‍ය මතකය සැහැල්ලුවෙන් පුහුණු කරයි.'
            : 'Gently exercises short-term visual memory with familiar cards.';
        break;
      case 'reasoning':
      case 'orientation':
      default:
        recommendedGame = isSi
            ? 'විනෝද චාරිකා මතක දාමය'
            : 'Picnic Memory Chain';
        gameReason = isSi
            ? 'සමාජ සම්බන්ධතාවය, තර්කනය සහ දෛනික මතකය එකට දියුණු කරයි.'
            : 'Combines social engagement, daily context, and structured recall.';
        break;
    }

    final String practiceGoal = rec.category == CognitiveRiskCategory.high
        ? (isSi
              ? 'දිනකට මිනිත්තු 10ක් • භාරකරුගේ සහාය ඇතිව'
              : '10 mins/day • Guided with caregiver')
        : (rec.category == CognitiveRiskCategory.moderate
              ? (isSi
                    ? 'සතියකට වාර 4–5ක් • මිනිත්තු 10–15ක්'
                    : '4–5 short sessions/week • 10–15 mins')
              : (isSi
                    ? 'සතියකට වාර 2–3ක් • නිදහසේ පුහුණුව'
                    : '2–3 fun sessions/week • Independent play'));

    // Follow-up & review schedule tailored to real risk category
    final String reviewCadence;
    final String escalationNote;
    switch (rec.category) {
      case CognitiveRiskCategory.high:
        reviewCadence = isSi
            ? 'සතිපතා සමාලෝචනය + වෛද්‍ය හමුව'
            : 'Weekly Check-in + Doctor Review';
        escalationNote = isSi
            ? 'දෛනික කටයුතුවලදී හදිසි ව්‍යාකූලත්වයක් හෝ පුද්ගලයින්/ස්ථාන අමතක වීම වැඩි වුවහොත් වහාම වෛද්‍යවරයා දැනුවත් කරන්න.'
            : 'Alert the doctor promptly if confusion, agitation, or sudden orientation difficulty increases.';
        break;
      case CognitiveRiskCategory.moderate:
        reviewCadence = isSi
            ? 'සති 2කට වරක් නැවත පරීක්ෂාව'
            : 'Re-assess Every 2 Weeks';
        escalationNote = isSi
            ? 'ඊළඟ සති 2 තුළ ලකුණු අඩු වීමක් හෝ දෛනික චර්යාවේ වෙනසක් දුටුවහොත් වෛද්‍ය උපදෙස් ලබා ගන්න.'
            : 'Escalate for clinical review if scores dip further or daily routine support needs grow.';
        break;
      case CognitiveRiskCategory.low:
      default:
        reviewCadence = isSi
            ? 'මාසිකව නිතිපතා සුවතා පරීක්ෂාව'
            : 'Monthly Routine Check-in';
        escalationNote = isSi
            ? 'නිතිපතා සමාජ ක්‍රියාකාරකම් සහ මතක ක්‍රීඩා දිගටම පවත්වා ගනිමින් මාසිකව ප්‍රගතිය සටහන් කරන්න.'
            : 'Maintain regular reading, social engagement, and monthly cognitive wellness tracking.';
        break;
    }

    if (_checklistLoadedFromPrefs != true) {
      _loadCheckedCognitiveActions();
    }
    final checkedSet = _checkedCognitivePlanActions ??= <String>{};
    final int doneCount = [
      for (int i = 0; i < recActions.length; i++)
        if (checkedSet.contains('${resident.id}:$i')) i,
    ].length;

    final int gameSessionsCount =
        _memoryGameProgress?.totalCompletedSessions ?? 0;

    // Real next review target date computed from latest assessment date + risk cadence
    final int cadenceDays = rec.category == CognitiveRiskCategory.high
        ? 7
        : (rec.category == CognitiveRiskCategory.moderate ? 14 : 30);
    final DateTime? parsedAssessedAt = cog.assessmentDate != null
        ? DateTime.tryParse(cog.assessmentDate!)?.toLocal()
        : null;
    final DateTime? nextReviewDate = parsedAssessedAt?.add(
      Duration(days: cadenceDays),
    );

    const monthNames = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    String formatShortDay(DateTime dt) =>
        '${dt.day.toString().padLeft(2, '0')} ${monthNames[dt.month - 1]} ${dt.year}';

    final String nextReviewDateText = nextReviewDate != null
        ? formatShortDay(nextReviewDate)
        : reviewCadence;

    String? reviewCountdownLabel;
    Color reviewCountdownBg = const Color(0xFFCCFBF1);
    Color reviewCountdownFg = const Color(0xFF0F766E);
    if (nextReviewDate != null) {
      final now = DateTime.now();
      final todayOnly = DateTime(now.year, now.month, now.day);
      final targetOnly = DateTime(
        nextReviewDate.year,
        nextReviewDate.month,
        nextReviewDate.day,
      );
      final diffDays = targetOnly.difference(todayOnly).inDays;
      if (diffDays < 0) {
        reviewCountdownLabel = isSi
            ? 'දින ${diffDays.abs()}ක් පමාවී ඇත'
            : '${diffDays.abs()}d overdue';
        reviewCountdownBg = const Color(0xFFFEE2E2);
        reviewCountdownFg = const Color(0xFFB91C1C);
      } else if (diffDays == 0) {
        reviewCountdownLabel = isSi ? 'අද නියමිතයි' : 'Due today';
        reviewCountdownBg = const Color(0xFFFEF3C7);
        reviewCountdownFg = const Color(0xFFB45309);
      } else if (diffDays <= 3) {
        reviewCountdownLabel = isSi
            ? 'තව දින $diffDaysක්'
            : 'Due in ${diffDays}d';
        reviewCountdownBg = const Color(0xFFFEF3C7);
        reviewCountdownFg = const Color(0xFFB45309);
      } else {
        reviewCountdownLabel = isSi
            ? 'තව දින $diffDaysක්'
            : 'In $diffDays days';
      }
    }

    final double progressRatio = recActions.isEmpty
        ? 0.0
        : (doneCount / recActions.length).clamp(0.0, 1.0);
    final bool allDone =
        recActions.isNotEmpty && doneCount == recActions.length;

    final actionMetaIcons = const [
      LucideIcons.heartHandshake,
      LucideIcons.brain,
      LucideIcons.users,
      LucideIcons.activity,
    ];
    final actionCategoryLabels = isSi
        ? const ['දෛනික සත්කාර', 'මතක අභ්‍යාස', 'සමාජ සම්බන්ධතා', 'නිරීක්ෂණය']
        : const [
            'Routine Care',
            'Brain Activity',
            'Social & Hobbies',
            'Monitoring',
          ];

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0xFFFAF9FF),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFE4DDFB), width: 1.3),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF4F46E5).withValues(alpha: 0.09),
            blurRadius: 28,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(23),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. CAREVORA SOFT LAVENDER HERO HEADER
            Container(
              width: double.infinity,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Color(0xFFF6F2FF),
                    Color(0xFFFAF8FF),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                border: Border(
                  bottom: BorderSide(color: Color(0xFFE5E0F3), width: 1.1),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 22,
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final isCompact = constraints.maxWidth < 760;

                    final leftHero = Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        const _AnimatedMindOrbitEmblem(size: 62),
                        const SizedBox(width: 16),
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    isSi
                                        ? 'මතක සත්කාර සැලසුම'
                                        : 'Cognitive Care Plan',
                                    style: const TextStyle(
                                      fontSize: 21,
                                      fontWeight: FontWeight.w900,
                                      color: AppColors.navy,
                                      letterSpacing: -0.35,
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 3.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: rec.badgeBg,
                                      borderRadius: BorderRadius.circular(99),
                                      border: Border.all(
                                        color: rec.badgeColor.withValues(
                                          alpha: 0.25,
                                        ),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          rec.icon,
                                          size: 12,
                                          color: rec.badgeColor,
                                        ),
                                        const SizedBox(width: 5),
                                        Text(
                                          _localizeRiskLabel(
                                            rec.categoryLabel,
                                            isSi,
                                          ),
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                            color: rec.badgeColor,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                recTitle,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.body,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  _buildHeroGlassPill(
                                    icon: LucideIcons.sparkles,
                                    iconColor: AppColors.primary,
                                    label: isSi
                                        ? 'අවසන් ලකුණු: $accuracyStr'
                                        : 'Latest Score: $accuracyStr',
                                  ),
                                  _buildHeroGlassPill(
                                    icon: LucideIcons.clock,
                                    iconColor: AppColors.primary,
                                    label: dateStr,
                                  ),
                                  if (focusSkill != null)
                                    _buildHeroGlassPill(
                                      icon: LucideIcons.target,
                                      iconColor: AppColors.primary,
                                      label: isSi
                                          ? 'අවධානය: ${focusSkill.$2} (${focusSkill.$3.round()}%)'
                                          : 'Focus: ${focusSkill.$2} (${focusSkill.$3.round()}%)',
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    );

                    final rightCluster = Wrap(
                      spacing: 12,
                      runSpacing: 10,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        // Clean Care Completion Ring Pill
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: const Color(0xFFDCD3F8),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 34,
                                height: 34,
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    CircularProgressIndicator(
                                      value: progressRatio,
                                      strokeWidth: 3.8,
                                      strokeCap: StrokeCap.round,
                                      backgroundColor:
                                          const Color(0xFFEDE9FE),
                                      color: allDone
                                          ? const Color(0xFF059669)
                                          : AppColors.primary,
                                    ),
                                    Text(
                                      '${(progressRatio * 100).round()}%',
                                      style: const TextStyle(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w900,
                                        color: AppColors.navy,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    isSi ? 'අද ප්‍රගතිය' : "Today's Plan",
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.muted,
                                    ),
                                  ),
                                  Text(
                                    isSi
                                        ? '$doneCount / ${recActions.length} සම්පූර්ණයි'
                                        : '$doneCount of ${recActions.length} done',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.navy,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        ElevatedButton.icon(
                          onPressed: () =>
                              context.go('/dashboard/cognitive/session'),
                          icon: const Icon(LucideIcons.barChart2, size: 15),
                          label: Text(
                            isSi
                                ? 'සතිපතා මතක වාර්තාව'
                                : 'Weekly Cognitive Report',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 13,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ],
                    );

                    if (isCompact) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          leftHero,
                          const SizedBox(height: 16),
                          rightCluster,
                        ],
                      );
                    }
                    return Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(child: leftHero),
                        const SizedBox(width: 16),
                        rightCluster,
                      ],
                    );
                  },
                ),
              ),
            ),

            // 2. SMART AT-A-GLANCE CARE SNAPSHOT STRIP
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(
                  bottom: BorderSide(color: Color(0xFFEDE9FE), width: 1.1),
                ),
              ),
              child: Wrap(
                spacing: 12,
                runSpacing: 10,
                children: [
                  _buildSmartSnapshotPill(
                    icon: LucideIcons.shieldCheck,
                    iconBg: rec.badgeBg,
                    iconColor: rec.badgeColor,
                    label: isSi ? 'මතක තත්ත්වය' : 'Cognitive Status',
                    value:
                        '$accuracyStr • ${_localizeRiskLabel(rec.categoryLabel, isSi)}',
                  ),
                  if (focusSkill != null)
                    _buildSmartSnapshotPill(
                      icon: LucideIcons.crosshair,
                      iconBg: AppColors.lavenderBg,
                      iconColor: AppColors.primary,
                      label: isSi
                          ? 'ප්‍රධාන ඉලක්ක අංශය'
                          : 'Primary Focus Skill',
                      value: '${focusSkill.$2} (${focusSkill.$3.round()}%)',
                    ),
                  _buildSmartSnapshotPill(
                    icon: LucideIcons.gamepad2,
                    iconBg: AppColors.lavenderBg,
                    iconColor: AppColors.primary,
                    label: isSi ? 'නිර්දේශිත ක්‍රීඩාව' : 'Recommended Game',
                    value: gameSessionsCount > 0
                        ? '$recommendedGame • $gameSessionsCount'
                        : recommendedGame,
                  ),
                  _buildSmartSnapshotPill(
                    icon: LucideIcons.calendarCheck,
                    iconBg: AppColors.lavenderBg,
                    iconColor: AppColors.primary,
                    label: isSi ? 'මීළඟ සමාලෝචනය' : 'Next Review Target',
                    value: reviewCountdownLabel != null
                        ? '$nextReviewDateText ($reviewCountdownLabel)'
                        : nextReviewDateText,
                  ),
                ],
              ),
            ),

            // 3. COHESIVE TWO-COLUMN CARE WORKSPACE (Zero Awkward Empty Gaps!)
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final bool isTwoCol = constraints.maxWidth >= 840;

                      // LEFT CARD: Smart Interactive Care Checklist
                      final checklistCard = Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: allDone
                                ? const Color(0xFFA7F3D0)
                                : const Color(0xFFE5E0F3),
                            width: 1.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.navy.withValues(alpha: 0.04),
                              blurRadius: 16,
                              offset: const Offset(0, 5),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(9),
                                  decoration: BoxDecoration(
                                    color: allDone
                                        ? const Color(0xFFECFDF5)
                                        : AppColors.lavenderBg,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: allDone
                                          ? const Color(0xFFA7F3D0)
                                          : const Color(0xFFE4DCF9),
                                    ),
                                  ),
                                  child: Icon(
                                    LucideIcons.listChecks,
                                    size: 18,
                                    color: allDone
                                        ? const Color(0xFF059669)
                                        : AppColors.primary,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        isSi
                                            ? 'දෛනික සත්කාරක පියවර'
                                            : "Today's Care Checklist",
                                        style: const TextStyle(
                                          fontSize: 15.5,
                                          fontWeight: FontWeight.w900,
                                          color: AppColors.navy,
                                        ),
                                      ),
                                      Text(
                                        isSi
                                            ? 'සම්පූර්ණ කළ පියවර මත ඔබා සලකුණු කරන්න'
                                            : 'Tap each care action as you complete it today',
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          color: AppColors.muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                // Quick Mark All / Reset toggle pill
                                InkWell(
                                  onTap: () {
                                    setState(() {
                                      if (allDone) {
                                        for (
                                          int i = 0;
                                          i < recActions.length;
                                          i++
                                        ) {
                                          checkedSet.remove(
                                            '${resident.id}:$i',
                                          );
                                        }
                                      } else {
                                        for (
                                          int i = 0;
                                          i < recActions.length;
                                          i++
                                        ) {
                                          checkedSet.add('${resident.id}:$i');
                                        }
                                      }
                                    });
                                    _saveCheckedCognitiveActions();
                                  },
                                  borderRadius: BorderRadius.circular(99),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: allDone
                                          ? const Color(0xFFF1F5F9)
                                          : AppColors.lavenderBg,
                                      borderRadius: BorderRadius.circular(99),
                                      border: Border.all(
                                        color: allDone
                                            ? const Color(0xFFCBD5E1)
                                            : const Color(0xFFDCD3F8),
                                      ),
                                    ),
                                    child: Text(
                                      allDone
                                          ? (isSi ? 'නැවත සකසන්න' : 'Reset')
                                          : (isSi
                                                ? 'සියල්ල සලකුණු'
                                                : 'Mark all'),
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: allDone
                                            ? const Color(0xFF475569)
                                            : AppColors.primary,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Text(
                              recSummary,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AppColors.body,
                                height: 1.45,
                              ),
                            ),
                            const SizedBox(height: 14),

                            // Smart Progress Header + Animated Bar
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  allDone
                                      ? (isSi
                                            ? '🎉 අද දවසේ සියලු සත්කාර සම්පූර්ණයි!'
                                            : '🎉 All care steps completed for today!')
                                      : (isSi
                                            ? 'දෛනික ප්‍රගතිය'
                                            : 'Daily Completion'),
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: allDone
                                        ? const Color(0xFF059669)
                                        : AppColors.navy,
                                  ),
                                ),
                                Text(
                                  '$doneCount / ${recActions.length} • ${(progressRatio * 100).round()}%',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: allDone
                                        ? const Color(0xFF059669)
                                        : AppColors.primary,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 7),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(99),
                              child: TweenAnimationBuilder<double>(
                                tween: Tween<double>(
                                  begin: 0,
                                  end: progressRatio,
                                ),
                                duration: const Duration(milliseconds: 280),
                                curve: Curves.easeOutCubic,
                                builder: (context, val, _) {
                                  return LinearProgressIndicator(
                                    value: val,
                                    minHeight: 7,
                                    backgroundColor: const Color(0xFFEDE9FE),
                                    color: allDone
                                        ? const Color(0xFF059669)
                                        : AppColors.primary,
                                  );
                                },
                              ),
                            ),
                            const SizedBox(height: 15),

                            // Rich Interactive Checklist Tiles
                            for (int i = 0; i < recActions.length; i++) ...[
                              Builder(
                                builder: (context) {
                                  final actionKey = '${resident.id}:$i';
                                  final isChecked = checkedSet.contains(
                                    actionKey,
                                  );
                                  final catIcon =
                                      actionMetaIcons[i %
                                          actionMetaIcons.length];
                                  final catLabel =
                                      actionCategoryLabels[i %
                                          actionCategoryLabels.length];
                                  return Padding(
                                    padding: EdgeInsets.only(
                                      bottom: i < recActions.length - 1
                                          ? 10
                                          : 0,
                                    ),
                                    child: InkWell(
                                      onTap: () {
                                        setState(() {
                                          if (isChecked) {
                                            checkedSet.remove(actionKey);
                                          } else {
                                            checkedSet.add(actionKey);
                                          }
                                        });
                                        _saveCheckedCognitiveActions();
                                      },
                                      borderRadius: BorderRadius.circular(14),
                                      child: AnimatedContainer(
                                        duration: const Duration(
                                          milliseconds: 180,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 12,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isChecked
                                              ? const Color(0xFFECFDF5)
                                              : const Color(0xFFFAF8FF),
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                          border: Border.all(
                                            color: isChecked
                                                ? const Color(0xFFA7F3D0)
                                                : const Color(0xFFE5E0F3),
                                            width: isChecked ? 1.3 : 1.0,
                                          ),
                                        ),
                                        child: Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.center,
                                          children: [
                                            AnimatedContainer(
                                              duration: const Duration(
                                                milliseconds: 180,
                                              ),
                                              width: 28,
                                              height: 28,
                                              alignment: Alignment.center,
                                              decoration: BoxDecoration(
                                                color: isChecked
                                                    ? const Color(0xFF059669)
                                                    : Colors.white,
                                                shape: BoxShape.circle,
                                                border: Border.all(
                                                  color: isChecked
                                                      ? const Color(0xFF059669)
                                                      : const Color(0xFFDCD3F8),
                                                  width: 1.5,
                                                ),
                                              ),
                                              child: isChecked
                                                  ? const Icon(
                                                      Icons.check_rounded,
                                                      size: 15,
                                                      color: Colors.white,
                                                    )
                                                  : Icon(
                                                      catIcon,
                                                      size: 13.5,
                                                      color: AppColors.primary,
                                                    ),
                                            ),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Row(
                                                    children: [
                                                      Text(
                                                        isSi
                                                            ? 'පියවර ${i + 1}'
                                                            : 'Step ${i + 1}',
                                                        style: TextStyle(
                                                          fontSize: 10,
                                                          fontWeight:
                                                              FontWeight.w800,
                                                          color: isChecked
                                                              ? const Color(
                                                                  0xFF059669,
                                                                )
                                                              : AppColors.primary,
                                                        ),
                                                      ),
                                                      const SizedBox(width: 6),
                                                      Container(
                                                        padding:
                                                            const EdgeInsets.symmetric(
                                                              horizontal: 6,
                                                              vertical: 1.5,
                                                            ),
                                                        decoration: BoxDecoration(
                                                          color: isChecked
                                                              ? const Color(
                                                                  0xFFD1FAE5,
                                                                )
                                                              : AppColors.lavenderBg,
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                6,
                                                              ),
                                                        ),
                                                        child: Text(
                                                          catLabel,
                                                          style: TextStyle(
                                                            fontSize: 9.5,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            color: isChecked
                                                                ? const Color(
                                                                    0xFF047857,
                                                                  )
                                                                : AppColors.primary,
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                  const SizedBox(height: 3),
                                                  Text(
                                                    recActions[i],
                                                    style: TextStyle(
                                                      fontSize: 13,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: isChecked
                                                          ? const Color(
                                                              0xFF047857,
                                                            )
                                                          : AppColors.navy,
                                                      decoration: isChecked
                                                          ? TextDecoration
                                                                .lineThrough
                                                          : TextDecoration.none,
                                                      height: 1.35,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Icon(
                                              isChecked
                                                  ? LucideIcons.checkCircle2
                                                  : LucideIcons.circle,
                                              size: 18,
                                              color: isChecked
                                                  ? const Color(0xFF059669)
                                                  : const Color(0xFFD1D5DB),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ],
                        ),
                      );

                      // RIGHT COLUMN: Two Distinct Purpose-Built Cards (Brain Activity + Follow-up Schedule)
                      final brainActivityCard = Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: const Color(0xFFE5E0F3),
                            width: 1.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.navy.withValues(alpha: 0.04),
                              blurRadius: 14,
                              offset: const Offset(0, 4),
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
                                    color: AppColors.lavenderBg,
                                    borderRadius: BorderRadius.circular(11),
                                    border: Border.all(
                                      color: const Color(0xFFE4DCF9),
                                    ),
                                  ),
                                  child: const Icon(
                                    LucideIcons.gamepad2,
                                    size: 17,
                                    color: AppColors.primary,
                                  ),
                                ),
                                const SizedBox(width: 11),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        isSi
                                            ? 'නිර්දේශිත මතක ක්‍රියාකාරකම'
                                            : 'Suggested Brain Activity',
                                        style: const TextStyle(
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w900,
                                          color: AppColors.navy,
                                        ),
                                      ),
                                      Text(
                                        isSi
                                            ? 'වඩාත් ගැළපෙන දෛනික පුහුණුව'
                                            : 'Tailored daily recall exercise',
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          color: AppColors.muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (gameSessionsCount > 0)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.lavenderBg,
                                      borderRadius: BorderRadius.circular(99),
                                      border: Border.all(
                                        color: const Color(0xFFDCD3F8),
                                      ),
                                    ),
                                    child: Text(
                                      isSi
                                          ? 'වාර $gameSessionsCount'
                                          : '$gameSessionsCount done',
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.primary,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 13),
                            // Spotlight Activity Box
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(13),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFAF8FF),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: const Color(0xFFE5E0F3),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 11,
                                          vertical: 5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppColors.primary,
                                          borderRadius: BorderRadius.circular(
                                            99,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(
                                              LucideIcons.sparkles,
                                              size: 12,
                                              color: Colors.white,
                                            ),
                                            const SizedBox(width: 5),
                                            Text(
                                              recommendedGame,
                                              style: const TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w800,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (focusSkill != null)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.white,
                                            borderRadius: BorderRadius.circular(
                                              99,
                                            ),
                                            border: Border.all(
                                              color: const Color(0xFFDCD3F8),
                                            ),
                                          ),
                                          child: Text(
                                            isSi
                                                ? 'ඉලක්කය: ${focusSkill.$2}'
                                                : 'Focus: ${focusSkill.$2}',
                                            style: const TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: AppColors.primary,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 9),
                                  Text(
                                    gameReason,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      color: AppColors.body,
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 10),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.lavenderBg,
                                borderRadius: BorderRadius.circular(11),
                                border: Border.all(
                                  color: const Color(0xFFE4DCF9),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    LucideIcons.target,
                                    size: 14,
                                    color: AppColors.primary,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      practiceGoal,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.navy,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );

                      final followUpCard = Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: const Color(0xFFE5E0F3),
                            width: 1.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.navy.withValues(alpha: 0.04),
                              blurRadius: 14,
                              offset: const Offset(0, 4),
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
                                    color: AppColors.lavenderBg,
                                    borderRadius: BorderRadius.circular(11),
                                    border: Border.all(
                                      color: const Color(0xFFE4DCF9),
                                    ),
                                  ),
                                  child: const Icon(
                                    LucideIcons.calendarClock,
                                    size: 17,
                                    color: AppColors.primary,
                                  ),
                                ),
                                const SizedBox(width: 11),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        isSi
                                            ? 'මීළඟ සමාලෝචන කාලසටහන'
                                            : 'Follow-up & Review',
                                        style: const TextStyle(
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w900,
                                          color: AppColors.navy,
                                        ),
                                      ),
                                      Text(
                                        reviewCadence,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.primary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (reviewCountdownLabel != null)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: reviewCountdownBg,
                                      borderRadius: BorderRadius.circular(99),
                                    ),
                                    child: Text(
                                      reviewCountdownLabel,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w800,
                                        color: reviewCountdownFg,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            if (nextReviewDate != null) ...[
                              const SizedBox(height: 12),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 9,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFAF8FF),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: const Color(0xFFE5E0F3),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            isSi
                                                ? 'අවසන් පරීක්ෂාව'
                                                : 'Last Check',
                                            style: const TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w700,
                                              color: AppColors.muted,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            parsedAssessedAt != null
                                                ? formatShortDay(
                                                    parsedAssessedAt,
                                                  )
                                                : dateStr,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w800,
                                              color: AppColors.navy,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const Icon(
                                      LucideIcons.arrowRight,
                                      size: 14,
                                      color: AppColors.primary,
                                    ),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.end,
                                        children: [
                                          Text(
                                            isSi ? 'මීළඟ දිනය' : 'Next Review',
                                            style: const TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w700,
                                              color: AppColors.primary,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            nextReviewDateText,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w900,
                                              color: AppColors.primary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: 10),
                            Text(
                              escalationNote,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AppColors.body,
                                height: 1.4,
                              ),
                            ),
                            const SizedBox(height: 12),
                            // Caregiver Comfort Cues (Tailored micro-pills)
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFAF8FF),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: const Color(0xFFE5E0F3),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    isSi
                                        ? 'සත්කාරක උපදෙස් සටහන'
                                        : 'Caregiver Support Cues',
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children:
                                        (rec.category ==
                                                    CognitiveRiskCategory.high
                                                ? (isSi
                                                      ? const [
                                                          '🗣️ සෙමින් හා පැහැදිලිව කතා කරන්න',
                                                          '🕰️ ස්ථාවර කාලසටහන',
                                                          '🩺 වෛද්‍ය උපදෙස්',
                                                        ]
                                                      : const [
                                                          '🗣️ Calm, clear cues',
                                                          '🕰️ Steady routine',
                                                          '🩺 Doctor check-in',
                                                        ])
                                                : (rec.category ==
                                                          CognitiveRiskCategory
                                                              .moderate
                                                      ? (isSi
                                                            ? const [
                                                                '💬 සුහද කතාබහ',
                                                                '🧩 දිනපතා මතක ක්‍රීඩා',
                                                                '💧 ජලය හා විවේකය',
                                                              ]
                                                            : const [
                                                                '💬 Warm conversation',
                                                                '🧩 Short brain games',
                                                                '💧 Hydration & rest',
                                                              ])
                                                      : (isSi
                                                            ? const [
                                                                '📚 කියවීම හා විනෝදාංශ',
                                                                '🤝 මිතුරු හමුවීම්',
                                                                '🌟 දෛනික දිරිමත් කිරීම',
                                                              ]
                                                            : const [
                                                                '📚 Reading & hobbies',
                                                                '🤝 Social connection',
                                                                '🌟 Celebrate daily wins',
                                                              ])))
                                            .map(
                                              (cue) => Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 8.5,
                                                      vertical: 4,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: Colors.white,
                                                  borderRadius:
                                                      BorderRadius.circular(99),
                                                  border: Border.all(
                                                    color: const Color(
                                                      0xFFDCD3F8,
                                                    ),
                                                  ),
                                                ),
                                                child: Text(
                                                  cue,
                                                  style: const TextStyle(
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.w700,
                                                    color: AppColors.primary,
                                                  ),
                                                ),
                                              ),
                                            )
                                            .toList(),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );

                      if (isTwoCol) {
                        return IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(flex: 7, child: checklistCard),
                              const SizedBox(width: 16),
                              Expanded(
                                flex: 5,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    brainActivityCard,
                                    const SizedBox(height: 14),
                                    Expanded(child: followUpCard),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      }

                      return Column(
                        children: [
                          checklistCard,
                          const SizedBox(height: 14),
                          brainActivityCard,
                          const SizedBox(height: 14),
                          followUpCard,
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 16),

                  // 4. SMART "DAILY COGNITIVE CARE RHYTHM" TIMELINE CARD
                  _CognitiveCareRhythmBanner(
                    category: rec.category,
                    recommendedGame: recommendedGame,
                    isSinhala: isSi,
                  ),
                  const SizedBox(height: 14),

                  // 5. CARE PLAN QUICK FOOTER BAR (Completes bottom cleanly with useful shortcuts)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFAF8FF),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: const Color(0xFFE5E0F3),
                        width: 1.1,
                      ),
                    ),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      runSpacing: 10,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(7),
                              decoration: BoxDecoration(
                                color: AppColors.lavenderBg,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: const Color(0xFFE4DCF9),
                                ),
                              ),
                              child: const Icon(
                                LucideIcons.sparkles,
                                size: 15,
                                color: AppColors.primary,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Flexible(
                              child: Text(
                                isSi
                                    ? 'නිතිපතා ආදරණීය සත්කාර සහ සුහද කතාබහ නේවාසිකයාගේ මතක ශක්තිය රැකගැනීමට උපකාරී වේ.'
                                    : 'Gentle daily routines and warm social connection nurture lasting cognitive strength.',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.navy,
                                ),
                              ),
                            ),
                          ],
                        ),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () =>
                                  context.go('/dashboard/residents'),
                              icon: const Icon(LucideIcons.users, size: 14),
                              label: Text(
                                isSi ? 'නේවාසික විස්තර' : 'Resident Directory',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.primary,
                                backgroundColor: Colors.white,
                                side: const BorderSide(
                                  color: Color(0xFFDCD3F8),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 13,
                                  vertical: 9,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(11),
                                ),
                              ),
                            ),
                            ElevatedButton.icon(
                              onPressed: () =>
                                  context.go('/dashboard/cognitive/session'),
                              icon: const Icon(
                                LucideIcons.barChart2,
                                size: 14,
                                color: Colors.white,
                              ),
                              label: Text(
                                isSi ? 'සතිපතා වාර්තාව' : 'Weekly Report',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 13,
                                  vertical: 9,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(11),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeroGlassPill({
    required IconData icon,
    required Color iconColor,
    required String label,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: const Color(0xFFDCD3F8)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: iconColor),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: AppColors.navy,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSmartSnapshotPill({
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String label,
    required String value,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFFAF9FF),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: const Color(0xFFEDE9FE)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 13.5, color: iconColor),
          ),
          const SizedBox(width: 9),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: AppColors.muted,
                ),
              ),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyCognitiveCard(CarePlanResident resident) {
    final isSi = ref.watch(languageProvider).isSinhala;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Center(
        child: Column(
          children: [
            const Icon(LucideIcons.brain, size: 40, color: AppColors.muted),
            const SizedBox(height: 12),
            Text(
              isSi
                  ? 'මතක පරීක්ෂණයක් තවම නොමැත'
                  : 'No Cognitive Assessment Recorded',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppColors.navy,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              isSi
                  ? 'මෙම නේවාසිකයා තවම මතක පරීක්ෂණයක් සම්පූර්ණ කර නැත. සත්කාර සැලසුම සෑදීමට මතක පරීක්ෂණයක් සම්පූර්ණ කළ යුතුය.'
                  : 'This resident has not completed a cognitive evaluation yet. A personalized care plan will appear here once an assessment is recorded.',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: AppColors.muted),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDomainScoresRow(CognitiveSubmissionResult result) {
    final isSi = ref.watch(languageProvider).isSinhala;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceSecondary,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isSi ? 'මතක අංශ ලකුණු' : 'Cognitive Domain Scores',
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: AppColors.muted,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _buildDomainScoreItem(
                  isSi ? 'දිශානතිය' : 'Orientation',
                  result.orientation,
                ),
              ),
              Expanded(
                child: _buildDomainScoreItem(
                  isSi ? 'මතකය' : 'Memory',
                  result.memory,
                ),
              ),
              Expanded(
                child: _buildDomainScoreItem(
                  isSi ? 'අවධානය' : 'Attention',
                  result.attention,
                ),
              ),
              Expanded(
                child: _buildDomainScoreItem(
                  isSi ? 'සිහිපත් කිරීම' : 'Recall',
                  result.recall,
                ),
              ),
              Expanded(
                child: _buildDomainScoreItem(
                  isSi ? 'තර්කනය' : 'Reasoning',
                  result.reasoning,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDomainScoreItem(String label, double? score) {
    final pct = CarePlansService.formatDomainScore(score);
    return Column(
      children: [
        Text(
          pct,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: AppColors.navy,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: AppColors.muted),
        ),
      ],
    );
  }

  List<CognitiveSubmissionResult> _getPriorRecords(CarePlanCognitiveData cog) {
    final latest = cog.latestAssessment;
    if (latest == null) return cog.history;
    return cog.history.where((item) {
      if (identical(item, latest)) return false;
      if (latest.id > 0 && item.id > 0 && item.id == latest.id) return false;
      if (latest.sessionId != null &&
          latest.sessionId!.isNotEmpty &&
          item.sessionId != null &&
          item.sessionId!.isNotEmpty &&
          item.sessionId == latest.sessionId) {
        return false;
      }
      return true;
    }).toList();
  }

  Widget _buildCognitiveHistoryList(
    List<CognitiveSubmissionResult> priorRecords,
  ) {
    final isSi = ref.watch(languageProvider).isSinhala;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceSecondary,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: ListView.separated(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: priorRecords.length,
        separatorBuilder: (context, index) =>
            const Divider(height: 1, color: AppColors.border),
        itemBuilder: (context, index) {
          final item = priorRecords[index];
          final date = _formatDate(item.createdAt);
          final accuracy = CarePlansService.formatTaskAccuracyScore(
            item.acrfScore,
          );
          String risk = item.riskLevel ?? item.mlPrediction ?? '';
          if (risk.isEmpty ||
              risk == 'UNKNOWN' ||
              risk == 'Not Available' ||
              risk == 'Risk Level Not Available' ||
              risk == 'Prediction Unavailable') {
            if (item.acrfScore != null) {
              final s = (item.acrfScore! <= 1.0 && item.acrfScore! > 0.0)
                  ? item.acrfScore! * 100.0
                  : item.acrfScore!;
              if (s >= 70.0) {
                risk = 'LOW';
              } else if (s >= 50.0) {
                risk = 'MODERATE';
              } else {
                risk = 'HIGH';
              }
            } else {
              risk = 'UNKNOWN';
            }
          }

          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                const Icon(
                  LucideIcons.calendar,
                  size: 16,
                  color: AppColors.muted,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        date,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.navy,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        isSi
                            ? 'පරීක්ෂා කළේ: ${item.assessedBy}'
                            : 'Assessed by ${item.assessedBy}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  isSi ? 'නිරවද්‍යතාව: $accuracy' : 'Accuracy: $accuracy',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.body,
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: _getRiskBadgeColor(risk).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    _localizeRiskLabel(risk, isSi),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: _getRiskBadgeColor(risk),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  // ----------------------------------------------------
  // 2. EMOTIONAL WELLNESS CARD
  // ----------------------------------------------------
  Widget _buildEmotionalSectionHeader({
    required String stepNumber,
    required String title,
    required String subtitle,
    required Color accentColor,
    required Color softBg,
    required IconData icon,
  }) {
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Row(
            children: [
              Expanded(
                child: Container(
                  height: 1.2,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        AppColors.lilac.withValues(alpha: 0.0),
                        AppColors.lilac,
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Flexible(
                child: _LiquidTitlePill(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: const BoxDecoration(shape: BoxShape.circle),
                        child: _AnimatedSectionIconBadge(
                          icon: icon,
                          baseColor: accentColor,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Flexible(
                        child: Text(
                          title,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primaryDeep,
                            letterSpacing: -0.15,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Container(
                  height: 1.2,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        AppColors.lilac,
                        AppColors.lilac.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12.2,
              color: AppColors.muted,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmotionalMetricTile({
    required IconData icon,
    required Color accentColor,
    required Color softBg,
    required String label,
    required String value,
    double valueFontSize = 22,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.lilac, width: 1.1),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: softBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.lilac),
            ),
            child: Icon(icon, size: 20, color: accentColor),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 11.8,
                    fontWeight: FontWeight.w600,
                    color: AppColors.muted,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: valueFontSize,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                    letterSpacing: -0.3,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmotionalWellnessCard() {
    final isSi = ref.watch(languageProvider).isSinhala;
    final auth = ref.watch(authProvider).state;
    final resident = _selectedResident;
    final emo = _emotionalData;
    final hasData = emo != null && emo.hasData;

    return ValueListenableBuilder<List<Map<String, dynamic>>>(
      valueListenable: EmotionalAssessmentService.liveElderSummariesNotifier,
      builder: (context, rawSummaries, _) {
        final latestSummary = resident != null
            ? _findLatestReasonSummaryForResident(rawSummaries, resident)
            : null;
        final double? effectiveWellness =
            (latestSummary?['wellnessScore'] as num?)?.toDouble() ??
            emo?.overallScore;
        final double? effectiveLoneliness =
            (latestSummary?['lonelinessRisk'] as num?)?.toDouble() ??
            (effectiveWellness != null
                ? (100.0 - effectiveWellness).clamp(0.0, 100.0)
                : null);
        final String? effectiveRiskRaw =
            latestSummary?['riskTier']?.toString() ?? emo?.riskLevel;
        final String? effectiveAssessmentDate =
            latestSummary?['timestamp']?.toString() ?? emo?.lastAssessmentDate;
        final bool effectiveHasData = hasData || latestSummary != null;
        final String effectiveRiskUpper =
            (effectiveRiskRaw ?? '').trim().toUpperCase();
        final String effectiveRiskBadgeText = effectiveRiskUpper.isEmpty
            ? ''
            : (isSi
                  ? _localizeRiskLabel(effectiveRiskRaw!, true)
                  : (effectiveRiskUpper.contains('RISK')
                        ? effectiveRiskUpper
                        : '$effectiveRiskUpper RISK'));
        final List<ShapFeatureDriver>? customShapDrivers =
            _buildEmotionalShapDriversFromSummary(latestSummary, isSi);
        final String? effectiveWellnessLabel = effectiveWellness != null
            ? '${effectiveWellness.toStringAsFixed(effectiveWellness % 1 == 0 ? 0 : 1)}%'
            : null;

        return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: AppColors.lilac,
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.04),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(21),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Clean Brand Header (no rainbow stripe)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
              decoration: const BoxDecoration(
                color: Color(0xFFFAF8FF),
                border: Border(bottom: BorderSide(color: AppColors.lilac)),
              ),
              child: LayoutBuilder(
                builder: (context, headerConstraints) {
                  final isCompact = headerConstraints.maxWidth < 520;
                  Color emotionalTierAccent(String? raw) {
                    final up = (raw ?? '').toUpperCase();
                    if (up.contains('HIGH')) return AppColors.riskHigh;
                    if (up.contains('MOD')) return AppColors.primaryDeep;
                    return AppColors.riskLow;
                  }
                  Color emotionalTierBg(String? raw) {
                    final up = (raw ?? '').toUpperCase();
                    if (up.contains('HIGH')) return AppColors.riskHighBg;
                    if (up.contains('MOD')) return AppColors.lavenderBg;
                    return AppColors.riskLowBg;
                  }

                  final badge = (effectiveHasData &&
                          effectiveRiskRaw != null &&
                          effectiveRiskRaw.trim().isNotEmpty)
                      ? Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: emotionalTierBg(effectiveRiskRaw),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: emotionalTierAccent(effectiveRiskRaw)
                                  .withValues(alpha: 0.32),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: emotionalTierAccent(effectiveRiskRaw),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                effectiveRiskBadgeText,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: emotionalTierAccent(effectiveRiskRaw),
                                ),
                              ),
                            ],
                          ),
                        )
                      : null;

                  final headerLeft = Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.primary.withValues(alpha: 0.22),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: const Icon(
                          LucideIcons.heartHandshake,
                          color: Colors.white,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isSi
                                  ? 'මානසික සුවතා සත්කාර සැලැස්ම සහ ක්‍රියාකාරකම්'
                                  : 'Emotional Care Protocol & Interventions',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: AppColors.navy,
                              ),
                            ),
                            const SizedBox(height: 6),
                            if (effectiveHasData)
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    isSi
                                        ? 'සමාජ සම්බන්ධතා සහ මානසික ස්ථාවරත්වය'
                                        : 'Social connectedness & affect stability',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      color: AppColors.muted,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(color: AppColors.lilac),
                                    ),
                                    child: Text(
                                      isSi
                                          ? _localizeRiskLabel(
                                              emo?.status ?? 'STABLE',
                                              true,
                                            )
                                          : (emo?.status ?? 'STABLE')
                                                .replaceAll('_', ' ')
                                                .toLowerCase()
                                                .split(' ')
                                                .map(
                                                  (w) => w.isEmpty
                                                      ? w
                                                      : '${w[0].toUpperCase()}${w.substring(1)}',
                                                )
                                                .join(' '),
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.primaryDeep,
                                      ),
                                    ),
                                  ),
                                  if (effectiveAssessmentDate != null &&
                                      effectiveAssessmentDate.trim().isNotEmpty)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 9,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(999),
                                        border: Border.all(
                                          color: const Color(0xFFE2E8F0),
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            LucideIcons.calendar,
                                            size: 11.5,
                                            color: AppColors.muted,
                                          ),
                                          const SizedBox(width: 5),
                                          Text(
                                            isSi
                                                ? 'අවසන් පරීක්ෂාව: ${_formatDate(effectiveAssessmentDate)}'
                                                : 'Last assessed: ${_formatDate(effectiveAssessmentDate)}',
                                            style: const TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                              color: AppColors.body,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              )
                            else
                              Text(
                                isSi
                                    ? 'හේතු-පාදක නිර්දේශ, සංගීත ප්‍රතිකාර, කියවීම සහ සමාජ සම්බන්ධතා'
                                    : 'Reason-based guidance, music therapy, literature & social engagement',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: AppColors.muted,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  );

                  if (isCompact) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        headerLeft,
                        if (badge != null) ...[
                          const SizedBox(height: 10),
                          badge,
                        ],
                      ],
                    );
                  }

                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(child: headerLeft),
                      if (badge != null) ...[const SizedBox(width: 12), badge],
                    ],
                  );
                },
              ),
            ),

            // Spacious Structured Content
            Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Executive 3-Metric Summary Strip (Wellness Gauge + Loneliness Index + Trend)
                  if (effectiveHasData && effectiveWellnessLabel != null) ...[
                    LayoutBuilder(
                      builder: (context, kpiConstraints) {
                        final String riskUp =
                            (effectiveRiskRaw ?? 'LOW').toUpperCase();
                        final Color riskColor = riskUp.contains('HIGH')
                            ? AppColors.riskHigh
                            : (riskUp.contains('MOD')
                                  ? AppColors.primary
                                  : AppColors.riskLow);
                        final Color riskSoftBg = riskUp.contains('HIGH')
                            ? AppColors.riskHighBg
                            : (riskUp.contains('MOD')
                                  ? AppColors.lavenderBg
                                  : AppColors.riskLowBg);
                        final double gaugeVal =
                            ((effectiveWellness ?? 0.0) / 100.0).clamp(
                              0.0,
                              1.0,
                            );
                        final String lonelinessLabel =
                            effectiveLoneliness != null
                            ? '${effectiveLoneliness.toStringAsFixed(effectiveLoneliness % 1 == 0 ? 0 : 1)}%'
                            : '--';

                        final scoreTile = _EmotionalAnimatedKpiTile(
                          child: Row(
                            children: [
                              SizedBox(
                                width: 52,
                                height: 52,
                                child: TweenAnimationBuilder<double>(
                                  tween: Tween<double>(begin: 0.0, end: gaugeVal),
                                  duration: const Duration(milliseconds: 700),
                                  curve: Curves.easeOutCubic,
                                  builder: (context, animVal, _) {
                                    return Stack(
                                      alignment: Alignment.center,
                                      children: [
                                        SizedBox(
                                          width: 52,
                                          height: 52,
                                          child: CircularProgressIndicator(
                                            value: animVal,
                                            strokeWidth: 5.2,
                                            strokeCap: StrokeCap.round,
                                            backgroundColor:
                                                const Color(0xFFEEEAF7),
                                            valueColor:
                                                AlwaysStoppedAnimation<Color>(
                                                  riskColor,
                                                ),
                                          ),
                                        ),
                                        Icon(
                                          LucideIcons.heartPulse,
                                          size: 18,
                                          color: riskColor,
                                        ),
                                      ],
                                    );
                                  },
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      isSi
                                          ? 'මානසික සුවතා ලකුණු'
                                          : 'Emotional Wellness Score',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.muted,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      effectiveWellnessLabel,
                                      style: const TextStyle(
                                        fontSize: 25,
                                        fontWeight: FontWeight.w900,
                                        color: AppColors.navy,
                                        letterSpacing: -0.5,
                                      ),
                                    ),
                                    Text(
                                      isSi
                                          ? 'සමස්ත බහු-මාධ්‍ය අගය'
                                          : 'Multimodal wellness index',
                                      style: const TextStyle(
                                        fontSize: 10.8,
                                        color: AppColors.muted,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );

                        final lonelinessTile = _EmotionalAnimatedKpiTile(
                          child: Row(
                            children: [
                              Container(
                                width: 48,
                                height: 48,
                                decoration: BoxDecoration(
                                  color: riskSoftBg,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: riskColor.withValues(alpha: 0.22),
                                  ),
                                ),
                                child: Icon(
                                  LucideIcons.activity,
                                  size: 21,
                                  color: riskColor,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      isSi
                                          ? 'තනිකම අවදානම් අගය'
                                          : 'Loneliness Risk Index',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.muted,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      lonelinessLabel,
                                      style: const TextStyle(
                                        fontSize: 25,
                                        fontWeight: FontWeight.w900,
                                        color: AppColors.navy,
                                        letterSpacing: -0.5,
                                      ),
                                    ),
                                    Text(
                                      isSi
                                          ? 'අඩු අගය වඩා යහපත්'
                                          : 'Lower score is better',
                                      style: const TextStyle(
                                        fontSize: 10.8,
                                        color: AppColors.muted,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );

                        final trendTile = _EmotionalAnimatedKpiTile(
                          child: Row(
                            children: [
                              Container(
                                width: 48,
                                height: 48,
                                decoration: BoxDecoration(
                                  color: AppColors.lavenderBg,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: AppColors.lilac),
                                ),
                                child: const Icon(
                                  LucideIcons.trendingUp,
                                  size: 21,
                                  color: AppColors.primary,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      isSi
                                          ? 'සමාජ සම්බන්ධතා ප්‍රවණතාව'
                                          : 'Social Connection Trend',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.muted,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      isSi
                                          ? _localizeTrajectory(
                                              emo?.trajectory,
                                              true,
                                            )
                                          : (emo?.trajectory ?? 'Stable'),
                                      style: const TextStyle(
                                        fontSize: 19,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.navy,
                                        letterSpacing: -0.2,
                                      ),
                                    ),
                                    Text(
                                      isSi
                                          ? 'කාලයත් සමඟ වෙනස් වීම'
                                          : 'Longitudinal pattern',
                                      style: const TextStyle(
                                        fontSize: 10.8,
                                        color: AppColors.muted,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );

                        if (kpiConstraints.maxWidth >= 760) {
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: scoreTile),
                              const SizedBox(width: 14),
                              Expanded(child: lonelinessTile),
                              const SizedBox(width: 14),
                              Expanded(child: trendTile),
                            ],
                          );
                        }
                        if (kpiConstraints.maxWidth >= 500) {
                          return Column(
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: scoreTile),
                                  const SizedBox(width: 12),
                                  Expanded(child: lonelinessTile),
                                ],
                              ),
                              const SizedBox(height: 12),
                              trendTile,
                            ],
                          );
                        }
                        return Column(
                          children: [
                            scoreTile,
                            const SizedBox(height: 12),
                            lonelinessTile,
                            const SizedBox(height: 12),
                            trendTile,
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 22),
                  ],

                  // Explainable AI: Live Multimodal SHAP Attribution + Caregiver Approval
                  // Synced with the resident's actual latest Emotional Assessment & reasons
                  EmotionalShapExplanationCard(
                    riskLevel: effectiveRiskRaw ?? 'LOW',
                    wellnessScore: effectiveWellness,
                    lonelinessScore: effectiveLoneliness,
                    isSinhala: isSi,
                    customDrivers: customShapDrivers,
                    useBrandTheme: true,
                  ),

                  // ------------------------------------------------------------
                  // SECTION 01: SHAP-ALIGNED CAREGIVER RECOMMENDATIONS & APPROVAL
                  // (Live-synced from Emotional Wellness Recommendations page)
                  // ------------------------------------------------------------
                  if (resident != null) ...[
                    const SizedBox(height: 28),
                    _buildEmotionalSectionHeader(
                      stepNumber: '01',
                      icon: LucideIcons.heartHandshake,
                      accentColor: AppColors.primary,
                      softBg: AppColors.lavenderBg,
                      title: isSi
                          ? 'SHAP හා හේතු-පාදක භාරකරු නිර්දේශ'
                          : 'SHAP & Reason-Based Caregiver Recommendations',
                      subtitle: isSi
                          ? 'SHAP අවදානම් සාධක, වැඩිහිටියා සටහන් කළ හේතු, වැඩිහිටියාට අනුමත කිරීම සහ සජීවී වේලාවන්'
                          : 'SHAP risk drivers, marked reasons, Elder approval toggle & live activity timings',
                    ),
                    const SizedBox(height: 14),
                    CarePlanReasonRecommendationsSection(
                      residentId: resident.id,
                      residentName: _localizeResidentName(
                        resident.name,
                        isSi,
                      ),
                      latestSummary: latestSummary,
                      completedRecKeys:
                          _completedReasonRecKeys ?? const <String>{},
                      activityLogs:
                          _reasonActivityLogs ??
                          const <String, RecommendationActivityLog>{},
                      isLoading: _isLoadingReasonRecs,
                      isSinhala: isSi,
                      onToggleCompleted: _toggleReasonRecommendationCompleted,
                      onRefresh: () {
                        setState(() => _isLoadingReasonRecs = true);
                        _loadReasonRecommendationsForResident(
                          resident,
                          ref.read(authProvider).state.token,
                        );
                      },
                      onOpenFullRecommendations: auth.isElder
                          ? () => context.go(
                              '/dashboard/elder-recommendations',
                            )
                          : null,
                    ),
                  ],

                  // ------------------------------------------------------------
                  // SECTION 02: LIVE RECORDED MUSIC / ACTIVITY SESSION (REAL DATA ONLY)
                  // ------------------------------------------------------------
                  if (hasData &&
                      (emo.therapySongs.isNotEmpty ||
                          emo.lastActivityDate.trim().isNotEmpty)) ...[
                    const SizedBox(height: 28),
                    _buildEmotionalSectionHeader(
                      stepNumber: '02',
                      icon: LucideIcons.music,
                      accentColor: AppColors.primary,
                      softBg: AppColors.lavenderBg,
                      title: isSi
                          ? 'සජීවී සංගීත සහ ක්‍රියාකාරකම් සැසිය'
                          : 'Recorded Music & Activity Session',
                      subtitle: isSi
                          ? 'මෙම වැඩිහිටියා වාර්තා කළ අවසන් සජීවී සැසිය'
                          : 'Latest live session recorded for this resident',
                    ),
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFAF8FF),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: AppColors.lilac),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.navy.withValues(alpha: 0.03),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 12,
                            runSpacing: 10,
                            children: [
                              if (emo.weeklyScheduleSummary.trim().isNotEmpty)
                                _buildSchedulePill(
                                  LucideIcons.calendar,
                                  isSi ? 'සැසි වර්ගය' : 'Session Type',
                                  emo.weeklyScheduleSummary,
                                ),
                              if (emo.scheduledTimeRange.trim().isNotEmpty)
                                _buildSchedulePill(
                                  LucideIcons.clock,
                                  isSi ? 'වේලාව' : 'Recorded At',
                                  emo.scheduledTimeRange,
                                ),
                              if (emo.sessionDuration.trim().isNotEmpty)
                                _buildSchedulePill(
                                  LucideIcons.timer,
                                  isSi ? 'කාලසීමාව' : 'Duration',
                                  emo.sessionDuration,
                                ),
                              if (emo.lastActivityDate.trim().isNotEmpty)
                                _buildSchedulePill(
                                  LucideIcons.checkCircle2,
                                  isSi
                                      ? 'අවසන් වරට සම්පූර්ණ කළ'
                                      : 'Latest Completed',
                                  emo.completedSongTitle != null &&
                                          emo.completedSongTitle!
                                              .trim()
                                              .isNotEmpty
                                      ? '${emo.lastActivityDate} • "${emo.completedSongTitle}"'
                                      : emo.lastActivityDate,
                                ),
                            ],
                          ),
                          if (emo.therapySongs.isNotEmpty) ...[
                            const SizedBox(height: 18),
                            const Divider(height: 1, color: AppColors.lilac),
                            const SizedBox(height: 14),
                            ...emo.therapySongs.map(
                              (track) => _buildTherapySongRow(track),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],

                  // ------------------------------------------------------------
                  // SECTION 03: PERSONALIZED THERAPEUTIC ACTIVITIES
                  // ------------------------------------------------------------
                  const SizedBox(height: 32),
                  _buildEmotionalSectionHeader(
                    stepNumber:
                        (hasData &&
                            (emo.therapySongs.isNotEmpty ||
                                emo.lastActivityDate.trim().isNotEmpty))
                        ? '03'
                        : '02',
                    icon: LucideIcons.heartHandshake,
                    accentColor: AppColors.primary,
                    softBg: AppColors.lavenderBg,
                    title: isSi ? 'පෞද්ගලික සුවතා ක්‍රියාකාරකම් සහ නිර්දේශ' : 'Personalized Therapeutic Activities & Recommendations',
                    subtitle: isSi
                        ? 'දෛනික කියවීම, සමාජ සම්බන්ධතා, මතක ක්‍රීඩා සහ මනස සැහැල්ලු කිරීමේ සැලැස්ම'
                        : 'Daily guided reading, social interaction, games, and emotional well-being routines',
                  ),
                  const SizedBox(height: 16),
                  if (hasData && emo.recommendations.isNotEmpty) ...[
                    LayoutBuilder(
                      builder: (context, recConstraints) {
                        final recs = emo.recommendations;
                        if (recConstraints.maxWidth >= 780) {
                          final rows = <Widget>[];
                          for (int i = 0; i < recs.length; i += 2) {
                            final hasRight = i + 1 < recs.length;
                            rows.add(
                              Padding(
                                padding: EdgeInsets.only(
                                  bottom: i + 2 < recs.length ? 16 : 0,
                                ),
                                child: IntrinsicHeight(
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Expanded(
                                        child:
                                            _buildEmotionalRecommendationTile(
                                              recs[i],
                                              compactBottomMargin: true,
                                            ),
                                      ),
                                      const SizedBox(width: 16),
                                      Expanded(
                                        child: hasRight
                                            ? _buildEmotionalRecommendationTile(
                                                recs[i + 1],
                                                compactBottomMargin: true,
                                              )
                                            : const SizedBox.shrink(),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          }
                          return Column(children: rows);
                        }
                        return Column(
                          children: recs
                              .map((item) => _buildEmotionalRecommendationTile(item))
                              .toList(),
                        );
                      },
                    ),
                  ] else ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: const Icon(
                              LucideIcons.heart,
                              size: 22,
                              color: AppColors.muted,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            effectiveHasData
                                ? (isSi
                                      ? 'අමතර පසුබිම් නිර්දේශ තවම වාර්තා වී නොමැත'
                                      : 'No Additional Backend Recommendations Recorded')
                                : (isSi
                                      ? 'මානසික සුවතා පරීක්ෂණයක් තවම නොමැත'
                                      : 'No Emotional Assessment Available'),
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.navy,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            effectiveHasData
                                ? (isSi
                                      ? 'ඉහත SHAP සහ හේතු-පාදක භාරකරු නිර්දේශ කොටසෙන් මෙම වැඩිහිටියාගේ සැබෑ ඇගයීම් නිර්දේශ බලා අනුමත කළ හැක.'
                                      : 'Review and approve the resident’s live assessment-based recommendations in the SHAP section above.')
                                : (isSi
                                      ? 'මෙම නේවාසිකයා සඳහා සංගීතය, කියවීම සහ සමාජ ක්‍රියාකාරකම් නිර්දේශ ලබා ගැනීමට මානසික සුවතා ප්‍රශ්නාවලිය සම්පූර්ණ කරන්න.'
                                      : 'Conduct an emotional wellness questionnaire to generate personalized music, literature, and social engagement recommendations for this resident.'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppColors.muted,
                              height: 1.45,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
      },
    );
  }

  Widget _buildSchedulePill(IconData icon, String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.lilac),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: AppColors.primary),
          const SizedBox(width: 6),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: const TextStyle(fontSize: 10, color: AppColors.muted),
              ),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: AppColors.navy,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTherapySongRow(CarePlanMusicTrackItem track) {
    final isSi = ref.watch(languageProvider).isSinhala;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: track.isListened
              ? const Color(0xFF86EFAC)
              : AppColors.lilac,
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: track.isListened
                  ? const Color(0xFFDCFCE7)
                  : AppColors.lavenderBg,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              track.isListened ? LucideIcons.disc : LucideIcons.music2,
              size: 15,
              color: track.isListened
                  ? const Color(0xFF166534)
                  : AppColors.primary,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        '"${track.title}"',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: AppColors.navy,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        '• ${track.artist}',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF475569),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  isSi
                      ? 'වර්ගය: ${track.genre} • කාලය: ${track.durationText}'
                      : 'Genre: ${track.genre} • Duration: ${track.durationText}',
                  style: const TextStyle(fontSize: 11, color: AppColors.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: track.isListened
                  ? const Color(0xFFDCFCE7)
                  : const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: track.isListened
                    ? const Color(0xFF86EFAC)
                    : const Color(0xFFBFDBFE),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  track.isListened
                      ? LucideIcons.checkCheck
                      : LucideIcons.calendarClock,
                  size: 12,
                  color: track.isListened
                      ? const Color(0xFF166534)
                      : const Color(0xFF1D4ED8),
                ),
                const SizedBox(width: 4),
                Text(
                  track.listenedDate ??
                      (track.isListened
                          ? (isSi ? 'සවන් දී ඇත ✓' : 'Listened ✓')
                          : (isSi ? 'සැලසුම් කර ඇත' : 'Scheduled')),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: track.isListened
                        ? const Color(0xFF166534)
                        : const Color(0xFF1D4ED8),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _localizeEmotionalCategory(String raw, bool isSi) {
    if (!isSi) return raw;
    final low = raw.toLowerCase();
    if (low.contains('music') || low.contains('song'))
      return 'සංගීත ප්‍රතිකාරය';
    if (low.contains('social')) return 'සමාජ සම්බන්ධතා';
    if (low.contains('book') || low.contains('read') || low.contains('liter'))
      return 'කියවීම';
    if (low.contains('game') || low.contains('memory')) return 'මතක ක්‍රීඩා';
    if (low.contains('mindful') ||
        low.contains('relax') ||
        low.contains('breath'))
      return 'මනස සැහැල්ලු කිරීම';
    if (low.contains('walk') ||
        low.contains('physical') ||
        low.contains('exercise'))
      return 'ශාරීරික ක්‍රියාකාරකම්';
    if (low.contains('family') || low.contains('call'))
      return 'පවුලේ සම්බන්ධතා';
    return raw;
  }

  String _localizeEmotionalPriority(String raw, bool isSi) {
    if (!isSi) return raw;
    final low = raw.toLowerCase();
    if (low.contains('essential') || low.contains('high'))
      return 'අත්‍යවශ්‍යයි';
    if (low.contains('recommend')) return 'නිර්දේශිතයි';
    if (low.contains('optional')) return 'අමතර';
    return raw;
  }

  Widget _buildEmotionalRecommendationTile(
    EmotionalRecommendationItem item, {
    bool compactBottomMargin = false,
  }) {
    final isSi = ref.watch(languageProvider).isSinhala;
    return Container(
      margin: EdgeInsets.only(bottom: compactBottomMargin ? 0 : 14),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.lilac, width: 1.05),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.025),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF5F3FF),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFDDD6FE)),
                ),
                child: Icon(item.icon, size: 20, color: AppColors.primary),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 5,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          item.title,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.navy,
                          ),
                        ),
                        if (item.category.trim().toLowerCase() !=
                            item.priority.trim().toLowerCase())
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.lavenderBg,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              _localizeEmotionalCategory(item.category, isSi),
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.primaryDeep,
                              ),
                            ),
                          ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: (item.priority.toLowerCase().contains('essential') ||
                                    item.priority.toLowerCase().contains('high'))
                                ? const Color(0xFFFEE2E2)
                                : (item.priority.toLowerCase().contains('med') ||
                                          item.priority.toLowerCase().contains('mod'))
                                      ? const Color(0xFFFEF3C7)
                                      : const Color(0xFFDCFCE7),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            _localizeEmotionalPriority(item.priority, isSi),
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                              color: (item.priority.toLowerCase().contains('essential') ||
                                      item.priority.toLowerCase().contains('high'))
                                  ? const Color(0xFFDC2626)
                                  : (item.priority.toLowerCase().contains('med') ||
                                            item.priority.toLowerCase().contains('mod'))
                                        ? const Color(0xFFB45309)
                                        : const Color(0xFF166534),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      item.description,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.body,
                        height: 1.48,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (item.adaptiveScore != null ||
              (item.targetDomains != null &&
                  item.targetDomains!.trim().isNotEmpty) ||
              item.outcomeDelta != null ||
              item.weeklySchedule.trim().isNotEmpty ||
              item.scheduledTime.trim().isNotEmpty ||
              item.lastSessionDate != null) ...[
            const SizedBox(height: 12),
            const Divider(height: 1, color: Color(0xFFF1F5F9)),
            const SizedBox(height: 10),
          ],
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              if (item.adaptiveScore != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.lavenderBg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.lilac),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        LucideIcons.gauge,
                        size: 13,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        isSi
                            ? 'AI ප්‍රමුඛතා ලකුණු: ${(item.adaptiveScore! * 100).round()}%'
                            : 'Adaptive Score: ${(item.adaptiveScore! * 100).round()}%',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryDeep,
                        ),
                      ),
                    ],
                  ),
                ),
              if (item.targetDomains != null &&
                  item.targetDomains!.trim().isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        LucideIcons.target,
                        size: 13,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          item.targetDomains!
                              .split(',')
                              .map((d) => d.trim().replaceAll('_', ' '))
                              .where((d) => d.isNotEmpty)
                              .join(' • '),
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.navy,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (item.outcomeDelta != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: item.outcomeDelta! >= 0
                        ? const Color(0xFFECFDF5)
                        : const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: item.outcomeDelta! >= 0
                          ? const Color(0xFFA7F3D0)
                          : const Color(0xFFFECACA),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        item.outcomeDelta! >= 0
                            ? LucideIcons.trendingUp
                            : LucideIcons.trendingDown,
                        size: 13,
                        color: item.outcomeDelta! >= 0
                            ? const Color(0xFF047857)
                            : const Color(0xFFDC2626),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        isSi
                            ? 'පෙර ප්‍රගතිය: ${item.outcomeDelta! >= 0 ? '+' : ''}${item.outcomeDelta!.toStringAsFixed(1)} pts'
                            : 'Prior Delta: ${item.outcomeDelta! >= 0 ? '+' : ''}${item.outcomeDelta!.toStringAsFixed(1)} pts',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: item.outcomeDelta! >= 0
                              ? const Color(0xFF065F46)
                              : const Color(0xFF991B1B),
                        ),
                      ),
                    ],
                  ),
                ),
              if (item.weeklySchedule.trim().isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        LucideIcons.calendar,
                        size: 13,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          item.weeklySchedule,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.navy,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (item.scheduledTime.trim().isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.lavenderBg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.lilac),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        LucideIcons.clock,
                        size: 13,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          item.sessionDuration.trim().isNotEmpty
                              ? '${item.scheduledTime} (${item.sessionDuration})'
                              : item.scheduledTime,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF9D174D),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (item.lastSessionDate != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0FDF4),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFBBF7D0)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        LucideIcons.checkCheck,
                        size: 13,
                        color: Color(0xFF166534),
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          isSi
                              ? 'අවසන් වාරය: ${item.lastSessionDate}'
                              : 'Last: ${item.lastSessionDate}',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF166534),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ----------------------------------------------------
  // 3. METABOLIC WELLNESS CARD (Strictly Honest Pending Status)
  // ----------------------------------------------------
  // ----------------------------------------------------
  // DOMAIN 4: LONELINESS WELLNESS CARE PLAN & ACTIVITIES
  // (100% real data via LonelinessAssessmentService + CaregiverLonelinessInterventionSection)
  // ----------------------------------------------------
  Widget _buildLonelinessWellnessCard(CarePlanResident resident) {
    final isSi = ref.watch(languageProvider).isSinhala;
    final token = ref.read(authProvider).state.token;
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final weekCutoff = todayStart.subtract(const Duration(days: 6));
    final todayKey = LonelinessAssessmentService.dateKeyFor(now);

    if (_isLoadingLoneliness && _lonelinessSummary == null) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 48),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0xFFCCFBF1), width: 1.2),
        ),
        child: const Center(
          child: CircularProgressIndicator(color: Color(0xFF0F766E)),
        ),
      );
    }

    final s = _lonelinessSummary;
    final m = s?.todayCheckIns[LonelinessTimeSlot.morning];
    final a = s?.todayCheckIns[LonelinessTimeSlot.afternoon];
    final n = s?.todayCheckIns[LonelinessTimeSlot.night];
    final ucla = s?.latestFormalUcla3;

    // 7-day rolling loneliness average from real check-ins (lower % = better)
    final seen = <String>{};
    final weekPcts = <double>[];
    if (s != null) {
      for (final rec in [...s.dailyCheckInHistory, ...s.todayCheckIns.values]) {
        if (!rec.isCompleted || rec.totalScore == null) continue;
        final key = '${rec.checkInDate}_${rec.timeSlot.apiValue}';
        if (!seen.add(key)) continue;
        final dt = DateTime.tryParse(rec.checkInDate);
        if (dt == null) continue;
        final d = DateTime(dt.year, dt.month, dt.day);
        if (!d.isBefore(weekCutoff)) {
          weekPcts.add(((rec.totalScore! / 6.0) * 100.0).clamp(0.0, 100.0));
        }
      }
    }
    final double? weekAvg = weekPcts.isEmpty
        ? null
        : weekPcts.reduce((x, y) => x + y) / weekPcts.length;

    final Color weekColor = weekAvg == null
        ? AppColors.muted
        : (weekAvg > 65.0
              ? const Color(0xFFDC2626)
              : (weekAvg > 35.0
                    ? const Color(0xFFD97706)
                    : const Color(0xFF15803D)));
    final String weekLabel = weekAvg == null
        ? (isSi ? 'දත්ත නැත' : 'No Data')
        : (weekAvg > 65.0
              ? (isSi ? 'ඉහළ අවදානම්' : 'High Risk')
              : (weekAvg > 35.0
                    ? (isSi ? 'මධ්‍යම අවදානම්' : 'Moderate')
                    : (isSi ? 'අවම අවදානම්' : 'Low Risk')));

    final bool uclaDone = ucla != null && ucla.isCompleted;
    final bool uclaLonely = uclaDone && (ucla.rawScore ?? 0) >= 6;

    Widget miniPill(String label, Color fg, Color bg) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10.8,
            fontWeight: FontWeight.w800,
            color: fg,
          ),
        ),
      );
    }

    Widget slotTile(
      String title,
      DailyLonelinessCheckInRecord? rec,
      IconData icon,
      Color accent,
    ) {
      final done = rec != null && rec.isCompleted && rec.totalScore != null;
      final int sc = done ? rec.totalScore! : 0;
      final String riskTxt = !done
          ? (isSi ? 'අපේක්ෂිතයි' : 'Pending')
          : (sc >= 5
                ? (isSi ? 'ඉහළ' : 'High')
                : (sc >= 3
                      ? (isSi ? 'මධ්‍යම' : 'Moderate')
                      : (isSi ? 'අවම' : 'Low')));
      final Color rFg = !done
          ? AppColors.muted
          : (sc >= 5
                ? const Color(0xFFDC2626)
                : (sc >= 3
                      ? const Color(0xFFD97706)
                      : const Color(0xFF15803D)));
      final Color rBg = !done
          ? const Color(0xFFF1F5F9)
          : (sc >= 5
                ? const Color(0xFFFEF2F2)
                : (sc >= 3
                      ? const Color(0xFFFFFBEB)
                      : const Color(0xFFECFDF5)));

      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 15, color: accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    title,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.navy,
                    ),
                  ),
                ),
                miniPill(riskTxt, rFg, rBg),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              done ? '$sc / 6' : '-- / 6',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color: done ? AppColors.navy : AppColors.muted,
              ),
            ),
            if (done && rec.updatedAt != null && rec.updatedAt!.trim().isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                _formatDate(rec.updatedAt),
                style: const TextStyle(
                  fontSize: 10.8,
                  color: AppColors.muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      );
    }

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFF99F6E4), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F766E).withValues(alpha: 0.06),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(21),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFFF0FDFA), Color(0xFFF5F3FF), Colors.white],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                border: Border(bottom: BorderSide(color: Color(0xFFCCFBF1))),
              ),
              child: Wrap(
                spacing: 12,
                runSpacing: 12,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF14B8A6), Color(0xFF0F766E)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF0F766E)
                                  .withValues(alpha: 0.25),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: const Icon(
                          LucideIcons.users,
                          color: Colors.white,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isSi
                                  ? 'තනිකම සුවතා සත්කාර සැලැස්ම සහ ක්‍රියාකාරකම්'
                                  : 'Loneliness Wellness Care Plan & Activities',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: AppColors.navy,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              isSi
                                  ? 'අද දිනය: $todayKey • දෛනික වේල් 3, UCLA-3 සහ පුද්ගලාරෝපිත ක්‍රියාකාරකම්'
                                  : 'Date: $todayKey • Daily 3 check-ins, Formal UCLA-3 & personalized activities',
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AppColors.muted,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _isLoadingLoneliness
                            ? null
                            : () => _loadLonelinessForResident(resident, token),
                        icon: const Icon(LucideIcons.refreshCw, size: 14),
                        label: Text(
                          isSi ? 'නැවුම් කරන්න' : 'Refresh',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF0F766E),
                          side: const BorderSide(color: Color(0xFF99F6E4)),
                          backgroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(11),
                          ),
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: () =>
                            context.go('/dashboard/loneliness-assessment'),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF0F766E),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(11),
                          ),
                        ),
                        icon: const Icon(LucideIcons.arrowRight, size: 14),
                        label: Text(
                          isSi
                              ? 'තනිකම පිටුව විවෘත කරන්න'
                              : 'Open Loneliness Hub',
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
            ),

            Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Daily 3 Check-in Sessions
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0FDFA),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFCCFBF1)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isSi
                              ? 'අද දවසේ පරීක්ෂණ ($todayKey)'
                              : 'Today’s Daily Check-ins ($todayKey)',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF115E59),
                          ),
                        ),
                        const SizedBox(height: 12),
                        LayoutBuilder(
                          builder: (context, box) {
                            if (box.maxWidth >= 600) {
                              return Row(
                                children: [
                                  Expanded(
                                    child: slotTile(
                                      isSi ? 'උදෑසන' : 'Morning',
                                      m,
                                      LucideIcons.sunrise,
                                      const Color(0xFFD97706),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: slotTile(
                                      isSi ? 'දහවල්' : 'Afternoon',
                                      a,
                                      LucideIcons.sun,
                                      const Color(0xFF0284C7),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: slotTile(
                                      isSi ? 'රාත්‍රී' : 'Night',
                                      n,
                                      LucideIcons.moon,
                                      AppColors.primary,
                                    ),
                                  ),
                                ],
                              );
                            }
                            return Column(
                              children: [
                                slotTile(
                                  isSi ? 'උදෑසන' : 'Morning',
                                  m,
                                  LucideIcons.sunrise,
                                  const Color(0xFFD97706),
                                ),
                                const SizedBox(height: 10),
                                slotTile(
                                  isSi ? 'දහවල්' : 'Afternoon',
                                  a,
                                  LucideIcons.sun,
                                  const Color(0xFF0284C7),
                                ),
                                const SizedBox(height: 10),
                                slotTile(
                                  isSi ? 'රාත්‍රී' : 'Night',
                                  n,
                                  LucideIcons.moon,
                                  AppColors.primary,
                                ),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 7-Day Average + Formal UCLA-3
                  LayoutBuilder(
                    builder: (context, box) {
                      final weekCard = Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF6FCFB),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFCCEAE5)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  LucideIcons.calendarRange,
                                  size: 15,
                                  color: Color(0xFF0F766E),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    isSi
                                        ? 'සතියේ සාමාන්‍ය තනිකම (දින 7)'
                                        : '7-Day Weekly Average',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF0F766E),
                                    ),
                                  ),
                                ),
                                miniPill(
                                  weekLabel,
                                  weekColor,
                                  weekColor.withValues(alpha: 0.12),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              weekAvg != null
                                  ? '${weekAvg.toStringAsFixed(1)}%'
                                  : '--',
                              style: TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w900,
                                color: weekAvg != null
                                    ? AppColors.navy
                                    : AppColors.muted,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              isSi
                                  ? 'මෙම සතියේ කළ පරීක්ෂණ: ${weekPcts.length} (අඩු අගය වඩා හොඳයි)'
                                  : 'Check-ins this week: ${weekPcts.length} (lower is better)',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppColors.body,
                              ),
                            ),
                          ],
                        ),
                      );

                      final uclaCard = Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF7FAFF),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFD6E4FA)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  LucideIcons.clipboardCheck,
                                  size: 15,
                                  color: Color(0xFF1D4ED8),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    isSi
                                        ? 'විධිමත් UCLA-3 පරීක්ෂණය'
                                        : 'Formal UCLA-3 Assessment',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF1D4ED8),
                                    ),
                                  ),
                                ),
                                miniPill(
                                  !uclaDone
                                      ? (isSi ? 'අපේක්ෂිතයි' : 'Pending')
                                      : (uclaLonely
                                            ? (isSi ? 'තනිකම ඉහළයි' : 'Lonely')
                                            : (isSi
                                                  ? 'සාමාන්‍යයි'
                                                  : 'Not Lonely')),
                                  !uclaDone
                                      ? AppColors.muted
                                      : (uclaLonely
                                            ? const Color(0xFFDC2626)
                                            : const Color(0xFF15803D)),
                                  !uclaDone
                                      ? const Color(0xFFF1F5F9)
                                      : (uclaLonely
                                            ? const Color(0xFFFEF2F2)
                                            : const Color(0xFFECFDF5)),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              uclaDone ? '${ucla.rawScore} / 9' : '-- / 9',
                              style: TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w900,
                                color: uclaDone
                                    ? AppColors.navy
                                    : AppColors.muted,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              uclaDone
                                  ? '${isSi ? 'දිනය' : 'Date'}: ${ucla.assessedDate}${s!.nextRecommendedUcla3Date != null ? ' • ${isSi ? 'ඊළඟ' : 'Next'}: ${s.nextRecommendedUcla3Date}' : ''}'
                                  : (isSi
                                        ? 'තවම UCLA-3 පරීක්ෂණයක් වාර්තා වී නැත.'
                                        : 'No Formal UCLA-3 assessment recorded yet.'),
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppColors.body,
                              ),
                            ),
                          ],
                        ),
                      );

                      if (box.maxWidth >= 620) {
                        return IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(child: weekCard),
                              const SizedBox(width: 14),
                              Expanded(child: uclaCard),
                            ],
                          ),
                        );
                      }
                      return Column(
                        children: [
                          weekCard,
                          const SizedBox(height: 12),
                          uclaCard,
                        ],
                      );
                    },
                  ),

                  // Personalized Loneliness Activity Management & Daily Care Cycle
                  if (s != null) ...[
                    const SizedBox(height: 22),
                    CaregiverLonelinessInterventionSection(
                      key: ValueKey<String>(
                        'care_plan_lon_intervention_${resident.id}_$todayKey',
                      ),
                      residentId: resident.id,
                      residentName: resident.name,
                      selectedDateKey: todayKey,
                      isSinhala: isSi,
                      residentSummary: s,
                      token: token,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetabolicWellnessCard() {
    final isSi = ref.watch(languageProvider).isSinhala;
    final meta = _metabolicData ?? const CarePlanMetabolicData();

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Card Header
          Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    LucideIcons.activity,
                    color: Color(0xFFD97706),
                    size: 24,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isSi
                            ? 'ශරීර සෞඛ්‍ය නිරීක්ෂණ සැලැස්ම'
                            : 'Metabolic Health Telemetry Protocol',
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: AppColors.navy,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        isSi
                            ? 'ශරීර සෞඛ්‍යය, රුධිර සීනි සහ නින්දේ රටාව නිරීක්ෂණය'
                            : 'Vitals tracking, glucose regularity, and sleep rhythm',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                // Pending Integration Badge
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: const Color(0xFFF59E0B).withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        LucideIcons.clock,
                        size: 12,
                        color: Color(0xFFD97706),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        isSi ? 'සම්බන්ධ වෙමින් පවතී' : meta.statusMessage,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFD97706),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.border),

          // Content Body
          Padding(
            padding: const EdgeInsets.all(20),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: AppColors.surfaceSecondary,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        LucideIcons.layers,
                        size: 16,
                        color: AppColors.muted,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        isSi
                            ? 'ශරීර සෞඛ්‍ය වාර්තා තවම නොමැත'
                            : 'No Metabolic Assessment Available',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: AppColors.navy,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    isSi
                        ? 'ශරීර සෞඛ්‍ය උපකරණ තවම සම්බන්ධ කර නොමැති බැවින් සජීවී දත්ත පසුව යාවත්කාලීන වේ.'
                        : meta.integrationNote,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.body,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    isSi
                        ? '• ශරීර සෞඛ්‍යය සහ රුධිර සීනි මැනීමේ සංවේදක උපකරණ තවමත් පරීක්ෂාවේ පවතී.\n• වෛද්‍ය වාර්තාවල නිරවද්‍යතාවය රැක ගැනීමට ව්‍යාජ දත්ත කිසිවක් පෙන්වන්නේ නැත.'
                        : '• Hardware sensors for continuous vital signs and glucose monitoring are pending facility hardware validation.\n• No simulated or fabricated measurements are shown to maintain clinical record integrity.',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.muted,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ----------------------------------------------------
  // ERROR BANNER
  // ----------------------------------------------------
  Widget _buildErrorBanner(String message, VoidCallback onRetry) {
    final isSi = ref.watch(languageProvider).isSinhala;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.riskHighBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.riskHigh.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          const Icon(
            LucideIcons.alertTriangle,
            color: AppColors.riskHigh,
            size: 22,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(fontSize: 13, color: AppColors.navy),
            ),
          ),
          TextButton(
            onPressed: onRetry,
            child: Text(
              isSi ? 'නැවත උත්සාහ කරන්න' : 'Retry',
              style: const TextStyle(
                color: AppColors.riskHigh,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ----------------------------------------------------
  // SECTION 4: MEMORY GAMES PROGRESS
  // ----------------------------------------------------
  Widget _buildMemoryGamesProgressSection(CarePlanResident resident) {
    final isSi = ref.watch(languageProvider).isSinhala;
    final displayResidentName = isSi
        ? SinhalaNameTransliterator.toSinhala(resident.name)
        : resident.name;
    final progress = _memoryGameProgress;
    final totalSessions = progress?.totalCompletedSessions ?? 0;
    final sessions = progress?.sessions ?? [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Section Header
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.primarySoft,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(
                LucideIcons.gamepad2,
                color: AppColors.primary,
                size: 24,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isSi ? 'මතක ක්‍රීඩා ප්‍රගතිය' : 'Memory Games Progress',
                    style: AppTextStyles.h3.copyWith(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppColors.navy,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    isSi ? 'මතක පුහුණු ක්‍රීඩා වාර සහ ලකුණු ප්‍රගතිය' : 'Longitudinal cognitive practice sessions and game performance',
                    style: const TextStyle(fontSize: 13, color: AppColors.body),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: totalSessions > 0
                    ? AppColors.riskLowBg
                    : AppColors.surfaceSecondary,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                isSi
                    ? 'වාර $totalSessions ක් සම්පූර්ණයි'
                    : '$totalSessions ${totalSessions == 1 ? 'Session' : 'Sessions'} Completed',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: totalSessions > 0
                      ? AppColors.riskLow
                      : AppColors.muted,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Non-Clinical Assessment Separation Disclaimer
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                LucideIcons.shieldCheck,
                size: 16,
                color: AppColors.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  isSi
                      ? 'පුහුණු ක්‍රීඩා දැනුම්දීම: මතක ක්‍රීඩා යනු මනස සක්‍රීයව තබා ගැනීමේ අමතර පුහුණු ක්‍රියාකාරකම් වේ. මෙම ලකුණු මඟින් වෛද්‍ය අවදානම් මට්ටම හෝ ප්‍රතිකාර සැලසුම් වෙනස් නොවේ.'
                      : 'Practice Activity Disclaimer: Memory Games are optional cognitive practice exercises. Performance scores reflect mental recreation and do not alter clinical AI risk level, ACRF scores, or formal medical care plans.',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.body,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // Neutral Caregiver Notice if repeated decline is observed
        if (progress?.hasRepeatedDecline == true) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF3C7),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFF59E0B)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  LucideIcons.alertTriangle,
                  size: 20,
                  color: Color(0xFFB45309),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isSi ? 'සත්කාරක නිරීක්ෂණය: ක්‍රීඩා ලකුණු වෙනස්වීමක්' : 'Caregiver Observation: Noticeable Practice Variation',
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF92400E),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        isSi
                            ? 'මෑත ක්‍රීඩා වාරවලදී ලකුණු සුළු වශයෙන් අඩුවීමක් පෙනේ. නේවාසිකයාට වෙහෙසක් තිබේදැයි බලා විවේකී වේලාවක නැවත පුහුණු වීමට උදව් කරන්න.'
                            : (progress?.caregiverNotice ??
                                  'A gentle decline in recent game scores has been observed across recent sessions. Consider scheduling a relaxed practice session or checking if the resident was fatigued during play.'),
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF78350F),
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
        ],

        // Friendly Empty State when 0 sessions exist
        if (totalSessions == 0) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
            decoration: BoxDecoration(
              color: AppColors.surfaceSecondary.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: const BoxDecoration(
                    color: AppColors.primarySoft,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    LucideIcons.gamepad2,
                    color: AppColors.primary,
                    size: 26,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  isSi
                      ? 'සම්පූර්ණ කළ ක්‍රීඩා වාර තවම නොමැත'
                      : 'No Completed Game Sessions Yet',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.navy,
                  ),
                ),
                const SizedBox(height: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Text(
                    isSi
                        ? '$displayResidentName අනුපිළිවෙල මතක තබා ගැනීම, යුගල ගැලපීම, භාණ්ඩ මතක තබා ගැනීම හෝ විනෝද චාරිකා මතක දාමය ක්‍රීඩා කළ පසු, ඔවුන්ගේ ලකුණු හා ප්‍රගතිය මෙහි පෙන්වයි.'
                        : 'When ${resident.name} plays Remember the Sequence, Matching Pairs, Remember the Items, or Shared Picnic Memory Chain, their practice accuracy, trends, and session records will be displayed here.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.body,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ] else ...[
          // Orderly Caregiver Memory Condition Overview Card
          _buildCaregiverMemoryConditionCard(resident, progress!),
          const SizedBox(height: 20),

          // 1. Separate Progress Summaries for All 4 Games (3 Individual + Collaborative)
          LayoutBuilder(
            builder: (context, constraints) {
              final double cardWidth = constraints.maxWidth < 680
                  ? constraints.maxWidth
                  : (constraints.maxWidth < 1040
                        ? (constraints.maxWidth - 16) / 2
                        : (constraints.maxWidth - 48) / 4);

              // Group sessions per game
              final seqSessions = sessions
                  .where((s) => s.gameType == 'SEQUENCE')
                  .toList();
              final pairsSessions = sessions
                  .where((s) => s.gameType == 'PAIRS')
                  .toList();
              final itemsSessions = sessions
                  .where((s) => s.gameType == 'ITEMS')
                  .toList();
              final collabSessions = sessions
                  .where((s) => s.gameType.contains('COLLABORATIVE'))
                  .toList();

              return Wrap(
                spacing: 16,
                runSpacing: 16,
                children: [
                  _buildGameSummaryCard(
                    title: isSi
                        ? 'අනුපිළිවෙල මතක තබා ගැනීම'
                        : 'Remember the Sequence',
                    icon: LucideIcons.sparkles,
                    color: const Color(0xFF7C3AED),
                    latestScore: seqSessions.isNotEmpty
                        ? seqSessions.first.scorePercentage
                        : null,
                    previousScore: seqSessions.length > 1
                        ? seqSessions[1].scorePercentage
                        : null,
                    totalSessions: seqSessions.length,
                    progressStatus: progress.sequenceProgress,
                    width: cardWidth,
                  ),
                  _buildGameSummaryCard(
                    title: isSi ? 'යුගල ගැලපීම' : 'Matching Pairs',
                    icon: LucideIcons.puzzle,
                    color: const Color(0xFF2563EB),
                    latestScore: pairsSessions.isNotEmpty
                        ? pairsSessions.first.scorePercentage
                        : null,
                    previousScore: pairsSessions.length > 1
                        ? pairsSessions[1].scorePercentage
                        : null,
                    totalSessions: pairsSessions.length,
                    progressStatus: progress.pairsProgress,
                    width: cardWidth,
                  ),
                  _buildGameSummaryCard(
                    title: isSi ? 'භාණ්ඩ මතක තබා ගැනීම' : 'Remember the Items',
                    icon: LucideIcons.bookOpen,
                    color: const Color(0xFF16A34A),
                    latestScore: itemsSessions.isNotEmpty
                        ? itemsSessions.first.scorePercentage
                        : null,
                    previousScore: itemsSessions.length > 1
                        ? itemsSessions[1].scorePercentage
                        : null,
                    totalSessions: itemsSessions.length,
                    progressStatus: progress.itemsProgress,
                    width: cardWidth,
                  ),
                  _buildGameSummaryCard(
                    title: isSi
                        ? 'විනෝද චාරිකා මතක දාමය'
                        : 'Shared Picnic Chain',
                    icon: LucideIcons.users,
                    color: const Color(0xFF0D9488),
                    latestScore: collabSessions.isNotEmpty
                        ? collabSessions.first.scorePercentage
                        : null,
                    previousScore: collabSessions.length > 1
                        ? collabSessions[1].scorePercentage
                        : null,
                    totalSessions: collabSessions.length,
                    progressStatus: progress.collaborativeProgress,
                    width: cardWidth,
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 24),

          // 2. Simple Progress Chart (Visual score bars of recent sessions)
          _buildProgressScoreChart(sessions),
          const SizedBox(height: 24),

          // 3. Session History
          _buildSessionHistoryList(sessions),
        ],
      ],
    );
  }

  Widget _buildCaregiverMemoryConditionCard(
    CarePlanResident resident,
    MemoryGameProgressSummary progress,
  ) {
    final isSi = ref.watch(languageProvider).isSinhala;
    final displayResidentName = isSi
        ? SinhalaNameTransliterator.toSinhala(resident.name)
        : resident.name;
    final avgScore = progress.averageScore;
    final isDecline =
        progress.hasRepeatedDecline || (avgScore != null && avgScore < 60.0);
    final isGood = !isDecline && avgScore != null && avgScore >= 80.0;

    final String conditionTitle = isSi
        ? (isGood
              ? 'මතක තත්ත්වය: ඉතා හොඳයි'
              : (isDecline
                    ? 'මතක තත්ත්වය: නිරීක්ෂණය අවශ්‍යයි'
                    : 'මතක තත්ත්වය: සාමාන්‍ය (ස්ථාවරයි)'))
        : (isGood
              ? 'Memory Condition: Good (Healthy Recall)'
              : (isDecline
                    ? 'Memory Condition: Needs Observation'
                    : 'Memory Condition: Fair (Stable Baseline)'));

    final String conditionBadge = isSi
        ? (isGood
              ? 'හොඳ තත්ත්වය'
              : (isDecline ? 'අවධානය අවශ්‍යයි' : 'ස්ථාවර තත්ත්වය'))
        : (isGood
              ? 'Good Condition'
              : (isDecline ? 'Needs Attention' : 'Stable Condition'));

    final Color primaryColor = isGood
        ? const Color(0xFF047857)
        : (isDecline ? const Color(0xFFB45309) : const Color(0xFF1D4ED8));

    final Color bgColor = isGood
        ? const Color(0xFFF0FDF4)
        : (isDecline ? const Color(0xFFFEF3C7) : const Color(0xFFEFF6FF));

    final Color borderColor = isGood
        ? const Color(0xFFA7F3D0)
        : (isDecline ? const Color(0xFFFDE68A) : const Color(0xFFBFDBFE));

    final IconData icon = isGood
        ? LucideIcons.checkCircle2
        : (isDecline ? LucideIcons.alertTriangle : LucideIcons.activity);

    final String evaluationText = isSi
        ? (isGood
              ? 'අනුපිළිවෙල මතක තබා ගැනීම, යුගල ගැලපීම, භාණ්ඩ මතක තබා ගැනීම සහ විනෝද චාරිකා මතක දාමය යන ක්‍රීඩා වාර අනුව, $displayResidentName හොඳ කෙටිකාලීන මතකයක්, රටා හඳුනාගැනීමේ හැකියාවක් සහ සමූහ මතක හැකියාවක් පෙන්වයි. මතක තත්ත්වය ඉතා හොඳ මට්ටමක පවතී.'
              : (isDecline
                    ? 'මෑත මතක ක්‍රීඩා වාරවලදී ලකුණු අඩුවීමක් වාර්තා වී ඇත. නැවත පුහුණු වීමට පෙර නේවාසිකයාට වෙහෙසක්, නින්දේ වෙනසක් හෝ අවධානය බිඳීමක් තිබේදැයි සත්කාරක විසින් නිරීක්ෂණය කළ යුතුය.'
                    : 'පුහුණු වාර හරහා මතක ක්‍රීඩා නිරවද්‍යතාවය සහ මතක තබා ගැනීම ස්ථාවරව පවතී. මනස සක්‍රීයව තබා ගැනීමට නිතිපතා මතක ක්‍රීඩා දිගටම කරගෙන යන්න.'))
        : (isGood
              ? 'Based on completed practice sessions across Remember the Sequence, Matching Pairs, Remember the Items, and Shared Picnic Memory Chain, ${resident.name} demonstrates strong short-term memory recall, sequence tracking, visual association, and collaborative recall. Memory function is in a good, healthy condition.'
              : (isDecline
                    ? 'A downward variation in memory game scores has been recorded across recent practice sessions. The caregiver should observe whether the resident is experiencing fatigue, changes in sleep, or temporary distractions before scheduling a relaxed retry.'
                    : 'Memory game accuracy and recall performance remain consistent and steady across practice rounds. Continue regular cognitive exercises to maintain active mental wellness.'));

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: primaryColor.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: primaryColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 20, color: primaryColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      conditionTitle,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: primaryColor,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isSi ? 'සත්කාරක මතක ඇගයීම • මතක ක්‍රීඩා 4ක පුහුණුව' : 'Caregiver Memory Assessment • 4 Cognitive Games Practice',
                      style: TextStyle(
                        fontSize: 12,
                        color: primaryColor.withValues(alpha: 0.8),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: borderColor),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: primaryColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      conditionBadge,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: primaryColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            evaluationText,
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.navy,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 14),
          const Divider(height: 1, color: AppColors.border),
          const SizedBox(height: 12),
          Wrap(
            spacing: 24,
            runSpacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    isSi
                        ? 'සමස්ත පුහුණු නිරවද්‍යතාව: '
                        : 'Overall Practice Accuracy: ',
                    style: const TextStyle(fontSize: 12, color: AppColors.body),
                  ),
                  Text(
                    avgScore != null ? '${avgScore.toStringAsFixed(1)}%' : '--',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: primaryColor,
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    isSi ? 'පරීක්ෂා කළ වාර: ' : 'Sessions Analyzed: ',
                    style: const TextStyle(fontSize: 12, color: AppColors.body),
                  ),
                  Text(
                    '${progress.totalCompletedSessions}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: AppColors.navy,
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    isSi ? 'මතක මට්ටම: ' : 'Game Recall Tier: ',
                    style: const TextStyle(fontSize: 12, color: AppColors.body),
                  ),
                  Text(
                    isSi
                        ? (isGood
                              ? 'ඉතා හොඳයි'
                              : (isDecline
                                    ? 'නිරීක්ෂණය අවශ්‍යයි'
                                    : 'සාමාන්‍යයි'))
                        : (isGood
                              ? 'Optimal'
                              : (isDecline
                                    ? 'Observation Needed'
                                    : 'Baseline')),
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: primaryColor,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildGameSummaryCard({
    required String title,
    required IconData icon,
    required Color color,
    required double? latestScore,
    required double? previousScore,
    required int totalSessions,
    required String progressStatus,
    required double width,
  }) {
    final isSi = ref.watch(languageProvider).isSinhala;
    String trendText;
    Color trendBg;
    Color trendColor;

    if (latestScore == null) {
      trendText = isSi ? 'තවම ක්‍රීඩා කර නැත' : 'No Plays Yet';
      trendBg = AppColors.surfaceSecondary;
      trendColor = AppColors.muted;
    } else if (previousScore == null) {
      trendText = isSi ? 'වාර 1ක් සම්පූර්ණයි' : '1 Round Completed';
      trendBg = AppColors.lavenderBg;
      trendColor = AppColors.primary;
    } else {
      final diff = latestScore - previousScore;
      if (diff > 0) {
        trendText = isSi
            ? '+${diff.toStringAsFixed(1)}% දියුණුවක්'
            : '+${diff.toStringAsFixed(1)}% Improvement';
        trendBg = AppColors.riskLowBg;
        trendColor = AppColors.riskLow;
      } else if (diff < 0) {
        trendText = isSi
            ? '${diff.toStringAsFixed(1)}% වෙනසක්'
            : '${diff.toStringAsFixed(1)}% Variation';
        trendBg = const Color(0xFFFEF3C7);
        trendColor = const Color(0xFFB45309);
      } else {
        trendText = isSi ? 'ස්ථාවරයි (0.0%)' : 'Steady (0.0%)';
        trendBg = AppColors.lavenderBg;
        trendColor = AppColors.primary;
      }
    }

    final String recallCondition = isSi
        ? (latestScore == null
              ? 'දත්ත නැත'
              : (latestScore >= 80.0
                    ? 'හොඳ මතකයක්'
                    : (latestScore >= 60.0
                          ? 'සාමාන්‍ය මතකයක්'
                          : 'පුහුණුව අවශ්‍යයි')))
        : (latestScore == null
              ? 'No Data'
              : (latestScore >= 80.0
                    ? 'Good Recall'
                    : (latestScore >= 60.0
                          ? 'Fair Recall'
                          : 'Needs Practice')));
    final Color conditionColor = latestScore == null
        ? AppColors.muted
        : (latestScore >= 80.0
              ? const Color(0xFF047857)
              : (latestScore >= 60.0
                    ? const Color(0xFF1D4ED8)
                    : const Color(0xFFB45309)));
    final Color conditionBg = latestScore == null
        ? AppColors.surfaceSecondary
        : (latestScore >= 80.0
              ? const Color(0xFFECFDF5)
              : (latestScore >= 60.0
                    ? const Color(0xFFEFF6FF)
                    : const Color(0xFFFEF3C7)));

    return Container(
      width: width,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: color),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: AppColors.navy,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                MemoryGameService.formatScore(latestScore),
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: latestScore != null ? AppColors.navy : AppColors.muted,
                ),
              ),
              const SizedBox(width: 8),
              if (previousScore != null)
                Text(
                  isSi
                      ? 'පෙර: ${MemoryGameService.formatScore(previousScore)}'
                      : 'Prev: ${MemoryGameService.formatScore(previousScore)}',
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 7,
                  vertical: 2.5,
                ),
                decoration: BoxDecoration(
                  color: conditionBg,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  isSi
                      ? 'තත්ත්වය: $recallCondition'
                      : 'Condition: $recallCondition',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: conditionColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: trendBg,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  trendText,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                    color: trendColor,
                  ),
                ),
              ),
              Text(
                isSi
                    ? 'වාර $totalSessions'
                    : '$totalSessions ${totalSessions == 1 ? 'play' : 'plays'}',
                style: const TextStyle(fontSize: 11, color: AppColors.muted),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildProgressScoreChart(List<MemoryGameSessionRecord> sessions) {
    final isSi = ref.watch(languageProvider).isSinhala;
    final recent = sessions.take(6).toList().reversed.toList();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.lavenderBg.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                LucideIcons.barChart2,
                size: 18,
                color: AppColors.primary,
              ),
              const SizedBox(width: 8),
              Text(
                isSi ? 'මෑත ප්‍රගති ප්‍රස්ථාරය' : 'Recent Performance Chart',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: AppColors.navy,
                ),
              ),
              const Spacer(),
              Text(
                isSi ? 'වාර අනුව නිරවද්‍යතාව %' : 'Accuracy % by session',
                style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Column(
            children: recent.map((s) {
              final gameName = s.gameType == 'SEQUENCE'
                  ? (isSi ? 'අනුපිළිවෙල' : 'Sequence')
                  : (s.gameType == 'PAIRS'
                        ? (isSi ? 'යුගල ගැලපීම' : 'Pairs')
                        : (s.gameType.contains('COLLABORATIVE')
                              ? (isSi ? 'මතක දාමය' : 'Picnic Chain')
                              : (isSi ? 'භාණ්ඩ මතකය' : 'Items')));
              final pct = (s.scorePercentage.clamp(0.0, 100.0)) / 100.0;
              final Color barColor = s.scorePercentage >= 80
                  ? AppColors.riskLow
                  : (s.scorePercentage >= 60
                        ? AppColors.primary
                        : AppColors.riskModerate);

              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    SizedBox(
                      width: isSi ? 104 : 88,
                      child: Text(
                        gameName,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.navy,
                        ),
                      ),
                    ),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: pct,
                          backgroundColor: Colors.white,
                          valueColor: AlwaysStoppedAnimation<Color>(barColor),
                          minHeight: 14,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 52,
                      child: Text(
                        '${s.scorePercentage.toStringAsFixed(1)}%',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppColors.navy,
                        ),
                        textAlign: TextAlign.end,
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

  Widget _buildSessionHistoryList(List<MemoryGameSessionRecord> sessions) {
    final isSi = ref.watch(languageProvider).isSinhala;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: () {
            setState(() {
              _showSessionHistory = !_showSessionHistory;
            });
          },
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                Icon(
                  _showSessionHistory
                      ? LucideIcons.chevronDown
                      : LucideIcons.chevronRight,
                  size: 18,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 8),
                const Icon(
                  LucideIcons.history,
                  size: 18,
                  color: AppColors.navy,
                ),
                const SizedBox(width: 8),
                Text(
                  isSi
                      ? 'ක්‍රීඩා වාර ඉතිහාසය (${sessions.length})'
                      : 'Session History (${sessions.length})',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: AppColors.navy,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _showSessionHistory
                        ? AppColors.primarySoft
                        : AppColors.surfaceSecondary,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: _showSessionHistory
                          ? AppColors.primary.withValues(alpha: 0.3)
                          : AppColors.border,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        isSi
                            ? (_showSessionHistory ? 'සඟවන්න' : 'ඉතිහාසය බලන්න')
                            : (_showSessionHistory
                                  ? 'Collapse'
                                  : 'Expand History'),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _showSessionHistory
                              ? AppColors.primary
                              : AppColors.muted,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        _showSessionHistory
                            ? LucideIcons.chevronUp
                            : LucideIcons.chevronDown,
                        size: 14,
                        color: _showSessionHistory
                            ? AppColors.primary
                            : AppColors.muted,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_showSessionHistory) ...[
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: sessions.length,
              separatorBuilder: (context, index) =>
                  const Divider(height: 1, color: AppColors.border),
              itemBuilder: (context, index) {
                final s = sessions[index];
                final isCollaborative = s.gameType.contains('COLLABORATIVE');
                final gameTitle = s.gameType == 'SEQUENCE'
                    ? (isSi
                          ? 'අනුපිළිවෙල මතක තබා ගැනීම'
                          : 'Remember the Sequence')
                    : (s.gameType == 'PAIRS'
                          ? (isSi ? 'යුගල ගැලපීම' : 'Matching Pairs')
                          : (isCollaborative
                                ? (isSi
                                      ? 'විනෝද චාරිකා මතක දාමය'
                                      : 'Shared Picnic Memory Chain')
                                : (isSi
                                      ? 'භාණ්ඩ මතක තබා ගැනීම'
                                      : 'Remember the Items')));
                final dateStr = s.completedAt != null
                    ? _formatDate(s.completedAt!.toIso8601String())
                    : (isSi ? 'මෑත වාරය' : 'Recent session');

                String metrics;
                if (s.gameType == 'SEQUENCE') {
                  metrics = isSi
                      ? 'මට්ටම: කොටු ${s.totalItems} • උත්සාහ: ${s.attempts} • නිවැරදි: ${s.correctAnswers}'
                      : 'Level: ${s.totalItems} Tiles • Attempts: ${s.attempts} • Correct: ${s.correctAnswers}';
                } else if (s.gameType == 'PAIRS') {
                  metrics = isSi
                      ? 'වාර: ${s.attempts} • සොයාගත් යුගල: ${s.correctAnswers} / ${s.totalItems}'
                      : 'Turns Taken: ${s.attempts} • Pairs Found: ${s.correctAnswers} / ${s.totalItems}';
                } else if (isCollaborative) {
                  metrics = isSi
                      ? 'සමූහ දාමය: භාණ්ඩ ${s.totalItems} • මතක තබා ගත්: ${s.correctAnswers} • උත්සාහ: ${s.attempts}'
                      : 'Collaborative Chain: ${s.totalItems} Items • Recalled: ${s.correctAnswers} • Team Attempts: ${s.attempts}';
                } else {
                  metrics = isSi
                      ? 'උත්සාහ: ${s.attempts} • මතක තබා ගත්: ${s.correctAnswers} / ${s.totalItems}'
                      : 'Attempts: ${s.attempts} • Recalled: ${s.correctAnswers} / ${s.totalItems} Items';
                }

                final statusText = isSi
                    ? (s.status.toUpperCase() == 'COMPLETED'
                          ? 'සම්පූර්ණයි'
                          : s.status)
                    : s.status;

                return Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 18,
                        backgroundColor: isCollaborative
                            ? const Color(0xFFCCFBF1)
                            : AppColors.primarySoft,
                        child: Text(
                          '#${index + 1}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: isCollaborative
                                ? const Color(0xFF0F766E)
                                : AppColors.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                Text(
                                  gameTitle,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.navy,
                                  ),
                                ),
                                if (isCollaborative)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFECFDF5),
                                      borderRadius: BorderRadius.circular(4),
                                      border: Border.all(
                                        color: const Color(0xFF99F6E4),
                                      ),
                                    ),
                                    child: Text(
                                      isSi ? 'සමූහ ක්‍රීඩාව' : 'COLLABORATIVE',
                                      style: const TextStyle(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w800,
                                        color: Color(0xFF0F766E),
                                      ),
                                    ),
                                  ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.surfaceSecondary,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    statusText,
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.muted,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              metrics,
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.body,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: s.scorePercentage >= 80
                                  ? AppColors.riskLowBg
                                  : (s.scorePercentage >= 60
                                        ? AppColors.lavenderBg
                                        : const Color(0xFFFEF3C7)),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '${s.scorePercentage.toStringAsFixed(1)}%',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: s.scorePercentage >= 80
                                    ? AppColors.riskLow
                                    : (s.scorePercentage >= 60
                                          ? AppColors.primary
                                          : const Color(0xFFB45309)),
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            dateStr,
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }

  // ----------------------------------------------------
  // HELPERS
  // ----------------------------------------------------
  Color _getRiskBadgeColor(String risk) {
    final norm = risk.toUpperCase();
    if (norm.contains('LOW')) return AppColors.riskLow;
    if (norm.contains('MODERATE')) return AppColors.riskModerate;
    if (norm.contains('HIGH')) return AppColors.riskHigh;
    return AppColors.muted;
  }

  String _formatDate(String? raw) {
    if (raw == null || raw.isEmpty) return 'Recent';
    try {
      final parsed = DateTime.parse(raw).toLocal();
      const months = [
        'Jan',
        'Feb',
        'Mar',
        'Apr',
        'May',
        'Jun',
        'Jul',
        'Aug',
        'Sep',
        'Oct',
        'Nov',
        'Dec',
      ];
      final m = months[parsed.month - 1];
      final day = parsed.day.toString().padLeft(2, '0');
      final year = parsed.year;
      final hour12 = parsed.hour % 12 == 0 ? 12 : parsed.hour % 12;
      final min = parsed.minute.toString().padLeft(2, '0');
      final amPm = parsed.hour >= 12 ? 'PM' : 'AM';
      return '$day $m $year, $hour12:$min $amPm';
    } catch (_) {
      return raw;
    }
  }
}

/// Soft light-lavender translucent liquid-glass pill with smooth shimmer & hover animation.
class _LiquidTitlePill extends StatefulWidget {
  final Widget child;

  const _LiquidTitlePill({required this.child});

  @override
  State<_LiquidTitlePill> createState() => _LiquidTitlePillState();
}

class _LiquidTitlePillState extends State<_LiquidTitlePill>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shimmer;
  bool _hovered = false;

  @override
  void initState() {
    super.initState();
    _shimmer = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3600),
    )..repeat();
  }

  @override
  void dispose() {
    _shimmer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool reduceMotion = MediaQuery.disableAnimationsOf(context);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0.0, end: 1.0),
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
        builder: (context, enter, child) {
          return Opacity(
            opacity: enter,
            child: Transform.scale(
              scale: 0.96 + (0.04 * enter),
              child: child,
            ),
          );
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          transform: Matrix4.translationValues(0, _hovered ? -2.0 : 0.0, 0),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(
                  alpha: _hovered ? 0.16 : 0.10,
                ),
                blurRadius: _hovered ? 20 : 16,
                offset: Offset(0, _hovered ? 6 : 4),
              ),
              BoxShadow(
                color: Colors.white.withValues(alpha: 0.7),
                blurRadius: 0,
                spreadRadius: 1,
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
              child: AnimatedBuilder(
                animation: _shimmer,
                builder: (context, inner) {
                  final double pos = reduceMotion
                      ? 0.0
                      : (-1.4 + (_shimmer.value * 2.8));
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: _hovered
                            ? AppColors.primary.withValues(alpha: 0.48)
                            : const Color(0xFFD6C8FA),
                        width: 1.25,
                      ),
                      gradient: LinearGradient(
                        begin: Alignment(pos - 0.8, -1.0),
                        end: Alignment(pos + 0.8, 1.0),
                        colors: [
                          const Color(0xFFF3EEFF).withValues(alpha: 0.78),
                          const Color(0xFFFFFFFF).withValues(alpha: 0.68),
                          const Color(0xFFEAE0FF).withValues(alpha: 0.76),
                        ],
                      ),
                    ),
                    child: inner,
                  );
                },
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Smooth color-shifting circular icon badge for Emotional Care Plan section headers.
class _AnimatedSectionIconBadge extends StatefulWidget {
  final IconData icon;
  final Color baseColor;

  const _AnimatedSectionIconBadge({
    required this.icon,
    required this.baseColor,
  });

  @override
  State<_AnimatedSectionIconBadge> createState() =>
      _AnimatedSectionIconBadgeState();
}

class _AnimatedSectionIconBadgeState extends State<_AnimatedSectionIconBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion) {
      return Container(
        decoration: BoxDecoration(
          color: widget.baseColor,
          shape: BoxShape.circle,
        ),
        child: Icon(widget.icon, size: 20, color: Colors.white),
      );
    }

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final double t = Curves.easeInOut.transform(_controller.value);
        final Color bgColor = Color.lerp(
          widget.baseColor,
          const Color(0xFF7C4DFF),
          t,
        )!;
        final double scale = 0.94 + (0.14 * t);
        final double tilt = (t - 0.5) * 0.14;
        return Transform.rotate(
          angle: tilt,
          child: Transform.scale(
            scale: scale,
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    bgColor,
                    Color.lerp(AppColors.primaryDeep, const Color(0xFF8B5CF6), t)!,
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: bgColor.withValues(alpha: 0.28 + (0.24 * t)),
                    blurRadius: 8 + (8 * t),
                    spreadRadius: t * 2.0,
                  ),
                ],
              ),
              child: child,
            ),
          ),
        );
      },
      child: Icon(widget.icon, size: 20, color: Colors.white),
    );
  }
}

/// Clean hover-lift KPI tile for Care Plans -> Emotional Wellness (finite animation).
class _EmotionalAnimatedKpiTile extends StatefulWidget {
  final Widget child;

  const _EmotionalAnimatedKpiTile({required this.child});

  @override
  State<_EmotionalAnimatedKpiTile> createState() =>
      _EmotionalAnimatedKpiTileState();
}

class _EmotionalAnimatedKpiTileState extends State<_EmotionalAnimatedKpiTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0.0, end: 1.0),
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOutCubic,
        builder: (context, t, child) {
          return Opacity(
            opacity: t,
            child: Transform.translate(
              offset: Offset(0, (1.0 - t) * 8.0),
              child: child,
            ),
          );
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          transform: Matrix4.translationValues(0, _hovered ? -2.0 : 0.0, 0),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: _hovered ? AppColors.primary : AppColors.lilac,
              width: _hovered ? 1.3 : 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(
                  alpha: _hovered ? 0.09 : 0.025,
                ),
                blurRadius: _hovered ? 14 : 10,
                offset: Offset(0, _hovered ? 5 : 3),
              ),
            ],
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

/// Clean hover-lift wrapper for Care Plans resident cards (no continuous floating).
class _FloatingCarePlanCardWrapper extends StatefulWidget {
  final int index;
  final Color glowColor;
  final Widget child;

  const _FloatingCarePlanCardWrapper({
    super.key,
    required this.index,
    required this.glowColor,
    required this.child,
  });

  @override
  State<_FloatingCarePlanCardWrapper> createState() =>
      _FloatingCarePlanCardWrapperState();
}

class _FloatingCarePlanCardWrapperState
    extends State<_FloatingCarePlanCardWrapper> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        transform: Matrix4.identity()
          ..translateByDouble(0.0, _isHovered ? -3.0 : 0.0, 0.0, 1.0),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          boxShadow: _isHovered
              ? [
                  BoxShadow(
                    color: AppColors.navy.withValues(alpha: 0.08),
                    blurRadius: 18,
                    offset: const Offset(0, 8),
                  ),
                ]
              : const [],
        ),
        child: widget.child,
      ),
    );
  }
}

// =============================================================================
// ANIMATED DAILY COGNITIVE CARE RHYTHM SHOWCASE BANNER (CARE PLANS ONLY)
// =============================================================================

class _AnimatedMindOrbitEmblem extends StatelessWidget {
  final double size;

  const _AnimatedMindOrbitEmblem({this.size = 60});

  @override
  Widget build(BuildContext context) {
    final badgeSize = size * 0.84;
    return Container(
      width: badgeSize,
      height: badgeSize,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: const Color(0xFFDCD3F8),
          width: 1.3,
        ),
      ),
      child: Icon(
        LucideIcons.brain,
        color: AppColors.primary,
        size: badgeSize * 0.48,
      ),
    );
  }
}

class _CognitiveCareRhythmBanner extends StatelessWidget {
  final CognitiveRiskCategory category;
  final String recommendedGame;
  final bool isSinhala;

  const _CognitiveCareRhythmBanner({
    required this.category,
    required this.recommendedGame,
    required this.isSinhala,
  });

  @override
  Widget build(BuildContext context) {
    final isSi = isSinhala;
    final hour = DateTime.now().hour;
    final int activePhase = hour < 12 ? 0 : (hour < 18 ? 1 : 2);

    final String morningNote;
    final String afternoonNote;
    final String eveningNote;

    switch (category) {
      case CognitiveRiskCategory.high:
        morningNote = isSi
            ? 'දිනය, වේලාව සහ උදෑසන කටයුතු සෙමින් සිහිපත් කර දෙන්න.'
            : 'Share gentle date & time cues and guide morning routine calmly.';
        afternoonNote = isSi
            ? 'භාරකරු සමඟ මිනිත්තු 10ක් $recommendedGame ක්‍රීඩා කරන්න.'
            : '10 mins guided $recommendedGame practice with warm encouragement.';
        eveningNote = isSi
            ? 'සන්සුන් සංගීතය, හුරුපුරුදු රාත්‍රී චර්යාව සහ සමීප නිරීක්ෂණය.'
            : 'Calming music, familiar bedtime cues, and reassuring check-in.';
        break;
      case CognitiveRiskCategory.moderate:
        morningNote = isSi
            ? 'සුහද උදෑසන කතාබහ, දිනය සිහිකිරීම සහ සැහැල්ලු ඇවිදීම.'
            : 'Friendly morning chat, calendar check-in, and light stretch walk.';
        afternoonNote = isSi
            ? 'මිනිත්තු 10–15ක් $recommendedGame සහ මිතුරන් සමඟ කාලය.'
            : '10–15 mins $recommendedGame + social tea time with peers.';
        eveningNote = isSi
            ? 'සන්සුන් පොත් කියවීම, සංගීතය සහ ප්‍රමාණවත් විවේකය තහවුරු කරන්න.'
            : 'Relaxing reading or music lounge, hydration, and restful sleep prep.';
        break;
      case CognitiveRiskCategory.low:
      default:
        morningNote = isSi
            ? 'පුවත් කියවීම, සුහද කතාබහ සහ ප්‍රබෝධමත් දින ආරම්භයක්.'
            : 'Morning newspaper, cheerful conversation, and active social start.';
        afternoonNote = isSi
            ? 'විනෝදයෙන් $recommendedGame ක්‍රීඩාව සහ විනෝදාංශ.'
            : 'Independent $recommendedGame play and favorite hobbies.';
        eveningNote = isSi
            ? 'සන්සුන් සවස් කාලය, සංගීතය සහ හොඳ නින්දක් සඳහා විවේකය.'
            : 'Peaceful evening routine, gentle music, and quality rest.';
        break;
    }

    final phases = [
      (
        title: isSi ? 'උදෑසන සත්කාරය' : 'Morning Orientation',
        time: '6:00 AM – 12:00 PM',
        note: morningNote,
        icon: LucideIcons.sunrise,
      ),
      (
        title: isSi ? 'දහවල් මතක පුහුණුව' : 'Afternoon Mind Play',
        time: '12:00 PM – 6:00 PM',
        note: afternoonNote,
        icon: LucideIcons.sparkles,
      ),
      (
        title: isSi ? 'සන්සුන් සැන්දෑව' : 'Evening Calm Routine',
        time: '6:00 PM – 10:00 PM',
        note: eveningNote,
        icon: LucideIcons.moonStar,
      ),
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE5E0F3), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.04),
            blurRadius: 14,
            offset: const Offset(0, 4),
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
                  color: AppColors.lavenderBg,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: const Color(0xFFE4DCF9)),
                ),
                child: const Icon(
                  LucideIcons.heartHandshake,
                  size: 17,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isSi
                          ? 'දෛනික මතක සත්කාර රිද්මය'
                          : 'Daily Cognitive Care Rhythm',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                        color: AppColors.navy,
                      ),
                    ),
                    Text(
                      isSi ? 'උදේ, දවල් සහ සවස සුමට සත්කාර මඟපෙන්වීම' : 'Calm morning-to-evening routine aligned with this resident’s plan',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4.5,
                ),
                decoration: BoxDecoration(
                  color: AppColors.lavenderBg,
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: const Color(0xFFDCD3F8)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: const BoxDecoration(
                        color: AppColors.primary,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      phases[activePhase].title,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // Sleek 3-Step Day Progress Bar
          Row(
            children: List.generate(phases.length, (idx) {
              final isPast = idx < activePhase;
              final isNow = idx == activePhase;
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(
                    right: idx < phases.length - 1 ? 8 : 0,
                  ),
                  child: Container(
                    height: 4.5,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(99),
                      color: isNow
                          ? AppColors.primary
                          : (isPast
                                ? const Color(0xFFC4B5FD)
                                : const Color(0xFFEDE9FE)),
                    ),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final stackPhases = constraints.maxWidth < 680;
              final cards = List.generate(phases.length, (idx) {
                final p = phases[idx];
                final isNow = idx == activePhase;
                return Container(
                  padding: const EdgeInsets.all(15),
                  decoration: BoxDecoration(
                    color: isNow
                        ? const Color(0xFFF6F2FF)
                        : const Color(0xFFFAF8FF),
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(
                      color: isNow
                          ? AppColors.primary
                          : const Color(0xFFE5E0F3),
                      width: isNow ? 1.5 : 1.0,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(7),
                            decoration: BoxDecoration(
                              color: isNow ? AppColors.primary : Colors.white,
                              borderRadius: BorderRadius.circular(9),
                              border: isNow
                                  ? null
                                  : Border.all(color: const Color(0xFFE4DCF9)),
                            ),
                            child: Icon(
                              p.icon,
                              size: 14,
                              color: isNow ? Colors.white : AppColors.primary,
                            ),
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              p.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: AppColors.navy,
                              ),
                            ),
                          ),
                          if (isNow)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2.5,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primary,
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Text(
                                isSi ? 'දැන්' : 'NOW',
                                style: const TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        p.time,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: isNow ? AppColors.primary : AppColors.muted,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        p.note,
                        style: const TextStyle(
                          fontSize: 12.5,
                          height: 1.4,
                          color: AppColors.body,
                        ),
                      ),
                    ],
                  ),
                );
              });

              if (stackPhases) {
                return Column(
                  children: [
                    for (int i = 0; i < cards.length; i++) ...[
                      cards[i],
                      if (i < cards.length - 1) const SizedBox(height: 10),
                    ],
                  ],
                );
              }
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (int i = 0; i < cards.length; i++) ...[
                      Expanded(child: cards[i]),
                      if (i < cards.length - 1) const SizedBox(width: 12),
                    ],
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
