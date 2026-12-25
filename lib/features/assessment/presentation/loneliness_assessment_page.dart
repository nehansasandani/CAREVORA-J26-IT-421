import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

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
  static const Color cream = Color(0xFFFAF9F6);
  static const Color softLavender = Color(0xFFF4F0FC);
  static const Color sageTint = Color(0xFFEFF5F0);
  static const Color sageBorder = Color(0xFFD5E3D9);
  static const Color sageDeep = Color(0xFF2F5D4A);
  static const Color cardBorder = Color(0xFFE3DCF6);
  static const Color completedBg = Color(0xFFEBF7F0);
  static const Color completedBorder = Color(0xFFBBE3CB);
  static const Color completedText = Color(0xFF195D3E);
  static const Color pendingBg = Color(0xFFFEF7E7);
  static const Color pendingBorder = Color(0xFFF2DAA8);
  static const Color pendingText = Color(0xFF8C5311);
}

class _LonelinessAssessmentPageState
    extends ConsumerState<LonelinessAssessmentPage> {
  late int _selectedTab;
  late LonelinessTimeSlot _selectedSlot;

  final Map<String, DailyLonelinessOption?> _dailyAnswers = {};
  final Map<String, int?> _ucla3Answers = {
    'UCLA3_Q1': null,
    'UCLA3_Q2': null,
    'UCLA3_Q3': null,
  };

  ResidentLonelinessSummary? _summary;
  bool _isLoading = true;
  bool _isSubmitting = false;
  String? _statusMessage;
  bool _statusIsError = false;

  @override
  void initState() {
    super.initState();
    _selectedTab = widget.initialTab.clamp(0, 1);
    _selectedSlot = LonelinessTimeSlotX.fromDateTime(DateTime.now());
    _loadSummary();
  }

  int? _resolveResidentId() {
    if (widget.residentId != null && widget.residentId! > 0) {
      return widget.residentId;
    }
    return ref.read(authProvider).state.residentId;
  }

  Future<void> _loadSummary() async {
    final resId = _resolveResidentId();
    if (resId == null) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
      return;
    }
    setState(() => _isLoading = true);
    final auth = ref.read(authProvider).state;
    final summary = await LonelinessAssessmentService.fetchResidentSummary(
      residentId: resId,
      token: auth.token,
    );
    if (!mounted) return;
    setState(() {
      _summary = summary;
      _isLoading = false;
      _prefillSlotAnswersIfIncomplete();
    });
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
    final resId = _resolveResidentId();
    if (resId == null) return;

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
      await _loadSummary();
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _statusIsError = false;
        _statusMessage = saved.isCompleted
            ? (isSi
                  ? '${_selectedSlot.label(isSinhala: true)} දෛනික තනිකම පරීක්ෂාව සාර්ථකව සුරැකිණි!'
                  : '${_selectedSlot.label(isSinhala: false)} Daily Loneliness Check-in saved!')
            : (isSi
                  ? 'අර්ධ පිළිතුරු සුරැකිණි (සම්පූර්ණ ලකුණු සඳහා ප්‍රශ්න 3ටම පිළිතුරු දෙන්න).'
                  : 'Partial responses saved as Incomplete (answer all 3 items to compute a score).');
      });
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
    }
  }

  Future<void> _submitFormalUcla3({required bool isSi}) async {
    final resId = _resolveResidentId();
    if (resId == null) return;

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
      await _loadSummary();
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _statusIsError = false;
        _ucla3Answers['UCLA3_Q1'] = null;
        _ucla3Answers['UCLA3_Q2'] = null;
        _ucla3Answers['UCLA3_Q3'] = null;
        _statusMessage = isSi
            ? 'UCLA-3 තනිකම ඇගයීම සාර්ථකව සුරැකිණි! (ලකුණු: ${saved.rawScore}/9)'
            : 'UCLA-3 Loneliness Assessment saved! (Raw score: ${saved.rawScore}/9)';
      });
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
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isSi = ref.watch(languageProvider).isSinhala;
    final bool reduceMotion = MediaQuery.disableAnimationsOf(context);
    final auth = ref.watch(authProvider).state;

    return Scaffold(
      backgroundColor: Colors.transparent,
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
    final answeredCount = slotQuestions
        .where((q) => _dailyAnswers[q.id] != null)
        .length;

    final slotCards = [
      _TimeSlotCard(
        slot: LonelinessTimeSlot.morning,
        imageAsset: 'assets/images/loneliness_morning.jpg',
        title: isSi ? 'උදෑසන' : 'Morning',
        subtitle: isSi ? 'ඔබේ දවස සතුටින් අරඹන්න' : 'Start your day',
        isSelected: _selectedSlot == LonelinessTimeSlot.morning,
        isCompleted:
            _summary?.todayCheckIns[LonelinessTimeSlot.morning]?.isCompleted ??
            false,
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
        isSelected: _selectedSlot == LonelinessTimeSlot.afternoon,
        isCompleted:
            _summary
                ?.todayCheckIns[LonelinessTimeSlot.afternoon]
                ?.isCompleted ??
            false,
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
        isSelected: _selectedSlot == LonelinessTimeSlot.night,
        isCompleted:
            _summary?.todayCheckIns[LonelinessTimeSlot.night]?.isCompleted ??
            false,
        isSi: isSi,
        onTap: () => setState(() {
          _selectedSlot = LonelinessTimeSlot.night;
          _statusMessage = null;
          _prefillSlotAnswersIfIncomplete();
        }),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
                      color: alreadyDone
                          ? _LonelinessPalette.completedBg
                          : _LonelinessPalette.softLavender,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: alreadyDone
                            ? _LonelinessPalette.completedBorder
                            : _LonelinessPalette.cardBorder,
                      ),
                    ),
                    child: Text(
                      alreadyDone
                          ? (isSi
                                ? 'සම්පූර්ණයි (${slotQuestions.length}/${slotQuestions.length})'
                                : 'Completed (${slotQuestions.length}/${slotQuestions.length})')
                          : (isSi
                                ? 'පිළිතුරු $answeredCount / ${slotQuestions.length}'
                                : 'Answered $answeredCount of ${slotQuestions.length}'),
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: alreadyDone
                            ? _LonelinessPalette.completedText
                            : AppColors.primary,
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
                      : (answeredCount / slotQuestions.length),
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

        // Completed Success Panel OR Question Cards + Save CTA
        AnimatedSwitcher(
          duration: Duration(milliseconds: reduceMotion ? 0 : 260),
          child: alreadyDone
              ? _buildDailyCompletedPanel(
                  record: todayRecord,
                  isSi: isSi,
                  reduceMotion: reduceMotion,
                )
              : Column(
                  key: ValueKey('daily_form_${_selectedSlot.apiValue}'),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (int i = 0; i < slotQuestions.length; i++) ...[
                      _buildDailyQuestionCard(
                        index: i + 1,
                        question: slotQuestions[i],
                        isSi: isSi,
                        isCompact: isCompact,
                      ),
                      const SizedBox(height: 16),
                    ],
                    const SizedBox(height: 4),
                    _buildPrimarySubmitButton(
                      isSubmitting: _isSubmitting,
                      icon: LucideIcons.checkCircle2,
                      label: isSi
                          ? '${_selectedSlot.label(isSinhala: true)} පරීක්ෂාව සුරකින්න'
                          : 'Save ${_selectedSlot.label(isSinhala: false)} Check-in',
                      onPressed: () => _submitDailyCheckIn(isSi: isSi),
                    ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildDailyCompletedPanel({
    required DailyLonelinessCheckInRecord record,
    required bool isSi,
    required bool reduceMotion,
  }) {
    return TweenAnimationBuilder<double>(
      key: ValueKey('daily_done_${_selectedSlot.apiValue}'),
      tween: Tween(begin: reduceMotion ? 1.0 : 0.94, end: 1.0),
      duration: Duration(milliseconds: reduceMotion ? 0 : 300),
      curve: Curves.easeOutCubic,
      builder: (context, scale, child) =>
          Transform.scale(scale: scale, child: child),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        decoration: BoxDecoration(
          color: _LonelinessPalette.completedBg,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: _LonelinessPalette.completedBorder,
            width: 1.5,
          ),
        ),
        child: Column(
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(
                  color: _LonelinessPalette.completedBorder,
                  width: 2,
                ),
              ),
              child: const Icon(
                LucideIcons.checkCircle2,
                size: 38,
                color: _LonelinessPalette.completedText,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              isSi
                  ? 'අද ${_selectedSlot.label(isSinhala: true)} දෛනික තනිකම පරීක්ෂාව සම්පූර්ණයි!'
                  : 'Today’s ${_selectedSlot.label(isSinhala: false)} Check-in is Complete!',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: _LonelinessPalette.completedText,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              isSi
                  ? 'ඔබගේ හැඟීම් බෙදා ගත්තාට ස්තුතියි. අද මෙම වේලාව සඳහා නැවත පිළිතුරු දීම අවශ්‍ය නොවේ.'
                  : 'Thank you for sharing how you feel. Duplicate submissions for this time slot are prevented.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 15.5,
                color: AppColors.body,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _LonelinessPalette.completedBorder),
              ),
              child: Text(
                isSi
                    ? 'දෛනික පරීක්ෂා ලකුණු: ${record.totalScore} / 6'
                    : 'Daily Check-in Score: ${record.totalScore} / 6',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: _LonelinessPalette.completedText,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDailyQuestionCard({
    required int index,
    required DailyLonelinessQuestion question,
    required bool isSi,
    required bool isCompact,
  }) {
    final selected = _dailyAnswers[question.id];
    final optionButtons = DailyLonelinessOption.values.map((opt) {
      return _QuestionOptionButton(
        label: opt.label(isSinhala: isSi),
        selected: selected == opt,
        onTap: () => setState(() => _dailyAnswers[question.id] = opt),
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
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: selected != null
                      ? AppColors.primary
                      : _LonelinessPalette.softLavender,
                  borderRadius: BorderRadius.circular(11),
                ),
                alignment: Alignment.center,
                child: Text(
                  '$index',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: selected != null ? Colors.white : AppColors.primary,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  question.text(isSinhala: isSi),
                  style: TextStyle(
                    fontSize: isCompact ? 18.5 : 20.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                    height: 1.4,
                  ),
                ),
              ),
            ],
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
      child: SizedBox(
        height: 60,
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
              fontSize: 18,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.2,
            ),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            disabledBackgroundColor: AppColors.primary.withValues(alpha: 0.55),
            disabledForegroundColor: Colors.white,
            elevation: 2,
            shadowColor: AppColors.primary.withValues(alpha: 0.30),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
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
                icon: const Icon(LucideIcons.arrowLeft, size: 15),
                label: Text(
                  isSi ? 'ආපසු' : 'Back',
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.navy,
                  backgroundColor: Colors.white.withValues(alpha: 0.92),
                  side: const BorderSide(color: _LonelinessPalette.cardBorder),
                  minimumSize: const Size(0, 40),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          isSi
              ? 'ඔබේ සිතේ සුවතාව අපට වැදගත්'
              : 'Your Emotional Wellbeing Matters',
          style: TextStyle(
            fontSize: isCompact ? 26 : 31,
            fontWeight: FontWeight.w800,
            color: AppColors.navy,
            height: 1.18,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          isSi
              ? 'ඔබ වෙනුවෙන් සන්සුන් මොහොතක් වෙන් කරගන්න. අද ඔබට දැනෙන සම්බන්ධතාව සහ සහයෝගය සරලව සටහන් කරන්න.'
              : 'Take a gentle moment for yourself. Let’s understand how connected and supported you feel today.',
          style: const TextStyle(
            fontSize: 15.5,
            color: AppColors.body,
            height: 1.48,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              LucideIcons.sparkles,
              size: 16,
              color: AppColors.primary,
            ),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                isSi
                    ? 'ඔබේ සෑම හැඟීමක්ම වටිනවා. ඔබ කිසිදා තනි නැහැ.'
                    : 'Every feeling matters. You are never alone.',
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
            ),
          ],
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
        gradient: const LinearGradient(
          colors: [_LonelinessPalette.cream, _LonelinessPalette.softLavender],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: _LonelinessPalette.cardBorder, width: 1.3),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.08),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(23),
        child: isCompact
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
                    child: textBlock,
                  ),
                  SizedBox(height: 200, child: heroPhoto),
                ],
              )
            : ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 256),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    return Stack(
                      alignment: Alignment.centerLeft,
                      children: [
                        Positioned(
                          top: 0,
                          bottom: 0,
                          right: 0,
                          left: constraints.maxWidth * 0.40,
                          child: heroPhoto,
                        ),
                        Positioned(
                          top: 0,
                          bottom: 0,
                          right: 0,
                          left: constraints.maxWidth * 0.40,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.centerLeft,
                                end: Alignment.centerRight,
                                colors: [
                                  _LonelinessPalette.cream,
                                  _LonelinessPalette.cream.withValues(
                                    alpha: 0.82,
                                  ),
                                  Colors.transparent,
                                ],
                                stops: const [0.0, 0.22, 0.52],
                              ),
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 30,
                            vertical: 26,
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
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: BorderRadius.circular(20),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: selected ? AppColors.primary : Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: selected
                      ? AppColors.primary
                      : (_hovered
                            ? AppColors.primary.withValues(alpha: 0.5)
                            : _LonelinessPalette.cardBorder),
                  width: selected ? 2 : 1.3,
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withValues(
                      alpha: selected ? 0.22 : (_hovered ? 0.08 : 0.04),
                    ),
                    blurRadius: selected ? 20 : 12,
                    offset: Offset(0, selected ? 7 : 4),
                  ),
                ],
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: selected
                          ? Colors.white.withValues(alpha: 0.18)
                          : _LonelinessPalette.softLavender,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      widget.icon,
                      size: 24,
                      color: selected ? Colors.white : AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                widget.title,
                                style: TextStyle(
                                  fontSize: 17.5,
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
                                size: 20,
                                color: Colors.white,
                              ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Text(
                          widget.description,
                          style: TextStyle(
                            fontSize: 14,
                            color: selected
                                ? Colors.white.withValues(alpha: 0.92)
                                : AppColors.body,
                            height: 1.35,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: widget.badges.map((b) {
                            return Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: selected
                                    ? Colors.white.withValues(alpha: 0.18)
                                    : _LonelinessPalette.cream,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: selected
                                      ? Colors.white.withValues(alpha: 0.28)
                                      : _LonelinessPalette.cardBorder,
                                ),
                              ),
                              child: Text(
                                b,
                                style: TextStyle(
                                  fontSize: 12,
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
  final bool isSelected;
  final bool isCompleted;
  final bool isSi;
  final VoidCallback onTap;

  const _TimeSlotCard({
    required this.slot,
    required this.imageAsset,
    required this.title,
    required this.subtitle,
    required this.isSelected,
    required this.isCompleted,
    required this.isSi,
    required this.onTap,
  });

  @override
  State<_TimeSlotCard> createState() => _TimeSlotCardState();
}

class _TimeSlotCardState extends State<_TimeSlotCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: widget.isSelected,
      label: '${widget.title} ${widget.subtitle}',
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
              duration: const Duration(milliseconds: 220),
              decoration: BoxDecoration(
                color: widget.isSelected
                    ? _LonelinessPalette.softLavender
                    : Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: widget.isSelected
                      ? AppColors.primary
                      : (_hovered
                            ? AppColors.primary.withValues(alpha: 0.45)
                            : _LonelinessPalette.cardBorder),
                  width: widget.isSelected ? 2.2 : 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withValues(
                      alpha: widget.isSelected
                          ? 0.14
                          : (_hovered ? 0.08 : 0.04),
                    ),
                    blurRadius: widget.isSelected ? 18 : 10,
                    offset: Offset(0, widget.isSelected ? 6 : 3),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: 112,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          AnimatedScale(
                            scale: _hovered ? 1.04 : 1.0,
                            duration: const Duration(milliseconds: 240),
                            child: Image.asset(
                              widget.imageAsset,
                              fit: BoxFit.cover,
                              alignment: const Alignment(0.0, -0.2),
                              errorBuilder: (_, _, _) => Container(
                                color: _LonelinessPalette.sageTint,
                                alignment: Alignment.center,
                                child: Text(
                                  widget.slot.emoji,
                                  style: const TextStyle(fontSize: 34),
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            top: 10,
                            right: 10,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: widget.isCompleted
                                    ? _LonelinessPalette.completedBg
                                    : Colors.white.withValues(alpha: 0.92),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: widget.isCompleted
                                      ? _LonelinessPalette.completedBorder
                                      : _LonelinessPalette.cardBorder,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    widget.isCompleted
                                        ? LucideIcons.checkCircle2
                                        : LucideIcons.clock,
                                    size: 13,
                                    color: widget.isCompleted
                                        ? _LonelinessPalette.completedText
                                        : AppColors.muted,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    widget.isCompleted
                                        ? (widget.isSi
                                              ? 'සම්පූර්ණයි'
                                              : 'Completed')
                                        : (widget.isSi ? 'සූදානම්' : 'Pending'),
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: widget.isCompleted
                                          ? _LonelinessPalette.completedText
                                          : AppColors.navy,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                      child: Row(
                        children: [
                          Text(
                            widget.slot.emoji,
                            style: const TextStyle(fontSize: 22),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.title,
                                  style: const TextStyle(
                                    fontSize: 17.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.navy,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  widget.subtitle,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    color: AppColors.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (widget.isSelected)
                            const Icon(
                              LucideIcons.checkCircle2,
                              size: 20,
                              color: AppColors.primary,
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
              duration: const Duration(milliseconds: 180),
              constraints: const BoxConstraints(minHeight: 60),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(
                color: selected
                    ? AppColors.primary
                    : (_hovered
                          ? _LonelinessPalette.softLavender
                          : _LonelinessPalette.cream),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: selected
                      ? AppColors.primary
                      : (_hovered
                            ? AppColors.primary.withValues(alpha: 0.5)
                            : _LonelinessPalette.cardBorder),
                  width: selected ? 2.2 : 1.3,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    selected ? LucideIcons.checkCircle2 : LucideIcons.circle,
                    size: 19,
                    color: selected ? Colors.white : AppColors.muted,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      widget.label,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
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
