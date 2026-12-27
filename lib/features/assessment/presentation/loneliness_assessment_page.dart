import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/localization/app_language.dart';
import '../../../core/theme/app_colors.dart';
import '../../auth/application/auth_controller.dart';
import '../application/loneliness_assessment_service.dart';

/// Elder-friendly dedicated Loneliness Assessment module (Option B).
///
/// Strictly separates:
///   1. Daily Loneliness Check-in (rotating Morning / Afternoon / Night custom questions)
///   2. Formal UCLA-3 Loneliness Assessment (Hughes, Waite, Hawkley, & Cacioppo, 2004)
///
/// Does not alter or replace Q1-Q10 Emotional Wellness, Facial/Voice analysis, or Social Audit.
class LonelinessAssessmentPage extends ConsumerStatefulWidget {
  final int? residentId;
  final int initialTab; // 0 = Daily Check-in, 1 = Formal UCLA-3

  const LonelinessAssessmentPage({
    super.key,
    this.residentId,
    this.initialTab = 0,
  });

  @override
  ConsumerState<LonelinessAssessmentPage> createState() =>
      _LonelinessAssessmentPageState();
}

class _LonelinessPalette {
  // Exact theme palette matched 1:1 with elder_interactive_home_page.dart (/dashboard/elder-home)
  static const Color pageBg = Color(0xFFF8F9FB);
  static const Color cream = Color(0xFFFFFFFF);
  static const Color softLavender = AppColors.lavenderBg; // #F4F0FF
  static const Color softPillTrack = Color(0xFFF3F1F9);
  static const Color neutralPillBg = Color(0xFFF8FAFC);
  static const Color sageTint = AppColors.lavenderBg; // #F4F0FF
  static const Color sageBorder = Color(0xFFE9E1FF);
  static const Color sageDeep = AppColors.primary; // #6C3FC5
  static const Color primaryDeep = AppColors.primaryDeep; // #5B2FB0
  static const Color orchid = Color(0xFF9333EA);
  static const Color cardBorder = Color(0xFFE2E8F0);
  static const Color completedBg = Color(0xFFF0FDF4);
  static const Color completedIconBg = Color(0xFFDCFCE7);
  static const Color completedBorder = Color(0xFF86EFAC);
  static const Color completedText = Color(0xFF15803D);
  // Matches elder-home's unified white + CAREVORA lavender/violet accent system (no off-theme amber)
  static const Color pendingBg = AppColors.lavenderBg;
  static const Color pendingBorder = Color(0xFFE9E1FF);
  static const Color pendingText = AppColors.primaryDeep;
}

enum _SlotAvailability { completed, active, upcoming, missed }

class _LonelinessAssessmentPageState
    extends ConsumerState<LonelinessAssessmentPage> {
  late int _selectedTab;
  late LonelinessTimeSlot _selectedSlot;
  DateTime _now = DateTime.now();
  Timer? _clockTimer;
  bool _reminderSnackShown = false;
  bool _missedOnlyBannerDismissed = false;

  final Map<String, DailyLonelinessOption?> _dailyAnswers = {};
  final Map<String, int?> _ucla3Answers = {
    'UCLA3_Q1': null,
    'UCLA3_Q2': null,
    'UCLA3_Q3': null,
  };

  ResidentLonelinessSummary? _summary;
  int? _lastLoadedResidentId;
  bool _isLoading = true;
  bool _isSubmitting = false;
  String? _statusMessage;
  bool _statusIsError = false;

  LonelinessTimeSlot get _currentTimeSlot =>
      LonelinessTimeSlotX.fromDateTime(_now);

  @override
  void initState() {
    super.initState();
    _selectedTab = widget.initialTab.clamp(0, 1);
    _now = DateTime.now();
    _selectedSlot = LonelinessTimeSlotX.fromDateTime(_now);
    _clockTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (!mounted) return;
      final refreshed = DateTime.now();
      final prevSlot = LonelinessTimeSlotX.fromDateTime(_now);
      final nextSlot = LonelinessTimeSlotX.fromDateTime(refreshed);
      setState(() {
        _now = refreshed;
        if (prevSlot != nextSlot && _selectedSlot == prevSlot) {
          _selectedSlot = nextSlot;
          _prefillSlotAnswersIfIncomplete();
        }
      });
    });
    _loadSummary();
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    super.dispose();
  }

  _SlotAvailability _availabilityFor(LonelinessTimeSlot slot) {
    final completed = _summary?.todayCheckIns[slot]?.isCompleted ?? false;
    if (completed) return _SlotAvailability.completed;
    final current = _currentTimeSlot;
    if (slot == current) return _SlotAvailability.active;
    if (slot.index < current.index) return _SlotAvailability.missed;
    return _SlotAvailability.upcoming;
  }

  String _slotTimeWindowLabel(LonelinessTimeSlot slot, {required bool isSi}) {
    switch (slot) {
      case LonelinessTimeSlot.morning:
        return isSi
            ? 'උදෑසන වරුවේදී (ප.ව. 12:00ට පෙර)'
            : 'Morning (before 12:00 PM)';
      case LonelinessTimeSlot.afternoon:
        return isSi
            ? 'දහවල් වරුවේදී (ප.ව. 12:00 – ප.ව. 5:00)'
            : 'Afternoon (12:00 PM – 5:00 PM)';
      case LonelinessTimeSlot.night:
        return isSi
            ? 'රාත්‍රී වරුවේදී (ප.ව. 5:00 – රාත්‍රී 12:00)'
            : 'Night (5:00 PM – 12:00 AM)';
    }
  }

  List<LonelinessTimeSlot> _missedEarlierSlots() {
    final current = _currentTimeSlot;
    return LonelinessTimeSlot.values.where((slot) {
      if (slot.index >= current.index) return false;
      final done = _summary?.todayCheckIns[slot]?.isCompleted ?? false;
      return !done;
    }).toList();
  }

  void _maybeShowInitialReminderSnack() {
    if (_reminderSnackShown || !mounted || _selectedTab != 0) return;
    final currentSlot = _currentTimeSlot;
    final currentDone =
        _summary?.todayCheckIns[currentSlot]?.isCompleted ?? false;
    final missedSlots = _missedEarlierSlots();
    if (currentDone && missedSlots.isEmpty) return;

    _reminderSnackShown = true;
    final isSi = ref.read(languageProvider).isSinhala;
    final String reminderText;
    if (missedSlots.isNotEmpty && !currentDone) {
      final missedLabels = missedSlots
          .map((s) => s.label(isSinhala: isSi))
          .join(isSi ? ' සහ ' : ' & ');
      reminderText = isSi
          ? 'මතක් කිරීම: අද $missedLabels පරීක්ෂාව මගහැරී ඇත. දැන් විවෘතව ඇති ${currentSlot.label(isSinhala: true)} පරීක්ෂාව සම්පූර්ණ කරන්න!'
          : 'Reminder: Today’s $missedLabels check-in was missed. Please complete your active ${currentSlot.label(isSinhala: false)} check-in now!';
    } else if (!currentDone) {
      reminderText = isSi
          ? 'මතක් කිරීම: අද ${currentSlot.label(isSinhala: true)} පරීක්ෂාව තවම සම්පූර්ණ කර නැත. කාලය අවසන් වීමට පෙර සම්පූර්ණ කරන්න.'
          : 'Reminder: Today’s ${currentSlot.label(isSinhala: false)} check-in is still pending. Please complete it before this window ends.';
    } else {
      final missedLabels = missedSlots
          .map((s) => s.label(isSinhala: isSi))
          .join(isSi ? ' සහ ' : ' & ');
      reminderText = isSi
          ? 'මතක් කිරීම: අද $missedLabels පරීක්ෂාව සම්පූර්ණ කිරීමට අමතක වී ඇත. හෙට අමතක නොකර සම්පූර්ණ කරන්න.'
          : 'Reminder: You missed today’s $missedLabels check-in. Please remember to complete it tomorrow.';
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      if (messenger == null) return;
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.navy,
          duration: const Duration(seconds: 5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          content: Row(
            children: [
              const Icon(
                LucideIcons.bellRing,
                color: AppColors.primarySoft,
                size: 18,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  reminderText,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    });
  }

  int? _resolveResidentId() {
    if (widget.residentId != null && widget.residentId! > 0) {
      return widget.residentId;
    }
    return ref.read(authProvider).state.residentId;
  }

  Future<int?> _resolveResidentIdAsync() async {
    final direct = _resolveResidentId();
    if (direct != null && direct > 0) return direct;
    try {
      final prefs = await SharedPreferences.getInstance();
      final cached = prefs.getInt('carevora_resident_id');
      if (cached != null && cached > 0) return cached;
    } catch (_) {}
    return null;
  }

  Future<void> _loadSummary({bool silent = false}) async {
    final resId = await _resolveResidentIdAsync();
    if (resId == null) {
      if (mounted && !silent) {
        setState(() => _isLoading = false);
      }
      return;
    }
    _lastLoadedResidentId = resId;
    if (!silent && mounted) {
      setState(() => _isLoading = true);
    }
    final auth = ref.read(authProvider).state;
    final summary = await LonelinessAssessmentService.fetchResidentSummary(
      residentId: resId,
      token: auth.token,
    );
    if (!mounted) return;
    setState(() {
      _summary = summary;
      _now = DateTime.now();
      _isLoading = false;
      _prefillSlotAnswersIfIncomplete();
    });
    _maybeShowInitialReminderSnack();
  }

  void _applySavedDailyCheckInLocally(
    int residentId,
    DailyLonelinessCheckInRecord saved,
  ) {
    final prev = _summary;
    final updatedToday = Map<LonelinessTimeSlot, DailyLonelinessCheckInRecord>.from(
      prev?.todayCheckIns ?? const {},
    );
    updatedToday[saved.timeSlot] = saved;
    final updatedHistory = <DailyLonelinessCheckInRecord>[
      saved,
      ...?prev?.dailyCheckInHistory.where(
        (r) =>
            !(r.checkInDate == saved.checkInDate &&
                r.timeSlot == saved.timeSlot),
      ),
    ];
    _summary = ResidentLonelinessSummary(
      residentId: residentId,
      latestFormalUcla3: prev?.latestFormalUcla3,
      formalUcla3History: prev?.formalUcla3History ?? const [],
      ucla3FrequencyDays: prev?.ucla3FrequencyDays ?? 7,
      nextRecommendedUcla3Date: prev?.nextRecommendedUcla3Date,
      ucla3Due: prev?.ucla3Due ?? true,
      todayCheckIns: updatedToday,
      dailyCheckInHistory: updatedHistory,
      syncedFromBackend: prev?.syncedFromBackend ?? false,
    );
  }

  void _applySavedUcla3Locally(int residentId, FormalUcla3Record saved) {
    final prev = _summary;
    final freq = prev?.ucla3FrequencyDays ?? 7;
    String? nextDate = prev?.nextRecommendedUcla3Date;
    if (saved.isCompleted) {
      final parsed = DateTime.tryParse(saved.assessedDate) ?? DateTime.now();
      nextDate = LonelinessAssessmentService.dateKeyFor(
        parsed.add(Duration(days: freq)),
      );
    }
    final updatedHistory = <FormalUcla3Record>[
      saved,
      ...?prev?.formalUcla3History.where(
        (r) => r.assessedDate != saved.assessedDate,
      ),
    ];
    _summary = ResidentLonelinessSummary(
      residentId: residentId,
      latestFormalUcla3: saved.isCompleted ? saved : prev?.latestFormalUcla3,
      formalUcla3History: updatedHistory,
      ucla3FrequencyDays: freq,
      nextRecommendedUcla3Date: nextDate,
      ucla3Due: saved.isCompleted ? false : (prev?.ucla3Due ?? true),
      todayCheckIns: prev?.todayCheckIns ?? const {},
      dailyCheckInHistory: prev?.dailyCheckInHistory ?? const [],
      syncedFromBackend: prev?.syncedFromBackend ?? false,
    );
  }

  void _prefillSlotAnswersIfIncomplete() {
    _dailyAnswers.clear();
    final todayRecord = _summary?.todayCheckIns[_selectedSlot];
    if (todayRecord != null) {
      for (final r in todayRecord.responses) {
        if (r.responseOption != null) {
          _dailyAnswers[r.questionId] = r.responseOption;
        }
      }
    }
  }

  Future<void> _submitDailyCheckIn({required bool isSi}) async {
    final resId = await _resolveResidentIdAsync();
    if (resId == null) {
      if (!mounted) return;
      setState(() {
        _statusIsError = true;
        _statusMessage = isSi
            ? 'නේවාසික ගිණුම හඳුනාගත නොහැකි විය. කරුණාකර වැඩිහිටි ගිණුමකින් නැවත පිවිසෙන්න.'
            : 'Resident profile not found. Please sign in with an elder account or open a resident profile.';
      });
      return;
    }

    final now = DateTime.now();
    final activeSlot = LonelinessTimeSlotX.fromDateTime(now);
    final alreadyDone =
        _summary?.todayCheckIns[_selectedSlot]?.isCompleted ?? false;
    if (alreadyDone) {
      setState(() {
        _now = now;
        _statusIsError = true;
        _statusMessage = isSi
            ? 'අද ${_selectedSlot.label(isSinhala: true)} පරීක්ෂාව දැනටමත් සම්පූර්ණ කර ඇත. එය නැවත සම්පූර්ණ කළ නොහැක.'
            : 'Today’s ${_selectedSlot.label(isSinhala: false)} check-in is already completed and cannot be submitted again.';
      });
      return;
    }

    if (_selectedSlot != activeSlot) {
      setState(() {
        _now = now;
        _statusIsError = true;
        _statusMessage = isSi
            ? '${_selectedSlot.label(isSinhala: true)} පරීක්ෂාව සම්පූර්ණ කළ හැක්කේ ${_slotTimeWindowLabel(_selectedSlot, isSi: true)} පමණි.'
            : '${_selectedSlot.label(isSinhala: false)} check-in can only be completed during ${_slotTimeWindowLabel(_selectedSlot, isSi: false)}.';
      });
      return;
    }

    final slotQuestions = LonelinessAssessmentService.questionsForSlot(
      _selectedSlot,
    );
    final answeredCount = slotQuestions
        .where((q) => _dailyAnswers[q.id] != null)
        .length;

    if (answeredCount == 0) {
      setState(() {
        _statusIsError = true;
        _statusMessage = isSi
            ? 'කරුණාකර අවම වශයෙන් එක් ප්‍රශ්නයකටවත් පිළිතුරක් තෝරන්න.'
            : 'Please select at least one answer before saving.';
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _statusMessage = null;
      _statusIsError = false;
    });

    try {
      final auth = ref.read(authProvider).state;
      final saved = await LonelinessAssessmentService.submitDailyCheckIn(
        residentId: resId,
        slot: _selectedSlot,
        answers: {for (final q in slotQuestions) q.id: _dailyAnswers[q.id]},
        token: auth.token,
      );
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _statusIsError = false;
        _now = DateTime.now();
        _applySavedDailyCheckInLocally(resId, saved);
        _statusMessage = saved.isCompleted
            ? (isSi
                  ? '${_selectedSlot.label(isSinhala: true)} දෛනික තනිකම පරීක්ෂාව සාර්ථකව සුරැකිණි!'
                  : '${_selectedSlot.label(isSinhala: false)} Daily Loneliness Check-in saved!')
            : (isSi
                  ? 'අර්ධ පිළිතුරු සුරැකිණි (සම්පූර්ණ ලකුණු සඳහා ප්‍රශ්න 3ටම පිළිතුරු දෙන්න).'
                  : 'Partial responses saved as Incomplete (answer all 3 items to compute a score).');
      });
      await _showCompletionSuccessDialog(
        isSi: isSi,
        isCompleted: saved.isCompleted,
        badgeLabel: saved.isCompleted
            ? (isSi ? 'සාර්ථකව සුරැකිණි ✓' : 'Successfully Saved ✓')
            : (isSi ? 'අර්ධව සුරැකිණි' : 'Progress Saved'),
        title: saved.isCompleted
            ? (isSi ? 'සාර්ථකව සම්පූර්ණයි!' : 'Successfully Completed!')
            : (isSi ? 'පිළිතුරු සුරැකිණි!' : 'Responses Saved!'),
        subtitle: saved.isCompleted
            ? (isSi
                  ? 'අද ${_selectedSlot.label(isSinhala: true)} දෛනික තනිකම පරීක්ෂාව සාර්ථකව සටහන් කරගන්නා ලදී. ඔබගේ හැඟීම් බෙදාගත්තාට ස්තුතියි!'
                  : 'Today’s ${_selectedSlot.label(isSinhala: false)} Daily Loneliness Check-in has been recorded successfully. Thank you for sharing how you feel!')
            : (isSi
                  ? 'ඔබගේ පිළිතුරු සුරැකිණි. සම්පූර්ණ ලකුණු ලබා ගැනීම සඳහා ඉතිරි ප්‍රශ්නවලටද පිළිතුරු ලබා දෙන්න.'
                  : 'Your partial responses have been saved. Please answer all 3 questions to complete this check-in.'),
        summaryLabel:
            '${_selectedSlot.emoji} ${isSi ? '${_selectedSlot.label(isSinhala: true)} පරීක්ෂාව' : '${_selectedSlot.label(isSinhala: false)} Check-in'}',
        scoreText: saved.isCompleted && saved.totalScore != null
            ? '${saved.totalScore} / 6'
            : '${saved.answeredCount} / 3',
        isElder: auth.isElder,
      );
      unawaited(_loadSummary(silent: true));
    } on LonelinessAssessmentException catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _statusIsError = true;
        _statusMessage = e.isDuplicate
            ? (isSi
                  ? 'අද ${_selectedSlot.label(isSinhala: true)} සඳහා පරීක්ෂාව දැනටමත් සම්පූර්ණ කර ඇත.'
                  : 'Today’s ${_selectedSlot.label(isSinhala: false)} check-in is already completed.')
            : e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _statusIsError = true;
        _statusMessage = isSi
            ? 'තොරතුරු සුරැකීමේදී ගැටලුවක් ඇතිවිය. කරුණාකර නැවත උත්සාහ කරන්න.'
            : 'Unable to save right now. Please try again.';
      });
    }
  }

  Future<void> _submitFormalUcla3({required bool isSi}) async {
    final resId = await _resolveResidentIdAsync();
    if (resId == null) {
      if (!mounted) return;
      setState(() {
        _statusIsError = true;
        _statusMessage = isSi
            ? 'නේවාසික ගිණුම හඳුනාගත නොහැකි විය. කරුණාකර වැඩිහිටි ගිණුමකින් නැවත පිවිසෙන්න.'
            : 'Resident profile not found. Please sign in with an elder account or open a resident profile.';
      });
      return;
    }

    final latestUcla = _summary?.latestFormalUcla3;
    final isUclaDue = _summary?.ucla3Due ?? true;
    if (latestUcla != null && latestUcla.isCompleted && !isUclaDue) {
      final nextDate = _summary?.nextRecommendedUcla3Date ?? '';
      setState(() {
        _statusIsError = true;
        _statusMessage = isSi
            ? 'ඔබ මෙම සතියට අදාළ UCLA-3 ඇගයීම දැනටමත් සම්පූර්ණ කර ඇත. ඔබට නැවත සම්පූර්ණ කළ හැක්කේ $nextDate දින සිටය.'
            : 'You have already completed this week’s UCLA-3 assessment. You can complete it again starting on $nextDate.';
      });
      return;
    }

    final q1 = _ucla3Answers['UCLA3_Q1'];
    final q2 = _ucla3Answers['UCLA3_Q2'];
    final q3 = _ucla3Answers['UCLA3_Q3'];

    if (q1 == null || q2 == null || q3 == null) {
      setState(() {
        _statusIsError = true;
        _statusMessage = isSi
            ? 'UCLA-3 ලකුණු ගණනය කිරීම සඳහා ප්‍රශ්න 3ටම පිළිතුරු ලබා දිය යුතුය.'
            : 'All 3 UCLA-3 questions must be answered to compute a valid score (Pending / Incomplete).';
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _statusMessage = null;
      _statusIsError = false;
    });

    try {
      final auth = ref.read(authProvider).state;
      final saved = await LonelinessAssessmentService.submitFormalUcla3(
        residentId: resId,
        q1LackCompanionship: q1,
        q2FeelLeftOut: q2,
        q3FeelIsolated: q3,
        languageCode: isSi ? 'si' : 'en',
        token: auth.token,
      );
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _statusIsError = false;
        _applySavedUcla3Locally(resId, saved);
        _ucla3Answers['UCLA3_Q1'] = null;
        _ucla3Answers['UCLA3_Q2'] = null;
        _ucla3Answers['UCLA3_Q3'] = null;
        _statusMessage = isSi
            ? 'UCLA-3 තනිකම ඇගයීම සාර්ථකව සුරැකිණි! (ලකුණු: ${saved.rawScore}/9)'
            : 'UCLA-3 Loneliness Assessment saved! (Raw score: ${saved.rawScore}/9)';
      });
      await _showCompletionSuccessDialog(
        isSi: isSi,
        isCompleted: true,
        badgeLabel: isSi ? 'සාර්ථකව සුරැකිණි ✓' : 'Successfully Saved ✓',
        title: isSi
            ? 'UCLA-3 ඇගයීම සම්පූර්ණයි!'
            : 'Assessment Completed!',
        subtitle: isSi
            ? 'ඔබගේ විධිමත් UCLA-3 තනිකම ඇගයීම සාර්ථකව සටහන් කරගන්නා ලදී. ඔබගේ කාලයට ස්තුතියි!'
            : 'Your Formal UCLA-3 Loneliness Assessment has been recorded successfully. Thank you for taking a moment for yourself!',
        summaryLabel: isSi
            ? 'UCLA-3 තනිකම ඇගයීම'
            : 'Formal UCLA-3 Assessment',
        scoreText: '${saved.rawScore ?? 0} / 9',
        isElder: auth.isElder,
      );
      unawaited(_loadSummary(silent: true));
    } on LonelinessAssessmentException catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _statusIsError = true;
        _statusMessage = e.isDuplicate
            ? (isSi
                  ? 'අද දින සඳහා UCLA-3 ඇගයීම දැනටමත් සම්පූර්ණ කර ඇත.'
                  : 'A Formal UCLA-3 assessment has already been completed today.')
            : e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _statusIsError = true;
        _statusMessage = isSi
            ? 'තොරතුරු සුරැකීමේදී ගැටලුවක් ඇතිවිය. කරුණාකර නැවත උත්සාහ කරන්න.'
            : 'Unable to save right now. Please try again.';
      });
    }
  }

  Future<void> _showCompletionSuccessDialog({
    required bool isSi,
    required bool isCompleted,
    required String badgeLabel,
    required String title,
    required String subtitle,
    required String summaryLabel,
    required String scoreText,
    required bool isElder,
  }) async {
    if (!mounted) return;
    final bool reduceMotion = MediaQuery.disableAnimationsOf(context);
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierColor: AppColors.navy.withValues(alpha: 0.44),
      builder: (dialogCtx) {
        return Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 24,
          ),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: reduceMotion ? 1.0 : 0.88, end: 1.0),
            duration: Duration(milliseconds: reduceMotion ? 0 : 280),
            curve: Curves.easeOutBack,
            builder: (ctx, scale, child) => Transform.scale(
              scale: scale,
              child: child,
            ),
            child: _CompletionSuccessDialog(
              isSi: isSi,
              isCompleted: isCompleted,
              badgeLabel: badgeLabel,
              title: title,
              subtitle: subtitle,
              summaryLabel: summaryLabel,
              scoreText: scoreText,
              reduceMotion: reduceMotion,
              onClose: () => Navigator.of(dialogCtx).pop(),
              onGoHome: isElder
                  ? () {
                      Navigator.of(dialogCtx).pop();
                      if (mounted) {
                        context.go('/dashboard/elder-home');
                      }
                    }
                  : null,
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isSi = ref.watch(languageProvider).isSinhala;
    final bool reduceMotion = MediaQuery.disableAnimationsOf(context);
    final auth = ref.watch(authProvider).state;

    final resolvedId = widget.residentId ?? auth.residentId;
    if (resolvedId != null &&
        resolvedId > 0 &&
        resolvedId != _lastLoadedResidentId) {
      _lastLoadedResidentId = resolvedId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _loadSummary(silent: _summary != null);
        }
      });
    }

    return Scaffold(
      backgroundColor: _LonelinessPalette.pageBg,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, viewport) {
            final bool isCompact = viewport.maxWidth < 760;
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1520),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // 1. Premium Editorial Welcome Hero Banner
                      _WelcomeHeroBanner(
                        isSi: isSi,
                        isCompact: isCompact,
                        reduceMotion: reduceMotion,
                        onBack: () {
                          if (auth.isElder) {
                            context.go('/dashboard/elder-home');
                          } else {
                            context.go('/dashboard/emotional');
                          }
                        },
                      ),
                      const SizedBox(height: 22),

                      // 2. Premium Two-Card Assessment Mode Selector
                      _buildModeSelector(isSi: isSi, isCompact: isCompact),

                      if (_statusMessage != null) ...[
                        const SizedBox(height: 16),
                        _buildStatusBanner(_statusMessage!, _statusIsError),
                      ],
                      const SizedBox(height: 22),

                      // 3. Smooth Animated Mode Body
                      AnimatedSwitcher(
                        duration: Duration(
                          milliseconds: reduceMotion ? 0 : 280,
                        ),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        child: _isLoading
                            ? _buildLoadingState(isSi)
                            : _selectedTab == 0
                            ? KeyedSubtree(
                                key: const ValueKey('tab_daily'),
                                child: _buildDailyCheckInSection(
                                  isSi,
                                  isCompact: isCompact,
                                  reduceMotion: reduceMotion,
                                ),
                              )
                            : KeyedSubtree(
                                key: const ValueKey('tab_ucla3'),
                                child: _buildFormalUcla3Section(
                                  isSi,
                                  isCompact: isCompact,
                                  reduceMotion: reduceMotion,
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildModeSelector({required bool isSi, required bool isCompact}) {
    final card1 = _AssessmentModeCard(
      selected: _selectedTab == 0,
      icon: LucideIcons.sunMedium,
      title: isSi ? 'දෛනික තනිකම පරීක්ෂාව' : 'Daily Loneliness Check-in',
      description: isSi
          ? 'දවස පුරා ඔබට දැනෙන හැඟීම් සරලව සටහන් කරන්න.'
          : 'Check in with your feelings throughout the day.',
      badges: isSi
          ? const ['උදෑසන', 'දහවල්', 'රාත්‍රී']
          : const ['Morning', 'Afternoon', 'Night'],
      onTap: () => setState(() {
        _selectedTab = 0;
        _statusMessage = null;
      }),
    );

    final card2 = _AssessmentModeCard(
      selected: _selectedTab == 1,
      icon: LucideIcons.clipboardCheck,
      title: isSi ? 'UCLA-3 තනිකම ඇගයීම' : 'UCLA-3 Loneliness Assessment',
      description: isSi
          ? 'තනිකම නිවැරදිව තේරුම් ගැනීමට කෙටි විධිමත් ඇගයීමක්.'
          : 'A short structured assessment to understand loneliness.',
      badges: isSi
          ? const ['ප්‍රශ්න 3යි', 'කාලාන්තර ඇගයීම']
          : const ['3 questions', 'Periodic assessment'],
      onTap: () => setState(() {
        _selectedTab = 1;
        _statusMessage = null;
      }),
    );

    if (isCompact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [card1, const SizedBox(height: 12), card2],
      );
    }

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: card1),
          const SizedBox(width: 16),
          Expanded(child: card2),
        ],
      ),
    );
  }

  Widget _buildLoadingState(bool isSi) {
    return Container(
      key: const ValueKey('loading_state'),
      padding: const EdgeInsets.symmetric(vertical: 54, horizontal: 24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _LonelinessPalette.cardBorder),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 36,
            height: 36,
            child: CircularProgressIndicator(
              strokeWidth: 3,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            isSi
                ? 'ඔබගේ සුවතා තොරතුරු සූදානම් කරමින්...'
                : 'Preparing your wellness check-in...',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppColors.muted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusBanner(String message, bool isError) {
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
        decoration: BoxDecoration(
          color: isError
              ? const Color(0xFFFEF2F2)
              : _LonelinessPalette.completedBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isError
                ? const Color(0xFFFECACA)
                : _LonelinessPalette.completedBorder,
            width: 1.3,
          ),
        ),
        child: Row(
          children: [
            Icon(
              isError ? LucideIcons.alertCircle : LucideIcons.checkCircle2,
              color: isError
                  ? const Color(0xFFDC2626)
                  : _LonelinessPalette.completedText,
              size: 22,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: isError
                      ? const Color(0xFF991B1B)
                      : _LonelinessPalette.completedText,
                  height: 1.35,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDailyCheckInSection(
    bool isSi, {
    required bool isCompact,
    required bool reduceMotion,
  }) {
    final slotQuestions = LonelinessAssessmentService.questionsForSlot(
      _selectedSlot,
    );
    final todayRecord = _summary?.todayCheckIns[_selectedSlot];
    final alreadyDone = todayRecord != null && todayRecord.isCompleted;
    final selectedAvailability = _availabilityFor(_selectedSlot);
    final currentSlot = _currentTimeSlot;
    final currentDone =
        _summary?.todayCheckIns[currentSlot]?.isCompleted ?? false;
    final missedSlots = _missedEarlierSlots();
    final showReminder =
        !currentDone || (missedSlots.isNotEmpty && !_missedOnlyBannerDismissed);
    final answeredCount = slotQuestions
        .where((q) => _dailyAnswers[q.id] != null)
        .length;

    final slotCards = [
      _TimeSlotCard(
        slot: LonelinessTimeSlot.morning,
        imageAsset: 'assets/images/loneliness_morning.jpg',
        title: isSi ? 'උදෑසන' : 'Morning',
        subtitle: isSi ? 'ඔබේ දවස සතුටින් අරඹන්න' : 'Start your day',
        timeRange: isSi ? 'ප.ව. 12:00ට පෙර' : 'Before 12:00 PM',
        isSelected: _selectedSlot == LonelinessTimeSlot.morning,
        availability: _availabilityFor(LonelinessTimeSlot.morning),
        isSi: isSi,
        onTap: () => setState(() {
          _selectedSlot = LonelinessTimeSlot.morning;
          _statusMessage = null;
          _prefillSlotAnswersIfIncomplete();
        }),
      ),
      _TimeSlotCard(
        slot: LonelinessTimeSlot.afternoon,
        imageAsset: 'assets/images/loneliness_afternoon.jpg',
        title: isSi ? 'දහවල්' : 'Afternoon',
        subtitle: isSi ? 'ඔබේ දවස කෙසේ ගෙවෙනවාද?' : 'How is your day going?',
        timeRange: isSi ? 'ප.ව. 12:00 – ප.ව. 5:00' : '12:00 PM – 5:00 PM',
        isSelected: _selectedSlot == LonelinessTimeSlot.afternoon,
        availability: _availabilityFor(LonelinessTimeSlot.afternoon),
        isSi: isSi,
        onTap: () => setState(() {
          _selectedSlot = LonelinessTimeSlot.afternoon;
          _statusMessage = null;
          _prefillSlotAnswersIfIncomplete();
        }),
      ),
      _TimeSlotCard(
        slot: LonelinessTimeSlot.night,
        imageAsset: 'assets/images/loneliness_night.jpg',
        title: isSi ? 'රාත්‍රී' : 'Night',
        subtitle: isSi ? 'ඔබේ දවස ආපසු හැරී බලන්න' : 'Reflect on your day',
        timeRange: isSi ? 'ප.ව. 5:00 – රාත්‍රී 12:00' : '5:00 PM – 12:00 AM',
        isSelected: _selectedSlot == LonelinessTimeSlot.night,
        availability: _availabilityFor(LonelinessTimeSlot.night),
        isSi: isSi,
        onTap: () => setState(() {
          _selectedSlot = LonelinessTimeSlot.night;
          _statusMessage = null;
          _prefillSlotAnswersIfIncomplete();
        }),
      ),
    ];

    final Color progressPillBg;
    final Color progressPillBorder;
    final Color progressPillText;
    final String progressPillLabel;
    switch (selectedAvailability) {
      case _SlotAvailability.completed:
        progressPillBg = _LonelinessPalette.completedBg;
        progressPillBorder = _LonelinessPalette.completedBorder;
        progressPillText = _LonelinessPalette.completedText;
        progressPillLabel = isSi
            ? 'සම්පූර්ණයි (${slotQuestions.length}/${slotQuestions.length})'
            : 'Completed (${slotQuestions.length}/${slotQuestions.length})';
      case _SlotAvailability.active:
        progressPillBg = _LonelinessPalette.softLavender;
        progressPillBorder = _LonelinessPalette.cardBorder;
        progressPillText = AppColors.primary;
        progressPillLabel = isSi
            ? 'පිළිතුරු $answeredCount / ${slotQuestions.length}'
            : 'Answered $answeredCount of ${slotQuestions.length}';
      case _SlotAvailability.missed:
        progressPillBg = _LonelinessPalette.pendingBg;
        progressPillBorder = _LonelinessPalette.pendingBorder;
        progressPillText = _LonelinessPalette.pendingText;
        progressPillLabel = isSi ? 'වේලාව අවසන් (මගහැරුණි)' : 'Time Window Closed';
      case _SlotAvailability.upcoming:
        progressPillBg = const Color(0xFFF1F5F9);
        progressPillBorder = const Color(0xFFCBD5E1);
        progressPillText = const Color(0xFF475569);
        progressPillLabel = isSi ? 'තවම විවෘත නැත' : 'Opens Later Today';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showReminder) ...[
          _DailyReminderBanner(
            currentSlot: currentSlot,
            currentDone: currentDone,
            missedSlots: missedSlots,
            selectedSlot: _selectedSlot,
            currentTimeWindowLabel: _slotTimeWindowLabel(
              currentSlot,
              isSi: isSi,
            ),
            isSi: isSi,
            reduceMotion: reduceMotion,
            onJumpToActive: () => setState(() {
              _selectedSlot = currentSlot;
              _statusMessage = null;
              _prefillSlotAnswersIfIncomplete();
            }),
            onDismiss: currentDone
                ? () => setState(() => _missedOnlyBannerDismissed = true)
                : null,
          ),
          const SizedBox(height: 16),
        ],

        // Time Slot Selection Row / Stack
        if (isCompact)
          Column(
            children: [
              slotCards[0],
              const SizedBox(height: 12),
              slotCards[1],
              const SizedBox(height: 12),
              slotCards[2],
            ],
          )
        else
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: slotCards[0]),
                const SizedBox(width: 16),
                Expanded(child: slotCards[1]),
                const SizedBox(width: 16),
                Expanded(child: slotCards[2]),
              ],
            ),
          ),
        const SizedBox(height: 20),

        // Modern Progress Card
        Container(
          padding: EdgeInsets.all(isCompact ? 16 : 20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _LonelinessPalette.cardBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _selectedSlot.emoji,
                        style: const TextStyle(fontSize: 20),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        isSi
                            ? '${_selectedSlot.label(isSinhala: true)} පරීක්ෂාව'
                            : '${_selectedSlot.label(isSinhala: false)} Check-in',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: AppColors.navy,
                        ),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: progressPillBg,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: progressPillBorder),
                    ),
                    child: Text(
                      progressPillLabel,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: progressPillText,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TweenAnimationBuilder<double>(
                tween: Tween<double>(
                  end: alreadyDone
                      ? 1.0
                      : (selectedAvailability == _SlotAvailability.active
                            ? (answeredCount / slotQuestions.length)
                            : 0.0),
                ),
                duration: Duration(milliseconds: reduceMotion ? 0 : 280),
                curve: Curves.easeOutCubic,
                builder: (context, value, _) {
                  return ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: value,
                      minHeight: 10,
                      color: alreadyDone
                          ? _LonelinessPalette.sageDeep
                          : AppColors.primary,
                      backgroundColor: _LonelinessPalette.softLavender,
                    ),
                  );
                },
              ),
              const SizedBox(height: 10),
              Text(
                isSi
                    ? 'සටහන: මෙය CAREVORA දෛනික තනිකම පරීක්ෂාවයි (විධිමත් UCLA-3 ඇගයීමෙන් වෙන්ව සටහන් වේ).'
                    : 'Note: Proposed CAREVORA Daily Loneliness Check-in — tracked separately from the formal UCLA-3 scale.',
                style: const TextStyle(
                  fontSize: 13.5,
                  color: AppColors.muted,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // Completed Success Panel OR Locked/Missed Panel OR Active Questions + Save CTA
        AnimatedSwitcher(
          duration: Duration(milliseconds: reduceMotion ? 0 : 260),
          child: alreadyDone
              ? _buildDailyCompletedPanel(
                  record: todayRecord,
                  isSi: isSi,
                  reduceMotion: reduceMotion,
                )
              : selectedAvailability != _SlotAvailability.active
              ? _buildDailyLockedPanel(
                  slot: _selectedSlot,
                  availability: selectedAvailability,
                  currentSlot: currentSlot,
                  currentDone: currentDone,
                  isSi: isSi,
                  reduceMotion: reduceMotion,
                )
              : _buildUnifiedDailyQuestionsCard(
                  slotQuestions: slotQuestions,
                  answeredCount: answeredCount,
                  isSi: isSi,
                  isCompact: isCompact,
                  reduceMotion: reduceMotion,
                ),
        ),
      ],
    );
  }

  Widget _buildDailyLockedPanel({
    required LonelinessTimeSlot slot,
    required _SlotAvailability availability,
    required LonelinessTimeSlot currentSlot,
    required bool currentDone,
    required bool isSi,
    required bool reduceMotion,
  }) {
    final bool isMissed = availability == _SlotAvailability.missed;
    final slotName = slot.label(isSinhala: isSi);
    final timeWindow = _slotTimeWindowLabel(slot, isSi: isSi);
    final currentSlotName = currentSlot.label(isSinhala: isSi);

    final Color bgTint = _LonelinessPalette.softLavender;
    final Color borderColor = _LonelinessPalette.sageBorder;
    final Color accentColor = isMissed
        ? _LonelinessPalette.primaryDeep
        : AppColors.primary;

    return _AnimatedPerimeterBorderCard(
      key: ValueKey('daily_locked_${slot.apiValue}_${availability.name}'),
      reduceMotion: reduceMotion,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 24),
        child: LayoutBuilder(
        builder: (context, constraints) {
          final isCompact = constraints.maxWidth < 640;

          final infoContent = Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (isMissed)
                _AnimatedRingingBellBadge(
                  size: 58,
                  iconSize: 28,
                  reduceMotion: reduceMotion,
                )
              else
                Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    color: bgTint,
                    shape: BoxShape.circle,
                    border: Border.all(color: borderColor, width: 1.8),
                  ),
                  child: Icon(
                    LucideIcons.lock,
                    size: 28,
                    color: accentColor,
                  ),
                ),
              const SizedBox(width: 18),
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
                        color: bgTint,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: borderColor),
                      ),
                      child: Text(
                        isMissed
                            ? (isSi
                                  ? 'වේලාව අවසන් • මතක් කිරීම'
                                  : 'Window Closed • Reminder')
                            : (isSi
                                  ? 'කාල සීමා අගුළු දමා ඇත'
                                  : 'Time-Window Locked'),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: accentColor,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      isMissed
                          ? (isSi
                                ? 'අද $slotName පරීක්ෂාවේ වේලාව අවසන් වී ඇත'
                                : 'Today’s $slotName Check-in Window Has Closed')
                          : (isSi
                                ? '$slotName පරීක්ෂාව තවම විවෘත නැත'
                                : '$slotName Check-in Is Not Open Yet'),
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: AppColors.navy,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      isMissed
                          ? (isSi
                                ? '$slotName පරීක්ෂාව සම්පූර්ණ කළ හැක්කේ $timeWindow පමණි. අද එය මගහැරී ඇති බැවින් කරුණාකර හෙට $slotName වරුවේදී අමතක නොකර සම්පූර්ණ කරන්න.'
                                : '$slotName check-in can only be completed during $timeWindow. Since it was missed today, please remember to complete it tomorrow during $slotName.')
                          : (isSi
                                ? '$slotName පරීක්ෂාව සම්පූර්ණ කළ හැක්කේ $timeWindow පමණි. එම වේලාව පැමිණි විට මෙය ස්වයංක්‍රීයව විවෘත වනු ඇත.'
                                : '$slotName check-in is only available during $timeWindow. It will unlock automatically when that time begins.'),
                      style: const TextStyle(
                        fontSize: 14.5,
                        color: AppColors.body,
                        height: 1.48,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );

          final actionButton = ElevatedButton.icon(
            onPressed: () => setState(() {
              _selectedSlot = currentSlot;
              _statusMessage = null;
              _prefillSlotAnswersIfIncomplete();
            }),
            icon: Icon(
              currentDone ? LucideIcons.checkCircle2 : LucideIcons.arrowRight,
              size: 18,
            ),
            label: Text(
              currentDone
                  ? (isSi
                        ? 'අද $currentSlotName වාර්තාව බලන්න'
                        : 'View Today’s $currentSlotName Status')
                  : (isSi
                        ? 'දැන් $currentSlotName පරීක්ෂාව කරන්න'
                        : 'Do Active $currentSlotName Check-in'),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          );

          if (isCompact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [infoContent, const SizedBox(height: 16), actionButton],
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: infoContent),
              const SizedBox(width: 20),
              actionButton,
            ],
          );
        },
        ),
      ),
    );
  }

  Widget _buildDailyCompletedPanel({
    required DailyLonelinessCheckInRecord record,
    required bool isSi,
    required bool reduceMotion,
  }) {
    final score = record.totalScore ?? 0;
    return _AnimatedDailyCompletedCard(
      key: ValueKey('daily_done_${_selectedSlot.apiValue}'),
      slotLabel: _selectedSlot.label(isSinhala: isSi),
      score: score,
      isSi: isSi,
      reduceMotion: reduceMotion,
    );
  }

  Widget _buildUnifiedDailyQuestionsCard({
    required List<DailyLonelinessQuestion> slotQuestions,
    required int answeredCount,
    required bool isSi,
    required bool isCompact,
    required bool reduceMotion,
  }) {
    final bool allAnswered = answeredCount == slotQuestions.length;
    final int remaining = (slotQuestions.length - answeredCount).clamp(
      0,
      slotQuestions.length,
    );

    return Container(
      key: ValueKey('daily_form_${_selectedSlot.apiValue}'),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: allAnswered
              ? _LonelinessPalette.completedBorder
              : _LonelinessPalette.cardBorder,
          width: allAnswered ? 1.3 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.035),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.04),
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
            // Card Header Strip
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: isCompact ? 18 : 26,
                vertical: isCompact ? 16 : 18,
              ),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [AppColors.lavenderBg, Colors.white],
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                ),
                border: Border(
                  bottom: BorderSide(color: Color(0xFFECE8F7), width: 1.0),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _LonelinessPalette.sageBorder),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primary.withValues(alpha: 0.08),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: const Icon(
                      LucideIcons.heartHandshake,
                      size: 20,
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
                              ? 'ඔබගේ හැඟීම් පහසුවෙන් සටහන් කරන්න'
                              : 'Share How You Feel',
                          style: const TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.navy,
                            letterSpacing: -0.2,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isSi
                              ? 'පහත ප්‍රශ්න ${slotQuestions.length} ට ඔබට වඩාත්ම ගැළපෙන පිළිතුර තෝරන්න'
                              : 'Tap the option that best matches your feeling for each question',
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.body,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  AnimatedContainer(
                    duration: Duration(milliseconds: reduceMotion ? 0 : 220),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: allAnswered
                          ? _LonelinessPalette.completedBg
                          : Colors.white,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: allAnswered
                            ? _LonelinessPalette.completedBorder
                            : _LonelinessPalette.sageBorder,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          allAnswered
                              ? LucideIcons.checkCircle2
                              : LucideIcons.sparkles,
                          size: 14,
                          color: allAnswered
                              ? _LonelinessPalette.completedText
                              : AppColors.primary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '$answeredCount / ${slotQuestions.length}',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: allAnswered
                                ? _LonelinessPalette.completedText
                                : AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // All 3 Questions cleanly arranged inside the unified card
            for (int i = 0; i < slotQuestions.length; i++) ...[
              if (i > 0)
                const Divider(
                  height: 1,
                  thickness: 1,
                  color: Color(0xFFF1EEF9),
                ),
              _buildDailyQuestionRow(
                index: i + 1,
                question: slotQuestions[i],
                isSi: isSi,
                isCompact: isCompact,
                reduceMotion: reduceMotion,
              ),
            ],

            // Clean Footer Action Bar with Save CTA
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: isCompact ? 18 : 26,
                vertical: isCompact ? 16 : 18,
              ),
              decoration: const BoxDecoration(
                color: Color(0xFFFAF9FD),
                border: Border(
                  top: BorderSide(color: Color(0xFFECE8F7), width: 1.0),
                ),
              ),
              child: isCompact
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              allAnswered
                                  ? LucideIcons.checkCircle2
                                  : LucideIcons.clock,
                              size: 16,
                              color: allAnswered
                                  ? _LonelinessPalette.completedText
                                  : AppColors.primary,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                allAnswered
                                    ? (isSi
                                          ? 'ප්‍රශ්න ${slotQuestions.length}ටම පිළිතුරු සූදානම්!'
                                          : 'All ${slotQuestions.length} questions answered!')
                                    : (isSi
                                          ? 'සම්පූර්ණ ලකුණු සඳහා තවත් ප්‍රශ්න $remaining කට පිළිතුරු දෙන්න'
                                          : '$remaining more question${remaining == 1 ? '' : 's'} left for a complete check-in'),
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: allAnswered
                                      ? _LonelinessPalette.completedText
                                      : AppColors.body,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        _buildPrimarySubmitButton(
                          isSubmitting: _isSubmitting,
                          icon: LucideIcons.checkCircle2,
                          label: isSi
                              ? '${_selectedSlot.label(isSinhala: true)} පරීක්ෂාව සුරකින්න'
                              : 'Save ${_selectedSlot.label(isSinhala: false)} Check-in',
                          onPressed: () => _submitDailyCheckIn(isSi: isSi),
                        ),
                      ],
                    )
                  : Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: allAnswered
                                ? _LonelinessPalette.completedIconBg
                                : AppColors.lavenderBg,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            allAnswered
                                ? LucideIcons.checkCircle2
                                : LucideIcons.clock,
                            size: 17,
                            color: allAnswered
                                ? _LonelinessPalette.completedText
                                : AppColors.primary,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            allAnswered
                                ? (isSi
                                      ? 'ප්‍රශ්න ${slotQuestions.length}ටම පිළිතුරු සූදානම් — දැන් සුරැකිය හැකිය!'
                                      : 'All ${slotQuestions.length} questions answered — ready to save!')
                                : (isSi
                                      ? 'සම්පූර්ණ ලකුණු සඳහා තවත් ප්‍රශ්න $remaining කට පිළිතුරු දෙන්න'
                                      : '$remaining more question${remaining == 1 ? '' : 's'} remaining for a complete check-in'),
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: allAnswered
                                  ? _LonelinessPalette.completedText
                                  : AppColors.body,
                            ),
                          ),
                        ),
                        const SizedBox(width: 20),
                        ConstrainedBox(
                          constraints: const BoxConstraints(minWidth: 260),
                          child: _buildPrimarySubmitButton(
                            isSubmitting: _isSubmitting,
                            icon: LucideIcons.checkCircle2,
                            label: isSi
                                ? '${_selectedSlot.label(isSinhala: true)} පරීක්ෂාව සුරකින්න'
                                : 'Save ${_selectedSlot.label(isSinhala: false)} Check-in',
                            onPressed: () => _submitDailyCheckIn(isSi: isSi),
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

  Widget _buildDailyQuestionRow({
    required int index,
    required DailyLonelinessQuestion question,
    required bool isSi,
    required bool isCompact,
    required bool reduceMotion,
  }) {
    final selected = _dailyAnswers[question.id];
    final bool isAnswered = selected != null;

    final optionButtons = DailyLonelinessOption.values.map((opt) {
      return _QuestionOptionButton(
        label: opt.label(isSinhala: isSi),
        selected: selected == opt,
        onTap: () => setState(() => _dailyAnswers[question.id] = opt),
      );
    }).toList();

    return AnimatedContainer(
      duration: Duration(milliseconds: reduceMotion ? 0 : 220),
      curve: Curves.easeOutCubic,
      padding: EdgeInsets.symmetric(
        horizontal: isCompact ? 18 : 26,
        vertical: isCompact ? 18 : 22,
      ),
      color: isAnswered
          ? AppColors.lavenderBg.withValues(alpha: 0.30)
          : Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: Duration(milliseconds: reduceMotion ? 0 : 220),
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: isAnswered
                      ? _LonelinessPalette.completedIconBg
                      : AppColors.lavenderBg,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isAnswered
                        ? _LonelinessPalette.completedBorder
                        : _LonelinessPalette.sageBorder,
                    width: 1.4,
                  ),
                ),
                alignment: Alignment.center,
                child: isAnswered
                    ? const Icon(
                        LucideIcons.check,
                        size: 18,
                        color: _LonelinessPalette.completedText,
                      )
                    : Text(
                        '0$index',
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primary,
                        ),
                      ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  question.text(isSinhala: isSi),
                  style: TextStyle(
                    fontSize: isCompact ? 17.5 : 19,
                    fontWeight: FontWeight.w700,
                    color: AppColors.navy,
                    height: 1.38,
                    letterSpacing: -0.15,
                  ),
                ),
              ),
              if (isAnswered && !isCompact) ...[
                const SizedBox(width: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _LonelinessPalette.completedBg,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: _LonelinessPalette.completedBorder,
                    ),
                  ),
                  child: Text(
                    isSi ? 'තෝරාගත්තා ✓' : 'Selected ✓',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: _LonelinessPalette.completedText,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 15),
          Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: _LonelinessPalette.softPillTrack,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFECE8F7)),
            ),
            child: isCompact
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      optionButtons[0],
                      const SizedBox(height: 8),
                      optionButtons[1],
                      const SizedBox(height: 8),
                      optionButtons[2],
                    ],
                  )
                : Row(
                    children: [
                      Expanded(child: optionButtons[0]),
                      const SizedBox(width: 8),
                      Expanded(child: optionButtons[1]),
                      const SizedBox(width: 8),
                      Expanded(child: optionButtons[2]),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormalUcla3Section(
    bool isSi, {
    required bool isCompact,
    required bool reduceMotion,
  }) {
    final latest = _summary?.latestFormalUcla3;
    final freq = _summary?.ucla3FrequencyDays ?? 7;
    final nextDate = _summary?.nextRecommendedUcla3Date;
    final isDue = _summary?.ucla3Due ?? true;
    final answered = _ucla3Answers.values.where((v) => v != null).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Dedicated Formal Assessment Introduction Card
        Container(
          padding: EdgeInsets.all(isCompact ? 18 : 24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: _LonelinessPalette.cardBorder),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.04),
                blurRadius: 16,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: _LonelinessPalette.softLavender,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      isSi ? 'UCLA-3 තනිකම ඇගයීම • Hughes et al. (2004)' : 'UCLA-3 Loneliness Assessment • Hughes et al. (2004)',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: isDue
                          ? _LonelinessPalette.pendingBg
                          : _LonelinessPalette.completedBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isDue
                            ? _LonelinessPalette.pendingBorder
                            : _LonelinessPalette.completedBorder,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isDue ? LucideIcons.clock : LucideIcons.checkCircle2,
                          size: 14,
                          color: isDue
                              ? _LonelinessPalette.pendingText
                              : _LonelinessPalette.completedText,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          isDue
                              ? (isSi
                                    ? 'සෑම දින $freq කට වරක් • දැන් සම්පූර්ණ කළ හැකිය'
                                    : 'Every $freq days • Due now')
                              : (isSi
                                    ? 'නියමිත දිනය: $nextDate'
                                    : 'Not due • Next scheduled: $nextDate'),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: isDue
                                ? _LonelinessPalette.pendingText
                                : _LonelinessPalette.completedText,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                isSi
                    ? LonelinessAssessmentService.ucla3LeadInSi
                    : LonelinessAssessmentService.ucla3LeadInEn,
                style: const TextStyle(
                  fontSize: 16.5,
                  color: AppColors.navy,
                  fontWeight: FontWeight.w600,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                isSi
                    ? 'විද්‍යාත්මක සටහන: මෙය වෛද්‍ය රෝග විනිශ්චයක් නොවන ඇගයීම් දර්ශකයකි. සිංහල පරිවර්තනය සායනිකව තහවුරු කිරීමට පෙර නිල පරිවර්තන/පසු-පරිවර්තන පරීක්ෂණ අවශ්‍ය වේ.'
                    : 'Scientific Note: This is an assessment indicator, not a medical diagnosis. Original English wording follows Hughes et al. (2004) (Hardly ever = 1, Some of the time = 2, Often = 3; Total 3–9). Sinhala text is a working translation pending formal validation.',
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.muted,
                  height: 1.4,
                ),
              ),
              if (latest != null && latest.isCompleted) ...[
                const SizedBox(height: 16),
                _Ucla3SummaryCard(latest: latest, isSi: isSi),
              ],
            ],
          ),
        ),
        const SizedBox(height: 18),

        // If completed for this cycle and not yet due, lock questions until nextDate
        if (latest != null && latest.isCompleted && !isDue)
          _AnimatedUcla3CompletedCard(
            latest: latest,
            nextDate:
                (nextDate != null && nextDate.isNotEmpty)
                    ? nextDate
                    : LonelinessAssessmentService.dateKeyFor(
                        (DateTime.tryParse(latest.assessedDate) ??
                                DateTime.now())
                            .add(Duration(days: freq)),
                      ),
            frequencyDays: freq,
            isSi: isSi,
            reduceMotion: reduceMotion,
          )
        else ...[
          // 3-Step Visual Progress Indicator
          _StepProgressIndicator(
            answeredCount: answered,
            q1Done: _ucla3Answers['UCLA3_Q1'] != null,
            q2Done: _ucla3Answers['UCLA3_Q2'] != null,
            q3Done: _ucla3Answers['UCLA3_Q3'] != null,
            isSi: isSi,
            reduceMotion: reduceMotion,
          ),
          const SizedBox(height: 18),

          // 3 Formal UCLA-3 Question Cards
          for (
            int i = 0;
            i < LonelinessAssessmentService.ucla3Questions.length;
            i++
          ) ...[
            _buildUcla3QuestionCard(
              index: i + 1,
              question: LonelinessAssessmentService.ucla3Questions[i],
              isSi: isSi,
              isCompact: isCompact,
            ),
            const SizedBox(height: 16),
          ],

          const SizedBox(height: 4),
          _buildPrimarySubmitButton(
            isSubmitting: _isSubmitting,
            icon: LucideIcons.clipboardCheck,
            label: isSi ? 'UCLA-3 ඇගයීම සුරකින්න' : 'Save UCLA-3 Assessment',
            onPressed: () => _submitFormalUcla3(isSi: isSi),
          ),
        ],
      ],
    );
  }

  Widget _buildUcla3QuestionCard({
    required int index,
    required Ucla3Question question,
    required bool isSi,
    required bool isCompact,
  }) {
    final selected = _ucla3Answers[question.id];
    final options = <(int, String, String)>[
      (1, 'Hardly ever', 'කලාතුරකින් හෝ නැත'),
      (2, 'Some of the time', 'සමහර විට'),
      (3, 'Often', 'නිතරම'),
    ];

    final optionButtons = options.map((entry) {
      final val = entry.$1;
      final label = isSi ? entry.$3 : entry.$2;
      return _QuestionOptionButton(
        label: '$label ($val)',
        selected: selected == val,
        onTap: () => setState(() => _ucla3Answers[question.id] = val),
      );
    }).toList();

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      padding: EdgeInsets.all(isCompact ? 18 : 24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: selected != null
              ? AppColors.primary
              : _LonelinessPalette.cardBorder,
          width: selected != null ? 1.8 : 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(
              alpha: selected != null ? 0.09 : 0.04,
            ),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$index. ${question.text(isSinhala: isSi)}',
            style: TextStyle(
              fontSize: isCompact ? 18.5 : 20.5,
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 18),
          if (isCompact)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                optionButtons[0],
                const SizedBox(height: 10),
                optionButtons[1],
                const SizedBox(height: 10),
                optionButtons[2],
              ],
            )
          else
            Row(
              children: [
                Expanded(child: optionButtons[0]),
                const SizedBox(width: 12),
                Expanded(child: optionButtons[1]),
                const SizedBox(width: 12),
                Expanded(child: optionButtons[2]),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildPrimarySubmitButton({
    required bool isSubmitting,
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
  }) {
    return Semantics(
      button: true,
      label: label,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: isSubmitting
                ? [
                    AppColors.primary.withValues(alpha: 0.55),
                    AppColors.primaryDeep.withValues(alpha: 0.55),
                  ]
                : const [AppColors.primary, AppColors.primaryDeep],
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ),
          borderRadius: BorderRadius.circular(999),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.24),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: SizedBox(
          height: 58,
          child: ElevatedButton.icon(
            onPressed: isSubmitting ? null : onPressed,
            icon: isSubmitting
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Colors.white,
                    ),
                  )
                : Icon(icon, size: 22),
            label: Text(
              label,
              style: const TextStyle(
                fontSize: 17.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.15,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.transparent,
              foregroundColor: Colors.white,
              disabledBackgroundColor: Colors.transparent,
              disabledForegroundColor: Colors.white,
              shadowColor: Colors.transparent,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WelcomeHeroBanner extends StatelessWidget {
  final bool isSi;
  final bool isCompact;
  final bool reduceMotion;
  final VoidCallback onBack;

  const _WelcomeHeroBanner({
    required this.isSi,
    required this.isCompact,
    required this.reduceMotion,
    required this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    final textBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: _LonelinessPalette.sageTint,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: _LonelinessPalette.sageBorder),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    LucideIcons.heartHandshake,
                    size: 14,
                    color: _LonelinessPalette.sageDeep,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    isSi
                        ? 'CAREVORA • මානසික සුවතාව'
                        : 'CAREVORA • EMOTIONAL WELLNESS',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: _LonelinessPalette.sageDeep,
                      letterSpacing: 0.4,
                    ),
                  ),
                ],
              ),
            ),
            Semantics(
              button: true,
              label: isSi ? 'ආපසු යන්න' : 'Go back',
              child: OutlinedButton.icon(
                onPressed: onBack,
                icon: const Icon(LucideIcons.arrowLeft, size: 14),
                label: Text(
                  isSi ? 'ආපසු' : 'Back',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  backgroundColor: AppColors.lavenderBg,
                  side: const BorderSide(color: _LonelinessPalette.sageBorder),
                  minimumSize: const Size(0, 32),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          isSi
              ? 'ඔබේ සිතේ සුවතාව අපට වැදගත්'
              : 'Your Emotional Wellbeing Matters',
          style: TextStyle(
            fontSize: isCompact ? 22 : 26,
            fontWeight: FontWeight.w700,
            color: AppColors.navy,
            height: 1.2,
            letterSpacing: -0.4,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          isSi
              ? 'ඔබ වෙනුවෙන් සන්සුන් මොහොතක් වෙන් කරගන්න. අද ඔබට දැනෙන සම්බන්ධතාව සහ සහයෝගය සරලව සටහන් කරන්න.'
              : 'Take a gentle moment for yourself. Let’s understand how connected and supported you feel today.',
          style: const TextStyle(
            fontSize: 14,
            color: AppColors.body,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 11),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.85),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: _LonelinessPalette.sageBorder),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                LucideIcons.sparkles,
                size: 14,
                color: AppColors.primary,
              ),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  isSi
                      ? 'ඔබේ සෑම හැඟීමක්ම වටිනවා. ඔබ කිසිදා තනි නැහැ.'
                      : 'Every feeling matters. You are never alone.',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );

    final heroPhoto = Image.asset(
      'assets/images/loneliness_hero_garden.jpg',
      fit: BoxFit.cover,
      alignment: const Alignment(0.25, -0.15),
      errorBuilder: (_, _, _) => Image.asset(
        'assets/images/social_audit_hero.jpg',
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) =>
            const ColoredBox(color: _LonelinessPalette.softLavender),
      ),
    );

    final banner = Container(
      decoration: BoxDecoration(
        color: AppColors.lavenderBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _LonelinessPalette.sageBorder, width: 1.0),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(15),
        child: isCompact
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [AppColors.primarySoft, AppColors.lavenderBg],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
                    child: textBlock,
                  ),
                  SizedBox(height: 170, child: heroPhoto),
                ],
              )
            : ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 194),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    return Stack(
                      alignment: Alignment.centerLeft,
                      children: [
                        // Clean soft light-purple background on the left side
                        const Positioned.fill(
                          child: IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    AppColors.primarySoft, // #EDE9FE
                                    AppColors.lavenderBg, // #F4F0FF
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        // Right-side editorial photo
                        Positioned(
                          top: 0,
                          bottom: 0,
                          right: 0,
                          left: constraints.maxWidth * 0.38,
                          child: heroPhoto,
                        ),
                        // Smooth light-purple fade into the photo
                        Positioned(
                          top: 0,
                          bottom: 0,
                          right: 0,
                          left: constraints.maxWidth * 0.38,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.centerLeft,
                                end: Alignment.centerRight,
                                colors: [
                                  AppColors.lavenderBg,
                                  AppColors.lavenderBg.withValues(alpha: 0.86),
                                  AppColors.lavenderBg.withValues(alpha: 0.22),
                                  Colors.transparent,
                                ],
                                stops: const [0.0, 0.22, 0.44, 0.62],
                              ),
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 28,
                            vertical: 22,
                          ),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: constraints.maxWidth * 0.52,
                            ),
                            child: textBlock,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
      ),
    );

    if (reduceMotion) return banner;

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) {
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, (1.0 - value) * 12),
            child: child,
          ),
        );
      },
      child: banner,
    );
  }
}

class _AssessmentModeCard extends StatefulWidget {
  final bool selected;
  final IconData icon;
  final String title;
  final String description;
  final List<String> badges;
  final VoidCallback onTap;

  const _AssessmentModeCard({
    required this.selected,
    required this.icon,
    required this.title,
    required this.description,
    required this.badges,
    required this.onTap,
  });

  @override
  State<_AssessmentModeCard> createState() => _AssessmentModeCardState();
}

class _AssessmentModeCardState extends State<_AssessmentModeCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    return Semantics(
      button: true,
      selected: selected,
      label: widget.title,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: BorderRadius.circular(16),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: selected ? null : Colors.white,
                gradient: selected
                    ? const LinearGradient(
                        colors: [AppColors.primary, AppColors.primaryDeep],
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                      )
                    : null,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: selected
                      ? AppColors.primary
                      : (_hovered
                            ? AppColors.primary.withValues(alpha: 0.38)
                            : _LonelinessPalette.cardBorder),
                  width: selected ? 1.5 : 1.0,
                ),
                boxShadow: [
                  BoxShadow(
                    color: (selected || _hovered
                            ? AppColors.primary
                            : Colors.black)
                        .withValues(
                          alpha: selected ? 0.18 : (_hovered ? 0.07 : 0.03),
                        ),
                    blurRadius: selected ? 14 : 8,
                    offset: Offset(0, selected ? 4 : 2),
                  ),
                ],
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: selected
                          ? Colors.white.withValues(alpha: 0.18)
                          : _LonelinessPalette.softLavender,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(
                      widget.icon,
                      size: 19,
                      color: selected ? Colors.white : AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                widget.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                  color: selected
                                      ? Colors.white
                                      : AppColors.navy,
                                ),
                              ),
                            ),
                            if (selected)
                              const Icon(
                                LucideIcons.checkCircle2,
                                size: 17,
                                color: Colors.white,
                              ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.description,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: selected
                                ? Colors.white.withValues(alpha: 0.90)
                                : AppColors.body,
                            height: 1.3,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 5,
                          runSpacing: 4,
                          children: widget.badges.map((b) {
                            return Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2.5,
                              ),
                              decoration: BoxDecoration(
                                color: selected
                                    ? Colors.white.withValues(alpha: 0.16)
                                    : _LonelinessPalette.neutralPillBg,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: selected
                                      ? Colors.white.withValues(alpha: 0.25)
                                      : _LonelinessPalette.cardBorder,
                                ),
                              ),
                              child: Text(
                                b,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: selected
                                      ? Colors.white
                                      : AppColors.navy,
                                ),
                              ),
                            );
                          }).toList(),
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
    );
  }
}

class _TimeSlotCard extends StatefulWidget {
  final LonelinessTimeSlot slot;
  final String imageAsset;
  final String title;
  final String subtitle;
  final String timeRange;
  final bool isSelected;
  final _SlotAvailability availability;
  final bool isSi;
  final VoidCallback onTap;

  const _TimeSlotCard({
    required this.slot,
    required this.imageAsset,
    required this.title,
    required this.subtitle,
    required this.timeRange,
    required this.isSelected,
    required this.availability,
    required this.isSi,
    required this.onTap,
  });

  @override
  State<_TimeSlotCard> createState() => _TimeSlotCardState();
}

class _TimeSlotCardState extends State<_TimeSlotCard> {
  bool _hovered = false;

  IconData _slotIcon() {
    switch (widget.slot) {
      case LonelinessTimeSlot.morning:
        return LucideIcons.sunrise;
      case LonelinessTimeSlot.afternoon:
        return LucideIcons.sun;
      case LonelinessTimeSlot.night:
        return LucideIcons.moonStar;
    }
  }

  @override
  Widget build(BuildContext context) {
    final availability = widget.availability;
    final bool isLocked =
        availability == _SlotAvailability.upcoming ||
        availability == _SlotAvailability.missed;
    final bool isCompleted = availability == _SlotAvailability.completed;
    final bool isActive = availability == _SlotAvailability.active;

    final Color badgeBg;
    final Color badgeBorder;
    final Color badgeFg;
    final IconData badgeIcon;
    final String badgeText;
    final String footerHint;

    switch (availability) {
      case _SlotAvailability.completed:
        badgeBg = _LonelinessPalette.completedBg;
        badgeBorder = _LonelinessPalette.completedBorder;
        badgeFg = _LonelinessPalette.completedText;
        badgeIcon = LucideIcons.checkCircle2;
        badgeText = widget.isSi ? 'සම්පූර්ණයි' : 'Completed';
        footerHint = widget.isSi ? 'අද සම්පූර්ණයි ✓' : 'Completed today ✓';
      case _SlotAvailability.active:
        badgeBg = Colors.white.withValues(alpha: 0.96);
        badgeBorder = AppColors.primary.withValues(alpha: 0.35);
        badgeFg = AppColors.primary;
        badgeIcon = LucideIcons.clock;
        badgeText = widget.isSi ? 'දැන් සූදානම්' : 'Open Now';
        footerHint = widget.isSi ? 'දැන් පිළිතුරු දෙන්න' : 'Ready to answer';
      case _SlotAvailability.missed:
        badgeBg = Colors.white.withValues(alpha: 0.94);
        badgeBorder = _LonelinessPalette.pendingBorder;
        badgeFg = _LonelinessPalette.pendingText;
        badgeIcon = LucideIcons.bellRing;
        badgeText = widget.isSi ? 'මගහැරුණි' : 'Missed';
        footerHint = widget.isSi ? 'වේලාව අවසන්' : 'Window closed';
      case _SlotAvailability.upcoming:
        badgeBg = const Color(0xFFF8FAFC).withValues(alpha: 0.94);
        badgeBorder = const Color(0xFFCBD5E1);
        badgeFg = const Color(0xFF475569);
        badgeIcon = LucideIcons.lock;
        badgeText = widget.isSi ? 'වසා ඇත' : 'Locked';
        footerHint = widget.isSi ? 'තවම විවෘත නැත' : 'Opens later today';
    }

    return Semantics(
      button: true,
      selected: widget.isSelected,
      label: '${widget.title} ${widget.subtitle} $badgeText',
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: BorderRadius.circular(20),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              transform: Matrix4.translationValues(
                0,
                _hovered ? -3.0 : 0.0,
                0,
              ),
              decoration: BoxDecoration(
                color: widget.isSelected
                    ? _LonelinessPalette.softLavender.withValues(alpha: 0.65)
                    : Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: widget.isSelected
                      ? AppColors.primary
                      : (_hovered
                            ? AppColors.primary.withValues(alpha: 0.42)
                            : _LonelinessPalette.cardBorder),
                  width: widget.isSelected ? 2.2 : 1.0,
                ),
                boxShadow: [
                  BoxShadow(
                    color: (widget.isSelected || _hovered
                            ? AppColors.primary
                            : Colors.black)
                        .withValues(
                          alpha: widget.isSelected
                              ? 0.14
                              : (_hovered ? 0.09 : 0.035),
                        ),
                    blurRadius: widget.isSelected
                        ? 22
                        : (_hovered ? 18 : 10),
                    offset: Offset(
                      0,
                      widget.isSelected ? 8 : (_hovered ? 6 : 2),
                    ),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18.5),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Spacious Editorial Photography Header
                    SizedBox(
                      height: 168,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          AnimatedScale(
                            scale: _hovered ? 1.05 : 1.0,
                            duration: const Duration(milliseconds: 380),
                            curve: Curves.easeOutCubic,
                            child: Image.asset(
                              widget.imageAsset,
                              fit: BoxFit.cover,
                              alignment: const Alignment(0.0, -0.25),
                              filterQuality: FilterQuality.high,
                              errorBuilder: (_, _, _) => Container(
                                color: _LonelinessPalette.sageTint,
                                alignment: Alignment.center,
                                child: Text(
                                  widget.slot.emoji,
                                  style: const TextStyle(fontSize: 38),
                                ),
                              ),
                            ),
                          ),
                          // Subtle bottom readability gradient
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            height: 60,
                            child: IgnorePointer(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Colors.transparent,
                                      Colors.black.withValues(alpha: 0.32),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          if (isLocked)
                            ColoredBox(
                              color: Colors.white.withValues(alpha: 0.18),
                            ),
                          // Top-Right Status Badge
                          Positioned(
                            top: 12,
                            right: 12,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: badgeBg,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: badgeBorder),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.08),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(badgeIcon, size: 13.5, color: badgeFg),
                                  const SizedBox(width: 5),
                                  Text(
                                    badgeText,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: badgeFg,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          // Bottom-Left Time Window Pill
                          Positioned(
                            left: 12,
                            bottom: 10,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.92),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    LucideIcons.clock,
                                    size: 12,
                                    color: AppColors.primary,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    widget.timeRange,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.navy,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Spacious Modern Editorial Card Body
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  color: isCompleted
                                      ? _LonelinessPalette.completedIconBg
                                      : (widget.isSelected
                                            ? AppColors.primary
                                            : AppColors.lavenderBg),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: isCompleted
                                        ? _LonelinessPalette.completedBorder
                                        : (widget.isSelected
                                              ? AppColors.primary
                                              : _LonelinessPalette.sageBorder),
                                  ),
                                ),
                                child: Icon(
                                  _slotIcon(),
                                  size: 20,
                                  color: isCompleted
                                      ? _LonelinessPalette.completedText
                                      : (widget.isSelected
                                            ? Colors.white
                                            : AppColors.primary),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      widget.title,
                                      style: const TextStyle(
                                        fontSize: 18.5,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.navy,
                                        letterSpacing: -0.2,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      widget.subtitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        color: AppColors.body,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          const Divider(
                            height: 1,
                            thickness: 1,
                            color: Color(0xFFF1EEF9),
                          ),
                          const SizedBox(height: 11),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  footerHint,
                                  style: TextStyle(
                                    fontSize: 12.8,
                                    fontWeight: FontWeight.w700,
                                    color: isCompleted
                                        ? _LonelinessPalette.completedText
                                        : (isActive
                                              ? AppColors.primary
                                              : AppColors.muted),
                                  ),
                                ),
                              ),
                              Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: isCompleted
                                      ? _LonelinessPalette.completedBg
                                      : (widget.isSelected && isActive
                                            ? AppColors.primary
                                            : AppColors.lavenderBg),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  isCompleted
                                      ? LucideIcons.check
                                      : (isLocked
                                            ? LucideIcons.lock
                                            : LucideIcons.arrowRight),
                                  size: 14,
                                  color: isCompleted
                                      ? _LonelinessPalette.completedText
                                      : (widget.isSelected && isActive
                                            ? Colors.white
                                            : (isLocked
                                                  ? AppColors.muted
                                                  : AppColors.primary)),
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
            ),
          ),
        ),
      ),
    );
  }
}

class _QuestionOptionButton extends StatefulWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _QuestionOptionButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_QuestionOptionButton> createState() => _QuestionOptionButtonState();
}

class _QuestionOptionButtonState extends State<_QuestionOptionButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    return Semantics(
      button: true,
      selected: selected,
      label: widget.label,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: BorderRadius.circular(16),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              constraints: const BoxConstraints(minHeight: 54),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: selected
                    ? null
                    : (_hovered ? AppColors.lavenderBg : Colors.white),
                gradient: selected
                    ? const LinearGradient(
                        colors: [AppColors.primary, AppColors.primaryDeep],
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                      )
                    : null,
                borderRadius: BorderRadius.circular(13),
                border: Border.all(
                  color: selected
                      ? AppColors.primary
                      : (_hovered
                            ? AppColors.primary.withValues(alpha: 0.40)
                            : _LonelinessPalette.cardBorder),
                  width: selected ? 1.5 : 1.0,
                ),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: AppColors.primary.withValues(alpha: 0.24),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ]
                    : [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.02),
                          blurRadius: 4,
                          offset: const Offset(0, 1),
                        ),
                      ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: selected
                          ? Colors.white.withValues(alpha: 0.22)
                          : (_hovered
                                ? Colors.white
                                : _LonelinessPalette.neutralPillBg),
                      border: Border.all(
                        color: selected
                            ? Colors.white.withValues(alpha: 0.85)
                            : (_hovered
                                  ? AppColors.primary.withValues(alpha: 0.5)
                                  : const Color(0xFFCBD5E1)),
                        width: 1.5,
                      ),
                    ),
                    child: selected
                        ? const Icon(
                            LucideIcons.check,
                            size: 13,
                            color: Colors.white,
                          )
                        : null,
                  ),
                  const SizedBox(width: 9),
                  Flexible(
                    child: Text(
                      widget.label,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: selected
                            ? FontWeight.w800
                            : FontWeight.w700,
                        color: selected ? Colors.white : AppColors.navy,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StepProgressIndicator extends StatelessWidget {
  final int answeredCount;
  final bool q1Done;
  final bool q2Done;
  final bool q3Done;
  final bool isSi;
  final bool reduceMotion;

  const _StepProgressIndicator({
    required this.answeredCount,
    required this.q1Done,
    required this.q2Done,
    required this.q3Done,
    required this.isSi,
    required this.reduceMotion,
  });

  @override
  Widget build(BuildContext context) {
    final steps = [
      (isSi ? 'ප්‍රශ්නය 1 / 3' : 'Question 1 of 3', q1Done),
      (isSi ? 'ප්‍රශ්නය 2 / 3' : 'Question 2 of 3', q2Done),
      (isSi ? 'ප්‍රශ්නය 3 / 3' : 'Question 3 of 3', q3Done),
    ];

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _LonelinessPalette.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              for (int i = 0; i < steps.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: AnimatedContainer(
                    duration: Duration(milliseconds: reduceMotion ? 0 : 220),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: steps[i].$2
                          ? _LonelinessPalette.completedBg
                          : _LonelinessPalette.cream,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: steps[i].$2
                            ? _LonelinessPalette.completedBorder
                            : _LonelinessPalette.cardBorder,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          steps[i].$2
                              ? LucideIcons.checkCircle2
                              : LucideIcons.circleDot,
                          size: 15,
                          color: steps[i].$2
                              ? _LonelinessPalette.completedText
                              : AppColors.muted,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            steps[i].$1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: steps[i].$2
                                  ? _LonelinessPalette.completedText
                                  : AppColors.navy,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          TweenAnimationBuilder<double>(
            tween: Tween(end: answeredCount / 3.0),
            duration: Duration(milliseconds: reduceMotion ? 0 : 260),
            builder: (context, value, _) {
              return ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: value,
                  minHeight: 8,
                  color: AppColors.primary,
                  backgroundColor: _LonelinessPalette.softLavender,
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _Ucla3SummaryCard extends StatelessWidget {
  final FormalUcla3Record latest;
  final bool isSi;

  const _Ucla3SummaryCard({required this.latest, required this.isSi});

  @override
  Widget build(BuildContext context) {
    final bool elevated = latest.category == 'LONELY';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _LonelinessPalette.cream,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _LonelinessPalette.cardBorder),
      ),
      child: Wrap(
        spacing: 16,
        runSpacing: 12,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isSi
                    ? 'පෙර UCLA-3 ඇගයීම් වාර්තාව (${latest.assessedDate})'
                    : 'Previous UCLA-3 Assessment (${latest.assessedDate})',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.muted,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                isSi
                    ? 'මූලික ලකුණු: ${latest.rawScore} / 9  •  රේඛීය දර්ශකය: ${latest.normalizedIndicator?.toStringAsFixed(1)}%'
                    : 'Raw Score: ${latest.rawScore} / 9  •  Linear Indicator: ${latest.normalizedIndicator?.toStringAsFixed(1)}%',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
            ],
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: elevated
                  ? const Color(0xFFFEF2F2)
                  : _LonelinessPalette.completedBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: elevated
                    ? const Color(0xFFFECACA)
                    : _LonelinessPalette.completedBorder,
              ),
            ),
            child: Text(
              elevated
                  ? (isSi
                        ? 'ඉහළ තනිකම් මට්ටම (6–9)'
                        : 'Elevated / Lonely (6–9)')
                  : (isSi ? 'අවම මට්ටම (3–5)' : 'Low / Below Threshold (3–5)'),
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: elevated
                    ? const Color(0xFF991B1B)
                    : _LonelinessPalette.completedText,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AnimatedDailyCompletedCard extends StatefulWidget {
  final String slotLabel;
  final int score;
  final bool isSi;
  final bool reduceMotion;

  const _AnimatedDailyCompletedCard({
    super.key,
    required this.slotLabel,
    required this.score,
    required this.isSi,
    required this.reduceMotion,
  });

  @override
  State<_AnimatedDailyCompletedCard> createState() =>
      _AnimatedDailyCompletedCardState();
}

class _AnimatedDailyCompletedCardState
    extends State<_AnimatedDailyCompletedCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _hovered = false;

  static const List<Color> _bgPalette = [
    Color(0xFFDCFCE7), // elder-home completed emerald soft
    AppColors.lavenderBg, // elder-home CAREVORA lavender (#F4F0FF)
    AppColors.primarySoft, // elder-home CAREVORA soft violet (#EDE9FE)
    Color(0xFFDCFCE7), // Seamless loop back to Emerald
  ];

  static const List<Color> _accentPalette = [
    Color(0xFF059669), // elder-home completed emerald
    AppColors.primary, // elder-home logo violet (#6C3FC5)
    AppColors.primaryDeep, // elder-home deep violet (#5B2FB0)
    Color(0xFF059669), // Seamless loop back to Emerald
  ];

  static const List<Color> _deepPalette = [
    Color(0xFF15803D), // elder-home deep emerald
    AppColors.primary, // elder-home logo violet (#6C3FC5)
    AppColors.primaryDeep, // elder-home deep violet (#5B2FB0)
    Color(0xFF15803D), // Seamless loop back to Emerald
  ];

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3000),
    );
    if (!widget.reduceMotion) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant _AnimatedDailyCompletedCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.reduceMotion && _controller.isAnimating) {
      _controller.stop();
    } else if (!widget.reduceMotion && !_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Color _samplePalette(List<Color> palette, double t) {
    final segments = palette.length - 1;
    final scaled = (t.clamp(0.0, 1.0)) * segments;
    final index = scaled.floor().clamp(0, segments - 1);
    final localT = scaled - index;
    return Color.lerp(palette[index], palette[index + 1], localT) ??
        palette[index];
  }

  @override
  Widget build(BuildContext context) {
    final progressTarget = (widget.score / 6.0).clamp(0.0, 1.0);

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: widget.reduceMotion ? 1.0 : 0.0, end: 1.0),
      duration: Duration(milliseconds: widget.reduceMotion ? 0 : 420),
      curve: Curves.easeOutCubic,
      builder: (context, enter, child) {
        return Opacity(
          opacity: enter,
          child: Transform.translate(
            offset: Offset(0, (1.0 - enter) * 14),
            child: Transform.scale(
              scale: 0.97 + (0.03 * enter),
              child: child,
            ),
          ),
        );
      },
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final t = widget.reduceMotion ? 0.0 : _controller.value;

            final badgeBg = _samplePalette(_bgPalette, t);
            final accentColor = _samplePalette(_accentPalette, t);
            final deepColor = _samplePalette(_deepPalette, t);

            // Harmonious gentle floating motion for the card & score tile
            final cardFloatY = widget.reduceMotion
                ? 0.0
                : math.sin(t * 2 * math.pi) * -2.2 + (_hovered ? -2.0 : 0.0);
            final scoreFloatY = widget.reduceMotion
                ? 0.0
                : math.sin((t * 2 * math.pi) + 0.9) * -2.2;

            // Check mark lively wiggle + pulse
            final checkAngle = widget.reduceMotion
                ? 0.0
                : math.sin(t * 4 * math.pi) * 0.22;
            final checkScale = widget.reduceMotion
                ? 1.0
                : 1.0 + 0.08 * math.sin(t * 2 * math.pi).abs();
            final checkDy = widget.reduceMotion
                ? 0.0
                : -1.8 * math.sin(t * 4 * math.pi).abs();

            // Soft concentric expanding halo ring behind the check circle
            final rippleProgress = widget.reduceMotion ? 0.0 : (t * 2) % 1.0;
            final rippleScale = 1.0 + (0.36 * rippleProgress);
            final rippleOpacity = (1.0 - rippleProgress) * 0.35;

            // Soft border & sheen synced with the check badge colors
            final scoreBorderColor =
                Color.lerp(const Color(0xFFE9E1FF), accentColor, 0.28) ??
                const Color(0xFFE9E1FF);
            final sheenAlignX = -1.8 + (3.6 * t);

            final checkBadge = SizedBox(
              width: 72,
              height: 72,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (!widget.reduceMotion)
                    Transform.scale(
                      scale: rippleScale,
                      child: Container(
                        width: 60,
                        height: 60,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: accentColor.withValues(alpha: rippleOpacity),
                            width: 2.0,
                          ),
                        ),
                      ),
                    ),
                  Container(
                    width: 62,
                    height: 62,
                    decoration: BoxDecoration(
                      color: badgeBg,
                      shape: BoxShape.circle,
                      border: Border.all(color: accentColor, width: 2.0),
                      boxShadow: [
                        BoxShadow(
                          color: accentColor.withValues(alpha: 0.26),
                          blurRadius: 15,
                          spreadRadius: 1,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Transform.translate(
                      offset: Offset(0, checkDy),
                      child: Transform.rotate(
                        angle: checkAngle,
                        child: Transform.scale(
                          scale: checkScale,
                          child: Icon(
                            LucideIcons.checkCircle2,
                            size: 32,
                            color: deepColor,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );

            final statusDotScale = widget.reduceMotion
                ? 1.0
                : 0.85 + 0.30 * math.sin(t * 4 * math.pi).abs();

            return Transform.translate(
              offset: Offset(0, cardFloatY),
              child: Container(
                width: double.infinity,
                padding: EdgeInsets.all(_hovered ? 3.5 : 3.0),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    transform: widget.reduceMotion
                        ? null
                        : GradientRotation(t * 2 * math.pi),
                    colors: [
                      accentColor,
                      AppColors.primary,
                      const Color(0xFF9333EA),
                      accentColor,
                    ],
                  ),
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: accentColor.withValues(
                        alpha: _hovered ? 0.16 : 0.09,
                      ),
                      blurRadius: _hovered ? 26 : 20,
                      offset: Offset(0, _hovered ? 10 : 6),
                    ),
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.05),
                      blurRadius: 12,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(21.4),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Colors.white,
                          Color.lerp(
                                AppColors.lavenderBg,
                                badgeBg,
                                0.20,
                              ) ??
                              AppColors.lavenderBg,
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                    child: Stack(
                      children: [
                        // Delicate diagonal glass light-sheen sweep
                        if (!widget.reduceMotion)
                          Positioned.fill(
                            child: IgnorePointer(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment(sheenAlignX - 0.55, -1.0),
                                    end: Alignment(sheenAlignX + 0.55, 1.0),
                                    colors: [
                                      Colors.transparent,
                                      Colors.white.withValues(alpha: 0.38),
                                      badgeBg.withValues(alpha: 0.16),
                                      Colors.transparent,
                                    ],
                                    stops: const [0.0, 0.45, 0.55, 1.0],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        // Main card content
                        Padding(
                          padding: const EdgeInsets.fromLTRB(26, 24, 26, 24),
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final isCompact = constraints.maxWidth < 640;

                            final leftContent = Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                checkBadge,
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 11,
                                          vertical: 5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: badgeBg.withValues(
                                            alpha: 0.75,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            20,
                                          ),
                                          border: Border.all(
                                            color: accentColor.withValues(
                                              alpha: 0.55,
                                            ),
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Transform.scale(
                                              scale: statusDotScale,
                                              child: Container(
                                                width: 7,
                                                height: 7,
                                                decoration: BoxDecoration(
                                                  color: accentColor,
                                                  shape: BoxShape.circle,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 7),
                                            Text(
                                              widget.isSi
                                                  ? 'සාර්ථකව සටහන් විය ✓'
                                                  : 'Recorded Successfully ✓',
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w800,
                                                color: deepColor,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      Text(
                                        widget.isSi
                                            ? 'අද ${widget.slotLabel} දෛනික තනිකම පරීක්ෂාව සම්පූර්ණයි!'
                                            : 'Today’s ${widget.slotLabel} Check-in is Complete!',
                                        style: const TextStyle(
                                          fontSize: 21,
                                          fontWeight: FontWeight.w800,
                                          color: AppColors.navy,
                                          height: 1.25,
                                          letterSpacing: -0.2,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        widget.isSi
                                            ? 'ඔබගේ හැඟීම් බෙදා ගත්තාට ස්තුතියි. අද මෙම වේලාව සඳහා නැවත පිළිතුරු දීම අවශ්‍ය නොවේ.'
                                            : 'Thank you for sharing how you feel. Duplicate submissions for this time slot are prevented.',
                                        style: const TextStyle(
                                          fontSize: 14.5,
                                          color: AppColors.body,
                                          height: 1.48,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            );

                            final scoreCard = Transform.translate(
                              offset: Offset(0, scoreFloatY),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 22,
                                  vertical: 16,
                                ),
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      Colors.white,
                                      AppColors.lavenderBg.withValues(
                                        alpha: 0.45,
                                      ),
                                    ],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(
                                    color: scoreBorderColor,
                                    width: 1.4,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: accentColor.withValues(
                                        alpha: 0.10,
                                      ),
                                      blurRadius: 14,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: isCompact
                                      ? CrossAxisAlignment.start
                                      : CrossAxisAlignment.center,
                                  children: [
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          LucideIcons.sparkles,
                                          size: 14,
                                          color: deepColor,
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          widget.isSi
                                              ? 'දෛනික පරීක්ෂා ලකුණු'
                                              : 'Daily Check-in Score',
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.muted,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    RichText(
                                      text: TextSpan(
                                        children: [
                                          TextSpan(
                                            text: '${widget.score}',
                                            style: TextStyle(
                                              fontSize: 30,
                                              fontWeight: FontWeight.w900,
                                              color:
                                                  Color.lerp(
                                                    AppColors.primary,
                                                    deepColor,
                                                    0.35,
                                                  ) ??
                                                  AppColors.primary,
                                            ),
                                          ),
                                          const TextSpan(
                                            text: ' / 6',
                                            style: TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w700,
                                              color: AppColors.muted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    TweenAnimationBuilder<double>(
                                      tween: Tween(
                                        begin: widget.reduceMotion
                                            ? progressTarget
                                            : 0.0,
                                        end: progressTarget,
                                      ),
                                      duration: Duration(
                                        milliseconds:
                                            widget.reduceMotion ? 0 : 650,
                                      ),
                                      curve: Curves.easeOutCubic,
                                      builder: (context, progress, _) {
                                        return Container(
                                          width: 132,
                                          height: 7,
                                          decoration: BoxDecoration(
                                            color: AppColors.lavenderBg,
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                          ),
                                          alignment: Alignment.centerLeft,
                                          child: FractionallySizedBox(
                                            widthFactor: progress.clamp(
                                              0.0,
                                              1.0,
                                            ),
                                            child: Container(
                                              decoration: BoxDecoration(
                                                gradient: LinearGradient(
                                                  colors: [
                                                    AppColors.primary,
                                                    accentColor,
                                                  ],
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                              ),
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            );

                            if (isCompact) {
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  leftContent,
                                  const SizedBox(height: 18),
                                  scoreCard,
                                ],
                              );
                            }

                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(child: leftContent),
                                const SizedBox(width: 24),
                                scoreCard,
                              ],
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _DailyReminderBanner extends StatefulWidget {
  final LonelinessTimeSlot currentSlot;
  final bool currentDone;
  final List<LonelinessTimeSlot> missedSlots;
  final LonelinessTimeSlot selectedSlot;
  final String currentTimeWindowLabel;
  final bool isSi;
  final bool reduceMotion;
  final VoidCallback onJumpToActive;
  final VoidCallback? onDismiss;

  const _DailyReminderBanner({
    required this.currentSlot,
    required this.currentDone,
    required this.missedSlots,
    required this.selectedSlot,
    required this.currentTimeWindowLabel,
    required this.isSi,
    required this.reduceMotion,
    required this.onJumpToActive,
    this.onDismiss,
  });

  @override
  State<_DailyReminderBanner> createState() => _DailyReminderBannerState();
}

class _DailyReminderBannerState extends State<_DailyReminderBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ringController;

  @override
  void initState() {
    super.initState();
    _ringController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    if (!widget.reduceMotion) {
      _ringController.forward();
    }
  }

  @override
  void dispose() {
    _ringController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isSi = widget.isSi;
    final currentLabel = widget.currentSlot.label(isSinhala: isSi);
    final missedLabels = widget.missedSlots
        .map((s) => s.label(isSinhala: isSi))
        .join(isSi ? ' සහ ' : ' & ');
    final bool hasMissed = widget.missedSlots.isNotEmpty;
    final bool showJumpButton =
        !widget.currentDone && widget.selectedSlot != widget.currentSlot;

    final String title;
    final String body;
    if (hasMissed && !widget.currentDone) {
      title = isSi
          ? 'දෛනික පරීක්ෂා මතක් කිරීම'
          : 'Daily Check-in Reminder';
      body = isSi
          ? 'ඔබට අද $missedLabels පරීක්ෂාව සම්පූර්ණ කිරීමට අමතක වී ඇත (හෙට එම වේලාවේදී අමතක නොකර සම්පූර්ණ කරන්න). දැන් විවෘතව ඇති $currentLabel පරීක්ෂාව ${widget.currentTimeWindowLabel} අවසන් වීමට පෙර සම්පූර්ණ කරන්න.'
          : 'You missed today’s $missedLabels check-in — please remember to complete it tomorrow. Please complete your active $currentLabel check-in during ${widget.currentTimeWindowLabel}.';
    } else if (!widget.currentDone) {
      title = isSi
          ? '$currentLabel පරීක්ෂාව මතක් කිරීම'
          : '$currentLabel Check-in Reminder';
      body = isSi
          ? 'ඔබ අද $currentLabel පරීක්ෂාව තවම සම්පූර්ණ කර නැත. එය ${widget.currentTimeWindowLabel} පමණක් කළ හැකි බැවින් වේලාව අවසන් වීමට පෙර දැන්ම සම්පූර්ණ කරන්න.'
          : 'You haven’t completed today’s $currentLabel check-in yet. It is only available during ${widget.currentTimeWindowLabel} — please complete it before time runs out.';
    } else {
      title = isSi
          ? 'මගහැරුණු පරීක්ෂා මතක් කිරීම'
          : 'Missed Check-in Reminder';
      body = isSi
          ? 'ඔබට අද $missedLabels පරීක්ෂාව සම්පූර්ණ කිරීමට අමතක වී ඇත. එහි වේලාව අවසන් බැවින් කරුණාකර හෙට එම වරුවේදී අමතක නොකර සම්පූර්ණ කරන්න.'
          : 'You missed today’s $missedLabels check-in. That time window has closed, so please remember to complete it during its time window tomorrow.';
    }

    return MouseRegion(
      onEnter: (_) {
        if (!widget.reduceMotion && !_ringController.isAnimating) {
          _ringController.forward(from: 0.0);
        }
      },
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Colors.white, AppColors.lavenderBg],
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: _LonelinessPalette.sageBorder,
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 10,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isCompact = constraints.maxWidth < 640;

            final bellBadge = _AnimatedRingingBellBadge(
              size: 48,
              iconSize: 22,
              reduceMotion: widget.reduceMotion,
            );

            final textContent = Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                bellBadge,
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              title,
                              style: const TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.navy,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: _LonelinessPalette.pendingBorder,
                              ),
                            ),
                            child: Text(
                              isSi ? 'මතක් කිරීම' : 'Reminder',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: _LonelinessPalette.pendingText,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        body,
                        style: const TextStyle(
                          fontSize: 13.8,
                          color: AppColors.body,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
                if (widget.onDismiss != null) ...[
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: isSi ? 'වසන්න' : 'Dismiss',
                    onPressed: widget.onDismiss,
                    icon: const Icon(
                      LucideIcons.x,
                      size: 18,
                      color: AppColors.muted,
                    ),
                    constraints: const BoxConstraints(
                      minWidth: 32,
                      minHeight: 32,
                    ),
                    padding: EdgeInsets.zero,
                  ),
                ],
              ],
            );

            if (!showJumpButton) {
              return textContent;
            }

            final jumpBtn = ElevatedButton.icon(
              onPressed: widget.onJumpToActive,
              icon: const Icon(LucideIcons.arrowRight, size: 16),
              label: Text(
                isSi
                    ? 'දැන් $currentLabel පරීක්ෂාව කරන්න'
                    : 'Do $currentLabel Now',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            );

            if (isCompact) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [textContent, const SizedBox(height: 12), jumpBtn],
              );
            }

            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: textContent),
                const SizedBox(width: 16),
                jumpBtn,
              ],
            );
          },
        ),
      ),
    );
  }
}

class _CompletionSuccessDialog extends StatefulWidget {
  final bool isSi;
  final bool isCompleted;
  final String badgeLabel;
  final String title;
  final String subtitle;
  final String summaryLabel;
  final String scoreText;
  final bool reduceMotion;
  final VoidCallback onClose;
  final VoidCallback? onGoHome;

  const _CompletionSuccessDialog({
    required this.isSi,
    required this.isCompleted,
    required this.badgeLabel,
    required this.title,
    required this.subtitle,
    required this.summaryLabel,
    required this.scoreText,
    required this.reduceMotion,
    required this.onClose,
    this.onGoHome,
  });

  @override
  State<_CompletionSuccessDialog> createState() =>
      _CompletionSuccessDialogState();
}

class _CompletionSuccessDialogState extends State<_CompletionSuccessDialog>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  static const List<Color> _bgPalette = [
    Color(0xFFDCFCE7),
    AppColors.lavenderBg,
    AppColors.primarySoft,
    Color(0xFFDCFCE7),
  ];

  static const List<Color> _accentPalette = [
    Color(0xFF059669),
    AppColors.primary,
    AppColors.primaryDeep,
    Color(0xFF059669),
  ];

  static const List<Color> _deepPalette = [
    Color(0xFF15803D),
    AppColors.primary,
    AppColors.primaryDeep,
    Color(0xFF15803D),
  ];

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    );
    if (!widget.reduceMotion) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Color _samplePalette(List<Color> palette, double t) {
    final segments = palette.length - 1;
    final scaled = (t.clamp(0.0, 1.0)) * segments;
    final index = scaled.floor().clamp(0, segments - 1);
    final localT = scaled - index;
    return Color.lerp(palette[index], palette[index + 1], localT) ??
        palette[index];
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 450),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(26),
            border: Border.all(
              color: _LonelinessPalette.sageBorder,
              width: 1.4,
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.navy.withValues(alpha: 0.16),
                blurRadius: 34,
                offset: const Offset(0, 14),
              ),
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.08),
                blurRadius: 20,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24.5),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Top luminous CAREVORA gradient strip
                Container(
                  height: 5,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Color(0xFF059669),
                        AppColors.primary,
                        AppColors.primaryDeep,
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(28, 28, 28, 26),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Animated Celebratory Check Badge
                      AnimatedBuilder(
                        animation: _controller,
                        builder: (context, _) {
                          final t = widget.reduceMotion
                              ? 0.0
                              : _controller.value;
                          final bgColor = _samplePalette(_bgPalette, t);
                          final accentColor = _samplePalette(_accentPalette, t);
                          final deepColor = _samplePalette(_deepPalette, t);

                          final angle = widget.reduceMotion
                              ? 0.0
                              : math.sin(t * 4 * math.pi) * 0.18;
                          final scale = widget.reduceMotion
                              ? 1.0
                              : 1.0 + 0.07 * math.sin(t * 2 * math.pi).abs();
                          final rippleProgress =
                              widget.reduceMotion ? 0.0 : (t * 2) % 1.0;
                          final rippleScale = 1.0 + (0.36 * rippleProgress);
                          final rippleOpacity = (1.0 - rippleProgress) * 0.35;

                          return SizedBox(
                            width: 96,
                            height: 96,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                if (!widget.reduceMotion)
                                  Transform.scale(
                                    scale: rippleScale,
                                    child: Container(
                                      width: 78,
                                      height: 78,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: accentColor.withValues(
                                            alpha: rippleOpacity,
                                          ),
                                          width: 2.2,
                                        ),
                                      ),
                                    ),
                                  ),
                                Container(
                                  width: 80,
                                  height: 80,
                                  decoration: BoxDecoration(
                                    color: bgColor,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: accentColor,
                                      width: 2.2,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: accentColor.withValues(
                                          alpha: 0.24,
                                        ),
                                        blurRadius: 18,
                                        spreadRadius: 1,
                                        offset: const Offset(0, 5),
                                      ),
                                    ],
                                  ),
                                  child: Transform.rotate(
                                    angle: angle,
                                    child: Transform.scale(
                                      scale: scale,
                                      child: Icon(
                                        widget.isCompleted
                                            ? LucideIcons.checkCircle2
                                            : LucideIcons.sparkles,
                                        size: 40,
                                        color: deepColor,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 14),

                      // Success Status Pill
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: widget.isCompleted
                              ? _LonelinessPalette.completedBg
                              : AppColors.lavenderBg,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: widget.isCompleted
                                ? _LonelinessPalette.completedBorder
                                : _LonelinessPalette.sageBorder,
                          ),
                        ),
                        child: Text(
                          widget.badgeLabel,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: widget.isCompleted
                                ? _LonelinessPalette.completedText
                                : AppColors.primary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Clear Elder-Friendly Title
                      Text(
                        widget.title,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 23.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.navy,
                          height: 1.25,
                          letterSpacing: -0.25,
                        ),
                      ),
                      const SizedBox(height: 8),

                      // Warm Reassuring Subtitle
                      Text(
                        widget.subtitle,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 14.8,
                          color: AppColors.body,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 18),

                      // Compact Score / Record Summary Strip
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.lavenderBg.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: _LonelinessPalette.sageBorder,
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: Text(
                                widget.summaryLabel,
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.navy,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: _LonelinessPalette.sageBorder,
                                ),
                              ),
                              child: Text(
                                widget.scoreText,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w900,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),

                      // Primary Gradient CTA Button
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [AppColors.primary, AppColors.primaryDeep],
                            begin: Alignment.centerLeft,
                            end: Alignment.centerRight,
                          ),
                          borderRadius: BorderRadius.circular(999),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.primary.withValues(alpha: 0.28),
                              blurRadius: 14,
                              offset: const Offset(0, 5),
                            ),
                          ],
                        ),
                        child: SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: ElevatedButton.icon(
                            onPressed: widget.onClose,
                            icon: const Icon(
                              LucideIcons.checkCircle2,
                              size: 19,
                            ),
                            label: Text(
                              widget.isSi
                                  ? 'හරි, ස්තුතියි'
                                  : 'Done, Thank You',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.transparent,
                              foregroundColor: Colors.white,
                              shadowColor: Colors.transparent,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                          ),
                        ),
                      ),

                      // Optional Secondary Action for Elders to return Home
                      if (widget.onGoHome != null) ...[
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          height: 44,
                          child: TextButton.icon(
                            onPressed: widget.onGoHome,
                            icon: const Icon(LucideIcons.home, size: 16),
                            label: Text(
                              widget.isSi
                                  ? 'මුල් පිටුවට යන්න'
                                  : 'Return to Home',
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            style: TextButton.styleFrom(
                              foregroundColor: AppColors.primary,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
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

class _AnimatedRingingBellBadge extends StatefulWidget {
  final double size;
  final double iconSize;
  final bool reduceMotion;

  const _AnimatedRingingBellBadge({
    required this.size,
    required this.iconSize,
    required this.reduceMotion,
  });

  @override
  State<_AnimatedRingingBellBadge> createState() =>
      _AnimatedRingingBellBadgeState();
}

class _AnimatedRingingBellBadgeState extends State<_AnimatedRingingBellBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  static const List<Color> _bgPalette = [
    AppColors.lavenderBg, // Soft CAREVORA Lavender (#F4F0FF)
    Color(0xFFFCE7F3), // Soft Orchid-Pink
    Color(0xFFDCFCE7), // Soft Emerald
    AppColors.lavenderBg, // Seamless loop back to Lavender
  ];

  static const List<Color> _borderPalette = [
    AppColors.primary, // CAREVORA Violet (#6C3FC5)
    Color(0xFF9333EA), // CAREVORA Orchid
    Color(0xFF059669), // Emerald
    AppColors.primary, // Seamless loop back to Violet
  ];

  static const List<Color> _iconPalette = [
    AppColors.primaryDeep, // Deep CAREVORA Violet (#5B2FB0)
    Color(0xFF9333EA), // Orchid
    Color(0xFF15803D), // Deep Emerald
    AppColors.primaryDeep, // Seamless loop back to Deep Violet
  ];

  bool get _isTestEnv =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    );
    if (!widget.reduceMotion && !_isTestEnv) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant _AnimatedRingingBellBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((widget.reduceMotion || _isTestEnv) && _controller.isAnimating) {
      _controller.stop();
    } else if (!widget.reduceMotion &&
        !_isTestEnv &&
        !_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Color _samplePalette(List<Color> palette, double t) {
    final segments = palette.length - 1;
    final scaled = (t.clamp(0.0, 1.0)) * segments;
    final index = scaled.floor().clamp(0, segments - 1);
    final localT = scaled - index;
    return Color.lerp(palette[index], palette[index + 1], localT) ??
        palette[index];
  }

  @override
  Widget build(BuildContext context) {
    if (widget.reduceMotion || _isTestEnv) {
      return Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          color: AppColors.lavenderBg,
          shape: BoxShape.circle,
          border: Border.all(
            color: _LonelinessPalette.sageBorder,
            width: 1.8,
          ),
        ),
        child: Icon(
          LucideIcons.bellRing,
          size: widget.iconSize,
          color: AppColors.primaryDeep,
        ),
      );
    }

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = _controller.value;
        final bgColor = _samplePalette(_bgPalette, t);
        final borderColor = _samplePalette(_borderPalette, t);
        final iconColor = _samplePalette(_iconPalette, t);

        // Lively bell ringing swing from top pivot + gentle pulse
        final angle = math.sin(t * 6 * math.pi) * 0.28;
        final scale = 1.0 + 0.08 * math.sin(t * 2 * math.pi).abs();
        final rippleProgress = (t * 2) % 1.0;
        final rippleScale = 1.0 + (0.34 * rippleProgress);
        final rippleOpacity = (1.0 - rippleProgress) * 0.34;

        return SizedBox(
          width: widget.size + 8,
          height: widget.size + 8,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Transform.scale(
                scale: rippleScale,
                child: Container(
                  width: widget.size - 2,
                  height: widget.size - 2,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: borderColor.withValues(alpha: rippleOpacity),
                      width: 1.8,
                    ),
                  ),
                ),
              ),
              Container(
                width: widget.size,
                height: widget.size,
                decoration: BoxDecoration(
                  color: bgColor,
                  shape: BoxShape.circle,
                  border: Border.all(color: borderColor, width: 2.0),
                  boxShadow: [
                    BoxShadow(
                      color: borderColor.withValues(alpha: 0.24),
                      blurRadius: 14,
                      spreadRadius: 1,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Transform.rotate(
                  angle: angle,
                  alignment: const Alignment(0, -0.35),
                  child: Transform.scale(
                    scale: scale,
                    child: Icon(
                      LucideIcons.bellRing,
                      size: widget.iconSize,
                      color: iconColor,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _AnimatedPerimeterBorderCard extends StatefulWidget {
  final Widget child;
  final bool reduceMotion;

  const _AnimatedPerimeterBorderCard({
    super.key,
    required this.child,
    required this.reduceMotion,
  });

  @override
  State<_AnimatedPerimeterBorderCard> createState() =>
      _AnimatedPerimeterBorderCardState();
}

class _AnimatedPerimeterBorderCardState
    extends State<_AnimatedPerimeterBorderCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _hovered = false;

  bool get _isTestEnv =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3600),
    );
    if (!widget.reduceMotion && !_isTestEnv) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant _AnimatedPerimeterBorderCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((widget.reduceMotion || _isTestEnv) && _controller.isAnimating) {
      _controller.stop();
    } else if (!widget.reduceMotion &&
        !_isTestEnv &&
        !_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool isStatic = widget.reduceMotion || _isTestEnv;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final t = isStatic ? 0.0 : _controller.value;
          final pulse = isStatic
              ? 0.0
              : (0.5 + 0.5 * math.sin(t * 2 * math.pi));
          final floatY = _hovered ? -2.0 : 0.0;

          return AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            transform: Matrix4.translationValues(0, floatY, 0),
            width: double.infinity,
            padding: EdgeInsets.all(_hovered ? 3.2 : 2.8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: SweepGradient(
                center: Alignment.center,
                transform: isStatic
                    ? null
                    : GradientRotation(t * 2 * math.pi),
                colors: const [
                  AppColors.primary, // CAREVORA Violet (#6C3FC5)
                  Color(0xFF9333EA), // Orchid highlight
                  Color(0xFFE9D5FF), // Luminous soft lavender beam
                  Colors.white, // Crisp specular glint
                  Color(0xFF059669), // Emerald accent glint
                  AppColors.primaryDeep, // Deep CAREVORA Violet (#5B2FB0)
                  AppColors.primary, // Seamless 360° wrap
                ],
                stops: const [0.0, 0.16, 0.28, 0.34, 0.46, 0.72, 1.0],
              ),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primary.withValues(
                    alpha: (_hovered ? 0.18 : 0.10) + (0.05 * pulse),
                  ),
                  blurRadius: (_hovered ? 24 : 16) + (6 * pulse),
                  offset: Offset(0, _hovered ? 8 : 4),
                ),
                BoxShadow(
                  color: const Color(0xFF9333EA).withValues(
                    alpha: 0.04 + (0.04 * pulse),
                  ),
                  blurRadius: 12,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(19.2),
              child: Container(
                color: Colors.white,
                child: child,
              ),
            ),
          );
        },
        child: widget.child,
      ),
    );
  }
}

class _AnimatedUcla3CompletedCard extends StatefulWidget {
  final FormalUcla3Record latest;
  final String nextDate;
  final int frequencyDays;
  final bool isSi;
  final bool reduceMotion;

  const _AnimatedUcla3CompletedCard({
    required this.latest,
    required this.nextDate,
    required this.frequencyDays,
    required this.isSi,
    required this.reduceMotion,
  });

  @override
  State<_AnimatedUcla3CompletedCard> createState() =>
      _AnimatedUcla3CompletedCardState();
}

class _AnimatedUcla3CompletedCardState
    extends State<_AnimatedUcla3CompletedCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  static const List<Color> _bgPalette = [
    Color(0xFFDCFCE7),
    AppColors.lavenderBg,
    AppColors.primarySoft,
    Color(0xFFDCFCE7),
  ];

  static const List<Color> _accentPalette = [
    Color(0xFF059669),
    AppColors.primary,
    AppColors.primaryDeep,
    Color(0xFF059669),
  ];

  static const List<Color> _deepPalette = [
    Color(0xFF15803D),
    AppColors.primary,
    AppColors.primaryDeep,
    Color(0xFF15803D),
  ];

  bool get _isTestEnv =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    );
    if (!widget.reduceMotion && !_isTestEnv) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant _AnimatedUcla3CompletedCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((widget.reduceMotion || _isTestEnv) && _controller.isAnimating) {
      _controller.stop();
    } else if (!widget.reduceMotion &&
        !_isTestEnv &&
        !_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Color _samplePalette(List<Color> palette, double t) {
    final segments = palette.length - 1;
    final scaled = (t.clamp(0.0, 1.0)) * segments;
    final index = scaled.floor().clamp(0, segments - 1);
    final localT = scaled - index;
    return Color.lerp(palette[index], palette[index + 1], localT) ??
        palette[index];
  }

  int? _computeDaysRemaining() {
    final target = DateTime.tryParse(widget.nextDate);
    if (target == null) return null;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final targetDay = DateTime(target.year, target.month, target.day);
    final diff = targetDay.difference(today).inDays;
    return diff > 0 ? diff : null;
  }

  @override
  Widget build(BuildContext context) {
    final isSi = widget.isSi;
    final isStatic = widget.reduceMotion || _isTestEnv;
    final daysRemaining = _computeDaysRemaining();

    return _AnimatedPerimeterBorderCard(
      key: ValueKey('ucla3_locked_${widget.nextDate}'),
      reduceMotion: widget.reduceMotion,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = isStatic ? 0.0 : _controller.value;
          final badgeBg = _samplePalette(_bgPalette, t);
          final accentColor = _samplePalette(_accentPalette, t);
          final deepColor = _samplePalette(_deepPalette, t);

          final angle = isStatic ? 0.0 : math.sin(t * 4 * math.pi) * 0.20;
          final scale = isStatic
              ? 1.0
              : 1.0 + 0.07 * math.sin(t * 2 * math.pi).abs();
          final rippleProgress = isStatic ? 0.0 : (t * 2) % 1.0;
          final rippleScale = 1.0 + (0.34 * rippleProgress);
          final rippleOpacity = (1.0 - rippleProgress) * 0.34;
          final dotScale = isStatic
              ? 1.0
              : 0.85 + 0.30 * math.sin(t * 4 * math.pi).abs();

          final checkBadge = SizedBox(
            width: 72,
            height: 72,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (!isStatic)
                  Transform.scale(
                    scale: rippleScale,
                    child: Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: accentColor.withValues(alpha: rippleOpacity),
                          width: 2.0,
                        ),
                      ),
                    ),
                  ),
                Container(
                  width: 62,
                  height: 62,
                  decoration: BoxDecoration(
                    color: badgeBg,
                    shape: BoxShape.circle,
                    border: Border.all(color: accentColor, width: 2.0),
                    boxShadow: [
                      BoxShadow(
                        color: accentColor.withValues(alpha: 0.24),
                        blurRadius: 14,
                        spreadRadius: 1,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Transform.rotate(
                    angle: angle,
                    child: Transform.scale(
                      scale: scale,
                      child: Icon(
                        LucideIcons.checkCircle2,
                        size: 32,
                        color: deepColor,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );

          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 24),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Colors.white,
                  Color.lerp(AppColors.lavenderBg, badgeBg, 0.20) ??
                      AppColors.lavenderBg,
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isCompact = constraints.maxWidth < 660;

                final leftContent = Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    checkBadge,
                    const SizedBox(width: 18),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: badgeBg.withValues(alpha: 0.78),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: accentColor.withValues(alpha: 0.55),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Transform.scale(
                                  scale: dotScale,
                                  child: Container(
                                    width: 7,
                                    height: 7,
                                    decoration: BoxDecoration(
                                      color: accentColor,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 7),
                                Text(
                                  isSi
                                      ? 'මෙම සතියේ ඇගයීම සම්පූර්ණයි ✓'
                                      : 'Completed for This Week ✓',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: deepColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            isSi
                                ? 'ඔබ මෙම සතියට අදාළ UCLA-3 ප්‍රශ්න සම්පූර්ණ කර ඇත!'
                                : 'You’ve Completed This Week’s UCLA-3 Assessment!',
                            style: const TextStyle(
                              fontSize: 20.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.navy,
                              height: 1.25,
                              letterSpacing: -0.2,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            isSi
                                ? 'ඔබගේ පිළිතුරු සාර්ථකව සටහන් කරගෙන ඇත. ඔබට නැවත මෙම ප්‍රශ්න සම්පූර්ණ කළ හැක්කේ ${widget.nextDate} දින සිටය.'
                                : 'Your responses have been recorded safely. You will be able to take this assessment again starting on ${widget.nextDate}.',
                            style: const TextStyle(
                              fontSize: 14.5,
                              color: AppColors.body,
                              height: 1.48,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );

                final nextDateTile = Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 16,
                  ),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.white,
                        AppColors.lavenderBg.withValues(alpha: 0.55),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color:
                          Color.lerp(
                            const Color(0xFFE9E1FF),
                            accentColor,
                            0.28,
                          ) ??
                          const Color(0xFFE9E1FF),
                      width: 1.4,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: accentColor.withValues(alpha: 0.10),
                        blurRadius: 14,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: isCompact
                        ? CrossAxisAlignment.start
                        : CrossAxisAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            LucideIcons.calendarCheck,
                            size: 15,
                            color: deepColor,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            isSi ? 'නැවත විවෘත වන දිනය' : 'Next Available Date',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        widget.nextDate,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          color: AppColors.primary,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.lavenderBg,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: _LonelinessPalette.sageBorder,
                          ),
                        ),
                        child: Text(
                          daysRemaining != null
                              ? (isSi
                                    ? 'තව දින $daysRemaining කින් විවෘත වේ'
                                    : 'Opens in $daysRemaining day${daysRemaining == 1 ? '' : 's'}')
                              : (isSi
                                    ? 'සෑම දින ${widget.frequencyDays} කට වරක්'
                                    : 'Every ${widget.frequencyDays} days'),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primaryDeep,
                          ),
                        ),
                      ),
                    ],
                  ),
                );

                if (isCompact) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      leftContent,
                      const SizedBox(height: 18),
                      nextDateTile,
                    ],
                  );
                }

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(child: leftContent),
                    const SizedBox(width: 24),
                    nextDateTile,
                  ],
                );
              },
            ),
          );
        },
      ),
    );
  }
}
