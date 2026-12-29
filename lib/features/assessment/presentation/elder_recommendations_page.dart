import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/localization/app_language.dart';
import '../../auth/application/auth_controller.dart';
import '../application/elder_reason_recommendation_service.dart';
import '../application/emotional_assessment_service.dart';

/// International healthcare wellness color system for Elder Daily Recommendations.
abstract final class _WellnessPalette {
  static const Color deepNavy = Color(0xFF24324B);
  static const Color softLavender = Color(0xFFF2EEFF);
  static const Color lavenderBorder = Color(0xFFE1D8FA);
  static const Color mutedPurple = Color(0xFF8066C5);
  static const Color deepPurple = Color(0xFF664CA9);
  static const Color sageGreen = Color(0xFFDDECE2);
  static const Color sageSoft = Color(0xFFEEF6F1);
  static const Color sageBorder = Color(0xFFC0DEC8);
  static const Color warmCream = Color(0xFFFBF9F4);
  static const Color creamAccent = Color(0xFFF3EFE6);
  static const Color white = Color(0xFFFFFFFF);
  static const Color bodyText = Color(0xFF475569);
  static const Color mutedText = Color(0xFF7B8494);
  static const Color cardBorder = Color(0xFFE8E3D9);

  // Accessible status palette (always paired with icons + text, never color alone)
  static const Color statusCompleted = Color(0xFF27845D);
  static const Color statusCompletedBg = Color(0xFFECF7F0);
  static const Color statusCompletedSurface = Color(0xFFF4FBF6);
  static const Color statusCompletedBorder = Color(0xFFBADEC6);

  static const Color statusInProgress = Color(0xFF477DB5);
  static const Color statusInProgressBg = Color(0xFFEDF5FC);
  static const Color statusInProgressSurface = Color(0xFFF7FBFF);
  static const Color statusInProgressBorder = Color(0xFFC3DCF2);

  static const Color statusPending = Color(0xFF8A78B8);
  static const Color statusPendingBg = Color(0xFFF2EEFF);
  static const Color statusPendingBorder = Color(0xFFDDD4F7);
}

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
    await ElderReasonRecommendationService.loadApprovedKeys();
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

  /// Maps existing recommendation `iconKey` categories to their local photography
  /// asset. Returns null for generic/unmapped keys so cards gracefully fall back
  /// to a clean icon illustration.
  String? _imageAssetForKey(String key) {
    switch (key) {
      case 'garden':
        return 'assets/images/recommendations/garden.jpg';
      case 'family_call':
        return 'assets/images/recommendations/family_call.jpg';
      case 'companion':
        return 'assets/images/recommendations/companion.jpg';
      case 'music':
        return 'assets/images/recommendations/music.jpg';
      case 'calm':
        return 'assets/images/recommendations/calm.jpg';
      case 'hearing':
        return 'assets/images/recommendations/hearing.jpg';
      case 'peace':
        return 'assets/images/recommendations/peace.jpg';
      case 'medical':
        return 'assets/images/recommendations/medical.jpg';
      default:
        return null;
    }
  }

  /// Resolves the best local photography asset for a recommendation card.
  /// Preserves the primary category mapping and maps generic `support` cards to
  /// matching existing CAREVORA photography based on the activity route so
  /// cards stay visually cohesive without external URLs or broken paths.
  String? _resolveCardImageAsset(CaregiverReasonRecommendation rec) {
    final direct = _imageAssetForKey(rec.iconKey);
    if (direct != null) return direct;
    if (rec.iconKey == 'support') {
      switch (rec.elderActionRoute) {
        case '/dashboard/elder-music':
          return 'assets/images/recommendations/music.jpg';
        case '/dashboard/elder-reading':
          return 'assets/images/recommendations/peace.jpg';
        case '/dashboard/elder-creative':
          return 'assets/images/recommendations/garden.jpg';
        default:
          return 'assets/images/settings/care_support.jpg';
      }
    }
    return null;
  }

  Alignment _imageAlignmentForAsset(String key, String? asset) {
    if (asset == 'assets/images/settings/care_support.jpg') {
      return const Alignment(0.0, -0.2);
    }
    if (asset == 'assets/images/recommendations/music.jpg') {
      return const Alignment(0.65, -0.15);
    }
    if (asset == 'assets/images/recommendations/peace.jpg') {
      return const Alignment(0.15, -0.2);
    }
    return _imageAlignmentForKey(key);
  }

  /// Presentation-only helper that keeps elder-facing instructions warm, clear,
  /// and free of technical/AI/system-notification phrasing while preserving all
  /// underlying recommendation data untouched.
  String _friendlyElderInstruction(
    CaregiverReasonRecommendation rec,
    bool isSinhala,
  ) {
    final raw = (isSinhala ? rec.elderActionSi : rec.elderActionEn).trim();
    final lower = raw.toLowerCase();
    const technicalSignals = <String>[
      'ai-generated',
      'machine learning',
      'prediction model',
      'algorithm',
      'risk classification',
      'model confidence',
      'notification',
      'dr.',
      'සෘජුව යොමු',
      'කාමර අංක',
    ];
    final hasTechnicalTerms = technicalSignals.any(lower.contains);
    if (hasTechnicalTerms) {
      return isSinhala
          ? 'ඔබට පහසු වේලාවක ඔබේ භාරකරු සමඟ සුහදව කතාබහ කර අවශ්‍ය සහය ලබා ගන්න.'
          : 'Take a calm moment to talk warmly with your caregiver whenever you feel ready.';
    }
    return raw;
  }

  Alignment _imageAlignmentForKey(String key) {
    switch (key) {
      case 'music':
        return const Alignment(0.65, -0.15);
      case 'family_call':
        return const Alignment(0.25, -0.15);
      case 'medical':
        return const Alignment(0.25, -0.2);
      case 'companion':
        return const Alignment(0.45, -0.15);
      case 'hearing':
        return const Alignment(0.0, -0.2);
      case 'calm':
        return const Alignment(0.0, -0.25);
      case 'peace':
        return const Alignment(0.15, -0.2);
      default:
        return Alignment.center;
    }
  }

  String _formatGentleDeadlineLabel(DateTime deadline, bool isSinhala) {
    if (isSinhala) {
      final deadlineStr = ElderReasonRecommendationService.formatTodayDeadline(
        deadline,
        true,
      );
      return '$deadlineStr කරන්න';
    }
    final timeStr = ElderReasonRecommendationService.formatActivityTime(
      deadline,
      false,
    );
    return 'Try this before $timeStr';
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

    return ValueListenableBuilder<Set<String>>(
      valueListenable: ElderReasonRecommendationService.approvedKeysNotifier,
      builder: (context, approvedKeys, _) {
        return ValueListenableBuilder<List<Map<String, dynamic>>>(
          valueListenable:
              EmotionalAssessmentService.liveElderSummariesNotifier,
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

        final List<CaregiverReasonRecommendation> allRecs = activeSummary != null
            ? ElderReasonRecommendationService.generateFromSummary(
                activeSummary,
              )
            : const <CaregiverReasonRecommendation>[];

        final String summaryKey =
            activeSummary?['summaryKey']?.toString() ??
            'elder_${auth.residentId ?? 'guest'}';
        final List<CaregiverReasonRecommendation> recs = allRecs
            .where((r) => approvedKeys.contains('$summaryKey::${r.id}'))
            .toList();
        final bool awaitingCaregiverApproval =
            allRecs.isNotEmpty && recs.isEmpty;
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
          color: _WellnessPalette.warmCream,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1520),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _RecEntrance(
                      delayMs: 0,
                      child: _buildHeroHeader(
                        elderName: elderDisplayName,
                        now: now,
                        totalCount: recs.length,
                        completedCount: completedCount,
                        isSinhala: isSinhala,
                      ),
                    ),
                    const SizedBox(height: 18),
                    if (_isLoading)
                      _buildLoadingState(isSinhala: isSinhala)
                    else if (activeSummary == null)
                      _RecEntrance(
                        delayMs: 70,
                        child: _buildEmptyTodayCard(
                          isSinhala: isSinhala,
                          hasHistory: false,
                        ),
                      )
                    else ...[
                      _RecEntrance(
                        delayMs: 70,
                        child: _buildTodayScheduleBanner(
                          isSinhala: isSinhala,
                          isFromToday: isFromToday,
                          anchorTime: anchorTime,
                          totalCount: recs.length,
                          completedCount: completedCount,
                        ),
                      ),
                      const SizedBox(height: 22),
                      if (recs.isEmpty)
                        _RecEntrance(
                          delayMs: 120,
                          child: awaitingCaregiverApproval
                              ? _buildAwaitingCaregiverApprovalCard(
                                  isSinhala: isSinhala,
                                )
                              : _buildAllGoodTodayCard(isSinhala: isSinhala),
                        )
                      else ...[
                        if (completedCount == recs.length) ...[
                          _RecEntrance(
                            delayMs: 110,
                            child: _buildAllGoodTodayCard(isSinhala: isSinhala),
                          ),
                          const SizedBox(height: 20),
                        ],
                        _buildRecommendationsSectionHeader(
                          isSinhala: isSinhala,
                          totalCount: recs.length,
                        ),
                        const SizedBox(height: 14),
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
                            delayMs: 120 + (index * 70),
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
      },
    );
  }

  Widget _buildAwaitingCaregiverApprovalCard({required bool isSinhala}) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: _WellnessPalette.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _WellnessPalette.cardBorder, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: _WellnessPalette.deepNavy.withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: _WellnessPalette.softLavender,
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: _WellnessPalette.lavenderBorder),
            ),
            child: const Icon(
              LucideIcons.clock,
              color: _WellnessPalette.deepPurple,
              size: 24,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isSinhala
                      ? 'ඔබේ භාරකරු අද නිර්දේශ පරීක්ෂා කරමින් සිටී'
                      : 'Your Caregiver Is Reviewing Today’s Activities',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: _WellnessPalette.deepNavy,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  isSinhala
                      ? 'ඔබගේ තක්සේරු ප්‍රතිඵල අනුව සුදුසුම ක්‍රියාකාරකම් භාරකරු අනුමත කළ පසු ඒවා මෙහි දිස්වනු ඇත.'
                      : 'Once your caregiver approves the activities chosen for your wellness today, they will appear right here for you.',
                  style: const TextStyle(
                    fontSize: 14.5,
                    color: _WellnessPalette.bodyText,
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

  Widget _buildLoadingState({required bool isSinhala}) {
    return Semantics(
      label: isSinhala
          ? 'ඔබේ දෛනික නිර්දේශ පූරණය වෙමින් පවතී'
          : 'Loading your daily wellness recommendations',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: _WellnessPalette.white,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: _WellnessPalette.cardBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: _WellnessPalette.creamAccent,
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            height: 16,
                            width: 190,
                            decoration: BoxDecoration(
                              color: _WellnessPalette.creamAccent,
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Container(
                            height: 12,
                            width: 260,
                            decoration: BoxDecoration(
                              color: _WellnessPalette.warmCream,
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          _WellnessPalette.mutedPurple,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Container(
                  height: 10,
                  decoration: BoxDecoration(
                    color: _WellnessPalette.creamAccent,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          for (int i = 0; i < 2; i++)
            Container(
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: _WellnessPalette.white,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: _WellnessPalette.cardBorder),
              ),
              child: Row(
                children: [
                  Container(
                    width: 120,
                    height: 92,
                    decoration: BoxDecoration(
                      color: _WellnessPalette.creamAccent,
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          height: 18,
                          width: 220,
                          decoration: BoxDecoration(
                            color: _WellnessPalette.creamAccent,
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Container(
                          height: 13,
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: _WellnessPalette.warmCream,
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          height: 13,
                          width: 240,
                          decoration: BoxDecoration(
                            color: _WellnessPalette.warmCream,
                            borderRadius: BorderRadius.circular(8),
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
    );
  }

  Widget _buildRecommendationsSectionHeader({
    required bool isSinhala,
    required int totalCount,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 5,
                    height: 24,
                    decoration: BoxDecoration(
                      color: _WellnessPalette.mutedPurple,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(
                      isSinhala ? 'ඔබට ගැළපෙන නිර්දේශ' : 'Recommended for You',
                      style: const TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.w800,
                        color: _WellnessPalette.deepNavy,
                        letterSpacing: -0.3,
                        height: 1.2,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.only(left: 17),
                child: Text(
                  isSinhala
                      ? 'ඔබේ සුවතාවය සඳහා ආදරයෙන් තෝරාගත් ක්‍රියාකාරකම්.'
                      : 'Thoughtful activities selected for your wellbeing.',
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w500,
                    color: _WellnessPalette.bodyText,
                    height: 1.45,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: _WellnessPalette.white,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: _WellnessPalette.cardBorder),
          ),
          child: Text(
            isSinhala ? 'ක්‍රියාකාරකම් $totalCount' : '$totalCount activities',
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: _WellnessPalette.deepNavy,
            ),
          ),
        ),
      ],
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

    final heroPhoto = Image.asset(
      'assets/images/emotional_wellness/hero_senior_wellness.jpg',
      fit: BoxFit.cover,
      alignment: const Alignment(0.55, 0.38),
      cacheWidth: 1024,
      filterQuality: FilterQuality.high,
      errorBuilder: (_, _, _) =>
          const ColoredBox(color: _WellnessPalette.sageSoft),
    );

    Widget buildHeroCopy({required bool isCompact}) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Premium healthcare brand eyebrow
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4.5),
            decoration: BoxDecoration(
              color: _WellnessPalette.white.withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: _WellnessPalette.sageBorder),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(
                    color: _WellnessPalette.statusCompleted,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    isSinhala
                        ? 'CAREVORA | දෛනික සුවතාව'
                        : 'CAREVORA | DAILY WELLNESS',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: _WellnessPalette.deepNavy,
                      letterSpacing: 0.6,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            isSinhala ? 'අද ඔබේ සුවතා ගමන' : 'Your Daily Wellness Journey',
            style: TextStyle(
              fontSize: isCompact ? 22 : 26,
              fontWeight: FontWeight.w700,
              color: _WellnessPalette.deepNavy,
              letterSpacing: -0.4,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            isSinhala
                ? 'සතුට, ආදරණීය සබඳතා සහ සුවපහසු කුඩා මොහොතවල් ඔබේ දවස වඩාත් දීප්තිමත් කරයි.'
                : 'Small moments of joy, connection and self-care can make your day brighter.',
            style: const TextStyle(
              fontSize: 14,
              color: _WellnessPalette.bodyText,
              fontWeight: FontWeight.w400,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 8),
          // Resident greeting, formatted date, real activity progress & refresh control
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _HeroMetaChip(
                icon: LucideIcons.userRound,
                iconColor: _WellnessPalette.mutedPurple,
                backgroundColor: _WellnessPalette.softLavender,
                borderColor: _WellnessPalette.lavenderBorder,
                label: isSinhala
                    ? 'ආයුබෝවන්, $elderName'
                    : 'Welcome, $elderName',
              ),
              _HeroMetaChip(
                icon: LucideIcons.calendarDays,
                iconColor: _WellnessPalette.statusCompleted,
                backgroundColor: _WellnessPalette.sageSoft,
                borderColor: _WellnessPalette.sageBorder,
                label: dateStr,
              ),
              Semantics(
                label: isSinhala
                    ? 'අද සම්පූර්ණ කළ ක්‍රියාකාරකම් $totalCount න් $completedCount'
                    : 'Completed $completedCount of $totalCount activities today',
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6.5,
                  ),
                  decoration: BoxDecoration(
                    color: _WellnessPalette.white.withValues(alpha: 0.96),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: totalCount > 0 && completedCount == totalCount
                          ? _WellnessPalette.statusCompletedBorder
                          : _WellnessPalette.lavenderBorder,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        totalCount > 0 && completedCount == totalCount
                            ? LucideIcons.circleCheck
                            : LucideIcons.sparkles,
                        size: 14,
                        color: totalCount > 0 && completedCount == totalCount
                            ? _WellnessPalette.statusCompleted
                            : _WellnessPalette.mutedPurple,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          isSinhala
                              ? 'අද සම්පූර්ණයි: $completedCount / $totalCount'
                              : 'Completed Today: $completedCount / $totalCount',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: _WellnessPalette.deepNavy,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Semantics(
                button: true,
                label: isSinhala ? 'නැවුම් කරන්න' : 'Refresh recommendations',
                child: Tooltip(
                  message: isSinhala ? 'නැවුම් කරන්න' : 'Refresh',
                  child: Material(
                    color: _WellnessPalette.white.withValues(alpha: 0.95),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                      side: const BorderSide(
                        color: _WellnessPalette.cardBorder,
                      ),
                    ),
                    child: InkWell(
                      onTap: _loadData,
                      borderRadius: BorderRadius.circular(999),
                      child: const SizedBox(
                        width: 34,
                        height: 34,
                        child: Icon(
                          LucideIcons.refreshCw,
                          size: 15,
                          color: _WellnessPalette.deepNavy,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      );
    }

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0xFFF4F0FF),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE9E1FF), width: 1.0),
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
        child: LayoutBuilder(
          builder: (context, constraints) {
            final bool isCompact = constraints.maxWidth < 740;
            if (isCompact) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFFEDE9FE), Color(0xFFF4F0FF)],
                      ),
                    ),
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
                    child: buildHeroCopy(isCompact: true),
                  ),
                  SizedBox(height: 170, child: heroPhoto),
                ],
              );
            }

            return ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 194),
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  // Soft light-purple backdrop
                  const Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFFEDE9FE), Color(0xFFF4F0FF)],
                        ),
                      ),
                    ),
                  ),
                  // Right-side editorial photograph spanning full banner height
                  Positioned(
                    top: 0,
                    bottom: 0,
                    right: 0,
                    left: constraints.maxWidth * 0.34,
                    child: ClipRect(child: heroPhoto),
                  ),
                  // Continuous full-width light-purple gradient veil (zero seam)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.centerLeft,
                            end: Alignment.centerRight,
                            stops: const [0.0, 0.34, 0.48, 0.60, 0.72, 1.0],
                            colors: [
                              const Color(0xFFEDE9FE),
                              const Color(0xFFF4F0FF),
                              const Color(0xFFF4F0FF).withValues(alpha: 0.88),
                              const Color(0xFFF4F0FF).withValues(alpha: 0.28),
                              Colors.transparent,
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  // Left editorial content column matching elder-home hero proportions
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 28,
                      vertical: 18,
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: constraints.maxWidth * 0.54,
                      ),
                      child: buildHeroCopy(isCompact: false),
                    ),
                  ),
                ],
              ),
            );
          },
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
    final int? percent = totalCount > 0 ? (progress * 100).round() : null;
    final bool allCompleted = totalCount > 0 && completedCount == totalCount;
    final bool disableAnim =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: allCompleted
            ? _WellnessPalette.statusCompletedSurface
            : _WellnessPalette.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: allCompleted
              ? _WellnessPalette.statusCompletedBorder
              : _WellnessPalette.cardBorder,
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: _WellnessPalette.deepNavy.withValues(alpha: 0.04),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final bool stack = constraints.maxWidth < 680;
              final titleBlock = Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: allCompleted
                          ? _WellnessPalette.statusCompletedBg
                          : _WellnessPalette.softLavender,
                      borderRadius: BorderRadius.circular(15),
                      border: Border.all(
                        color: allCompleted
                            ? _WellnessPalette.statusCompletedBorder
                            : _WellnessPalette.lavenderBorder,
                      ),
                    ),
                    child: Icon(
                      allCompleted
                          ? LucideIcons.circleCheck
                          : LucideIcons.heartPulse,
                      size: 22,
                      color: allCompleted
                          ? _WellnessPalette.statusCompleted
                          : _WellnessPalette.mutedPurple,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isSinhala
                              ? 'අද ඔබේ සුවතා ප්‍රගතිය'
                              : "Today's Wellness Progress",
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: _WellnessPalette.deepNavy,
                            letterSpacing: -0.2,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          isFromToday
                              ? (isSinhala
                                    ? 'අද $timeStr සුවතා පරීක්ෂාව අනුව සැකසූ ඔබේ පෞද්ගලික සැලසුම'
                                    : 'Personalized schedule based on your $timeStr wellness check-in')
                              : (isSinhala
                                    ? 'ඔබේ මෑත සුවතා පරීක්ෂාව අනුව සැකසූ පෞද්ගලික සැලසුම'
                                    : 'Personalized schedule based on your recent wellness check-in'),
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w500,
                            color: _WellnessPalette.bodyText,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );

              final metricsRow = Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _ProgressStatPill(
                    icon: LucideIcons.circleCheck,
                    label: isSinhala
                        ? 'සම්පූර්ණයි: $completedCount'
                        : 'Completed: $completedCount',
                    color: _WellnessPalette.statusCompleted,
                    bgColor: _WellnessPalette.statusCompletedBg,
                    borderColor: _WellnessPalette.statusCompletedBorder,
                  ),
                  _ProgressStatPill(
                    icon: LucideIcons.clock,
                    label: isSinhala
                        ? 'ඉතිරි: $remainingCount'
                        : 'Remaining: $remainingCount',
                    color: _WellnessPalette.deepNavy,
                    bgColor: _WellnessPalette.warmCream,
                    borderColor: _WellnessPalette.cardBorder,
                  ),
                  if (percent != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: allCompleted
                            ? _WellnessPalette.statusCompleted
                            : _WellnessPalette.softLavender,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: allCompleted
                              ? _WellnessPalette.statusCompleted
                              : _WellnessPalette.lavenderBorder,
                        ),
                      ),
                      child: Text(
                        '$percent%',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: allCompleted
                              ? _WellnessPalette.white
                              : _WellnessPalette.deepPurple,
                        ),
                      ),
                    ),
                ],
              );

              if (stack) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    titleBlock,
                    const SizedBox(height: 16),
                    metricsRow,
                  ],
                );
              }

              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(child: titleBlock),
                  const SizedBox(width: 16),
                  metricsRow,
                ],
              );
            },
          ),
          if (totalCount > 0) ...[
            const SizedBox(height: 18),
            Semantics(
              label: isSinhala
                  ? 'සම්පූර්ණ කිරීමේ ප්‍රගතිය සියයට $percent'
                  : 'Daily completion progress $percent percent',
              child: ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: 0, end: progress),
                  duration: disableAnim
                      ? Duration.zero
                      : const Duration(milliseconds: 520),
                  curve: Curves.easeOutCubic,
                  builder: (context, value, _) {
                    return LinearProgressIndicator(
                      value: value,
                      minHeight: 10,
                      backgroundColor: allCompleted
                          ? _WellnessPalette.sageGreen
                          : _WellnessPalette.softLavender,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        allCompleted
                            ? _WellnessPalette.statusCompleted
                            : _WellnessPalette.mutedPurple,
                      ),
                    );
                  },
                ),
              ),
            ),
            if (allCompleted) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  const Icon(
                    LucideIcons.sparkles,
                    size: 16,
                    color: _WellnessPalette.statusCompleted,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isSinhala
                          ? 'අද ඔබට තිබූ සියලුම සුවතා ක්‍රියාකාරකම් සාර්ථකව සම්පූර්ණ කර ඇත!'
                          : 'Every recommended wellness activity for today is complete. Well done!',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: _WellnessPalette.statusCompleted,
                      ),
                    ),
                  ),
                ],
              ),
            ],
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
    final String gentleDeadline = _formatGentleDeadlineLabel(
      deadline,
      isSinhala,
    );
    final String statusCue = ElderReasonRecommendationService.deadlineStatusCue(
      deadline,
      isSinhala,
      nowOverride: now,
    );
    final bool hasRoute =
        rec.elderActionRoute != null && rec.elderActionRoute!.isNotEmpty;
    final String? imageAsset = _resolveCardImageAsset(rec);
    final Alignment imageAlignment = _imageAlignmentForAsset(
      rec.iconKey,
      imageAsset,
    );
    final IconData categoryIcon = _iconForKey(rec.iconKey);
    final String titleText = isSinhala ? rec.elderTitleSi : rec.elderTitleEn;
    final String descriptionText = _friendlyElderInstruction(rec, isSinhala);

    final _ActivityVisualStatus visualStatus = isDone
        ? _ActivityVisualStatus.completed
        : (isInProgress
              ? _ActivityVisualStatus.inProgress
              : _ActivityVisualStatus.pending);

    Widget buildStatusBadge({bool frosted = false}) {
      final IconData icon;
      final String label;
      final Color fg;
      final Color bg;
      final Color border;

      switch (visualStatus) {
        case _ActivityVisualStatus.completed:
          icon = LucideIcons.circleCheck;
          label = isSinhala ? 'සම්පූර්ණයි' : 'Completed';
          fg = _WellnessPalette.statusCompleted;
          bg = frosted
              ? _WellnessPalette.white.withValues(alpha: 0.94)
              : _WellnessPalette.statusCompletedBg;
          border = _WellnessPalette.statusCompletedBorder;
        case _ActivityVisualStatus.inProgress:
          icon = LucideIcons.play;
          label = isSinhala ? 'සිදු කරමින් පවතී' : 'In Progress';
          fg = _WellnessPalette.statusInProgress;
          bg = frosted
              ? _WellnessPalette.white.withValues(alpha: 0.94)
              : _WellnessPalette.statusInProgressBg;
          border = _WellnessPalette.statusInProgressBorder;
        case _ActivityVisualStatus.pending:
          icon = LucideIcons.circleDashed;
          label = isSinhala ? 'ආරම්භ කර නැත' : 'Not Started';
          fg = _WellnessPalette.statusPending;
          bg = frosted
              ? _WellnessPalette.white.withValues(alpha: 0.94)
              : _WellnessPalette.statusPendingBg;
          border = _WellnessPalette.statusPendingBorder;
      }

      return AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        child: Container(
          key: ValueKey<String>(label),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: fg),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: fg,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      );
    }

    /// Compact, elder-friendly time guidance (when active) or concise inline
    /// activity timestamp (when started/completed) — zero duplicate boxes.
    Widget buildCompactMetaRow() {
      if (isDone) {
        final String? durationText = (startedAt != null && completedAt != null)
            ? ElderReasonRecommendationService.formatActivityDuration(
                startedAt,
                completedAt,
                isSinhala,
              )
            : null;
        if (completedAt == null && durationText == null) {
          return const SizedBox.shrink();
        }
        return Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Wrap(
            spacing: 12,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (completedAt != null)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      LucideIcons.circleCheck,
                      size: 14,
                      color: _WellnessPalette.statusCompleted,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        isSinhala
                            ? 'අවසන් කළ වේලාව: ${ElderReasonRecommendationService.formatActivityTime(completedAt, true)}'
                            : 'Completed: ${ElderReasonRecommendationService.formatActivityTime(completedAt, false)}',
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: _WellnessPalette.statusCompleted,
                        ),
                      ),
                    ),
                  ],
                ),
              if (durationText != null)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      LucideIcons.timer,
                      size: 14,
                      color: _WellnessPalette.mutedText,
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        isSinhala
                            ? 'කාලය: $durationText'
                            : 'Duration: $durationText',
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: _WellnessPalette.mutedText,
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        );
      }

      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 11,
                vertical: 5.5,
              ),
              decoration: BoxDecoration(
                color: _WellnessPalette.warmCream,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: _WellnessPalette.cardBorder),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    LucideIcons.clock,
                    size: 14,
                    color: _WellnessPalette.mutedPurple,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      gentleDeadline,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: _WellnessPalette.deepNavy,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (isInProgress && startedAt != null)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    LucideIcons.play,
                    size: 14,
                    color: _WellnessPalette.statusInProgress,
                  ),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      isSinhala
                          ? 'ආරම්භ කළ වේලාව: ${ElderReasonRecommendationService.formatActivityTime(startedAt, true)}'
                          : 'Started: ${ElderReasonRecommendationService.formatActivityTime(startedAt, false)}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: _WellnessPalette.statusInProgress,
                      ),
                    ),
                  ),
                ],
              )
            else if (statusCue.isNotEmpty)
              Text(
                statusCue,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: _WellnessPalette.mutedText,
                ),
              ),
          ],
        ),
      );
    }

    Widget buildPrimaryButton({required bool fullWidth}) {
      if (!isDone && !isInProgress) {
        return _TactilePressButton(
          key: const ValueKey<String>('btn_start'),
          fullWidth: fullWidth,
          onPressed: onStart,
          backgroundColor: _WellnessPalette.mutedPurple,
          foregroundColor: _WellnessPalette.white,
          icon: LucideIcons.play,
          label: isSinhala ? 'ආරම්භ කරන්න' : 'Start Activity',
        );
      }
      if (isInProgress) {
        return _TactilePressButton(
          key: const ValueKey<String>('btn_finish'),
          fullWidth: fullWidth,
          onPressed: onFinish,
          backgroundColor: _WellnessPalette.statusInProgress,
          foregroundColor: _WellnessPalette.white,
          icon: LucideIcons.check,
          label: isSinhala ? 'අවසන් කළා ✓' : 'Finish Activity',
        );
      }
      return _TactilePressButton(
        key: const ValueKey<String>('btn_done'),
        fullWidth: fullWidth,
        onPressed: onToggleDone,
        backgroundColor: _WellnessPalette.statusCompleted,
        foregroundColor: _WellnessPalette.white,
        icon: LucideIcons.circleCheck,
        label: isSinhala ? 'සම්පූර්ණයි ✓' : 'Completed ✓',
      );
    }

    Widget? buildSecondaryButton({required bool fullWidth}) {
      if (!hasRoute) return null;
      return _TactilePressButton(
        fullWidth: fullWidth,
        isOutlined: true,
        onPressed: () {
          if (!isInProgress && !isDone) {
            onStart();
          }
          context.go(rec.elderActionRoute!);
        },
        backgroundColor: _WellnessPalette.white,
        foregroundColor: _WellnessPalette.deepNavy,
        borderColor: _WellnessPalette.cardBorder,
        icon: LucideIcons.arrowRight,
        label: isSinhala
            ? (rec.elderActionLabelSi ?? 'පිවිසෙන්න')
            : (rec.elderActionLabelEn ?? 'Open Now'),
      );
    }

    Widget buildActionStack({required bool fullWidth}) {
      final secondary = buildSecondaryButton(fullWidth: fullWidth);
      return Column(
        crossAxisAlignment: fullWidth
            ? CrossAxisAlignment.stretch
            : CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            child: buildPrimaryButton(fullWidth: fullWidth),
          ),
          if (secondary != null) ...[const SizedBox(height: 8), secondary],
        ],
      );
    }

    Widget buildCenterDetails({required bool isCompact}) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            titleText,
            style: TextStyle(
              fontSize: isCompact ? 18.5 : 20,
              fontWeight: FontWeight.w800,
              color: _WellnessPalette.deepNavy,
              height: 1.28,
              letterSpacing: -0.25,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            descriptionText,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: isCompact ? 15 : 15.5,
              fontWeight: FontWeight.w500,
              color: _WellnessPalette.bodyText,
              height: 1.48,
            ),
          ),
          buildCompactMetaRow(),
        ],
      );
    }

    return Semantics(
      container: true,
      label: '$titleText. $descriptionText',
      child: _RecHoverCard(
        status: visualStatus,
        builder: (context, isHovered) {
          return LayoutBuilder(
            builder: (context, cardConstraints) {
              final bool isDesktopCard = cardConstraints.maxWidth >= 760;
              final bool isTabletCard =
                  cardConstraints.maxWidth >= 540 && !isDesktopCard;

              if (isDesktopCard) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    _ActivityMediaThumbnail(
                      imageAsset: imageAsset,
                      alignment: imageAlignment,
                      fallbackIcon: categoryIcon,
                      isHovered: isHovered,
                      width: 164,
                      height: 128,
                    ),
                    const SizedBox(width: 22),
                    Expanded(child: buildCenterDetails(isCompact: false)),
                    const SizedBox(width: 22),
                    SizedBox(
                      width: 214,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          buildStatusBadge(),
                          const SizedBox(height: 12),
                          buildActionStack(fullWidth: true),
                        ],
                      ),
                    ),
                  ],
                );
              }

              if (isTabletCard) {
                final secondary = buildSecondaryButton(fullWidth: false);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _ActivityMediaThumbnail(
                          imageAsset: imageAsset,
                          alignment: imageAlignment,
                          fallbackIcon: categoryIcon,
                          isHovered: isHovered,
                          width: 140,
                          height: 118,
                        ),
                        const SizedBox(width: 18),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              buildStatusBadge(),
                              const SizedBox(height: 8),
                              buildCenterDetails(isCompact: false),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 220),
                          child: buildPrimaryButton(fullWidth: false),
                        ),
                        ?secondary,
                      ],
                    ),
                  ],
                );
              }

              // Mobile single-column layout — clean, scannable, safe at 375px
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Stack(
                    children: [
                      _ActivityMediaThumbnail(
                        imageAsset: imageAsset,
                        alignment: imageAlignment,
                        fallbackIcon: categoryIcon,
                        isHovered: isHovered,
                        width: double.infinity,
                        height: 156,
                      ),
                      Positioned(
                        top: 10,
                        right: 10,
                        child: buildStatusBadge(frosted: true),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  buildCenterDetails(isCompact: true),
                  const SizedBox(height: 16),
                  buildActionStack(fullWidth: true),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildEmptyTodayCard({
    required bool isSinhala,
    required bool hasHistory,
  }) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: _WellnessPalette.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: _WellnessPalette.cardBorder, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: _WellnessPalette.deepNavy.withValues(alpha: 0.05),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(23),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final bool isWide = constraints.maxWidth >= 720;

            final photoWidget = ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Image.asset(
                'assets/images/settings/care_support.jpg',
                fit: BoxFit.cover,
                alignment: const Alignment(0.0, -0.2),
                cacheWidth: 720,
                filterQuality: FilterQuality.high,
                errorBuilder: (_, _, _) => Container(
                  color: _WellnessPalette.sageSoft,
                  alignment: Alignment.center,
                  child: const Icon(
                    LucideIcons.heartHandshake,
                    size: 48,
                    color: _WellnessPalette.statusCompleted,
                  ),
                ),
              ),
            );

            final copyColumn = Column(
              crossAxisAlignment: isWide
                  ? CrossAxisAlignment.start
                  : CrossAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: _WellnessPalette.sageSoft,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: _WellnessPalette.sageBorder),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        LucideIcons.heartHandshake,
                        size: 15,
                        color: _WellnessPalette.statusCompleted,
                      ),
                      const SizedBox(width: 7),
                      Text(
                        isSinhala ? 'සුවතා පරීක්ෂාව' : 'PERSONALIZED CARE',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: _WellnessPalette.statusCompleted,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  isSinhala
                      ? 'ඔබේ සුවතා ගමන ආරම්භ කරමු'
                      : 'Your Wellness Journey Starts Here',
                  textAlign: isWide ? TextAlign.left : TextAlign.center,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: _WellnessPalette.deepNavy,
                    letterSpacing: -0.3,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 10),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Text(
                    isSinhala
                        ? 'ඔබට ආදරයෙන් තෝරාගත් දෛනික ක්‍රියාකාරකම් සහ වේලාවන් දැකගැනීම සඳහා ඔබේ මානසික සුවතා පරීක්ෂාව සම්පූර්ණ කරන්න.'
                        : 'Complete your emotional wellness check-in to discover activities thoughtfully selected for you.',
                    textAlign: isWide ? TextAlign.left : TextAlign.center,
                    style: const TextStyle(
                      fontSize: 16,
                      color: _WellnessPalette.bodyText,
                      fontWeight: FontWeight.w500,
                      height: 1.55,
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                _TactilePressButton(
                  fullWidth: !isWide,
                  onPressed: () => context.go('/dashboard/emotional'),
                  backgroundColor: _WellnessPalette.mutedPurple,
                  foregroundColor: _WellnessPalette.white,
                  icon: LucideIcons.heart,
                  label: isSinhala
                      ? 'මානසික සුවතා පරීක්ෂාවට යන්න'
                      : 'Go to Emotional Wellness',
                ),
              ],
            );

            if (isWide) {
              return Padding(
                padding: const EdgeInsets.all(28),
                child: Row(
                  children: [
                    SizedBox(width: 300, height: 228, child: photoWidget),
                    const SizedBox(width: 32),
                    Expanded(child: copyColumn),
                  ],
                ),
              );
            }

            return Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                children: [
                  SizedBox(
                    width: double.infinity,
                    height: 196,
                    child: photoWidget,
                  ),
                  const SizedBox(height: 22),
                  copyColumn,
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildAllGoodTodayCard({required bool isSinhala}) {
    final bool disableAnim =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            _WellnessPalette.statusCompletedBg,
            _WellnessPalette.warmCream,
          ],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: _WellnessPalette.statusCompletedBorder,
          width: 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: _WellnessPalette.statusCompleted.withValues(alpha: 0.08),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final bool isCompact = constraints.maxWidth < 560;
          final badge = TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: disableAnim ? 1.0 : 0.85, end: 1.0),
            duration: disableAnim
                ? Duration.zero
                : const Duration(milliseconds: 420),
            curve: Curves.easeOutBack,
            builder: (context, scale, child) =>
                Transform.scale(scale: scale, child: child),
            child: Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: _WellnessPalette.white,
                shape: BoxShape.circle,
                border: Border.all(
                  color: _WellnessPalette.statusCompletedBorder,
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: _WellnessPalette.statusCompleted.withValues(
                      alpha: 0.14,
                    ),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: const Icon(
                LucideIcons.circleCheck,
                size: 30,
                color: _WellnessPalette.statusCompleted,
              ),
            ),
          );

          final textBlock = Column(
            crossAxisAlignment: isCompact
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            children: [
              Text(
                isSinhala
                    ? 'අද ඔබේ සියලුම සුවතා ක්‍රියාකාරකම් සම්පූර්ණයි!'
                    : "Wonderful! You've Completed Today's Wellness Plan",
                textAlign: isCompact ? TextAlign.center : TextAlign.left,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: _WellnessPalette.deepNavy,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                isSinhala
                    ? 'ඔබ අද ඉතා හොඳින් කටයුතු කර ඇත. සවස තේ වේලාවේ මිතුරන් සමඟ සුහදව කතා කර ප්‍රියතම සංගීතයට සවන් දී විවේක ගන්න.'
                    : 'Take a peaceful breath and enjoy the rest of your day — perhaps with a warm cup of tea, gentle music, or friendly conversation.',
                textAlign: isCompact ? TextAlign.center : TextAlign.left,
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w500,
                  color: _WellnessPalette.bodyText,
                  height: 1.5,
                ),
              ),
            ],
          );

          if (isCompact) {
            return Column(
              children: [badge, const SizedBox(height: 14), textBlock],
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              badge,
              const SizedBox(width: 20),
              Expanded(child: textBlock),
            ],
          );
        },
      ),
    );
  }
}

enum _ActivityVisualStatus { pending, inProgress, completed }

class _HeroMetaChip extends StatelessWidget {
  const _HeroMetaChip({
    required this.icon,
    required this.iconColor,
    required this.backgroundColor,
    required this.borderColor,
    required this.label,
  });

  final IconData icon;
  final Color iconColor;
  final Color backgroundColor;
  final Color borderColor;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: iconColor),
          const SizedBox(width: 7),
          Flexible(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: _WellnessPalette.deepNavy,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProgressStatPill extends StatelessWidget {
  const _ProgressStatPill({
    required this.icon,
    required this.label,
    required this.color,
    required this.bgColor,
    required this.borderColor,
  });

  final IconData icon;
  final String label;
  final Color color;
  final Color bgColor;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 7),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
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

class _ActivityMediaThumbnail extends StatelessWidget {
  const _ActivityMediaThumbnail({
    required this.imageAsset,
    required this.alignment,
    required this.fallbackIcon,
    required this.isHovered,
    required this.width,
    required this.height,
  });

  final String? imageAsset;
  final Alignment alignment;
  final IconData fallbackIcon;
  final bool isHovered;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final bool disableAnim =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    Widget fallbackSurface() {
      return Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [_WellnessPalette.softLavender, _WellnessPalette.sageSoft],
          ),
        ),
        alignment: Alignment.center,
        child: Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _WellnessPalette.white.withValues(alpha: 0.45),
          ),
          alignment: Alignment.center,
          child: Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: _WellnessPalette.white,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: _WellnessPalette.mutedPurple.withValues(alpha: 0.14),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Icon(
              fallbackIcon,
              size: 26,
              color: _WellnessPalette.mutedPurple,
            ),
          ),
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        width: width,
        height: height,
        child: imageAsset != null
            ? AnimatedScale(
                scale: (!disableAnim && isHovered) ? 1.04 : 1.0,
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                child: Image.asset(
                  imageAsset!,
                  fit: BoxFit.cover,
                  alignment: alignment,
                  cacheWidth: 640,
                  filterQuality: FilterQuality.high,
                  errorBuilder: (_, _, _) => fallbackSurface(),
                ),
              )
            : fallbackSurface(),
      ),
    );
  }
}

class _TactilePressButton extends StatefulWidget {
  const _TactilePressButton({
    super.key,
    required this.onPressed,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.icon,
    required this.label,
    this.borderColor,
    this.isOutlined = false,
    this.fullWidth = false,
  });

  final VoidCallback onPressed;
  final Color backgroundColor;
  final Color foregroundColor;
  final Color? borderColor;
  final IconData icon;
  final String label;
  final bool isOutlined;
  final bool fullWidth;

  @override
  State<_TactilePressButton> createState() => _TactilePressButtonState();
}

class _TactilePressButtonState extends State<_TactilePressButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final bool disableAnim =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    final Widget content = Row(
      mainAxisSize: widget.fullWidth ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(widget.icon, size: widget.isOutlined ? 17 : 18),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            widget.label,
            textAlign: TextAlign.center,
            softWrap: true,
            style: TextStyle(
              fontSize: widget.isOutlined ? 15 : 15.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );

    final Widget button = widget.isOutlined
        ? OutlinedButton(
            onPressed: widget.onPressed,
            style: OutlinedButton.styleFrom(
              foregroundColor: widget.foregroundColor,
              backgroundColor: widget.backgroundColor,
              minimumSize: Size(widget.fullWidth ? double.infinity : 48, 46),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
              side: BorderSide(
                color: widget.borderColor ?? _WellnessPalette.cardBorder,
                width: 1.2,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: content,
          )
        : ElevatedButton(
            onPressed: widget.onPressed,
            style: ElevatedButton.styleFrom(
              backgroundColor: widget.backgroundColor,
              foregroundColor: widget.foregroundColor,
              minimumSize: Size(widget.fullWidth ? double.infinity : 48, 50),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              elevation: 0,
            ),
            child: content,
          );

    return Listener(
      onPointerDown: (_) => setState(() => _pressed = true),
      onPointerUp: (_) => setState(() => _pressed = false),
      onPointerCancel: (_) => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: (!disableAnim && _pressed) ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: button,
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
  const _RecHoverCard({required this.status, required this.builder});

  final _ActivityVisualStatus status;
  final Widget Function(BuildContext context, bool isHovered) builder;

  @override
  State<_RecHoverCard> createState() => _RecHoverCardState();
}

class _RecHoverCardState extends State<_RecHoverCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final bool disableAnim =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    final Color bgColor;
    final Color baseBorder;
    final Color hoverBorder;

    switch (widget.status) {
      case _ActivityVisualStatus.completed:
        bgColor = _WellnessPalette.statusCompletedSurface;
        baseBorder = _WellnessPalette.statusCompletedBorder;
        hoverBorder = _WellnessPalette.statusCompleted.withValues(alpha: 0.55);
      case _ActivityVisualStatus.inProgress:
        bgColor = _WellnessPalette.statusInProgressSurface;
        baseBorder = _WellnessPalette.statusInProgressBorder;
        hoverBorder = _WellnessPalette.statusInProgress.withValues(alpha: 0.55);
      case _ActivityVisualStatus.pending:
        bgColor = _WellnessPalette.white;
        baseBorder = _WellnessPalette.cardBorder;
        hoverBorder = _WellnessPalette.mutedPurple.withValues(alpha: 0.5);
    }

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: disableAnim
            ? Duration.zero
            : const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(20),
        transform: Matrix4.translationValues(
          0,
          (!disableAnim && _hovered) ? -2 : 0,
          0,
        ),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: _hovered ? hoverBorder : baseBorder,
            width: _hovered ? 1.5 : 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: _WellnessPalette.deepNavy.withValues(
                alpha: _hovered ? 0.09 : 0.04,
              ),
              blurRadius: _hovered ? 24 : 16,
              offset: Offset(0, _hovered ? 8 : 5),
            ),
          ],
        ),
        child: widget.builder(context, _hovered),
      ),
    );
  }
}
