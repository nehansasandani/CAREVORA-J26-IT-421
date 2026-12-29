import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/config/app_config.dart';
import '../../../core/localization/app_language.dart';
import '../../../core/localization/sinhala_name_transliterator.dart';
import '../../../core/services/tts_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/carevora_avatar.dart';
import '../../assessment/application/emotional_assessment_service.dart';
import '../../assessment/application/social_audit_service.dart';
import '../../auth/application/auth_controller.dart';

enum DayPeriod { morning, afternoon, evening, night }

enum DailyAssessmentSlot { morning, afternoon, night }

DailyAssessmentSlot _getCurrentAssessmentSlot(DateTime dt) {
  final hour = dt.hour;
  if (hour < 12) return DailyAssessmentSlot.morning;
  if (hour < 17) return DailyAssessmentSlot.afternoon;
  return DailyAssessmentSlot.night;
}

class ElderInteractiveHomePage extends ConsumerStatefulWidget {
  const ElderInteractiveHomePage({super.key});

  @override
  ConsumerState<ElderInteractiveHomePage> createState() =>
      _ElderInteractiveHomePageState();
}

class _ElderInteractiveHomePageState
    extends ConsumerState<ElderInteractiveHomePage> {
  Timer? _clockTimer;
  DateTime _now = DateTime.now();

  // Routine & hydration check state (persisted per day in SharedPreferences)
  bool _routineMealDone = false;
  bool _routineRestDone = false;
  int _waterGlassesCount = 0;
  bool _hasSpokenInitialGreeting = false;
  bool _isSpeakingVoice = false;

  // 3-Sessions Per Day Tracking State
  bool _emotionalMorningDone = false;
  bool _emotionalAfternoonDone = false;
  bool _emotionalNightDone = false;
  bool _memoryMorningDone = false;
  bool _memoryAfternoonDone = false;
  bool _memoryNightDone = false;

  // Interactive Slot Selection State
  DailyAssessmentSlot? _selectedEmotionalSlot;
  DailyAssessmentSlot? _selectedMemorySlot;

  // Track last synced resident/token so cold auth restore triggers a backend sync
  int? _lastSyncedResidentId;
  String? _lastSyncedToken;

  // Leisure quick-filter selection
  int _affirmationIndex = 0;

  static const int _waterGoal = 6;

  @override
  void initState() {
    super.initState();
    _affirmationIndex = _now.day % 3;
    ElderActivityTelemetryService.telemetryVersion.addListener(
      _onTelemetryUpdated,
    );
    _loadDailySessionStatus(syncBackend: true);

    final isTestEnv = WidgetsBinding.instance.runtimeType.toString().contains(
      'Test',
    );
    if (!isTestEnv) {
      _clockTimer = Timer.periodic(const Duration(seconds: 20), (_) {
        if (mounted) {
          setState(() => _now = DateTime.now());
          _loadDailySessionStatus();
        }
      });

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_hasSpokenInitialGreeting) {
          _hasSpokenInitialGreeting = true;
          final authState = ref.read(authProvider).state;
          final isSinhala = ref.read(languageProvider).isSinhala;
          final displayName = _resolveDisplayName(authState, isSinhala);
          final period = _getCurrentDayPeriod(_now);
          _speakInitialGreeting(displayName, period, isSinhala);
        }
      });
    }
  }

  @override
  void dispose() {
    ElderActivityTelemetryService.telemetryVersion.removeListener(
      _onTelemetryUpdated,
    );
    _clockTimer?.cancel();
    TtsService.instance.stop();
    super.dispose();
  }

  DayPeriod _getCurrentDayPeriod(DateTime dt) {
    final hour = dt.hour;
    if (hour < 12) return DayPeriod.morning;
    if (hour < 16) return DayPeriod.afternoon;
    if (hour < 19) return DayPeriod.evening;
    return DayPeriod.night;
  }

  static String _toSinhalaResidentName(String name) {
    if (name.isEmpty) return 'නේවාසික සාමාජිකයා';
    final trimmed = name.trim();
    if (RegExp(r'[\u0D80-\u0DFF]').hasMatch(trimmed)) {
      return trimmed;
    }

    final lower = trimmed.toLowerCase();
    if (lower == 'kumara' || lower == 'mr. kumara' || lower == 'mr kumara') {
      return 'කුමාර මහත්මයා';
    }
    if (lower == 'malini' ||
        lower == 'malini bandara' ||
        lower == 'mrs. malini bandara') {
      return 'මාලිනී බණ්ඩාර';
    }
    if (lower == 'arthur' ||
        lower == 'arthur pendleton' ||
        lower == 'mr. arthur pendleton') {
      return 'ආතර් පෙන්ඩ්ල්ටන්';
    }
    if (lower == 'sarah' ||
        lower == 'sarah jenkins' ||
        lower == 'mrs. sarah jenkins') {
      return 'සාරා ජෙන්කින්ස්';
    }
    if (lower == 'margaret' ||
        lower == 'margaret chen' ||
        lower == 'mrs. margaret chen') {
      return 'මාග්‍රට් චෙන්';
    }
    if (lower == 'seetha' ||
        lower == 'seetha wickramasinghe' ||
        lower == 'mrs. seetha wickramasinghe') {
      return 'සීතා වික්‍රමසිංහ';
    }
    if (lower == 'kamal' ||
        lower == 'kamal perera' ||
        lower == 'mr. kamal perera') {
      return 'කමල් පෙරේරා';
    }
    if (lower == 'sunil' ||
        lower == 'sunil silva' ||
        lower == 'mr. sunil silva') {
      return 'සුනිල් සිල්වා';
    }
    if (lower == 'nimal' || lower == 'nimal perera') return 'නිමල්';
    if (lower == 'resident' || lower == 'senior resident') {
      return 'නේවාසික සාමාජිකයා';
    }

    try {
      final trans = SinhalaNameTransliterator.toSinhala(trimmed);
      if (trans.isNotEmpty) return trans;
    } catch (_) {}

    return trimmed;
  }

  String _resolveDisplayName(AuthState authState, bool isSinhala) {
    String rawName = '';
    if (authState.userName != null && authState.userName!.trim().isNotEmpty) {
      rawName = authState.userName!.trim();
    } else if (authState.email != null && authState.email!.isNotEmpty) {
      final handle = authState.email!.split('@').first.replaceAll('.', ' ');
      rawName = handle.isNotEmpty
          ? handle[0].toUpperCase() + handle.substring(1)
          : 'Kumara';
    } else {
      rawName = isSinhala ? 'කුමාර' : 'Kumara';
    }
    return isSinhala ? _toSinhalaResidentName(rawName) : rawName;
  }

  String _formatElderHonorific(String name, bool isSinhala) {
    return name.replaceAll(RegExp(r'\s*(මහත්මිය|මහත්මයා|මහතා)\s*'), ' ').trim();
  }

  void _speakInitialGreeting(
    String displayName,
    DayPeriod period,
    bool isSinhala,
  ) {
    final String greeting;
    if (isSinhala) {
      switch (period) {
        case DayPeriod.morning:
          greeting = 'සුබ උදෑසනක්! ඔබගේ සුවබර දිනය අදත් හොඳින් ගතවෙනවාද? ඔබ ගැන අදත් හොඳින් සලකමු!';
          break;
        case DayPeriod.afternoon:
          greeting = 'සුබ දහවලක්! ඔබගේ සුවබර දිනය අදත් හොඳින් ගතවෙනවාද? ඔබ ගැන අදත් හොඳින් සලකමු!';
          break;
        case DayPeriod.evening:
          greeting = 'සුබ සන්ධ්‍යාවක්! ඔබගේ සුවබර දිනය අදත් හොඳින් ගතවෙනවාද? ඔබ ගැන අදත් හොඳින් සලකමු!';
          break;
        case DayPeriod.night:
          greeting = 'සුබ රාත්‍රියක්! ඔබගේ සුවබර දිනය අදත් හොඳින් ගතවෙනවාද? ඔබ ගැන අදත් හොඳින් සලකමු!';
          break;
      }
    } else {
      switch (period) {
        case DayPeriod.morning:
          greeting = 'Good morning, $displayName! Wishing you a peaceful day.';
          break;
        case DayPeriod.afternoon:
          greeting =
              'Good afternoon, $displayName! Hope your day is going well.';
          break;
        case DayPeriod.evening:
          greeting = 'Good evening, $displayName! Take time to unwind calmly.';
          break;
        case DayPeriod.night:
          greeting = 'Good night, $displayName! Wishing you restful peace.';
          break;
      }
    }
    TtsService.instance.speak(greeting, isSinhala: isSinhala);
  }

  Future<void> _speak(String text, {bool? isSinhala}) async {
    final si = isSinhala ?? ref.read(languageProvider).isSinhala;
    if (mounted) setState(() => _isSpeakingVoice = true);
    await TtsService.instance.speak(text, isSinhala: si);
    if (mounted) setState(() => _isSpeakingVoice = false);
  }

  String _todayKey() {
    return "${_now.year.toString().padLeft(4, '0')}-${_now.month.toString().padLeft(2, '0')}-${_now.day.toString().padLeft(2, '0')}";
  }

  void _onTelemetryUpdated() {
    if (mounted) {
      _loadDailySessionStatus(syncBackend: false, reloadStorage: false);
    }
  }

  Future<void> _loadDailySessionStatus({
    bool syncBackend = false,
    bool reloadStorage = true,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (reloadStorage) {
        await ElderActivityTelemetryService.loadFromStorage();
      }
      if (!mounted) return;

      final authState = ref.read(authProvider).state;
      final key = _todayKey();
      final int? residentId = authState.residentId;
      final String? scopedPrefix = (residentId != null && residentId > 0)
          ? 'carevora_${key}_r${residentId}_'
          : null;
      final int? legacyOwnerRid = prefs.getInt('carevora_${key}_owner_rid');
      final bool allowLegacyFallback =
          scopedPrefix == null ||
          legacyOwnerRid == null ||
          legacyOwnerRid == residentId;

      bool readBoolFlag(String suffix) {
        if (scopedPrefix != null) {
          final scopedVal = prefs.getBool('$scopedPrefix$suffix');
          if (scopedVal != null) return scopedVal;
        }
        if (allowLegacyFallback) {
          return prefs.getBool('carevora_${key}_$suffix') ?? false;
        }
        return false;
      }

      int readIntValue(String suffix) {
        if (scopedPrefix != null) {
          final scopedVal = prefs.getInt('$scopedPrefix$suffix');
          if (scopedVal != null) return scopedVal;
        }
        if (allowLegacyFallback) {
          return prefs.getInt('carevora_${key}_$suffix') ?? 0;
        }
        return 0;
      }

      bool emMorning = readBoolFlag('emotional_morning');
      bool emAfternoon = readBoolFlag('emotional_afternoon');
      bool emNight = readBoolFlag('emotional_night');
      bool memMorning = readBoolFlag('memory_morning');
      bool memAfternoon = readBoolFlag('memory_afternoon');
      bool memNight = readBoolFlag('memory_night');
      bool mealDone = readBoolFlag('routine_meal');
      bool restDone = readBoolFlag('routine_rest');
      final int waterCount = readIntValue('water_glasses');

      void applyReport(ElderDailyActivityReport report) {
        void applyPeriod(
          String period,
          void Function() markEmotional,
          void Function() markMemory,
        ) {
          for (final item in report.activitiesForPeriod(period)) {
            if (!item.completed) continue;
            if (item.activityType == 'emotional') {
              markEmotional();
            } else if (item.activityType == 'cognitive' ||
                item.activityType == 'memory' ||
                item.activityType == 'games') {
              markMemory();
            } else if (item.activityType == 'meal') {
              mealDone = true;
            } else if (item.activityType == 'rest') {
              restDone = true;
            }
          }
        }

        applyPeriod('morning', () => emMorning = true, () => memMorning = true);
        applyPeriod(
          'afternoon',
          () => emAfternoon = true,
          () => memAfternoon = true,
        );
        applyPeriod('night', () => emNight = true, () => memNight = true);
      }

      applyReport(
        ElderActivityTelemetryService.getReportForResidentSync(
          residentId: residentId,
          residentName: authState.userName,
          date: _now,
        ),
      );

      if (residentId != null && residentId > 0) {
        for (final local in EmotionalAssessmentService.getLocalAssessments(
          residentId,
        )) {
          final tsRaw = (local['timestamp'] ?? local['createdAt'])?.toString();
          final dt = tsRaw != null ? DateTime.tryParse(tsRaw)?.toLocal() : null;
          if (dt != null &&
              ElderActivityTelemetryService.dateKeyFor(dt) == key) {
            final slot = _getCurrentAssessmentSlot(dt);
            if (slot == DailyAssessmentSlot.morning) emMorning = true;
            if (slot == DailyAssessmentSlot.afternoon) emAfternoon = true;
            if (slot == DailyAssessmentSlot.night) emNight = true;
          }
        }
      }

      if (!mounted) return;
      setState(() {
        _emotionalMorningDone = emMorning;
        _emotionalAfternoonDone = emAfternoon;
        _emotionalNightDone = emNight;
        _memoryMorningDone = memMorning;
        _memoryAfternoonDone = memAfternoon;
        _memoryNightDone = memNight;
        _routineMealDone = mealDone;
        _routineRestDone = restDone;
        _waterGlassesCount = waterCount;
      });

      final isTestEnv = WidgetsBinding.instance.runtimeType.toString().contains(
        'Test',
      );
      if (syncBackend &&
          !isTestEnv &&
          residentId != null &&
          residentId > 0 &&
          authState.token != null &&
          authState.token!.isNotEmpty) {
        _lastSyncedResidentId = residentId;
        _lastSyncedToken = authState.token;
        await ElderActivityTelemetryService.syncResidentActivitiesFromBackend(
          residentId: residentId,
          residentName: authState.userName,
          token: authState.token,
          date: _now,
        );
        if (!mounted) return;
        applyReport(
          ElderActivityTelemetryService.getReportForResidentSync(
            residentId: residentId,
            residentName: authState.userName,
            date: _now,
          ),
        );
        setState(() {
          _emotionalMorningDone = emMorning;
          _emotionalAfternoonDone = emAfternoon;
          _emotionalNightDone = emNight;
          _memoryMorningDone = memMorning;
          _memoryAfternoonDone = memAfternoon;
          _memoryNightDone = memNight;
          _routineMealDone = mealDone;
          _routineRestDone = restDone;
        });
      }
    } catch (_) {}
  }

  Future<void> _saveRoutinePrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _todayKey();
      final int? residentId = ref.read(authProvider).state.residentId;
      if (residentId != null && residentId > 0) {
        final scopedPrefix = 'carevora_${key}_r${residentId}_';
        await prefs.setInt('carevora_${key}_owner_rid', residentId);
        await prefs.setBool('${scopedPrefix}routine_meal', _routineMealDone);
        await prefs.setBool('${scopedPrefix}routine_rest', _routineRestDone);
        await prefs.setInt('${scopedPrefix}water_glasses', _waterGlassesCount);
      }
      await prefs.setBool('carevora_${key}_routine_meal', _routineMealDone);
      await prefs.setBool('carevora_${key}_routine_rest', _routineRestDone);
      await prefs.setInt('carevora_${key}_water_glasses', _waterGlassesCount);
    } catch (_) {}
  }

  Future<void> _markSessionCompleted(
    String activity,
    DailyAssessmentSlot slot,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _todayKey();
      final int? residentId = ref.read(authProvider).state.residentId;
      if (residentId != null && residentId > 0) {
        await prefs.setInt('carevora_${key}_owner_rid', residentId);
        await prefs.setBool(
          'carevora_${key}_r${residentId}_${activity}_${slot.name}',
          true,
        );
      }
      await prefs.setBool('carevora_${key}_${activity}_${slot.name}', true);
      await _loadDailySessionStatus();
    } catch (_) {}
  }

  bool _isSlotDone(String activity, DailyAssessmentSlot slot) {
    if (activity == 'emotional') {
      switch (slot) {
        case DailyAssessmentSlot.morning:
          return _emotionalMorningDone;
        case DailyAssessmentSlot.afternoon:
          return _emotionalAfternoonDone;
        case DailyAssessmentSlot.night:
          return _emotionalNightDone;
      }
    }
    switch (slot) {
      case DailyAssessmentSlot.morning:
        return _memoryMorningDone;
      case DailyAssessmentSlot.afternoon:
        return _memoryAfternoonDone;
      case DailyAssessmentSlot.night:
        return _memoryNightDone;
    }
  }

  String _slotLabel(DailyAssessmentSlot slot, bool isSinhala) {
    if (isSinhala) {
      switch (slot) {
        case DailyAssessmentSlot.morning:
          return 'උදෑසන';
        case DailyAssessmentSlot.afternoon:
          return 'දවල්';
        case DailyAssessmentSlot.night:
          return 'රාත්‍රී';
      }
    }
    switch (slot) {
      case DailyAssessmentSlot.morning:
        return 'Morning';
      case DailyAssessmentSlot.afternoon:
        return 'Afternoon';
      case DailyAssessmentSlot.night:
        return 'Evening';
    }
  }

  String _nextSlotInfo(DailyAssessmentSlot slot, bool isSinhala) {
    if (isSinhala) {
      switch (slot) {
        case DailyAssessmentSlot.morning:
          return 'දහවල් 12:00 ට';
        case DailyAssessmentSlot.afternoon:
          return 'සවස 05:00 ට';
        case DailyAssessmentSlot.night:
          return 'හෙට උදෑසන';
      }
    }
    switch (slot) {
      case DailyAssessmentSlot.morning:
        return '12:00 PM';
      case DailyAssessmentSlot.afternoon:
        return '5:00 PM';
      case DailyAssessmentSlot.night:
        return 'Tomorrow morning';
    }
  }

  int get _todayCompletedCount {
    int count = 0;
    if (_routineMealDone) count++;
    if (_routineRestDone) count++;
    if (_waterGlassesCount >= 3) count++;
    if (_emotionalMorningDone ||
        _emotionalAfternoonDone ||
        _emotionalNightDone) {
      count++;
    }
    if (_memoryMorningDone || _memoryAfternoonDone || _memoryNightDone) {
      count++;
    }
    return count;
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider).state;
    if (authState.isAuthenticated &&
        authState.residentId != null &&
        authState.residentId! > 0 &&
        (authState.residentId != _lastSyncedResidentId ||
            authState.token != _lastSyncedToken)) {
      _lastSyncedResidentId = authState.residentId;
      _lastSyncedToken = authState.token;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _loadDailySessionStatus(syncBackend: true);
        }
      });
    }
    final isSinhala = ref.watch(languageProvider).isSinhala;
    final displayName = _resolveDisplayName(authState, isSinhala);
    final period = _getCurrentDayPeriod(_now);
    final currentSlot = _getCurrentAssessmentSlot(_now);

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FB),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1520),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. Hero Wellness Portal + Daily Care Pulse Ring
                _buildHeroPortal(
                  displayName: displayName,
                  period: period,
                  avatarUrl: authState.avatarUrl,
                  isSinhala: isSinhala,
                ),
                const SizedBox(height: 14),

                // 2. Daily Self-Care Pulse (Meal, Rest & Interactive Hydration)
                _buildDailyCheckinStrip(period, isSinhala),
                const SizedBox(height: 22),

                // 3. Today's Guided Care Journey (Emotional + Memory Bento Cards)
                _buildGuidedCareJourney(context, currentSlot, isSinhala),
                const SizedBox(height: 22),

                // 5. Mindful Leisure Studio (Books, Creative Arts, Calm Music)
                _buildLeisureStudioSection(context, isSinhala),
                const SizedBox(height: 18),

                // 5B. Additive Personalized Joy & Connection Activities Portal
                if (AppConfig.enableLonelinessInterventions) ...[
                  const SizedBox(height: 4),
                  _buildSectionHeader(
                    icon: LucideIcons.heartHandshake,
                    iconColor: AppColors.primary,
                    iconBg: AppColors.lavenderBg,
                    title: isSinhala
                        ? 'භාරකරුගේ නිර්දේශ'
                        : 'Caregiver Recommendations',
                    badgeText: isSinhala
                        ? 'ඔබ වෙනුවෙන්ම'
                        : 'Recommended for You',
                    badgeColor: AppColors.primaryDeep,
                    badgeBg: AppColors.lavenderBg,
                  ),
                  const SizedBox(height: 14),
                  _buildPersonalizedConnectionBanner(context, isSinhala),
                  const SizedBox(height: 18),
                ],

                // 6. Calm Daily Affirmation & Breathing Prompt
                _buildDailyAffirmationBanner(isSinhala),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPersonalizedConnectionBanner(
    BuildContext context,
    bool isSinhala,
  ) {
    final int hour = DateTime.now().hour;
    final bool isMorning = hour < 12;
    final bool isAfternoon = hour >= 12 && hour < 18;

    final IconData slotIcon = isMorning
        ? LucideIcons.sunrise
        : (isAfternoon ? LucideIcons.sun : LucideIcons.moon);

    final String slotBadge = isMorning
        ? (isSinhala ? 'උදෑසන සැසිය' : 'Morning Session')
        : (isAfternoon
              ? (isSinhala ? 'දහවල් සැසිය' : 'Afternoon Session')
              : (isSinhala ? 'රාත්‍රී සැසිය' : 'Night Session'));

    final String titleText = isMorning
        ? (isSinhala
              ? 'කරුණාකර උදෑසන තනිකම අවම කිරීමේ නිර්දේශිත ක්‍රියාකාරකම් සිදු කරන්න'
              : 'Please Do Morning Loneliness Recommendation Activities')
        : (isAfternoon
              ? (isSinhala
                    ? 'කරුණාකර දහවල් තනිකම අවම කිරීමේ නිර්දේශිත ක්‍රියාකාරකම් සිදු කරන්න'
                    : 'Please Do Afternoon Loneliness Recommendation Activities')
              : (isSinhala
                    ? 'කරුණාකර රාත්‍රී තනිකම අවම කිරීමේ නිර්දේශිත ක්‍රියාකාරකම් සිදු කරන්න'
                    : 'Please Do Night Loneliness Recommendation Activities'));

    final String subtitleText = isSinhala
        ? 'ඔබ වෙනුවෙන් නිර්දේශ කර ඇති සුහද ක්‍රියාකාරකම් බලන්න, කැමති දෙයක් තෝරාගෙන ඔබගේ අදහස් බෙදාගන්න.'
        : 'Explore warm activities recommended for this time of day, enjoy what you like, and share how it felt.';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFF3EEFF), Color(0xFFFAF8FF), Color(0xFFFFFFFF)],
          stops: [0.0, 0.55, 1.0],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.lilac, width: 1.4),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.08),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final bool wide = constraints.maxWidth >= 680;
          final info = Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF7B4FE0), AppColors.primary],
                  ),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.25),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Icon(slotIcon, color: Colors.white, size: 25),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: AppColors.lilac),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(slotIcon, size: 13, color: AppColors.primary),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              slotBadge,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: AppColors.primaryDeep,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      titleText,
                      style: const TextStyle(
                        fontSize: 17.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.navy,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitleText,
                      style: const TextStyle(
                        fontSize: 13.8,
                        color: AppColors.body,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );

          final cta = FilledButton.icon(
            onPressed: () =>
                context.go('/dashboard/elder-loneliness-activities'),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              elevation: 0,
              minimumSize: const Size(196, 50),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(15),
              ),
            ),
            icon: const Icon(LucideIcons.arrowRight, size: 18),
            label: Text(
              isSinhala ? 'ක්‍රියාකාරකම් බලන්න' : 'View Activities',
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          );

          if (wide) {
            return Row(
              children: [
                Expanded(child: info),
                const SizedBox(width: 16),
                cta,
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [info, const SizedBox(height: 14), cta],
          );
        },
      ),
    );
  }

  // =========================================================================
  // 1. HERO WELLNESS PORTAL
  // =========================================================================
  Widget _buildHeroPortal({
    required String displayName,
    required DayPeriod period,
    required String? avatarUrl,
    required bool isSinhala,
  }) {
    final honorific = _formatElderHonorific(displayName, isSinhala);

    final String greetingTitle;
    final String badgeText;
    final String subtitle;
    final IconData periodIcon;

    switch (period) {
      case DayPeriod.morning:
        greetingTitle = isSinhala
            ? 'සුබ උදෑසනක්, $honorific!'
            : 'Good Morning, $honorific!';
        badgeText = isSinhala ? 'උදෑසන සුවතා මධ්‍යස්ථානය' : 'MORNING CARE HUB';
        subtitle = isSinhala
            ? 'අදත් ප්‍රබෝධයෙන් ඔබගේ දවසේ ක්‍රියාකාරකම් සතුටින් ආරම්භ කරමු.'
            : 'Start your morning calmly with today\'s guided wellness activities.';
        periodIcon = LucideIcons.sunrise;
        break;
      case DayPeriod.afternoon:
        greetingTitle = isSinhala
            ? 'සුබ දහවලක්, $honorific!'
            : 'Good Afternoon, $honorific!';
        badgeText = isSinhala
            ? 'දහවල් සුවතා මධ්‍යස්ථානය'
            : 'AFTERNOON CARE HUB';
        subtitle = isSinhala
            ? 'සන්සුන් මනසකින් හා ප්‍රබෝධයෙන් දවසේ ඉතිරි කාලය ගත කරමු.'
            : 'Keep your mind fresh with gentle afternoon games and hydration.';
        periodIcon = LucideIcons.sun;
        break;
      case DayPeriod.evening:
        greetingTitle = isSinhala
            ? 'සුබ සන්ධ්‍යාවක්, $honorific!'
            : 'Good Evening, $honorific!';
        badgeText = isSinhala
            ? 'සන්ධ්‍යා සුවතා මධ්‍යස්ථානය'
            : 'EVENING CARE HUB';
        subtitle = isSinhala
            ? 'සවස සිසිලස විඳිමින් මනස සැහැල්ලු කරන ක්‍රියාකාරකම් බලමු.'
            : 'Unwind peacefully with gentle music, reading, and evening reflection.';
        periodIcon = LucideIcons.sunset;
        break;
      case DayPeriod.night:
        greetingTitle = isSinhala
            ? 'සුබ රාත්‍රියක්, $honorific!'
            : 'Good Evening, $honorific!';
        badgeText = isSinhala ? 'රාත්‍රී සුවතා මධ්‍යස්ථානය' : 'NIGHT REST HUB';
        subtitle = isSinhala
            ? 'සුවබර නින්දකට පෙර සන්සුන්ව ඔබගේ දවසේ සටහන් සම්පූර්ණ කරමු.'
            : 'Prepare for restful sleep with a calm check-in and gentle reflection.';
        periodIcon = LucideIcons.moonStar;
        break;
    }

    final doneCount = _todayCompletedCount;
    const totalCount = 5;
    final progress = (doneCount / totalCount).clamp(0.0, 1.0);
    final initials = displayName
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .take(2)
        .map((p) => p[0])
        .join();

    return _EditorialHeroPortal(
      greetingTitle: greetingTitle,
      badgeText: badgeText,
      subtitle: subtitle,
      periodIcon: periodIcon,
      avatarUrl: avatarUrl,
      initials: initials,
      isSinhala: isSinhala,
      isSpeakingVoice: _isSpeakingVoice,
      doneCount: doneCount,
      totalCount: totalCount,
      progress: progress,
      onListenTap: () =>
          _speak('$greetingTitle $subtitle', isSinhala: isSinhala),
      onMealsTap: () => context.go('/dashboard/elder-meal'),
    );
  }

  // =========================================================================
  // 2. DAILY CHECK-IN STRIP (MEAL, REST & INTERACTIVE HYDRATION)
  // =========================================================================
  Widget _buildDailyCheckinStrip(DayPeriod period, bool isSinhala) {
    final String mealTitle;
    final String mealSubtitle;
    final String restTitle;
    final String restSubtitle;

    switch (period) {
      case DayPeriod.morning:
        mealTitle = isSinhala ? 'උදෑසන ආහාරය ගත්තාද?' : 'Had Breakfast?';
        mealSubtitle = isSinhala
            ? 'ආහාර සටහන් කිරීමට ඔබන්න'
            : 'Tap to log morning meal';
        restTitle = isSinhala ? 'උදෑසන විවේකය හොඳින්ද?' : 'Rested Well?';
        restSubtitle = isSinhala
            ? 'සුවපහසු නම් සලකුණු කරන්න'
            : 'Tap to mark morning rest';
        break;
      case DayPeriod.afternoon:
        mealTitle = isSinhala ? 'දිවා ආහාරය ගත්තාද?' : 'Had Lunch?';
        mealSubtitle = isSinhala
            ? 'දිවා ආහාර විස්තර බලන්න'
            : 'Tap to review afternoon meal';
        restTitle = isSinhala ? 'දහවල් විවේකයක් ගත්තාද?' : 'Afternoon Break?';
        restSubtitle = isSinhala
            ? 'කෙටි විවේකයක් ගත්තා නම් ඔබන්න'
            : 'Tap when refreshed';
        break;
      case DayPeriod.evening:
        mealTitle = isSinhala ? 'සවස තේ පැන් ගත්තාද?' : 'Evening Tea & Snack?';
        mealSubtitle = isSinhala
            ? 'සවස ආහාර සටහන බලන්න'
            : 'Tap to view evening menu';
        restTitle = isSinhala ? 'නැවුම් සුළඟ වින්දාද?' : 'Fresh Air Break?';
        restSubtitle = isSinhala
            ? 'සිත සැහැල්ලු නම් සලකුණු කරන්න'
            : 'Tap after relaxing outdoors';
        break;
      case DayPeriod.night:
        mealTitle = isSinhala
            ? 'රාත්‍රී ආහාර හා ඖෂධ?'
            : 'Dinner & Evening Meds?';
        mealSubtitle = isSinhala
            ? 'රාත්‍රී ආහාර සටහන බලන්න'
            : 'Tap to confirm dinner log';
        restTitle = isSinhala ? 'සුව නින්දට සූදානම්ද?' : 'Ready for Rest?';
        restSubtitle = isSinhala
            ? 'සැහැල්ලුවෙන් නින්දට යන්න'
            : 'Tap when winding down';
        break;
    }

    final mealCard = _buildCheckinTile(
      icon: LucideIcons.utensilsCrossed,
      iconBg: AppColors.lavenderBg,
      iconColor: AppColors.primary,
      title: mealTitle,
      subtitle: mealSubtitle,
      isDone: _routineMealDone,
      actionLabel: _routineMealDone
          ? (isSinhala ? 'ගත්තා ✓' : 'Logged ✓')
          : (isSinhala ? 'සටහන් කරන්න' : 'Log Meal'),
      onTap: () {
        setState(() => _routineMealDone = true);
        _saveRoutinePrefs();
        final auth = ref.read(authProvider).state;
        if (auth.isElder) {
          unawaited(
            ElderActivityTelemetryService.recordCompletedActivity(
              residentId: auth.residentId,
              residentName: auth.userName,
              activityType: 'meal',
              details: mealTitle,
              secondsDelta: 11,
              token: auth.token,
            ),
          );
        }
        _speak(
          isSinhala
              ? 'අද දින ආහාර සටහන විවෘත කරමු.'
              : 'Opening today\'s meal schedule.',
          isSinhala: isSinhala,
        );
        context.go('/dashboard/elder-meal');
      },
    );

    final restCard = _buildCheckinTile(
      icon: LucideIcons.bedDouble,
      iconBg: AppColors.lavenderBg,
      iconColor: AppColors.primary,
      title: restTitle,
      subtitle: restSubtitle,
      isDone: _routineRestDone,
      actionLabel: _routineRestDone
          ? (isSinhala ? 'විවේක ගත්තා ✓' : 'Rested ✓')
          : (isSinhala ? 'තවම නැහැ' : 'Mark Rest'),
      onTap: () {
        setState(() => _routineRestDone = !_routineRestDone);
        _saveRoutinePrefs();
        final auth = ref.read(authProvider).state;
        if (auth.isElder && _routineRestDone) {
          unawaited(
            ElderActivityTelemetryService.recordCompletedActivity(
              residentId: auth.residentId,
              residentName: auth.userName,
              activityType: 'rest',
              details: restTitle,
              token: auth.token,
            ),
          );
        }
        _speak(
          _routineRestDone
              ? (isSinhala
                    ? 'ඉතා හොඳයි! විවේකයෙන් ඔබේ සිරුරට හා මනසට සුවයක් ලැබේ.'
                    : 'Wonderful! Taking gentle rest refreshes your body and mind.')
              : (isSinhala
                    ? 'කෙටි විවේකයක් ලබා ගැනීමට අමතක නොකරන්න.'
                    : 'Remember to take a peaceful rest whenever you need.'),
          isSinhala: isSinhala,
        );
      },
    );

    final hydrationCard = _buildHydrationTile(isSinhala);

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 900) {
          return Row(
            children: [
              Expanded(child: mealCard),
              const SizedBox(width: 12),
              Expanded(child: restCard),
              const SizedBox(width: 12),
              Expanded(child: hydrationCard),
            ],
          );
        }
        return Column(
          children: [
            mealCard,
            const SizedBox(height: 10),
            restCard,
            const SizedBox(height: 10),
            hydrationCard,
          ],
        );
      },
    );
  }

  Widget _buildCheckinTile({
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String title,
    required String subtitle,
    required bool isDone,
    required String actionLabel,
    required VoidCallback onTap,
  }) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: isDone ? const Color(0xFFF0FDF4) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDone ? const Color(0xFF86EFAC) : const Color(0xFFE2E8F0),
          width: 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: isDone ? const Color(0xFFDCFCE7) : iconBg,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(
                    isDone ? LucideIcons.checkCircle2 : icon,
                    color: isDone ? const Color(0xFF15803D) : iconColor,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.navy,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: AppColors.body,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: isDone
                        ? const Color(0xFF15803D)
                        : AppColors.lavenderBg,
                    borderRadius: BorderRadius.circular(999),
                    border: isDone
                        ? null
                        : Border.all(color: const Color(0xFFE9E1FF)),
                  ),
                  child: Text(
                    actionLabel,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isDone ? Colors.white : AppColors.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHydrationTile(bool isSinhala) {
    final isHydrated = _waterGlassesCount >= _waterGoal;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: isHydrated ? const Color(0xFFF0FDF4) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isHydrated ? const Color(0xFF86EFAC) : const Color(0xFFE2E8F0),
          width: 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            setState(() {
              if (_waterGlassesCount < _waterGoal) {
                _waterGlassesCount++;
              } else {
                _waterGlassesCount = 1;
              }
            });
            _saveRoutinePrefs();
            final auth = ref.read(authProvider).state;
            if (auth.isElder) {
              unawaited(
                ElderActivityTelemetryService.recordCompletedActivity(
                  residentId: auth.residentId,
                  residentName: auth.userName,
                  activityType: 'hydration',
                  details:
                      'Water & Hydration ($_waterGlassesCount/$_waterGoal)',
                  token: auth.token,
                ),
              );
            }
            _speak(
              isSinhala
                  ? 'අපූරුයි! ඔබ අද ජල වීදුරු $_waterGlassesCount ක් පානය කර ඇත.'
                  : 'Great job! You have had $_waterGlassesCount glasses of water today.',
              isSinhala: isSinhala,
            );
          },
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: isHydrated
                        ? const Color(0xFFDCFCE7)
                        : AppColors.lavenderBg,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(
                    isHydrated
                        ? LucideIcons.checkCircle2
                        : LucideIcons.droplets,
                    color: isHydrated
                        ? const Color(0xFF15803D)
                        : AppColors.primary,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isSinhala ? 'ජලය පානය කළාද?' : 'Water & Hydration',
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.navy,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: List.generate(_waterGoal, (index) {
                          final filled = index < _waterGlassesCount;
                          return Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              width: 14,
                              height: 6,
                              decoration: BoxDecoration(
                                color: filled
                                    ? (isHydrated
                                          ? const Color(0xFF15803D)
                                          : AppColors.primary)
                                    : const Color(0xFFE2E8F0),
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                          );
                        }),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: isHydrated
                        ? const Color(0xFF15803D)
                        : AppColors.primary,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$_waterGlassesCount/$_waterGoal +1',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // =========================================================================
  // 3. GUIDED CARE JOURNEY (EMOTIONAL WELLNESS & MEMORY CARE)
  // =========================================================================
  Widget _buildGuidedCareJourney(
    BuildContext context,
    DailyAssessmentSlot currentSlot,
    bool isSinhala,
  ) {
    final emotionalSlot = _selectedEmotionalSlot ?? currentSlot;
    final memorySlot = _selectedMemorySlot ?? currentSlot;

    Widget buildEmotionalCard({
      required bool stretchHeight,
    }) => _EditorialJourneyCard(
      staggerIndex: 0,
      isSinhala: isSinhala,
      stretchHeight: stretchHeight,
      activityKey: 'emotional',
      imageAsset: 'assets/images/journey_emotional.jpg',
      categoryTag: isSinhala ? '01 · හදවතට සමීප සුවය' : '01 · CALM & CARE',
      title: isSinhala ? 'මානසික සුවතාවය' : 'Emotional Wellness',
      subtitle: isSinhala
          ? 'ඔබගේ හැඟීම් බෙදාගෙන සිත සැහැල්ලු කරගමු'
          : 'Share your thoughts and calm your mind with AI companion',
      icon: LucideIcons.heartHandshake,
      selectedSlot: emotionalSlot,
      currentSlot: currentSlot,
      isSlotDone: (slot) => _isSlotDone('emotional', slot),
      slotLabelBuilder: (slot) => _slotLabel(slot, isSinhala),
      onSlotChanged: (slot) {
        setState(() => _selectedEmotionalSlot = slot);
        _speak(
          '${_slotLabel(slot, isSinhala)} ${isSinhala ? 'මානසික සුවතා සැසිය' : 'emotional session'}',
          isSinhala: isSinhala,
        );
      },
      slotTitle: _emotionalSlotTitle(emotionalSlot, isSinhala),
      slotTime: _slotTimeRange(emotionalSlot, isSinhala),
      activities: _emotionalActivities(emotionalSlot, isSinhala),
      primaryButtonText: _isSlotDone('emotional', emotionalSlot)
          ? (isSinhala
                ? 'සම්පූර්ණයි (${_nextSlotInfo(emotionalSlot, true)}) ✓'
                : 'Completed (${_nextSlotInfo(emotionalSlot, false)}) ✓')
          : (isSinhala ? 'මෙම සැසිය ආරම්භ කරන්න' : 'Open Wellness Session'),
      onPrimaryTap: () {
        if (_isSlotDone('emotional', emotionalSlot)) {
          _showSessionAlreadyCompletedDialog(
            context: context,
            activityTitle: isSinhala
                ? 'මානසික ක්‍රියාකාරකම්'
                : 'Emotional Wellness',
            slot: emotionalSlot,
            isSinhala: isSinhala,
            onContinueAnyway: () => context.go('/dashboard/emotional'),
          );
        } else {
          _markSessionCompleted('emotional', emotionalSlot);
          _speak(
            isSinhala
                ? 'මානසික සුවතා කතාබහ වෙත පිවිසෙමු.'
                : 'Opening emotional wellness check-in.',
            isSinhala: isSinhala,
          );
          context.go('/dashboard/emotional');
        }
      },
      footerHintText: isSinhala
          ? 'හඬින් හෝ අතින් පහසුවෙන් කතා කරන්න'
          : 'Voice-friendly calm AI companion',
    );

    Widget buildMemoryCard({
      required bool stretchHeight,
    }) => _EditorialJourneyCard(
      staggerIndex: 1,
      isSinhala: isSinhala,
      stretchHeight: stretchHeight,
      activityKey: 'memory',
      imageAsset: 'assets/images/journey_memory.jpg',
      categoryTag: isSinhala ? '02 · මනස ප්‍රබෝධය' : '02 · BRAIN BOOST',
      title: isSinhala ? 'මතක ශක්තිය හා ක්‍රීඩා' : 'Memory & Mind Games',
      subtitle: isSinhala
          ? 'මතකය සහ අවධානය සතුටින් වර්ධනය කරන ක්‍රීඩා'
          : 'Fun puzzles & recall challenges to keep your mind sharp',
      icon: LucideIcons.brainCircuit,
      selectedSlot: memorySlot,
      currentSlot: currentSlot,
      isSlotDone: (slot) => _isSlotDone('memory', slot),
      slotLabelBuilder: (slot) => _slotLabel(slot, isSinhala),
      onSlotChanged: (slot) {
        setState(() => _selectedMemorySlot = slot);
        _speak(
          '${_slotLabel(slot, isSinhala)} ${isSinhala ? 'මනස ක්‍රීඩා සැසිය' : 'memory session'}',
          isSinhala: isSinhala,
        );
      },
      slotTitle: _memorySlotTitle(memorySlot, isSinhala),
      slotTime: _slotTimeRange(memorySlot, isSinhala),
      activities: _memoryActivities(memorySlot, isSinhala),
      primaryButtonText: _isSlotDone('memory', memorySlot)
          ? (isSinhala
                ? 'සම්පූර්ණයි (${_nextSlotInfo(memorySlot, true)}) ✓'
                : 'Completed (${_nextSlotInfo(memorySlot, false)}) ✓')
          : (isSinhala ? 'මෙම සැසිය ආරම්භ කරන්න' : 'Open Memory Session'),
      onPrimaryTap: () {
        if (_isSlotDone('memory', memorySlot)) {
          _showSessionAlreadyCompletedDialog(
            context: context,
            activityTitle: isSinhala ? 'මතක පරීක්ෂාව' : 'Memory Assessment',
            slot: memorySlot,
            isSinhala: isSinhala,
            onContinueAnyway: () => context.go('/dashboard/cognitive/session'),
          );
        } else {
          _markSessionCompleted('memory', memorySlot);
          _speak(
            isSinhala
                ? 'මතක පරීක්ෂාව වෙත පිවිසෙමු.'
                : 'Opening memory assessment.',
            isSinhala: isSinhala,
          );
          context.go('/dashboard/cognitive/session');
        }
      },
      secondaryActionText: isSinhala
          ? 'මතක පරීක්ෂාව කරන්න'
          : 'Take Memory Check',
      onSecondaryTap: () => context.go('/dashboard/cognitive/session'),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader(
          icon: LucideIcons.calendarHeart,
          iconColor: AppColors.primary,
          iconBg: AppColors.primarySoft,
          title: isSinhala ? 'අද දින සුවතා ගමන' : "Today's Guided Care Journey",
          badgeText: isSinhala ? 'දිනකට සැසි 3ක්' : '3 Sessions Daily',
          badgeColor: AppColors.primary,
          badgeBg: AppColors.primarySoft,
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= 900) {
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: buildEmotionalCard(stretchHeight: true)),
                    const SizedBox(width: 16),
                    Expanded(child: buildMemoryCard(stretchHeight: true)),
                  ],
                ),
              );
            }
            return Column(
              children: [
                buildEmotionalCard(stretchHeight: false),
                const SizedBox(height: 14),
                buildMemoryCard(stretchHeight: false),
              ],
            );
          },
        ),
      ],
    );
  }

  String _slotTimeRange(DailyAssessmentSlot slot, bool isSinhala) {
    switch (slot) {
      case DailyAssessmentSlot.morning:
        return isSinhala ? 'පෙ.ව. 6:00 – 12:00' : '6:00 AM – 12:00 PM';
      case DailyAssessmentSlot.afternoon:
        return isSinhala ? 'ප.ව. 12:00 – 5:00' : '12:00 PM – 5:00 PM';
      case DailyAssessmentSlot.night:
        return isSinhala ? 'ප.ව. 5:00 – 10:00' : '5:00 PM – 10:00 PM';
    }
  }

  String _emotionalSlotTitle(DailyAssessmentSlot slot, bool isSinhala) {
    if (isSinhala) {
      switch (slot) {
        case DailyAssessmentSlot.morning:
          return 'උදෑසන සිත සනසන සැසිය';
        case DailyAssessmentSlot.afternoon:
          return 'දහවල් ප්‍රබෝධමත් සැසිය';
        case DailyAssessmentSlot.night:
          return 'රාත්‍රී සන්සුන් භාවනා සැසිය';
      }
    }
    switch (slot) {
      case DailyAssessmentSlot.morning:
        return 'Morning Calm Check-In';
      case DailyAssessmentSlot.afternoon:
        return 'Afternoon Mood Refresh';
      case DailyAssessmentSlot.night:
        return 'Evening Peace & Gratitude';
    }
  }

  List<String> _emotionalActivities(DailyAssessmentSlot slot, bool isSinhala) {
    if (isSinhala) {
      switch (slot) {
        case DailyAssessmentSlot.morning:
          return [
            'හෙමින් හුස්ම ගැනීම (Breathing Exercise)',
            'හඬින් සිතැඟි බෙදාගැනීම (AI Companion)',
            'සිතට සතුට ගෙනෙන අදහස් සටහන',
          ];
        case DailyAssessmentSlot.afternoon:
          return [
            'දිවා විවේක සුවය හා සංසුන් බව',
            'සිත සනසන සංගීත චිකිත්සාව',
            'AI මිතුරා සමඟ කෙටි කතාබහ',
          ];
        case DailyAssessmentSlot.night:
          return [
            'සුවබර නින්දට සූදානම් වීම',
            'දවසේ සුන්දර මතක ආවර්ජනය',
            'රාත්‍රී සන්සුන් සෙත් පිරිත් ශ්‍රවණය',
          ];
      }
    }
    switch (slot) {
      case DailyAssessmentSlot.morning:
        return [
          'Slow mindful breathing exercise',
          'Warm voice check-in with AI friend',
          'Positive intention for today',
        ];
      case DailyAssessmentSlot.afternoon:
        return [
          'Relaxed afternoon mood check-in',
          'Soothing acoustic music therapy',
          'Friendly guided conversation',
        ];
      case DailyAssessmentSlot.night:
        return [
          'Calm evening wind-down',
          'Gratitude reflection for the day',
          'Peaceful night relaxation chant',
        ];
    }
  }

  String _memorySlotTitle(DailyAssessmentSlot slot, bool isSinhala) {
    if (isSinhala) {
      switch (slot) {
        case DailyAssessmentSlot.morning:
          return 'උදෑසන මනස ප්‍රබෝධමත් ක්‍රීඩා';
        case DailyAssessmentSlot.afternoon:
          return 'දහවල් අවධානය හා රටා ක්‍රීඩා';
        case DailyAssessmentSlot.night:
          return 'රාත්‍රී සැහැල්ලු මතක ආවර්ජනය';
      }
    }
    switch (slot) {
      case DailyAssessmentSlot.morning:
        return 'Morning Brain Warm-Up';
      case DailyAssessmentSlot.afternoon:
        return 'Afternoon Pattern & Focus';
      case DailyAssessmentSlot.night:
        return 'Evening Gentle Recall';
    }
  }

  List<String> _memoryActivities(DailyAssessmentSlot slot, bool isSinhala) {
    if (isSinhala) {
      switch (slot) {
        case DailyAssessmentSlot.morning:
          return [
            'වර්ණ හා අංක අනුපිළිවෙල (Sequence)',
            'රූප යුගල ගැලපීම (Matching Pairs)',
            'මතක භාණ්ඩ හඳුනාගැනීම',
          ];
        case DailyAssessmentSlot.afternoon:
          return [
            'මිතුරෙකු සමඟ සාමූහික ක්‍රීඩාව',
            'අවධානය සහ රටා හඳුනාගැනීම',
            'සරල තර්ක ප්‍රශ්න (Brain Quiz)',
          ];
        case DailyAssessmentSlot.night:
          return [
            'දවසේ මතකය සැහැල්ලුවෙන් සිහිපත් කිරීම',
            'සරල වචන ප්‍රහේලිකා',
            'සන්සුන් මනෝ ක්‍රීඩා',
          ];
      }
    }
    switch (slot) {
      case DailyAssessmentSlot.morning:
        return [
          'Color & number sequence recall',
          'Card matching pairs challenge',
          'Everyday object memory recall',
        ];
      case DailyAssessmentSlot.afternoon:
        return [
          'Play together with a friend (Live Room)',
          'Visual pattern recognition',
          'Gentle brain focus quiz',
        ];
      case DailyAssessmentSlot.night:
        return [
          'Calm end-of-day recall reflection',
          'Light word & symbol puzzle',
          'Relaxed unhurried play',
        ];
    }
  }

  // =========================================================================
  // 5. MINDFUL LEISURE STUDIO (READING, ART, MUSIC, GAMES)
  // =========================================================================
  Widget _buildLeisureStudioSection(BuildContext context, bool isSinhala) {
    final cards = [
      _EditorialLeisureCard(
        staggerIndex: 0,
        categoryTag: isSinhala ? '01 · කියවීම' : '01 · READING',
        icon: LucideIcons.bookOpenCheck,
        imageAsset: 'assets/images/leisure_reading.jpg',
        title: isSinhala ? 'පොත් කියවීම' : 'Story & Wisdom Corner',
        subtitle: isSinhala
            ? 'හිත සැනසෙන කතා, පුවත් සහ ජීවිත උපදෙස්'
            : 'Inspiring tales, uplifting news & health tips',
        buttonText: isSinhala ? 'පොත් කියවන්න' : 'Open Library',
        onTap: () => context.go('/dashboard/elder-reading'),
      ),
      _EditorialLeisureCard(
        staggerIndex: 1,
        categoryTag: isSinhala ? '02 · විනෝදාංශ' : '02 · CREATIVE',
        icon: LucideIcons.palette,
        imageAsset: 'assets/images/leisure_creative.jpg',
        title: isSinhala ? 'නිර්මාණාත්මක විනෝදාංශ' : 'Creative & Garden Joy',
        subtitle: isSinhala
            ? 'චිත්‍ර, මල් වගාව සහ සරල අත්කම් විනෝදය'
            : 'Relaxing art ideas, flower care & crafts',
        buttonText: isSinhala ? 'නිර්මාණය කරන්න' : 'Explore Ideas',
        onTap: () {
          _speak(
            isSinhala
                ? 'නිර්මාණාත්මක විනෝදාංශ මැදිරිය ඔබ වෙනුවෙන් විවෘත කළා.'
                : 'Opening Creative Art & Garden Joy Studio.',
            isSinhala: isSinhala,
          );
          context.go('/dashboard/elder-creative');
        },
      ),
      _EditorialLeisureCard(
        staggerIndex: 2,
        categoryTag: isSinhala ? '03 · සංගීතය' : '03 · SOUND',
        icon: LucideIcons.headphones,
        imageAsset: 'assets/images/leisure_music.jpg',
        title: isSinhala ? 'සන්සුන් සංගීතය' : 'Calming Soundscapes',
        subtitle: isSinhala
            ? 'මිහිරි තනු සහ ස්වභාවික කුරුළු නාද අසන්න'
            : 'Soothing acoustic melodies & nature sounds',
        buttonText: isSinhala ? 'සංගීතය අහන්න' : 'Listen Calmly',
        onTap: () {
          _speak(
            isSinhala
                ? 'සන්සුන් සිංහල ගීත මැදිරිය ඔබ වෙනුවෙන් විවෘත කළා.'
                : 'Opening Classic Sinhala Music Lounge.',
            isSinhala: isSinhala,
          );
          context.go('/dashboard/elder-music');
        },
      ),
      _EditorialLeisureCard(
        staggerIndex: 3,
        categoryTag: isSinhala ? '04 · ක්‍රීඩා' : '04 · GAMES',
        icon: LucideIcons.gamepad2,
        imageAsset: 'assets/images/leisure_games.jpg',
        title: isSinhala ? 'ක්‍රීඩා කරමු' : "Let's Play Games",
        subtitle: isSinhala
            ? 'සතුටු හැඟීම් ක්‍රීඩා කර ලකුණු සහ තරු දිනාගන්න'
            : 'Play joyful emotional games & earn marks and stars',
        buttonText: isSinhala ? 'ක්‍රීඩා කරන්න' : 'Play Games',
        onTap: () {
          _speak(
            isSinhala
                ? 'සතුටු හැඟීම් ක්‍රීඩා උයන ඔබ වෙනුවෙන් විවෘත කළා.'
                : 'Opening Emotional Wellness Games Studio.',
            isSinhala: isSinhala,
          );
          context.go('/dashboard/emotional-games');
        },
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader(
          icon: LucideIcons.compass,
          iconColor: const Color(0xFF0F766E),
          iconBg: const Color(0xFFCCFBF1),
          title: isSinhala
              ? 'නිදහසේ කාලය ගත කරන්න කැමතිද?'
              : 'Relax & Enjoy Your Free Time',
          badgeText: isSinhala ? 'මගේ කැමැත්ත තෝරන්න' : 'Choose Your Joy',
          badgeColor: const Color(0xFF0F766E),
          badgeBg: const Color(0xFFF0FDFA),
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= 1000) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: cards[0]),
                  const SizedBox(width: 14),
                  Expanded(child: cards[1]),
                  const SizedBox(width: 14),
                  Expanded(child: cards[2]),
                  const SizedBox(width: 14),
                  Expanded(child: cards[3]),
                ],
              );
            }
            if (constraints.maxWidth >= 620) {
              return Column(
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: cards[0]),
                      const SizedBox(width: 14),
                      Expanded(child: cards[1]),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: cards[2]),
                      const SizedBox(width: 14),
                      Expanded(child: cards[3]),
                    ],
                  ),
                ],
              );
            }
            return Column(
              children: [
                cards[0],
                const SizedBox(height: 12),
                cards[1],
                const SizedBox(height: 12),
                cards[2],
                const SizedBox(height: 12),
                cards[3],
              ],
            );
          },
        ),
      ],
    );
  }

  // =========================================================================
  // 6. DAILY AFFIRMATION & BREATHING PROMPT
  // =========================================================================
  Widget _buildDailyAffirmationBanner(bool isSinhala) {
    final quotesSi = [
      '“හෙමින් ගැඹුරු හුස්මක් ගෙන සිනහවකින් දවස විඳින්න — ඔබ සැමවිටම ආරක්ෂිත හා ආදරණීය පරිසරයක සිටී.”',
      '“කුඩා සතුටු මොහොතක් සිතට මහත් ශක්තියක් ගෙනදෙයි. අදත් ඔබේ සුවබර බව අපට ඉතා වටී.”',
      '“ඔබගේ මතකය, සිනහව සහ සන්සුන් බව අප සැමට ආලෝකයකි. සැහැල්ලුවෙන් විවේක ගන්න.”',
    ];
    final quotesEn = [
      '"Take a gentle breath and smile — you are surrounded by warmth, care, and peaceful support."',
      '"Every small joyful moment brings renewed strength. Your peace and comfort matter deeply today."',
      '"Your wisdom, smile, and calm presence brighten every day. Enjoy things at your own gentle pace."',
    ];
    final quote = isSinhala
        ? quotesSi[_affirmationIndex % quotesSi.length]
        : quotesEn[_affirmationIndex % quotesEn.length];

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0), width: 1.0),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: AppColors.lavenderBg,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: const Color(0xFFE9E1FF)),
            ),
            child: const Icon(
              LucideIcons.feather,
              color: AppColors.primary,
              size: 19,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              quote,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: AppColors.navy,
                height: 1.5,
              ),
            ),
          ),
          const SizedBox(width: 10),
          IconButton(
            tooltip: isSinhala ? 'වෙනස් උපුටා දැක්වීමක්' : 'Next thought',
            onPressed: () {
              setState(() => _affirmationIndex++);
            },
            icon: const Icon(LucideIcons.refreshCw, size: 17),
            color: AppColors.body,
          ),
          const SizedBox(width: 4),
          _EditorialHeroPillButton(
            icon: LucideIcons.volume2,
            label: isSinhala ? 'අසන්න' : 'Listen',
            onTap: () => _speak(quote, isSinhala: isSinhala),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader({
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required String title,
    required String badgeText,
    required Color badgeColor,
    required Color badgeBg,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 18.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.navy,
                  letterSpacing: -0.3,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 11,
                vertical: 4.5,
              ),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Text(
                badgeText,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.body,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        const Divider(height: 1, thickness: 1, color: Color(0xFFE2E8F0)),
      ],
    );
  }

  // =========================================================================
  // DIALOG & MODALS (PRESERVED & MODERNIZED)
  // =========================================================================
  void _showSessionAlreadyCompletedDialog({
    required BuildContext context,
    required String activityTitle,
    required DailyAssessmentSlot slot,
    required bool isSinhala,
    required VoidCallback onContinueAnyway,
  }) {
    final slotName = _slotLabel(slot, isSinhala);
    final nextSlot = _nextSlotInfo(slot, isSinhala);
    final speechText = isSinhala
        ? 'ඔබ අද $slotName $activityTitle දැනටමත් සම්පූර්ණ කර ඇත. මීළඟ සැසිය $nextSlot විවෘත වේ.'
        : 'You have already completed your $slotName $activityTitle. Next session opens at $nextSlot.';

    _speak(speechText, isSinhala: isSinhala);

    showDialog(
      context: context,
      builder: (ctx) {
        return Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          child: Container(
            padding: const EdgeInsets.all(24),
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: const BoxDecoration(
                    color: AppColors.primarySoft,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const Text('🎉', style: TextStyle(fontSize: 32)),
                ),
                const SizedBox(height: 14),
                Text(
                  isSinhala
                      ? 'අද $slotName සැසිය සම්පූර්ණයි! ✓'
                      : '$slotName Session Complete! ✓',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  isSinhala
                      ? 'ඔබ අද $slotName $activityTitle සාර්ථකව සම්පූර්ණ කර ඇත. මීළඟ සැසිය $nextSlot සූදානම් වේ.'
                      : 'You completed $activityTitle cleanly. Your next session will be ready at $nextSlot.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.body,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          onContinueAnyway();
                        },
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: Text(
                          isSinhala ? 'නැවත යන්න' : 'Open Again',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: Text(
                          isSinhala ? 'හරි, ස්තූතියි' : 'Okay, Thanks',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _RingProgressPainter extends CustomPainter {
  final double progress;

  const _RingProgressPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width / 2) - 5;

    final trackPaint = Paint()
      ..color = const Color(0xFFF1EEF9)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7.0;
    canvas.drawCircle(center, radius, trackPaint);

    final activePaint = Paint()
      ..shader = const LinearGradient(
        colors: [AppColors.primary, Color(0xFF9333EA)],
      ).createShader(Rect.fromCircle(center: center, radius: radius))
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 7.0;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      math.pi * 2 * progress.clamp(0.0, 1.0),
      false,
      activePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _RingProgressPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

/// Editorial, unified, smoothly animated Leisure Card with real-life gallery
/// photography, staggered entrance glide, hover elevation + image zoom, and
/// identical unified button geometry/colors across all 4 cards.
class _EditorialLeisureCard extends StatefulWidget {
  final int staggerIndex;
  final String categoryTag;
  final IconData icon;
  final String imageAsset;
  final String title;
  final String subtitle;
  final String buttonText;
  final VoidCallback onTap;

  const _EditorialLeisureCard({
    required this.staggerIndex,
    required this.categoryTag,
    required this.icon,
    required this.imageAsset,
    required this.title,
    required this.subtitle,
    required this.buttonText,
    required this.onTap,
  });

  @override
  State<_EditorialLeisureCard> createState() => _EditorialLeisureCardState();
}

class _EditorialLeisureCardState extends State<_EditorialLeisureCard>
    with SingleTickerProviderStateMixin {
  // Official CAREVORA Logo Palette (Royal Violet -> Deep Violet-Orchid)
  static const Color _logoViolet = AppColors.primary; // #6C3FC5
  static const Color _logoDeepViolet = AppColors.primaryDeep; // #5B2FB0
  static const Color _logoOrchid = Color(0xFF9333EA);

  late final AnimationController _enterController;
  late final Animation<double> _fadeAnim;
  late final Animation<Offset> _slideAnim;
  Timer? _staggerTimer;

  bool _isHovered = false;
  bool _isPressed = false;

  @override
  void initState() {
    super.initState();
    _enterController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
    _fadeAnim = CurvedAnimation(
      parent: _enterController,
      curve: Curves.easeOutCubic,
    );
    _slideAnim = Tween<Offset>(begin: const Offset(0, 0.07), end: Offset.zero)
        .animate(
          CurvedAnimation(parent: _enterController, curve: Curves.easeOutCubic),
        );

    final isTestEnv = WidgetsBinding.instance.runtimeType.toString().contains(
      'Test',
    );
    if (isTestEnv || widget.staggerIndex == 0) {
      _enterController.forward();
    } else {
      _staggerTimer = Timer(
        Duration(milliseconds: widget.staggerIndex * 85),
        () {
          if (mounted) _enterController.forward();
        },
      );
    }
  }

  @override
  void dispose() {
    _staggerTimer?.cancel();
    _enterController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fadeAnim,
      child: SlideTransition(
        position: _slideAnim,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _isHovered = true),
          onExit: (_) => setState(() {
            _isHovered = false;
            _isPressed = false;
          }),
          child: GestureDetector(
            onTapDown: (_) => setState(() => _isPressed = true),
            onTapUp: (_) => setState(() => _isPressed = false),
            onTapCancel: () => setState(() => _isPressed = false),
            onTap: widget.onTap,
            child: AnimatedScale(
              scale: _isPressed ? 0.985 : 1.0,
              duration: const Duration(milliseconds: 110),
              curve: Curves.easeOut,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOutCubic,
                transform: Matrix4.translationValues(
                  0,
                  _isHovered ? -5.0 : 0.0,
                  0,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: _isHovered
                        ? _logoViolet.withValues(alpha: 0.38)
                        : const Color(0xFFE2E8F0),
                    width: 1.0,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: (_isHovered ? _logoViolet : Colors.black)
                          .withValues(alpha: _isHovered ? 0.10 : 0.03),
                      blurRadius: _isHovered ? 20 : 10,
                      offset: Offset(0, _isHovered ? 8 : 2),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(15),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Clean Full-Bleed Editorial Photo with Smooth Hover Zoom
                      SizedBox(
                        height: 174,
                        child: ClipRect(
                          child: AnimatedScale(
                            scale: _isHovered ? 1.06 : 1.0,
                            duration: const Duration(milliseconds: 420),
                            curve: Curves.easeOutCubic,
                            child: Image.asset(
                              widget.imageAsset,
                              fit: BoxFit.cover,
                              filterQuality: FilterQuality.high,
                              errorBuilder: (_, _, _) => Container(
                                color: AppColors.lavenderBg,
                                alignment: Alignment.center,
                                child: Icon(
                                  widget.icon,
                                  color: _logoViolet,
                                  size: 36,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const Divider(
                        height: 1,
                        thickness: 1,
                        color: Color(0xFFF3F0FA),
                      ),

                      // Clean Uniform Editorial Body
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Unified Logo-Palette Category Eyebrow Row
                            Row(
                              children: [
                                Icon(
                                  widget.icon,
                                  size: 13.5,
                                  color: _logoViolet,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    widget.categoryTag,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: _logoViolet,
                                      letterSpacing: 0.7,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),

                            // Crisp Title (Single Line Aligned)
                            Text(
                              widget.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.navy,
                                letterSpacing: -0.25,
                              ),
                            ),
                            const SizedBox(height: 6),

                            // Equal-Height 2-Line Description Box (Aligns All 4 Buttons Horizontally)
                            SizedBox(
                              height: 40,
                              child: Text(
                                widget.subtitle,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w400,
                                  color: AppColors.body,
                                  height: 1.48,
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),

                            // Unified Smooth Pill Button Using Official CAREVORA Logo Colors
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 220),
                              curve: Curves.easeOutCubic,
                              height: 44,
                              width: double.infinity,
                              padding: const EdgeInsets.fromLTRB(18, 0, 10, 0),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: _isHovered
                                      ? const [_logoDeepViolet, _logoOrchid]
                                      : const [_logoViolet, _logoDeepViolet],
                                  begin: Alignment.centerLeft,
                                  end: Alignment.centerRight,
                                ),
                                borderRadius: BorderRadius.circular(999),
                                boxShadow: [
                                  BoxShadow(
                                    color: _logoViolet.withValues(
                                      alpha: _isHovered ? 0.34 : 0.22,
                                    ),
                                    blurRadius: _isHovered ? 14 : 9,
                                    offset: Offset(0, _isHovered ? 5 : 3),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Flexible(
                                    child: Text(
                                      widget.buttonText,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.white,
                                        letterSpacing: 0.15,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  AnimatedSlide(
                                    offset: _isHovered
                                        ? const Offset(0.14, 0)
                                        : Offset.zero,
                                    duration: const Duration(milliseconds: 220),
                                    curve: Curves.easeOutCubic,
                                    child: Container(
                                      width: 28,
                                      height: 28,
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(
                                          alpha: 0.18,
                                        ),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        LucideIcons.arrowRight,
                                        size: 14,
                                        color: Colors.white,
                                      ),
                                    ),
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
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Editorial, unified, smoothly animated Guided Care Journey Card matching
/// `_EditorialLeisureCard` and the official CAREVORA violet logo palette.
/// Intentionally avoids `LayoutBuilder` so desktop `IntrinsicHeight` stays safe.
class _EditorialJourneyCard extends StatefulWidget {
  final int staggerIndex;
  final bool isSinhala;
  final bool stretchHeight;
  final String activityKey;
  final String imageAsset;
  final String categoryTag;
  final String title;
  final String subtitle;
  final IconData icon;
  final DailyAssessmentSlot selectedSlot;
  final DailyAssessmentSlot currentSlot;
  final bool Function(DailyAssessmentSlot slot) isSlotDone;
  final String Function(DailyAssessmentSlot slot) slotLabelBuilder;
  final ValueChanged<DailyAssessmentSlot> onSlotChanged;
  final String slotTitle;
  final String slotTime;
  final List<String> activities;
  final String primaryButtonText;
  final VoidCallback onPrimaryTap;
  final String? secondaryActionText;
  final VoidCallback? onSecondaryTap;
  final String? footerHintText;

  const _EditorialJourneyCard({
    required this.staggerIndex,
    required this.isSinhala,
    required this.stretchHeight,
    required this.activityKey,
    required this.imageAsset,
    required this.categoryTag,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selectedSlot,
    required this.currentSlot,
    required this.isSlotDone,
    required this.slotLabelBuilder,
    required this.onSlotChanged,
    required this.slotTitle,
    required this.slotTime,
    required this.activities,
    required this.primaryButtonText,
    required this.onPrimaryTap,
    this.secondaryActionText,
    this.onSecondaryTap,
    this.footerHintText,
  });

  @override
  State<_EditorialJourneyCard> createState() => _EditorialJourneyCardState();
}

class _EditorialJourneyCardState extends State<_EditorialJourneyCard>
    with SingleTickerProviderStateMixin {
  // Unified CAREVORA Logo Palette (Identical to _EditorialLeisureCard)
  static const Color _logoViolet = AppColors.primary; // #6C3FC5
  static const Color _logoDeepViolet = AppColors.primaryDeep; // #5B2FB0
  static const Color _logoOrchid = Color(0xFF9333EA);

  late final AnimationController _enterController;
  late final Animation<double> _fadeAnim;
  late final Animation<Offset> _slideAnim;
  Timer? _staggerTimer;

  bool _isCardHovered = false;
  bool _isBtnHovered = false;
  bool _isBtnPressed = false;

  @override
  void initState() {
    super.initState();
    _enterController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
    _fadeAnim = CurvedAnimation(
      parent: _enterController,
      curve: Curves.easeOutCubic,
    );
    _slideAnim = Tween<Offset>(begin: const Offset(0, 0.06), end: Offset.zero)
        .animate(
          CurvedAnimation(parent: _enterController, curve: Curves.easeOutCubic),
        );

    final isTestEnv = WidgetsBinding.instance.runtimeType.toString().contains(
      'Test',
    );
    if (isTestEnv || widget.staggerIndex == 0) {
      _enterController.forward();
    } else {
      _staggerTimer = Timer(
        Duration(milliseconds: widget.staggerIndex * 95),
        () {
          if (mounted) _enterController.forward();
        },
      );
    }
  }

  @override
  void dispose() {
    _staggerTimer?.cancel();
    _enterController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isCurrentSelectedDone = widget.isSlotDone(widget.selectedSlot);

    final bodyContent = Padding(
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Editorial Eyebrow Category Tag + Compact Status Pill (Zero Image Clutter)
          Row(
            children: [
              Icon(widget.icon, size: 14, color: _logoViolet),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  widget.categoryTag,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: _logoViolet,
                    letterSpacing: 0.7,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: isCurrentSelectedDone
                      ? const Color(0xFFECFDF5)
                      : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: isCurrentSelectedDone
                        ? const Color(0xFFA7F3D0)
                        : const Color(0xFFE2E8F0),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isCurrentSelectedDone
                          ? LucideIcons.checkCircle2
                          : LucideIcons.clock,
                      size: 12,
                      color: isCurrentSelectedDone
                          ? const Color(0xFF059669)
                          : _logoViolet,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      isCurrentSelectedDone
                          ? (widget.isSinhala ? 'සම්පූර්ණයි ✓' : 'Done ✓')
                          : widget.slotLabelBuilder(widget.selectedSlot),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: isCurrentSelectedDone
                            ? const Color(0xFF047857)
                            : AppColors.navy,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Crisp Editorial Title & Subtitle (Clean, No Redundant Icon Box)
          Text(
            widget.title,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: AppColors.navy,
              letterSpacing: -0.25,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            widget.subtitle,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w400,
              color: AppColors.body,
              height: 1.45,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 16),

          // Refined Pill Segmented Time-Slot Switcher
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: const Color(0xFFF3F1F9),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              children: DailyAssessmentSlot.values.map((slot) {
                final selected = slot == widget.selectedSlot;
                final done = widget.isSlotDone(slot);
                final isNow = slot == widget.currentSlot;
                return Expanded(
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () => widget.onSlotChanged(slot),
                      borderRadius: BorderRadius.circular(999),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        curve: Curves.easeOutCubic,
                        padding: const EdgeInsets.symmetric(
                          vertical: 8,
                          horizontal: 6,
                        ),
                        decoration: BoxDecoration(
                          color: selected ? Colors.white : Colors.transparent,
                          borderRadius: BorderRadius.circular(999),
                          boxShadow: selected
                              ? [
                                  BoxShadow(
                                    color: _logoViolet.withValues(alpha: 0.10),
                                    blurRadius: 6,
                                    offset: const Offset(0, 2),
                                  ),
                                ]
                              : null,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              slot == DailyAssessmentSlot.morning
                                  ? LucideIcons.sunrise
                                  : (slot == DailyAssessmentSlot.afternoon
                                        ? LucideIcons.sun
                                        : LucideIcons.moon),
                              size: 13.5,
                              color: selected ? _logoViolet : AppColors.muted,
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                widget.slotLabelBuilder(slot),
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: selected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: selected
                                      ? AppColors.navy
                                      : AppColors.body,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (done) ...[
                              const SizedBox(width: 4),
                              const Icon(
                                LucideIcons.checkCircle2,
                                size: 13,
                                color: Color(0xFF059669),
                              ),
                            ] else if (isNow) ...[
                              const SizedBox(width: 4),
                              Container(
                                width: 5.5,
                                height: 5.5,
                                decoration: const BoxDecoration(
                                  color: _logoViolet,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 16),

          // Smooth Fade + Subtle Vertical Slide Slot Activity Transition
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 240),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) {
              return FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 0.04),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              );
            },
            child: KeyedSubtree(
              key: ValueKey(
                '${widget.activityKey}_${widget.selectedSlot.name}_${widget.isSinhala}',
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          widget.slotTitle,
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.navy,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              LucideIcons.clock,
                              size: 12,
                              color: _logoViolet,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              widget.slotTime,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.body,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ...widget.activities.map(
                    (item) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        children: [
                          Container(
                            width: 21,
                            height: 21,
                            decoration: BoxDecoration(
                              color: isCurrentSelectedDone
                                  ? const Color(0xFFDCFCE7)
                                  : AppColors.lavenderBg,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              LucideIcons.check,
                              size: 12,
                              color: isCurrentSelectedDone
                                  ? const Color(0xFF15803D)
                                  : _logoViolet,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              item,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w500,
                                color: Color(0xFF334155),
                                height: 1.35,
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

          if (widget.stretchHeight)
            const Spacer()
          else
            const SizedBox(height: 14),

          // Unified Smooth Pill CTA Button (Identical Shape, Color & Style on Both Cards)
          MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) => setState(() => _isBtnHovered = true),
            onExit: (_) => setState(() {
              _isBtnHovered = false;
              _isBtnPressed = false;
            }),
            child: GestureDetector(
              onTapDown: (_) => setState(() => _isBtnPressed = true),
              onTapUp: (_) => setState(() => _isBtnPressed = false),
              onTapCancel: () => setState(() => _isBtnPressed = false),
              onTap: widget.onPrimaryTap,
              child: AnimatedScale(
                scale: _isBtnPressed ? 0.985 : 1.0,
                duration: const Duration(milliseconds: 110),
                curve: Curves.easeOut,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  height: 46,
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(20, 0, 10, 0),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: isCurrentSelectedDone
                          ? const [Color(0xFF059669), Color(0xFF047857)]
                          : (_isBtnHovered
                                ? const [_logoDeepViolet, _logoOrchid]
                                : const [_logoViolet, _logoDeepViolet]),
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                    ),
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: [
                      BoxShadow(
                        color:
                            (isCurrentSelectedDone
                                    ? const Color(0xFF059669)
                                    : _logoViolet)
                                .withValues(alpha: _isBtnHovered ? 0.34 : 0.22),
                        blurRadius: _isBtnHovered ? 14 : 9,
                        offset: Offset(0, _isBtnHovered ? 5 : 3),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          widget.primaryButtonText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                            letterSpacing: 0.15,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      AnimatedSlide(
                        offset: _isBtnHovered
                            ? const Offset(0.14, 0)
                            : Offset.zero,
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        child: Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            isCurrentSelectedDone
                                ? LucideIcons.check
                                : LucideIcons.arrowRight,
                            size: 14.5,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          const SizedBox(height: 10),

          // Equal-Height Unified Footer Slot
          SizedBox(
            height: 36,
            child: Center(
              child:
                  (widget.secondaryActionText != null &&
                      widget.onSecondaryTap != null)
                  ? TextButton.icon(
                      onPressed: widget.onSecondaryTap,
                      style: TextButton.styleFrom(
                        foregroundColor: _logoViolet,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                      icon: const Icon(
                        LucideIcons.clipboardCheck,
                        size: 15,
                        color: _logoViolet,
                      ),
                      label: Text(
                        widget.secondaryActionText!,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: _logoViolet,
                        ),
                      ),
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          LucideIcons.mic,
                          size: 13.5,
                          color: AppColors.muted,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          widget.footerHintText ?? '',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: AppColors.body,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );

    return FadeTransition(
      opacity: _fadeAnim,
      child: SlideTransition(
        position: _slideAnim,
        child: MouseRegion(
          onEnter: (_) => setState(() => _isCardHovered = true),
          onExit: (_) => setState(() => _isCardHovered = false),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            transform: Matrix4.translationValues(
              0,
              _isCardHovered ? -4.0 : 0.0,
              0,
            ),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: _isCardHovered
                    ? _logoViolet.withValues(alpha: 0.38)
                    : const Color(0xFFE2E8F0),
                width: 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: (_isCardHovered ? _logoViolet : Colors.black)
                      .withValues(alpha: _isCardHovered ? 0.10 : 0.03),
                  blurRadius: _isCardHovered ? 20 : 10,
                  offset: Offset(0, _isCardHovered ? 8 : 2),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(15),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Unobstructed Full-Bleed Real-Life Editorial Photo with Smooth Hover Zoom
                  SizedBox(
                    height: 184,
                    child: ClipRect(
                      child: AnimatedScale(
                        scale: _isCardHovered ? 1.05 : 1.0,
                        duration: const Duration(milliseconds: 420),
                        curve: Curves.easeOutCubic,
                        child: Image.asset(
                          widget.imageAsset,
                          fit: BoxFit.cover,
                          filterQuality: FilterQuality.high,
                          errorBuilder: (_, _, _) => Container(
                            color: AppColors.lavenderBg,
                            alignment: Alignment.center,
                            child: Icon(
                              widget.icon,
                              color: _logoViolet,
                              size: 40,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const Divider(
                    height: 1,
                    thickness: 1,
                    color: Color(0xFFF3F0FA),
                  ),
                  if (widget.stretchHeight)
                    Expanded(child: bodyContent)
                  else
                    bodyContent,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Clean architectural split Editorial Hero Portal matching `_EditorialJourneyCard`
/// and `_EditorialLeisureCard` with authentic 35mm garden photography, unified
/// CAREVORA logo violet pill buttons, smooth entrance & hover animations, and
/// zero `IntrinsicHeight` usage.
class _EditorialHeroPortal extends StatefulWidget {
  final String greetingTitle;
  final String badgeText;
  final String subtitle;
  final IconData periodIcon;
  final String? avatarUrl;
  final String initials;
  final bool isSinhala;
  final bool isSpeakingVoice;
  final int doneCount;
  final int totalCount;
  final double progress;
  final VoidCallback onListenTap;
  final VoidCallback onMealsTap;

  const _EditorialHeroPortal({
    required this.greetingTitle,
    required this.badgeText,
    required this.subtitle,
    required this.periodIcon,
    required this.avatarUrl,
    required this.initials,
    required this.isSinhala,
    required this.isSpeakingVoice,
    required this.doneCount,
    required this.totalCount,
    required this.progress,
    required this.onListenTap,
    required this.onMealsTap,
  });

  @override
  State<_EditorialHeroPortal> createState() => _EditorialHeroPortalState();
}

class _EditorialHeroPortalState extends State<_EditorialHeroPortal>
    with SingleTickerProviderStateMixin {
  static const Color _logoViolet = AppColors.primary; // #6C3FC5

  late final AnimationController _enterController;
  late final Animation<double> _fadeAnim;
  late final Animation<Offset> _slideAnim;

  bool _isCardHovered = false;

  @override
  void initState() {
    super.initState();
    _enterController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 480),
    );
    _fadeAnim = CurvedAnimation(
      parent: _enterController,
      curve: Curves.easeOutCubic,
    );
    _slideAnim = Tween<Offset>(begin: const Offset(0, 0.04), end: Offset.zero)
        .animate(
          CurvedAnimation(parent: _enterController, curve: Curves.easeOutCubic),
        );
    _enterController.forward();
  }

  @override
  void dispose() {
    _enterController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fadeAnim,
      child: SlideTransition(
        position: _slideAnim,
        child: MouseRegion(
          onEnter: (_) => setState(() => _isCardHovered = true),
          onExit: (_) => setState(() => _isCardHovered = false),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            transform: Matrix4.translationValues(
              0,
              _isCardHovered ? -3.0 : 0.0,
              0,
            ),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: _isCardHovered
                    ? _logoViolet.withValues(alpha: 0.38)
                    : const Color(0xFFE2E8F0),
                width: 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: (_isCardHovered ? _logoViolet : Colors.black)
                      .withValues(alpha: _isCardHovered ? 0.10 : 0.03),
                  blurRadius: _isCardHovered ? 20 : 10,
                  offset: Offset(0, _isCardHovered ? 8 : 2),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(15),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final showRightPanel = constraints.maxWidth >= 740;

                  return Stack(
                    children: [
                      // Full-Bleed Authentic Sunlit Courtyard Photography Spanning Entire Banner
                      Positioned.fill(
                        child: IgnorePointer(
                          child: ClipRect(
                            child: AnimatedScale(
                              scale: _isCardHovered ? 1.04 : 1.0,
                              duration: const Duration(milliseconds: 450),
                              curve: Curves.easeOutCubic,
                              child: Image.asset(
                                'assets/images/elder_hero_banner_bg.jpg',
                                fit: BoxFit.cover,
                                alignment: Alignment.center,
                                filterQuality: FilterQuality.high,
                                errorBuilder: (_, _, _) =>
                                    Container(color: AppColors.lavenderBg),
                              ),
                            ),
                          ),
                        ),
                      ),

                      // Clean Airy Left-to-Transparent Readability Veil (Crisp Text Left, Unobstructed Photo Right)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.centerLeft,
                                end: Alignment.centerRight,
                                stops: const [0.0, 0.36, 0.62, 1.0],
                                colors: [
                                  Colors.white.withValues(alpha: 0.92),
                                  Colors.white.withValues(alpha: 0.78),
                                  Colors.white.withValues(alpha: 0.20),
                                  Colors.transparent,
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),

                      // Foreground Content Row (No IntrinsicHeight)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          // Left Editorial Greeting & Action Area
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 28,
                                vertical: 24,
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  // Framed Elder Avatar in Soft CAREVORA Lavender
                                  Container(
                                    width: 78,
                                    height: 78,
                                    padding: const EdgeInsets.all(3),
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Colors.white,
                                      border: Border.all(
                                        color: const Color(0xFFE9E1FF),
                                        width: 1.5,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: _logoViolet.withValues(
                                            alpha: 0.08,
                                          ),
                                          blurRadius: 12,
                                          offset: const Offset(0, 4),
                                        ),
                                      ],
                                    ),
                                    child: CarevoraAvatar(
                                      avatarUrl: widget.avatarUrl,
                                      radius: 36,
                                      initials: widget.initials,
                                      backgroundColor: AppColors.lavenderBg,
                                      foregroundColor: _logoViolet,
                                    ),
                                  ),
                                  const SizedBox(width: 22),

                                  // Eyebrow Pill, Greeting, Subtitle & Unified Pill Buttons
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppColors.lavenderBg,
                                            borderRadius: BorderRadius.circular(
                                              999,
                                            ),
                                            border: Border.all(
                                              color: const Color(0xFFE9E1FF),
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                widget.periodIcon,
                                                size: 13.5,
                                                color: _logoViolet,
                                              ),
                                              const SizedBox(width: 6),
                                              Text(
                                                widget.badgeText,
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w700,
                                                  color: _logoViolet,
                                                  letterSpacing: 0.6,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 11),
                                        Text(
                                          widget.greetingTitle,
                                          style: const TextStyle(
                                            fontSize: 26,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.navy,
                                            letterSpacing: -0.4,
                                            height: 1.2,
                                          ),
                                        ),
                                        const SizedBox(height: 5),
                                        Text(
                                          widget.subtitle,
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w400,
                                            color: AppColors.body,
                                            height: 1.45,
                                          ),
                                        ),
                                        const SizedBox(height: 16),

                                        // Unified Identical CAREVORA Logo Violet Pill Buttons
                                        Wrap(
                                          spacing: 10,
                                          runSpacing: 8,
                                          children: [
                                            _EditorialHeroPillButton(
                                              icon: widget.isSpeakingVoice
                                                  ? LucideIcons.volumeX
                                                  : LucideIcons.volume2,
                                              label: widget.isSinhala
                                                  ? (widget.isSpeakingVoice
                                                        ? 'කියවමින් පවතී...'
                                                        : 'සවන් දෙන්න')
                                                  : (widget.isSpeakingVoice
                                                        ? 'Speaking...'
                                                        : 'Listen'),
                                              onTap: widget.onListenTap,
                                            ),
                                            _EditorialHeroPillButton(
                                              icon: LucideIcons.utensils,
                                              label: widget.isSinhala
                                                  ? 'අද ආහාර සටහන'
                                                  : 'Today\'s Meals',
                                              onTap: widget.onMealsTap,
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),

                          // Right Frosted Daily Care Pulse Card Floating Cleanly Over Full-Bleed Photo
                          if (showRightPanel)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(0, 20, 24, 20),
                              child: Center(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 22,
                                    vertical: 16,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.94),
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(
                                      color: const Color(0xFFE9E1FF),
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: 0.10,
                                        ),
                                        blurRadius: 16,
                                        offset: const Offset(0, 6),
                                      ),
                                    ],
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      SizedBox(
                                        width: 78,
                                        height: 78,
                                        child: Stack(
                                          alignment: Alignment.center,
                                          children: [
                                            TweenAnimationBuilder<double>(
                                              tween: Tween(
                                                begin: 0,
                                                end: widget.progress,
                                              ),
                                              duration: const Duration(
                                                milliseconds: 650,
                                              ),
                                              curve: Curves.easeOutCubic,
                                              builder: (context, val, _) {
                                                return CustomPaint(
                                                  size: const Size(78, 78),
                                                  painter: _RingProgressPainter(
                                                    progress: val,
                                                  ),
                                                );
                                              },
                                            ),
                                            Column(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(
                                                  '${widget.doneCount}/${widget.totalCount}',
                                                  style: const TextStyle(
                                                    fontSize: 19,
                                                    fontWeight: FontWeight.w700,
                                                    color: AppColors.navy,
                                                  ),
                                                ),
                                                Text(
                                                  widget.isSinhala
                                                      ? 'සම්පූර්ණයි'
                                                      : 'DONE',
                                                  style: const TextStyle(
                                                    fontSize: 9.5,
                                                    fontWeight: FontWeight.w600,
                                                    color: AppColors.muted,
                                                    letterSpacing: 0.4,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        widget.isSinhala
                                            ? 'දවසේ සුවතා ප්‍රගතිය'
                                            : 'Daily Care Pulse',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.navy,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Identical official CAREVORA logo violet pill button used for Hero actions,
/// matching the exact color, rounded capsule shape, and hover/press feel of
/// `_EditorialJourneyCard` and `_EditorialLeisureCard`.
class _EditorialHeroPillButton extends StatefulWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _EditorialHeroPillButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  State<_EditorialHeroPillButton> createState() =>
      _EditorialHeroPillButtonState();
}

class _EditorialHeroPillButtonState extends State<_EditorialHeroPillButton> {
  static const Color _logoViolet = AppColors.primary; // #6C3FC5
  static const Color _logoDeepViolet = AppColors.primaryDeep; // #5B2FB0
  static const Color _logoOrchid = Color(0xFF9333EA);

  bool _isHovered = false;
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() {
        _isHovered = false;
        _isPressed = false;
      }),
      child: GestureDetector(
        onTapDown: (_) => setState(() => _isPressed = true),
        onTapUp: (_) => setState(() => _isPressed = false),
        onTapCancel: () => setState(() => _isPressed = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _isPressed ? 0.985 : 1.0,
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOut,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: _isHovered
                    ? const [_logoDeepViolet, _logoOrchid]
                    : const [_logoViolet, _logoDeepViolet],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
              borderRadius: BorderRadius.circular(999),
              boxShadow: [
                BoxShadow(
                  color: _logoViolet.withValues(
                    alpha: _isHovered ? 0.34 : 0.22,
                  ),
                  blurRadius: _isHovered ? 12 : 8,
                  offset: Offset(0, _isHovered ? 4 : 2),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(widget.icon, size: 15, color: Colors.white),
                const SizedBox(width: 8),
                Text(
                  widget.label,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                    letterSpacing: 0.15,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
