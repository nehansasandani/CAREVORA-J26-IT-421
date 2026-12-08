import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/localization/app_language.dart';
import '../../../core/theme/app_colors.dart';
import '../../auth/application/auth_controller.dart';
import '../application/elder_reason_recommendation_service.dart';
import '../application/emotional_assessment_service.dart';

/// Elder Dashboard page showing today's personalized recommendations with clear
/// "complete before [time]" guidance based on what the elder marked.
class ElderRecommendationsPage extends ConsumerStatefulWidget {
  const ElderRecommendationsPage({super.key});

  @override
  ConsumerState<ElderRecommendationsPage> createState() =>
      _ElderRecommendationsPageState();
}

class _ElderRecommendationsPageState
    extends ConsumerState<ElderRecommendationsPage> {
  bool _isLoading = true;
  Map<String, RecommendationActivityLog> _activityLogs =
      <String, RecommendationActivityLog>{};

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    if (mounted) setState(() => _isLoading = true);

    await EmotionalAssessmentService.loadElderAssessmentSummaries();
    final logs = await ElderReasonRecommendationService.loadActivityLogs();
    final auth = ref.read(authProvider).state;

    final Map<int, String> fallbackNames = {};
    if (auth.residentId != null &&
        auth.userName != null &&
        auth.userName!.trim().isNotEmpty) {
      fallbackNames[auth.residentId!] = auth.userName!.trim();
    }
    await EmotionalAssessmentService.syncRecentBackendElderSummaries(
      token: auth.token,
      fallbackResidents: fallbackNames,
    );

    if (!mounted) return;
    setState(() {
      _activityLogs = logs;
      _isLoading = false;
    });
  }

  DateTime? _parseTs(String? iso) {
    if (iso == null || iso.trim().isEmpty) return null;
    return DateTime.tryParse(iso.trim())?.toLocal();
  }

  bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  String _cleanName(String s) {
    return s
        .toLowerCase()
        .replaceAll('mrs.', '')
        .replaceAll('mr.', '')
        .replaceAll('ms.', '')
        .replaceAll('dr.', '')
        .trim();
  }

  bool _belongsToElder(Map<String, dynamic> summary, AuthState auth) {
    final sId = summary['residentId']?.toString().trim() ?? '';
    if (auth.residentId != null && sId == auth.residentId.toString()) {
      return true;
    }
    final userName = auth.userName?.trim() ?? '';
    final sName = summary['residentName']?.toString().trim() ?? '';
    if (userName.isNotEmpty && sName.isNotEmpty) {
      final cleanUser = _cleanName(userName);
      final cleanSum = _cleanName(sName);
      if (cleanUser == cleanSum ||
          cleanSum.contains(cleanUser) ||
          cleanUser.contains(cleanSum)) {
        return true;
      }
    }
    return false;
  }

  String _formatTodayHeaderDate(DateTime now, bool isSinhala) {
    if (isSinhala) {
      const siMonths = [
        'ජනවාරි',
        'පෙබරවාරි',
        'මාර්තු',
        'අප්‍රේල්',
        'මැයි',
        'ජූනි',
        'ජූලි',
        'අගෝස්තු',
        'සැප්තැම්බර්',
        'ඔක්තෝබර්',
        'නොවැම්බර්',
        'දෙසැම්බර්',
      ];
      return '${now.year} ${siMonths[now.month - 1]} ${now.day}';
    }
    const enMonths = [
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
    return '${now.day} ${enMonths[now.month - 1]} ${now.year}';
  }

  IconData _iconForKey(String key) {
    switch (key) {
      case 'medical':
        return LucideIcons.stethoscope;
      case 'family_call':
        return LucideIcons.phoneCall;
      case 'companion':
        return LucideIcons.users;
      case 'music':
        return LucideIcons.music;
      case 'calm':
        return LucideIcons.wind;
      case 'hearing':
        return LucideIcons.ear;
      case 'peace':
        return LucideIcons.bookOpen;
      case 'garden':
        return LucideIcons.trees;
      default:
        return LucideIcons.heartHandshake;
    }
  }

  Future<void> _startActivity(String summaryKey, String recId) async {
    final updated = await ElderReasonRecommendationService.startActivity(
      '$summaryKey::$recId',
    );
    if (!mounted) return;
    setState(() {
      _activityLogs = updated;
    });
  }

  Future<void> _finishActivity(String summaryKey, String recId) async {
    final updated = await ElderReasonRecommendationService.finishActivity(
      '$summaryKey::$recId',
    );
    if (!mounted) return;
    setState(() {
      _activityLogs = updated;
    });
  }

  Future<void> _toggleCompleted(String summaryKey, String recId) async {
    await ElderReasonRecommendationService.toggleCompletedKey(
      '$summaryKey::$recId',
    );
    final updated = await ElderReasonRecommendationService.loadActivityLogs();
    if (!mounted) return;
    setState(() {
      _activityLogs = updated;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isSinhala = ref.watch(languageProvider).isSinhala;
    final auth = ref.watch(authProvider).state;
    final now = DateTime.now();

    return ValueListenableBuilder<List<Map<String, dynamic>>>(
      valueListenable: EmotionalAssessmentService.liveElderSummariesNotifier,
      builder: (context, rawSummaries, _) {
        final elderSummaries = rawSummaries
            .where((s) => _belongsToElder(s, auth))
            .map((e) => EmotionalAssessmentService.applyFixedMultimodalFormula(e))
            .toList()
          ..sort((a, b) {
            final ta = _parseTs(a['timestamp']?.toString()) ?? DateTime(2000);
            final tb = _parseTs(b['timestamp']?.toString()) ?? DateTime(2000);
            return tb.compareTo(ta);
          });

        final todaySummaries = elderSummaries.where((s) {
          final ts = _parseTs(s['timestamp']?.toString());
          return ts != null && _isSameDay(ts, now);
        }).toList();

        // Prefer today's session; fallback to latest session if elder already took one.
        final Map<String, dynamic>? activeSummary = todaySummaries.isNotEmpty
            ? todaySummaries.first
            : (elderSummaries.isNotEmpty ? elderSummaries.first : null);
        final bool isFromToday = todaySummaries.isNotEmpty;

        final List<CaregiverReasonRecommendation> recs = activeSummary != null
            ? ElderReasonRecommendationService.generateFromSummary(activeSummary)
            : const <CaregiverReasonRecommendation>[];

        final String summaryKey = activeSummary?['summaryKey']?.toString() ??
            'elder_${auth.residentId ?? 'guest'}';
        final DateTime anchorTime =
            _parseTs(activeSummary?['timestamp']?.toString()) ?? now;

        final int completedCount = recs
            .where((r) => _activityLogs['$summaryKey::${r.id}']?.isCompleted == true)
            .length;

        final String elderDisplayName = (auth.userName?.trim().isNotEmpty == true)
            ? auth.userName!.trim()
            : (activeSummary?['residentName']?.toString() ??
                (isSinhala ? 'ඔබ' : 'Friend'));

        return SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeroHeader(
                elderName: elderDisplayName,
                now: now,
                totalCount: recs.length,
                completedCount: completedCount,
                isSinhala: isSinhala,
              ),
              const SizedBox(height: 18),
              if (_isLoading)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 48),
                    child: CircularProgressIndicator(),
                  ),
                )
              else if (activeSummary == null)
                _buildEmptyTodayCard(isSinhala: isSinhala, hasHistory: false)
              else ...[
                _buildTodayScheduleBanner(
                  isSinhala: isSinhala,
                  isFromToday: isFromToday,
                  anchorTime: anchorTime,
                  totalCount: recs.length,
                  completedCount: completedCount,
                ),
                const SizedBox(height: 16),
                if (recs.isEmpty)
                  _buildAllGoodTodayCard(isSinhala: isSinhala)
                else
                  ...List.generate(recs.length, (index) {
                    final rec = recs[index];
                    final deadline =
                        ElderReasonRecommendationService.computeTodayDeadline(
                      rec,
                      anchorTime,
                      slotIndex: index,
                      nowOverride: now,
                    );
                    final log = _activityLogs['$summaryKey::${rec.id}'];
                    return _buildElderRecommendationCard(
                      rec: rec,
                      deadline: deadline,
                      now: now,
                      log: log,
                      isSinhala: isSinhala,
                      onStart: () => _startActivity(summaryKey, rec.id),
                      onFinish: () => _finishActivity(summaryKey, rec.id),
                      onToggleDone: () => _toggleCompleted(summaryKey, rec.id),
                    );
                  }),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildHeroHeader({
    required String elderName,
    required DateTime now,
    required int totalCount,
    required int completedCount,
    required bool isSinhala,
  }) {
    final dateStr = _formatTodayHeaderDate(now, isSinhala);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF6D28D9), Color(0xFF4F46E5), Color(0xFF0D9488)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.2),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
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
              Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(
                  LucideIcons.sparkles,
                  color: Colors.white,
                  size: 28,
                ),
              ),
              const SizedBox(width: 14),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isSinhala
                          ? 'අද දවසේ ඔබේ නිර්දේශ (Recommendations)'
                          : "Today's Recommendations for You",
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isSinhala
                          ? '$elderName • අද ($dateStr) පහත වේලාවන්ට පෙර සිදු කරන්න'
                          : '$elderName • Complete today ($dateStr) before the suggested times',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.white.withValues(alpha: 0.92),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.35),
                  ),
                ),
                child: Text(
                  isSinhala
                      ? 'සම්පූර්ණයි: $completedCount / $totalCount'
                      : 'Completed: $completedCount / $totalCount',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              IconButton(
                tooltip: isSinhala ? 'නැවුම් කරන්න' : 'Refresh',
                onPressed: _loadData,
                style: IconButton.styleFrom(
                  backgroundColor: Colors.white.withValues(alpha: 0.2),
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(LucideIcons.refreshCw, size: 18),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTodayScheduleBanner({
    required bool isSinhala,
    required bool isFromToday,
    required DateTime anchorTime,
    required int totalCount,
    required int completedCount,
  }) {
    final hh = anchorTime.hour % 12 == 0 ? 12 : anchorTime.hour % 12;
    final mm = anchorTime.minute.toString().padLeft(2, '0');
    final siPeriod = anchorTime.hour >= 12 ? 'ප.ව.' : 'පෙ.ව.';
    final enPeriod = anchorTime.hour >= 12 ? 'PM' : 'AM';
    final timeStr = isSinhala ? '$siPeriod $hh:$mm' : '$hh:$mm $enPeriod';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      decoration: BoxDecoration(
        color: const Color(0xFFF5F3FF),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFDDD6FE)),
      ),
      child: Row(
        children: [
          const Icon(
            LucideIcons.clock,
            size: 20,
            color: AppColors.primary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              isFromToday
                  ? (isSinhala
                      ? 'අද $timeStr ට ඔබ ලබා දුන් හැඟීම් අනුව, අද දවස තුළ පහත වේලාවන්ට ඉස්සෙල්ලා මේවා කරන්න:'
                      : 'Based on your check-in at $timeStr today, try to complete each step before its suggested time:')
                  : (isSinhala
                      ? 'ඔබගේ මෑත සුවතා පරීක්ෂාව අනුව අද දවසට ගැළපෙන නිර්දේශ පහතින් දැක්වේ:'
                      : "Here are today's recommended comfort activities from your recent wellness check-in:"),
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.navy,
                height: 1.4,
              ),
            ),
          ),
          if (totalCount > 0 && completedCount == totalCount) ...[
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: AppColors.riskLowBg,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(
                isSinhala ? 'අද සියල්ල හරි! 🌟' : 'All Done Today! 🌟',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF15803D),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildElderRecommendationCard({
    required CaregiverReasonRecommendation rec,
    required DateTime deadline,
    required DateTime now,
    required RecommendationActivityLog? log,
    required bool isSinhala,
    required VoidCallback onStart,
    required VoidCallback onFinish,
    required VoidCallback onToggleDone,
  }) {
    final bool isDone = log?.isCompleted == true;
    final bool isInProgress = log?.isInProgress == true;
    final DateTime? startedAt = log?.startedAt;
    final DateTime? completedAt = log?.completedAt;
    final deadlineStr =
        ElderReasonRecommendationService.formatTodayDeadline(deadline, isSinhala);
    final statusCue = ElderReasonRecommendationService.deadlineStatusCue(
      deadline,
      isSinhala,
      nowOverride: now,
    );
    final bool hasRoute =
        rec.elderActionRoute != null && rec.elderActionRoute!.isNotEmpty;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDone ? const Color(0xFFF0FDF4) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDone
              ? AppColors.riskLow.withValues(alpha: 0.45)
              : rec.accentColor.withValues(alpha: 0.35),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: (isDone ? AppColors.riskLow : rec.accentColor)
                .withValues(alpha: 0.08),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top "Do Before Time" pill row
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 8,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: isDone
                      ? AppColors.riskLowBg
                      : rec.accentColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(
                    color: isDone
                        ? AppColors.riskLow.withValues(alpha: 0.35)
                        : rec.accentColor.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isDone ? LucideIcons.circleCheck : LucideIcons.alarmClock,
                      size: 16,
                      color: isDone ? AppColors.riskLow : rec.accentColor,
                    ),
                    const SizedBox(width: 7),
                    Text(
                      isDone
                          ? (isSinhala
                              ? 'සම්පූර්ණයි ✓ ($deadlineStr)'
                              : 'Completed ✓ ($deadlineStr)')
                          : (isSinhala
                              ? '$deadlineStr කරන්න'
                              : deadlineStr),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: isDone ? const Color(0xFF15803D) : rec.accentColor,
                      ),
                    ),
                  ],
                ),
              ),
              if (!isDone)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFBEB),
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(color: const Color(0xFFFDE68A)),
                  ),
                  child: Text(
                    statusCue,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFB45309),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),

          // Main Title & Icon
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: isDone
                      ? Colors.white
                      : rec.softBackground,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: (isDone ? AppColors.riskLow : rec.accentColor)
                        .withValues(alpha: 0.25),
                  ),
                ),
                child: Icon(
                  _iconForKey(rec.iconKey),
                  size: 22,
                  color: isDone ? AppColors.riskLow : rec.accentColor,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isSinhala ? rec.elderTitleSi : rec.elderTitleEn,
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.navy,
                        decoration: isDone ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      isSinhala ? rec.elderActionSi : rec.elderActionEn,
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppColors.body,
                        height: 1.45,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          if (rec.matchedReasons.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.surfaceSecondary,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    isSinhala ? 'ඔබ තෝරාගත් හේතුව:' : 'Because you shared:',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.muted,
                    ),
                  ),
                  ...rec.matchedReasons.map(
                    (reason) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Text(
                        reason,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.navy,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          if (startedAt != null || completedAt != null) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: isDone
                    ? const Color(0xFFDCFCE7)
                    : const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isDone
                      ? const Color(0xFF86EFAC)
                      : const Color(0xFFBFDBFE),
                ),
              ),
              child: Wrap(
                spacing: 14,
                runSpacing: 6,
                children: [
                  if (startedAt != null)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          LucideIcons.play,
                          size: 15,
                          color: Color(0xFF2563EB),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          isSinhala
                              ? 'ආරම්භ කළ වේලාව: ${ElderReasonRecommendationService.formatActivityTime(startedAt, true)}'
                              : 'Started: ${ElderReasonRecommendationService.formatActivityTime(startedAt, false)}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF1E3A8A),
                          ),
                        ),
                      ],
                    ),
                  if (completedAt != null)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          LucideIcons.circleCheck,
                          size: 15,
                          color: Color(0xFF15803D),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          isSinhala
                              ? 'අවසන් කළ වේලාව: ${ElderReasonRecommendationService.formatActivityTime(completedAt, true)}'
                              : 'Finished: ${ElderReasonRecommendationService.formatActivityTime(completedAt, false)}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF14532D),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              if (!isDone && !isInProgress)
                ElevatedButton.icon(
                  onPressed: onStart,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2563EB),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 11,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(LucideIcons.play, size: 16),
                  label: Text(
                    isSinhala ? 'ආරම්භ කරන්න' : 'Start Activity',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                )
              else if (isInProgress)
                ElevatedButton.icon(
                  onPressed: onFinish,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.riskLow,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 11,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(LucideIcons.check, size: 16),
                  label: Text(
                    isSinhala ? 'අවසන් කළා ✓' : 'Finish Activity ✓',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                )
              else
                ElevatedButton.icon(
                  onPressed: onToggleDone,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.riskLow,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 11,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(LucideIcons.circleCheck, size: 16),
                  label: Text(
                    isSinhala ? 'සම්පූර්ණයි ✓' : 'Completed ✓',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              if (hasRoute)
                OutlinedButton.icon(
                  onPressed: () {
                    if (!isInProgress && !isDone) {
                      onStart();
                    }
                    context.go(rec.elderActionRoute!);
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: rec.accentColor,
                    side: BorderSide(
                      color: rec.accentColor.withValues(alpha: 0.5),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 15,
                      vertical: 11,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(LucideIcons.arrowRight, size: 16),
                  label: Text(
                    isSinhala
                        ? (rec.elderActionLabelSi ?? 'පිවිසෙන්න')
                        : (rec.elderActionLabelEn ?? 'Open Now'),
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyTodayCard({
    required bool isSinhala,
    required bool hasHistory,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.lavenderBg,
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Icon(
              LucideIcons.heartHandshake,
              size: 34,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            isSinhala
                ? 'අද දින සඳහා නිර්දේශ තවම සකස් වී නොමැත'
                : "Today's Recommendations Are Ready Once You Check In",
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            isSinhala
                ? 'මානසික සුවතා පරීක්ෂාවේදී ඔබට දැනෙන දේ තෝරාගත් පසු, අද දවසට ගැළපෙන නිර්දේශ සහ වේලාවන් මෙහි ස්වයංක්‍රීයව පෙන්වනු ඇත.'
                : 'Complete your emotional wellness check-in and tap how you feel — your personalized schedule for today will appear right here.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13.5,
              color: AppColors.body,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 18),
          ElevatedButton.icon(
            onPressed: () => context.go('/dashboard/emotional'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            icon: const Icon(LucideIcons.heart, size: 18),
            label: Text(
              isSinhala
                  ? 'මානසික සුවතා පරීක්ෂාවට යන්න'
                  : 'Go to Emotional Wellness',
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAllGoodTodayCard({required bool isSinhala}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.riskLowBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppColors.riskLow.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        children: [
          const Icon(LucideIcons.smile, size: 32, color: AppColors.riskLow),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              isSinhala
                  ? 'අද ඔබ ඉතා සතුටින් හා සුවෙන් සිටිනවා! සවස තේ වේලාවට මිතුරන් සමඟ සුහදව කතා කර ප්‍රියතම සංගීතයට සවන් දෙන්න.'
                  : 'You are feeling wonderful today! Enjoy your favorite music, a calm walk, and cheerful conversation with friends.',
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: Color(0xFF14532D),
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
