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
    final auth = ref.watch(authProvider).state;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildHeader(isSi: isSi, isElder: auth.isElder),
                  const SizedBox(height: 18),
                  _buildModeSwitcher(isSi),
                  if (_statusMessage != null) ...[
                    const SizedBox(height: 14),
                    _buildStatusBanner(_statusMessage!, _statusIsError),
                  ],
                  const SizedBox(height: 18),
                  if (_isLoading)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.all(40),
                        child: CircularProgressIndicator(
                          color: AppColors.primary,
                        ),
                      ),
                    )
                  else if (_selectedTab == 0)
                    _buildDailyCheckInSection(isSi)
                  else
                    _buildFormalUcla3Section(isSi),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader({required bool isSi, required bool isElder}) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Colors.white, Color(0xFFFAF8FF)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFDCD3F8), width: 1.3),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.06),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: AppColors.lavenderBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFDCD3F8)),
            ),
            child: const Icon(
              LucideIcons.heartHandshake,
              color: AppColors.primary,
              size: 26,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isSi
                      ? 'තනිකම ඇගයීම් මධ්‍යස්ථානය'
                      : 'Loneliness Check-in & UCLA-3',
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  isSi
                      ? 'ඔබට දැනෙන හැඟීම් පහසුවෙන් සටහන් කරන්න. මෙය Q1–Q10 මානසික සුවතා ප්‍රශ්නාවලියෙන් වෙන්ව ක්‍රියාත්මක වේ.'
                      : 'A calm, separate space to check in on feelings of loneliness — kept distinct from the Q1–Q10 Emotional Wellness check and Social Audit.',
                  style: const TextStyle(
                    fontSize: 15,
                    color: AppColors.body,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          OutlinedButton.icon(
            onPressed: () {
              if (isElder) {
                context.go('/dashboard/elder-home');
              } else {
                context.go('/dashboard/emotional');
              }
            },
            icon: const Icon(LucideIcons.arrowLeft, size: 16),
            label: Text(isSi ? 'ආපසු' : 'Back'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.primary,
              side: const BorderSide(color: Color(0xFFDCD3F8)),
              minimumSize: const Size(0, 44),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModeSwitcher(bool isSi) {
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFDCD3F8)),
      ),
      child: Row(
        children: [
          Expanded(
            child: _buildTabButton(
              selected: _selectedTab == 0,
              icon: LucideIcons.sunMedium,
              title: isSi
                  ? 'දෛනික තනිකම පරීක්ෂාව'
                  : 'Daily Loneliness Check-in',
              subtitle: isSi
                  ? 'උදෑසන • දහවල් • රාත්‍රී'
                  : 'Morning • Afternoon • Night',
              onTap: () => setState(() {
                _selectedTab = 0;
                _statusMessage = null;
              }),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _buildTabButton(
              selected: _selectedTab == 1,
              icon: LucideIcons.clipboardCheck,
              title: isSi
                  ? 'UCLA-3 තනිකම ඇගයීම'
                  : 'UCLA-3 Loneliness Assessment',
              subtitle: isSi
                  ? 'විධිමත් ප්‍රශ්න 3 (සතියකට වරක්)'
                  : 'Formal 3-Item Scale (Periodic)',
              onTap: () => setState(() {
                _selectedTab = 1;
                _statusMessage = null;
              }),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabButton({
    required bool selected,
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Material(
      color: selected ? AppColors.primary : Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Icon(
                icon,
                size: 20,
                color: selected ? Colors.white : AppColors.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: selected ? Colors.white : AppColors.navy,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: selected
                            ? Colors.white.withValues(alpha: 0.9)
                            : AppColors.muted,
                      ),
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

  Widget _buildStatusBanner(String message, bool isError) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: isError ? const Color(0xFFFEF2F2) : const Color(0xFFECFDF5),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isError ? const Color(0xFFFECACA) : const Color(0xFFA7F3D0),
        ),
      ),
      child: Row(
        children: [
          Icon(
            isError ? LucideIcons.alertCircle : LucideIcons.checkCircle2,
            color: isError ? const Color(0xFFDC2626) : const Color(0xFF059669),
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: isError
                    ? const Color(0xFF991B1B)
                    : const Color(0xFF065F46),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDailyCheckInSection(bool isSi) {
    final slotQuestions = LonelinessAssessmentService.questionsForSlot(
      _selectedSlot,
    );
    final todayRecord = _summary?.todayCheckIns[_selectedSlot];
    final alreadyDone = todayRecord != null && todayRecord.isCompleted;
    final answeredCount = slotQuestions
        .where((q) => _dailyAnswers[q.id] != null)
        .length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Time Slot Selector (Morning / Afternoon / Night)
        Row(
          children: LonelinessTimeSlot.values.map((slot) {
            final isSelected = slot == _selectedSlot;
            final slotRec = _summary?.todayCheckIns[slot];
            final done = slotRec != null && slotRec.isCompleted;
            return Expanded(
              child: Padding(
                padding: EdgeInsets.only(
                  right: slot == LonelinessTimeSlot.night ? 0 : 10,
                ),
                child: Material(
                  color: isSelected ? AppColors.lavenderBg : Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => setState(() {
                      _selectedSlot = slot;
                      _statusMessage = null;
                      _prefillSlotAnswersIfIncomplete();
                    }),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isSelected
                              ? AppColors.primary
                              : const Color(0xFFDCD3F8),
                          width: isSelected ? 2 : 1.2,
                        ),
                      ),
                      child: Column(
                        children: [
                          Text(
                            slot.emoji,
                            style: const TextStyle(fontSize: 22),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            slot.label(isSinhala: isSi),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: AppColors.navy,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            done
                                ? (isSi ? 'සම්පූර්ණයි ✓' : 'Completed ✓')
                                : (isSi ? 'සූදානම්' : 'Pending'),
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: done
                                  ? const Color(0xFF059669)
                                  : AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 16),

        // Progress & Disclaimer Bar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFDCD3F8)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    isSi
                        ? '${_selectedSlot.emoji} ${_selectedSlot.label(isSinhala: true)} පරීක්ෂාව — පිළිතුරු $answeredCount / ${slotQuestions.length}'
                        : '${_selectedSlot.emoji} ${_selectedSlot.label(isSinhala: false)} Check-in — Answered $answeredCount / ${slotQuestions.length}',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppColors.navy,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: alreadyDone
                      ? 1.0
                      : answeredCount / slotQuestions.length,
                  minHeight: 8,
                  color: AppColors.primary,
                  backgroundColor: AppColors.lavenderBg,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                isSi
                    ? 'සටහන: මෙය CAREVORA දෛනික තනිකම පරීක්ෂාවයි (විධිමත් UCLA-3 ඇගයීමෙන් වෙන්ව සටහන් වේ).'
                    : 'Note: Proposed CAREVORA Daily Loneliness Check-in (tracked separately from the validated UCLA-3 scale).',
                style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        if (alreadyDone)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: const Color(0xFFECFDF5),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFA7F3D0)),
            ),
            child: Column(
              children: [
                const Icon(
                  LucideIcons.checkCircle2,
                  size: 42,
                  color: Color(0xFF059669),
                ),
                const SizedBox(height: 10),
                Text(
                  isSi
                      ? 'අද ${_selectedSlot.label(isSinhala: true)} දෛනික තනිකම පරීක්ෂාව සම්පූර්ණයි!'
                      : 'Today’s ${_selectedSlot.label(isSinhala: false)} Check-in is Complete!',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF065F46),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  isSi
                      ? 'ලකුණු: ${todayRecord.totalScore} / 6 (අද දින මෙම වේලාව සඳහා නැවත ඉදිරිපත් කිරීම අවශ්‍ය නොවේ).'
                      : 'Daily Check-in Score: ${todayRecord.totalScore} / 6 (duplicate submissions for this time slot are prevented).',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 15,
                    color: Color(0xFF047857),
                  ),
                ),
              ],
            ),
          )
        else ...[
          for (int i = 0; i < slotQuestions.length; i++) ...[
            _buildDailyQuestionCard(
              index: i + 1,
              question: slotQuestions[i],
              isSi: isSi,
            ),
            const SizedBox(height: 14),
          ],
          const SizedBox(height: 6),
          SizedBox(
            height: 58,
            child: ElevatedButton.icon(
              onPressed: _isSubmitting
                  ? null
                  : () => _submitDailyCheckIn(isSi: isSi),
              icon: _isSubmitting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(LucideIcons.check, size: 22),
              label: Text(
                isSi
                    ? '${_selectedSlot.label(isSinhala: true)} පරීක්ෂාව සුරකින්න'
                    : 'Save ${_selectedSlot.label(isSinhala: false)} Check-in',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildDailyQuestionCard({
    required int index,
    required DailyLonelinessQuestion question,
    required bool isSi,
  }) {
    final selected = _dailyAnswers[question.id];
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: selected != null ? AppColors.primary : const Color(0xFFDCD3F8),
          width: selected != null ? 1.6 : 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.05),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$index. ${question.text(isSinhala: isSi)}',
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: DailyLonelinessOption.values.map((opt) {
              final isChosen = selected == opt;
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(
                    right: opt == DailyLonelinessOption.often ? 0 : 10,
                  ),
                  child: SizedBox(
                    height: 56,
                    child: OutlinedButton(
                      onPressed: () =>
                          setState(() => _dailyAnswers[question.id] = opt),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: isChosen
                            ? AppColors.primary
                            : const Color(0xFFFAF8FF),
                        foregroundColor: isChosen
                            ? Colors.white
                            : AppColors.navy,
                        side: BorderSide(
                          color: isChosen
                              ? AppColors.primary
                              : const Color(0xFFDCD3F8),
                          width: isChosen ? 2 : 1.2,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Text(
                        opt.label(isSinhala: isSi),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildFormalUcla3Section(bool isSi) {
    final latest = _summary?.latestFormalUcla3;
    final freq = _summary?.ucla3FrequencyDays ?? 7;
    final nextDate = _summary?.nextRecommendedUcla3Date;
    final isDue = _summary?.ucla3Due ?? true;
    final answered = _ucla3Answers.values.where((v) => v != null).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Scale Header & Schedule Info
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFDCD3F8)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.lavenderBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      isSi ? 'UCLA-3 තනිකම ඇගයීම (Hughes et al., 2004)' : 'UCLA-3 Loneliness Assessment (Hughes et al., 2004)',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: isDue
                          ? const Color(0xFFFEF3C7)
                          : const Color(0xFFECFDF5),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      isDue
                          ? (isSi
                                ? 'සෑම දින $freq කට වරක් • දැන් සම්පූර්ණ කළ හැකිය'
                                : 'Every $freq days • Due now')
                          : (isSi
                                ? 'ඊළඟ නිර්දේශිත දිනය: $nextDate'
                                : 'Next scheduled: $nextDate'),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: isDue
                            ? const Color(0xFF92400E)
                            : const Color(0xFF065F46),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                isSi
                    ? LonelinessAssessmentService.ucla3LeadInSi
                    : LonelinessAssessmentService.ucla3LeadInEn,
                style: const TextStyle(
                  fontSize: 15.5,
                  color: AppColors.navy,
                  fontWeight: FontWeight.w600,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                isSi
                    ? 'පර්යේෂණ සටහන: සිංහල පරිවර්තනය සායනිකව තහවුරු කිරීමට පෙර නිල පරිවර්තන/පසු-පරිවර්තන (back-translation) සහ වැඩිහිටි අවබෝධ පරීක්ෂණ අවශ්‍ය වේ.'
                    : 'Research Note: Original English wording follows Hughes et al. (2004) (Hardly ever = 1, Some of the time = 2, Often = 3; Total 3–9). Sinhala text is a working translation pending formal back-translation validation.',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.muted,
                  height: 1.35,
                ),
              ),
              if (latest != null && latest.isCompleted) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFAF8FF),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFDCD3F8)),
                  ),
                  child: Text(
                    isSi
                        ? 'අවසන් UCLA-3 වාර්තාව (${latest.assessedDate}): ලකුණු ${latest.rawScore}/9 (${latest.normalizedIndicator?.toStringAsFixed(1)}% රේඛීය දර්ශකය)'
                        : 'Latest UCLA-3 (${latest.assessedDate}): Raw Score ${latest.rawScore}/9 (${latest.normalizedIndicator?.toStringAsFixed(1)}% linear indicator • ${latest.category == 'LONELY' ? 'Elevated (6–9)' : 'Low / Below Threshold (3–5)'})',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.navy,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Progress Bar
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: answered / 3.0,
            minHeight: 8,
            color: AppColors.primary,
            backgroundColor: AppColors.lavenderBg,
          ),
        ),
        const SizedBox(height: 16),

        for (
          int i = 0;
          i < LonelinessAssessmentService.ucla3Questions.length;
          i++
        ) ...[
          _buildUcla3QuestionCard(
            index: i + 1,
            question: LonelinessAssessmentService.ucla3Questions[i],
            isSi: isSi,
          ),
          const SizedBox(height: 14),
        ],

        const SizedBox(height: 6),
        SizedBox(
          height: 58,
          child: ElevatedButton.icon(
            onPressed: _isSubmitting
                ? null
                : () => _submitFormalUcla3(isSi: isSi),
            icon: _isSubmitting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Colors.white,
                    ),
                  )
                : const Icon(LucideIcons.clipboardCheck, size: 22),
            label: Text(
              isSi ? 'UCLA-3 ඇගයීම සුරකින්න' : 'Save UCLA-3 Assessment',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildUcla3QuestionCard({
    required int index,
    required Ucla3Question question,
    required bool isSi,
  }) {
    final selected = _ucla3Answers[question.id];
    final options = <(int, String, String)>[
      (1, 'Hardly ever', 'කලාතුරකින් හෝ නැත'),
      (2, 'Some of the time', 'සමහර විට'),
      (3, 'Often', 'නිතරම'),
    ];

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: selected != null ? AppColors.primary : const Color(0xFFDCD3F8),
          width: selected != null ? 1.6 : 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$index. ${question.text(isSinhala: isSi)}',
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: options.map((entry) {
              final val = entry.$1;
              final label = isSi ? entry.$3 : entry.$2;
              final isChosen = selected == val;
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: val == 3 ? 0 : 10),
                  child: SizedBox(
                    height: 58,
                    child: OutlinedButton(
                      onPressed: () =>
                          setState(() => _ucla3Answers[question.id] = val),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: isChosen
                            ? AppColors.primary
                            : const Color(0xFFFAF8FF),
                        foregroundColor: isChosen
                            ? Colors.white
                            : AppColors.navy,
                        side: BorderSide(
                          color: isChosen
                              ? AppColors.primary
                              : const Color(0xFFDCD3F8),
                          width: isChosen ? 2 : 1.2,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Text(
                        '$label ($val)',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}
