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
        final elderSummaries =
            rawSummaries
                .where((s) => _belongsToElder(s, auth))
                .map(
                  (e) =>
                      EmotionalAssessmentService.applyFixedMultimodalFormula(e),
                )
                .toList()
              ..sort((a, b) {
                final ta =
                    _parseTs(a['timestamp']?.toString()) ?? DateTime(2000);
                final tb =
                    _parseTs(b['timestamp']?.toString()) ?? DateTime(2000);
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
            ? ElderReasonRecommendationService.generateFromSummary(
                activeSummary,
              )
            : const <CaregiverReasonRecommendation>[];

        final String summaryKey =
            activeSummary?['summaryKey']?.toString() ??
            'elder_${auth.residentId ?? 'guest'}';
        final DateTime anchorTime =
            _parseTs(activeSummary?['timestamp']?.toString()) ?? now;

        final int completedCount = recs
            .where(
              (r) => _activityLogs['$summaryKey::${r.id}']?.isCompleted == true,
            )
            .length;

        final String elderDisplayName =
            (auth.userName?.trim().isNotEmpty == true)
            ? auth.userName!.trim()
            : (activeSummary?['residentName']?.toString() ??
                  (isSinhala ? 'ඔබ' : 'Friend'));

        return ColoredBox(
          color: const Color(0xFFF8F9FB),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1520),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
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
                      _buildEmptyTodayCard(
                        isSinhala: isSinhala,
                        hasHistory: false,
                      )
                    else ...[
                      _buildTodayScheduleBanner(
                        isSinhala: isSinhala,
                        isFromToday: isFromToday,
                        anchorTime: anchorTime,
                        totalCount: recs.length,
                        completedCount: completedCount,
                      ),
                      const SizedBox(height: 22),
                      if (recs.isEmpty)
                        _buildAllGoodTodayCard(isSinhala: isSinhala)
                      else ...[
                        Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: Row(
                            children: [
                              Container(
                                width: 4,
                                height: 22,
                                decoration: BoxDecoration(
                                  color: AppColors.primary,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  isSinhala
                                      ? 'ඔබට ගැළපෙන නිර්දේශ'
                                      : 'Recommended for You',
                                  style: const TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.navy,
                                    letterSpacing: -0.2,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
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
                          return _RecEntrance(
                            delayMs: index * 60,
                            child: _buildElderRecommendationCard(
                              rec: rec,
                              deadline: deadline,
                              now: now,
                              log: log,
                              isSinhala: isSinhala,
                              onStart: () => _startActivity(summaryKey, rec.id),
                              onFinish: () =>
                                  _finishActivity(summaryKey, rec.id),
                              onToggleDone: () =>
                                  _toggleCompleted(summaryKey, rec.id),
                            ),
                          );
                        }),
                      ],
                    ],
                  ],
                ),
              ),
            ),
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
      constraints: const BoxConstraints(minHeight: 196),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0), width: 1.0),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(15),
        child: Stack(
          children: [
            Positioned.fill(
              child: Image.asset(
                'assets/images/elder_recommendations_hero.jpg',
                fit: BoxFit.cover,
                alignment: Alignment.centerRight,
                errorBuilder: (_, _, _) =>
                    const ColoredBox(color: AppColors.lavenderBg),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      stops: const [0.0, 0.42, 0.68, 1.0],
                      colors: [
                        Colors.white.withValues(alpha: 0.78),
                        Colors.white.withValues(alpha: 0.56),
                        Colors.white.withValues(alpha: 0.14),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(
              width: double.infinity,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 22,
                ),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 600),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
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
                                  isSinhala
                                      ? 'CAREVORA • දෛනික සුවතා නිර්දේශ'
                                      : 'CAREVORA • DAILY RECOMMENDATIONS',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.primary,
                                    letterSpacing: 0.4,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          isSinhala
                              ? 'අද ඔබේ සුවතා ගමන'
                              : 'Your Daily Wellness Journey',
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            color: AppColors.navy,
                            letterSpacing: -0.4,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          isSinhala
                              ? 'ඔබේ දවස තවත් සතුටින් ගත කිරීමට අද ඔබට ගැළපෙන සුහද නිර්දේශ මෙන්න.'
                              : 'Small activities can make your day brighter. Here are some thoughtful suggestions for you.',
                          style: const TextStyle(
                            fontSize: 14,
                            color: AppColors.body,
                            fontWeight: FontWeight.w500,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '$elderName • $dateStr',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.muted,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.94),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: const Color(0xFFE9E1FF),
                                ),
                              ),
                              child: Text(
                                isSinhala
                                    ? 'සම්පූර්ණයි: $completedCount / $totalCount'
                                    : 'Completed: $completedCount / $totalCount',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: isSinhala ? 'නැවුම් කරන්න' : 'Refresh',
                              onPressed: _loadData,
                              style: IconButton.styleFrom(
                                backgroundColor: Colors.white.withValues(
                                  alpha: 0.94,
                                ),
                                foregroundColor: AppColors.primary,
                                side: const BorderSide(
                                  color: Color(0xFFE2E8F0),
                                ),
                              ),
                              icon: const Icon(LucideIcons.refreshCw, size: 17),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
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

    final int remainingCount = (totalCount - completedCount).clamp(
      0,
      totalCount,
    );
    final double progress = totalCount > 0 ? completedCount / totalCount : 0.0;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFDCD3F8), width: 1.3),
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
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 14,
            runSpacing: 12,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.lavenderBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE9E1FF)),
                    ),
                    child: const Icon(
                      LucideIcons.clock,
                      size: 19,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isSinhala ? 'අද ඔබේ ප්‍රගතිය' : 'Your progress today',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppColors.navy,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        isFromToday
                            ? (isSinhala
                                  ? 'අද $timeStr පරීක්ෂාව අනුව සැකසූ සැලසුම'
                                  : 'Personalized from your $timeStr check-in')
                            : (isSinhala
                                  ? 'මෑත සුවතා පරීක්ෂාව අනුව සැකසූ සැලසුම'
                                  : 'Personalized from your recent wellness check-in'),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.lavenderBg,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: const Color(0xFFE9E1FF)),
                    ),
                    child: Text(
                      isSinhala
                          ? 'සම්පූර්ණ කළ: $completedCount'
                          : 'Completed: $completedCount',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8F9FB),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Text(
                      isSinhala
                          ? 'තවම කිරීමට ඇති: $remainingCount'
                          : 'Still to enjoy: $remainingCount',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.navy,
                      ),
                    ),
                  ),
                  if (totalCount > 0 && completedCount == totalCount)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        isSinhala ? 'අද සියල්ල හරි!' : 'All Done Today!',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
          if (totalCount > 0) ...[
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: progress),
                duration: const Duration(milliseconds: 500),
                curve: Curves.easeOutCubic,
                builder: (context, value, _) {
                  return LinearProgressIndicator(
                    value: value,
                    minHeight: 8,
                    backgroundColor: AppColors.lavenderBg,
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      AppColors.primary,
                    ),
                  );
                },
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
    final deadlineStr = ElderReasonRecommendationService.formatTodayDeadline(
      deadline,
      isSinhala,
    );
    final statusCue = ElderReasonRecommendationService.deadlineStatusCue(
      deadline,
      isSinhala,
      nowOverride: now,
    );
    final bool hasRoute =
        rec.elderActionRoute != null && rec.elderActionRoute!.isNotEmpty;

    return _RecHoverCard(
      isDone: isDone,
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
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppColors.lavenderBg,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: const Color(0xFFE9E1FF)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isDone ? LucideIcons.circleCheck : LucideIcons.alarmClock,
                      size: 16,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 7),
                    Text(
                      isDone
                          ? (isSinhala
                                ? 'සම්පූර්ණයි ✓ ($deadlineStr)'
                                : 'Completed ✓ ($deadlineStr)')
                          : (isSinhala ? '$deadlineStr කරන්න' : deadlineStr),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
              if (!isDone && statusCue.isNotEmpty)
                Text(
                  statusCue,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.muted,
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
                  color: AppColors.lavenderBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE9E1FF)),
                ),
                child: Icon(
                  _iconForKey(rec.iconKey),
                  size: 22,
                  color: AppColors.primary,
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
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),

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
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
                    elevation: 0,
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
                    backgroundColor: AppColors.primaryDeep,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
                    elevation: 0,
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
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
                    elevation: 0,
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
                    foregroundColor: AppColors.primary,
                    backgroundColor: Colors.white,
                    side: const BorderSide(color: Color(0xFFE9E1FF)),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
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
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 34),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFDCD3F8), width: 1.4),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.06),
            blurRadius: 18,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.lavenderBg,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFE9E1FF)),
            ),
            child: const Icon(
              LucideIcons.heartHandshake,
              size: 36,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            isSinhala
                ? 'ඔබේ සුවතා ගමන ආරම්භ කරමු'
                : 'Your wellness journey starts with a check-in',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
            ),
          ),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Text(
              isSinhala
                  ? 'මානසික සුවතා පරීක්ෂාවේදී ඔබට දැනෙන දේ තෝරාගත් පසු, අද දවසට ගැළපෙන නිර්දේශ සහ වේලාවන් මෙහි ස්වයංක්‍රීයව පෙන්වනු ඇත.'
                  : 'Complete your emotional wellness check-in and tap how you feel — your personalized schedule for today will appear right here.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.body,
                height: 1.5,
              ),
            ),
          ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: () => context.go('/dashboard/emotional'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(999),
              ),
              elevation: 0,
            ),
            icon: const Icon(LucideIcons.heart, size: 18),
            label: Text(
              isSinhala
                  ? 'මානසික සුවතා පරීක්ෂාවට යන්න'
                  : 'Go to Emotional Wellness',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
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
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFDCD3F8), width: 1.4),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.lavenderBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE9E1FF)),
            ),
            child: const Icon(
              LucideIcons.smile,
              size: 28,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isSinhala
                      ? 'අද ඔබේ සියලුම ක්‍රියාකාරකම් සම්පූර්ණයි!'
                      : "Wonderful! You've completed today's activities.",
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  isSinhala
                      ? 'සවස තේ වේලාවට මිතුරන් සමඟ සුහදව කතා කර ප්‍රියතම සංගීතයට සවන් දෙන්න.'
                      : 'Enjoy your favorite music, a calm walk, and cheerful conversation with friends.',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: AppColors.body,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RecEntrance extends StatefulWidget {
  const _RecEntrance({required this.child, this.delayMs = 0});

  final Widget child;
  final int delayMs;

  @override
  State<_RecEntrance> createState() => _RecEntranceState();
}

class _RecEntranceState extends State<_RecEntrance>
    with SingleTickerProviderStateMixin {
  AnimationController? _ctrl;
  Animation<double>? _opacity;
  Animation<Offset>? _slide;

  @override
  void initState() {
    super.initState();
    final isTest = WidgetsBinding.instance.runtimeType.toString().contains(
      'Test',
    );
    if (isTest) return;

    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    );
    _opacity = CurvedAnimation(parent: _ctrl!, curve: Curves.easeOut);
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.03),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _ctrl!, curve: Curves.easeOutCubic));

    Future<void>.delayed(Duration(milliseconds: widget.delayMs), () {
      if (mounted) _ctrl?.forward();
    });
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final disableAnim = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (disableAnim || _ctrl == null) return widget.child;
    return FadeTransition(
      opacity: _opacity!,
      child: SlideTransition(position: _slide!, child: widget.child),
    );
  }
}

class _RecHoverCard extends StatefulWidget {
  const _RecHoverCard({required this.isDone, required this.child});

  final bool isDone;
  final Widget child;

  @override
  State<_RecHoverCard> createState() => _RecHoverCardState();
}

class _RecHoverCardState extends State<_RecHoverCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(22),
        transform: Matrix4.translationValues(0, _hovered ? -2 : 0, 0),
        decoration: BoxDecoration(
          color: widget.isDone
              ? AppColors.lavenderBg.withValues(alpha: 0.45)
              : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: _hovered
                ? AppColors.primary.withValues(alpha: 0.55)
                : (widget.isDone
                      ? AppColors.primary.withValues(alpha: 0.35)
                      : const Color(0xFFDCD3F8)),
            width: _hovered ? 1.6 : 1.4,
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(
                alpha: _hovered ? 0.11 : 0.05,
              ),
              blurRadius: _hovered ? 20 : 14,
              offset: Offset(0, _hovered ? 6 : 4),
            ),
          ],
        ),
        child: widget.child,
      ),
    );
  }
}
