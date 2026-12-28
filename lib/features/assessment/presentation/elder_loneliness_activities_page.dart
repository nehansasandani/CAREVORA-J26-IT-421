import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/localization/app_language.dart';
import '../../../core/services/url_launcher_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../auth/application/auth_controller.dart';
import '../application/loneliness_assessment_service.dart';
import '../application/loneliness_intervention_provider.dart';
import '../application/loneliness_intervention_service.dart';
import '../domain/loneliness_intervention_models.dart';

/// Warm, serene, international elderly-wellness design tokens strictly scoped
/// to [ElderLonelinessActivitiesPage].
class _ElderActivitiesPalette {
  _ElderActivitiesPalette._();

  // Warm ivory & clean neutral surfaces
  static const Color canvas = Color(0xFFFAF8F4);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceWarm = Color(0xFFFDFBF7);
  static const Color border = Color(0xFFE8E2F4);

  // Muted lavender / brand violet accents
  static const Color lavender = AppColors.primary;
  static const Color lavenderDeep = Color(0xFF542DA8);
  static const Color lavenderTint = Color(0xFFF3EEFF);
  static const Color lavenderBorder = Color(0xFFDFD2FA);

  // Deep navy & high-contrast readable typography
  static const Color textPrimary = AppColors.navy;
  static const Color textBody = Color(0xFF484B66);
  static const Color textMuted = Color(0xFF6B6E87);

  // Soft sage green (completed & positive confirmation)
  static const Color sage = Color(0xFF1E6B47);
  static const Color sageButton = Color(0xFF1D7A4B);
  static const Color sageBg = Color(0xFFEEF9F3);
  static const Color sageSurface = Color(0xFFF5FCF8);
  static const Color sageBorder = Color(0xFFB7E4CA);

  // Gentle peach (warm welcome & invitation)
  static const Color peach = Color(0xFFB85630);
  static const Color peachBg = Color(0xFFFFF4ED);
  static const Color peachBorder = Color(0xFFF8D8C4);

  // Light sky blue (informational timing & in-progress)
  static const Color sky = Color(0xFF1C5D8C);
  static const Color skyBg = Color(0xFFEEF6FC);
  static const Color skySurface = Color(0xFFF8FBFF);
  static const Color skyBorder = Color(0xFFC8E1F4);

  // Calm neutral (declined for now)
  static const Color neutral = Color(0xFF596275);
  static const Color neutralBg = Color(0xFFF2F4F8);
  static const Color neutralSurface = Color(0xFFFAFAFC);
  static const Color neutralBorder = Color(0xFFDDE2EC);
}

/// Separate, warm, elder-friendly Personalized Activities page for CAREVORA.
///
/// STRICT PRIVACY & UX BOUNDARY:
/// - Never displays clinical risk labels (High/Moderate/Low Risk), UCLA-3 scores,
///   or caregiver clinical rationales/observations.
/// - Respects the Elder's autonomy to choose, accept, or gently decline activities.
/// - Collects post-activity feedback strictly separate from loneliness scoring.
class ElderLonelinessActivitiesPage extends ConsumerStatefulWidget {
  const ElderLonelinessActivitiesPage({
    super.key,
    this.residentId,
    this.initialFeed,
  });

  final int? residentId;
  final ElderActivitiesFeed? initialFeed;

  @override
  ConsumerState<ElderLonelinessActivitiesPage> createState() =>
      _ElderLonelinessActivitiesPageState();
}

class _ElderLonelinessActivitiesPageState
    extends ConsumerState<ElderLonelinessActivitiesPage> {
  ElderActivitiesFeed? _feed;
  bool _loading = true;

  int _resolveResidentId() {
    if (widget.residentId != null && widget.residentId! > 0) {
      return widget.residentId!;
    }
    final authId = ref.read(authProvider).state.residentId;
    if (authId != null && authId > 0) return authId;
    return 1;
  }

  @override
  void initState() {
    super.initState();
    if (widget.initialFeed != null) {
      _feed = widget.initialFeed;
      _loading = false;
    } else {
      _loadFeed();
    }
  }

  Future<void> _loadFeed() async {
    if (mounted) setState(() => _loading = true);
    final auth = ref.read(authProvider).state;
    final resId = _resolveResidentId();
    final data = await LonelinessInterventionService.fetchElderActivitiesFeed(
      residentId: resId,
      token: auth.token,
    );
    if (mounted) {
      setState(() {
        _feed = data;
        _loading = false;
      });
    }
  }

  void _bumpAndReload() {
    ref.read(lonelinessInterventionRevisionProvider).bump();
    _loadFeed();
  }

  bool _isWhatsAppCallActivity(String activityCode, String iconKey) {
    final code = activityCode.trim().toUpperCase();
    final icon = iconKey.trim().toLowerCase();
    return code == 'FAMILY_PHONE_CALL' ||
        code == 'FAMILY_VIDEO_CALL' ||
        code == 'FAMILY_FRIEND_CALL' ||
        icon == 'phone' ||
        icon == 'video' ||
        icon == 'friend';
  }

  bool _isMemoryGameActivity(String activityCode, String iconKey) {
    final code = activityCode.trim().toUpperCase();
    final icon = iconKey.trim().toLowerCase();
    return code == 'SOCIAL_BOARD_GAME' || icon == 'games';
  }

  void _navigateToMemoryGames() {
    if (!mounted) return;
    GoRouter.maybeOf(context)?.go('/dashboard/memory-games');
  }

  void _openWhatsAppContactPicker(bool isSi) {
    UrlLauncherService.launchWhatsAppContacts();
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(LucideIcons.phoneCall, size: 18, color: Colors.white),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  isSi
                      ? 'WhatsApp විවෘත වෙමින් පවතී — ඇමතුම ලබා ගැනීමට අවශ්‍ය කෙනා තෝරන්න...'
                      : 'Opening WhatsApp — select the person you would like to call...',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          behavior: SnackBarBehavior.floating,
          backgroundColor: _ElderActivitiesPalette.sageButton,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          duration: const Duration(seconds: 3),
        ),
      );
  }

  /// Resolves the best authentic local photograph for each activity without
  /// altering backend or service catalogue records.
  String? _resolveActivityImageAsset(ElderScheduledActivityItem item) {
    final code = item.activityCode.trim().toUpperCase();
    switch (code) {
      case 'SOCIAL_BOARD_GAME':
        return 'assets/images/loneliness/activity_board_game.jpg';
      case 'SOCIAL_GROUP_TEA':
        return 'assets/images/loneliness/care_home_common_area.jpg';
      case 'SOCIAL_PEER_CHAT':
        return 'assets/images/recommendations/companion.jpg';
      case 'SOCIAL_CAREGIVER_COMPANIONSHIP':
        return 'assets/images/loneliness/caregiver_welcome_hero.jpg';
      case 'FAMILY_PHONE_CALL':
        return 'assets/images/loneliness/activity_phone_call.jpg';
      case 'FAMILY_VIDEO_CALL':
        return 'assets/images/recommendations/family_call.jpg';
      case 'FAMILY_FRIEND_CALL':
        return 'assets/images/loneliness/social_connection.jpg';
      case 'FAMILY_SHARE_MEMORIES':
        return 'assets/images/loneliness/activity_share_memories.jpg';
      case 'PERSONAL_GARDENING':
        return 'assets/images/recommendations/garden.jpg';
      case 'PERSONAL_FAVOURITE_MUSIC':
        return 'assets/images/recommendations/music.jpg';
      case 'PERSONAL_DRAWING_PAINTING':
        return 'assets/images/loneliness/activity_drawing_painting.jpg';
      case 'PERSONAL_READING_JOY_GAMES':
        return 'assets/images/recommendations/peace.jpg';
    }

    switch (item.iconKey.trim().toLowerCase()) {
      case 'games':
        return 'assets/images/loneliness/activity_board_game.jpg';
      case 'phone':
        return 'assets/images/loneliness/activity_phone_call.jpg';
      case 'video':
        return 'assets/images/recommendations/family_call.jpg';
      case 'memories':
        return 'assets/images/loneliness/activity_share_memories.jpg';
      case 'creative':
        return 'assets/images/loneliness/activity_drawing_painting.jpg';
      case 'garden':
        return 'assets/images/recommendations/garden.jpg';
      case 'music':
        return 'assets/images/recommendations/music.jpg';
      case 'reading':
        return 'assets/images/recommendations/peace.jpg';
      case 'group':
        return 'assets/images/loneliness/care_home_common_area.jpg';
      case 'caregiver':
        return 'assets/images/loneliness/caregiver_welcome_hero.jpg';
      case 'companion':
        return 'assets/images/recommendations/companion.jpg';
      case 'friend':
        return 'assets/images/loneliness/social_connection.jpg';
      default:
        return item.imageAssetPath;
    }
  }

  IconData _iconForKey(String key) {
    switch (key) {
      case 'games':
        return LucideIcons.gamepad2;
      case 'group':
        return LucideIcons.users;
      case 'caregiver':
        return LucideIcons.heartHandshake;
      case 'phone':
        return LucideIcons.phoneCall;
      case 'video':
        return LucideIcons.video;
      case 'memories':
        return LucideIcons.bookHeart;
      case 'garden':
        return LucideIcons.flower2;
      case 'music':
        return LucideIcons.music;
      case 'creative':
        return LucideIcons.palette;
      case 'reading':
        return LucideIcons.bookOpen;
      default:
        return LucideIcons.smile;
    }
  }

  IconData _feedbackOptionIcon(ElderActivityFeedbackOption option) {
    switch (option) {
      case ElderActivityFeedbackOption.enjoyedActivity:
        return LucideIcons.smile;
      case ElderActivityFeedbackOption.feelMoreConnected:
        return LucideIcons.users;
      case ElderActivityFeedbackOption.feelALittleBetter:
        return LucideIcons.sun;
      case ElderActivityFeedbackOption.noNoticeableChange:
        return LucideIcons.minus;
      case ElderActivityFeedbackOption.didNotEnjoy:
        return LucideIcons.cloud;
    }
  }

  Future<void> _openFeedbackDialog(
    ElderScheduledActivityItem item,
    bool isSi,
  ) async {
    ElderActivityFeedbackOption? picked =
        item.elderFeedbackOption ?? ElderActivityFeedbackOption.enjoyedActivity;
    final bool reduceMotion = MediaQuery.disableAnimationsOf(context);

    final confirmed = await showGeneralDialog<ElderActivityFeedbackOption>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: _ElderActivitiesPalette.textPrimary.withValues(alpha: 0.42),
      transitionDuration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 240),
      transitionBuilder: (ctx, animation, secondaryAnimation, child) {
        if (reduceMotion) return child;
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.95, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
      pageBuilder: (dialogCtx, _, _) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 24,
                ),
                child: Material(
                  color: _ElderActivitiesPalette.surface,
                  elevation: 16,
                  shadowColor: _ElderActivitiesPalette.textPrimary.withValues(
                    alpha: 0.18,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(28),
                    side: const BorderSide(
                      color: _ElderActivitiesPalette.lavenderBorder,
                      width: 1.2,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 540),
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Warm conversational header band
                          Container(
                            padding: const EdgeInsets.fromLTRB(24, 22, 24, 18),
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  _ElderActivitiesPalette.lavenderTint,
                                  _ElderActivitiesPalette.peachBg,
                                ],
                              ),
                              border: Border(
                                bottom: BorderSide(
                                  color: _ElderActivitiesPalette.border,
                                ),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      width: 48,
                                      height: 48,
                                      decoration: BoxDecoration(
                                        color: _ElderActivitiesPalette.surface,
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(
                                          color: _ElderActivitiesPalette
                                              .lavenderBorder,
                                        ),
                                      ),
                                      child: const Icon(
                                        LucideIcons.heart,
                                        color: _ElderActivitiesPalette.lavender,
                                        size: 23,
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            isSi
                                                ? 'මෙම ක්‍රියාකාරකම ඔබට දැනුණේ කෙසේද?'
                                                : 'How Did This Activity Feel for You?',
                                            style: const TextStyle(
                                              fontSize: 20,
                                              fontWeight: FontWeight.w800,
                                              color: _ElderActivitiesPalette
                                                  .textPrimary,
                                              height: 1.25,
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 11,
                                              vertical: 5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: _ElderActivitiesPalette
                                                  .surface
                                                  .withValues(alpha: 0.9),
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                              border: Border.all(
                                                color: _ElderActivitiesPalette
                                                    .border,
                                              ),
                                            ),
                                            child: Text(
                                              item.title(isSinhala: isSi),
                                              style: const TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w700,
                                                color: _ElderActivitiesPalette
                                                    .lavenderDeep,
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
                          ),
                          // Conversational options list
                          Padding(
                            padding: const EdgeInsets.fromLTRB(22, 18, 22, 22),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  isSi ? 'ඔබට වඩාත් ගැළපෙන අදහස තෝරන්න:' : 'Choose the feeling that best matches your experience:',
                                  style: const TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w600,
                                    color: _ElderActivitiesPalette.textBody,
                                  ),
                                ),
                                const SizedBox(height: 14),
                                for (final opt
                                    in ElderActivityFeedbackOption.values) ...[
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: _buildFeedbackOptionTile(
                                      option: opt,
                                      selected: picked == opt,
                                      isSi: isSi,
                                      onTap: () =>
                                          setDialogState(() => picked = opt),
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 8),
                                Wrap(
                                  alignment: WrapAlignment.end,
                                  spacing: 12,
                                  runSpacing: 10,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.of(dialogCtx).pop(),
                                      style: TextButton.styleFrom(
                                        foregroundColor:
                                            _ElderActivitiesPalette.textBody,
                                        minimumSize: const Size(88, 48),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 18,
                                          vertical: 12,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                        ),
                                      ),
                                      child: Text(
                                        isSi ? 'පසුව' : 'Later',
                                        style: const TextStyle(
                                          fontSize: 15.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    FilledButton.icon(
                                      onPressed: picked == null
                                          ? null
                                          : () =>
                                                Navigator.of(dialogCtx)
                                                    .pop(picked),
                                      style: FilledButton.styleFrom(
                                        backgroundColor:
                                            _ElderActivitiesPalette.lavender,
                                        foregroundColor: Colors.white,
                                        elevation: 0,
                                        minimumSize: const Size(156, 52),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 22,
                                          vertical: 14,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            15,
                                          ),
                                        ),
                                      ),
                                      icon: const Icon(
                                        LucideIcons.check,
                                        size: 18,
                                      ),
                                      label: Text(
                                        isSi ? 'යවන්න' : 'Save Feedback',
                                        style: const TextStyle(
                                          fontSize: 15.5,
                                          fontWeight: FontWeight.w800,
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
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    if (confirmed != null) {
      final auth = ref.read(authProvider).state;
      await LonelinessInterventionService.elderSubmitFeedback(
        residentId: _resolveResidentId(),
        scheduledId: item.id,
        feedbackOption: confirmed,
        token: auth.token,
      );
      _bumpAndReload();
    }
  }

  Widget _buildFeedbackOptionTile({
    required ElderActivityFeedbackOption option,
    required bool selected,
    required bool isSi,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          constraints: const BoxConstraints(minHeight: 58),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          decoration: BoxDecoration(
            color: selected
                ? _ElderActivitiesPalette.lavender
                : _ElderActivitiesPalette.surfaceWarm,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected
                  ? _ElderActivitiesPalette.lavenderDeep
                  : _ElderActivitiesPalette.border,
              width: selected ? 1.8 : 1.2,
            ),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: _ElderActivitiesPalette.lavender.withValues(
                        alpha: 0.2,
                      ),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: selected
                      ? Colors.white.withValues(alpha: 0.2)
                      : _ElderActivitiesPalette.lavenderTint,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  _feedbackOptionIcon(option),
                  size: 18,
                  color: selected
                      ? Colors.white
                      : _ElderActivitiesPalette.lavender,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Text(
                  option.label(isSinhala: isSi),
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: selected
                        ? Colors.white
                        : _ElderActivitiesPalette.textPrimary,
                    height: 1.3,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Icon(
                selected ? LucideIcons.circleCheck : LucideIcons.circleDashed,
                size: 21,
                color: selected
                    ? Colors.white
                    : _ElderActivitiesPalette.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isSi = ref.watch(languageProvider).isSinhala;
    final auth = ref.watch(authProvider).state;
    final feed = _feed;
    final bool reduceMotion = MediaQuery.disableAnimationsOf(context);

    return ColoredBox(
      color: _ElderActivitiesPalette.canvas,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 44),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1320),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _SmoothFadeSlide(
                  delayMs: 0,
                  reduceMotion: reduceMotion,
                  child: _buildHeroBanner(isSi, auth.userName ?? '', feed),
                ),
                const SizedBox(height: 28),
                if (_loading || feed == null)
                  _buildLoadingState(isSi)
                else ...[
                  // 1. TODAY'S CAREGIVER-RECOMMENDED ACTIVITIES
                  _SmoothFadeSlide(
                    delayMs: 60,
                    reduceMotion: reduceMotion,
                    child: _buildSectionHeader(
                      icon: LucideIcons.sparkles,
                      iconFg: _ElderActivitiesPalette.lavender,
                      iconBg: _ElderActivitiesPalette.lavenderTint,
                      iconBorder: _ElderActivitiesPalette.lavenderBorder,
                      title: isSi
                          ? 'අද ඔබ වෙනුවෙන් තෝරාගත් ක්‍රියාකාරකම්'
                          : 'Activities Chosen for Your Day',
                      subtitle: feed.encouragement(isSinhala: isSi),
                      countLabel: feed.todayActivities.isEmpty
                          ? null
                          : (isSi
                                ? 'ක්‍රියාකාරකම් ${feed.todayActivities.length}'
                                : '${feed.todayActivities.length} ${feed.todayActivities.length == 1 ? 'Activity' : 'Activities'}'),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (feed.todayActivities.isEmpty)
                    _SmoothFadeSlide(
                      delayMs: 110,
                      reduceMotion: reduceMotion,
                      child: _buildFriendlyEmptyToday(isSi),
                    )
                  else
                    for (int i = 0; i < feed.todayActivities.length; i++) ...[
                      if (i > 0) const SizedBox(height: 16),
                      _SmoothFadeSlide(
                        delayMs: math.min(90 + (i * 55), 260),
                        reduceMotion: reduceMotion,
                        child: _buildElderScheduledCard(
                          feed.todayActivities[i],
                          isSi,
                        ),
                      ),
                    ],

                  // 2. COMPLETED ACTIVITIES SECTION
                  if (feed.completedHistory.isNotEmpty) ...[
                    const SizedBox(height: 36),
                    _SmoothFadeSlide(
                      delayMs: 140,
                      reduceMotion: reduceMotion,
                      child: _buildSectionHeader(
                        icon: LucideIcons.circleCheck,
                        iconFg: _ElderActivitiesPalette.sage,
                        iconBg: _ElderActivitiesPalette.sageBg,
                        iconBorder: _ElderActivitiesPalette.sageBorder,
                        title: isSi
                            ? 'ඔබ සම්පූර්ණ කළ ක්‍රියාකාරකම්'
                            : 'Completed Activities',
                        subtitle: isSi
                            ? 'ඔබ සහභාගී වූ සතුටුදායක අවස්ථා'
                            : 'Moments of connection and joy you completed',
                        countLabel: isSi
                            ? 'සම්පූර්ණ කළ ${feed.completedHistory.length}'
                            : '${feed.completedHistory.length} Completed',
                        countFg: _ElderActivitiesPalette.sage,
                        countBg: _ElderActivitiesPalette.sageBg,
                        countBorder: _ElderActivitiesPalette.sageBorder,
                      ),
                    ),
                    const SizedBox(height: 16),
                    _SmoothFadeSlide(
                      delayMs: 180,
                      reduceMotion: reduceMotion,
                      child: _buildCompletedHistoryGrid(
                        feed.completedHistory,
                        isSi,
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLoadingState(bool isSi) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 54, horizontal: 24),
      decoration: BoxDecoration(
        color: _ElderActivitiesPalette.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: _ElderActivitiesPalette.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 34,
            height: 34,
            child: CircularProgressIndicator(
              strokeWidth: 3,
              color: _ElderActivitiesPalette.lavender,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            isSi
                ? 'අද ඔබගේ සුහද ක්‍රියාකාරකම් සූදානම් වෙමින් පවතී...'
                : 'Preparing your activities for today...',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w600,
              color: _ElderActivitiesPalette.textBody,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroBanner(
    bool isSi,
    String userName,
    ElderActivitiesFeed? feed,
  ) {
    final int todayCount = feed?.todayActivities.length ?? 0;
    final int completedCount = feed?.completedHistory.length ?? 0;

    final heroPhoto = Image.asset(
      'assets/images/loneliness/elder_activities_hero.jpg',
      fit: BoxFit.cover,
      alignment: const Alignment(0.15, -0.58),
      errorBuilder: (_, _, _) => Image.asset(
        'assets/images/emotional_wellness/hero_senior_wellness.jpg',
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => Container(
          color: AppColors.lavenderBg,
          alignment: Alignment.center,
          child: const Icon(
            LucideIcons.heartHandshake,
            size: 48,
            color: AppColors.primary,
          ),
        ),
      ),
    );

    return Container(
      decoration: BoxDecoration(
        color: AppColors.lavenderBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _ElderActivitiesPalette.lavenderBorder,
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
      child: ClipRRect(
        borderRadius: BorderRadius.circular(15),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final bool isCompact = constraints.maxWidth < 680;
            final bool desktop = constraints.maxWidth >= 840;

            final textBlock = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => context.go('/dashboard/elder-home'),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: _ElderActivitiesPalette.lavenderDeep,
                        minimumSize: const Size(0, 36),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 7,
                        ),
                        side: const BorderSide(
                          color: _ElderActivitiesPalette.lavenderBorder,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                      icon: const Icon(LucideIcons.arrowLeft, size: 15),
                      label: Text(
                        isSi ? 'මුල් පිටුවට' : 'Back to Home',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: _ElderActivitiesPalette.lavenderBorder,
                        ),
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
                                  ? 'CAREVORA • සුහද ක්‍රියාකාරකම්'
                                  : 'CAREVORA • JOY & CONNECTION',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: _ElderActivitiesPalette.lavenderDeep,
                                letterSpacing: 0.3,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  isSi
                      ? 'ආයුබෝවන්${userName.trim().isNotEmpty ? ', $userName' : ''}! ඔබ කැමති ක්‍රියාකාරකමක් තෝරාගන්න'
                      : 'Brighten Your Day${userName.trim().isNotEmpty ? ', $userName' : ''}!',
                  style: TextStyle(
                    fontSize: desktop ? 24 : 21,
                    fontWeight: FontWeight.w800,
                    color: _ElderActivitiesPalette.textPrimary,
                    height: 1.2,
                    letterSpacing: -0.25,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  isSi
                      ? 'මිතුරන් සමඟ කතාබහ කිරීමට, පවුලේ අයට ඇමතුමක් ගැනීමට හෝ ඔබ කැමතිම විනෝදාංශයක නිරත වීමට නිදහසේ තෝරාගන්න.'
                      : 'Enjoy warm moments with friends, family, or your favourite peaceful hobbies — always at your own comfortable pace.',
                  style: const TextStyle(
                    fontSize: 14.5,
                    color: _ElderActivitiesPalette.textBody,
                    height: 1.4,
                  ),
                ),
                if (feed != null) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _heroInfoPill(
                        icon: LucideIcons.calendar,
                        label: isSi
                            ? 'අද ක්‍රියාකාරකම්: $todayCount'
                            : 'Today: $todayCount',
                        fg: _ElderActivitiesPalette.sky,
                        bg: Colors.white.withValues(alpha: 0.9),
                        border: _ElderActivitiesPalette.skyBorder,
                      ),
                      if (completedCount > 0)
                        _heroInfoPill(
                          icon: LucideIcons.circleCheck,
                          label: isSi
                              ? 'සම්පූර්ණ කළ: $completedCount'
                              : 'Completed: $completedCount',
                          fg: _ElderActivitiesPalette.sage,
                          bg: Colors.white.withValues(alpha: 0.9),
                          border: _ElderActivitiesPalette.sageBorder,
                        ),
                      IconButton(
                        tooltip: isSi ? 'නැවුම් කරන්න' : 'Refresh',
                        onPressed: _loadFeed,
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: _ElderActivitiesPalette.lavenderDeep,
                          minimumSize: const Size(34, 34),
                          padding: const EdgeInsets.all(6),
                          side: const BorderSide(
                            color: _ElderActivitiesPalette.lavenderBorder,
                          ),
                        ),
                        icon: const Icon(LucideIcons.refreshCw, size: 15),
                      ),
                    ],
                  ),
                ],
              ],
            );

            if (isCompact) {
              return Column(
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
              );
            }

            return ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 194),
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  // Soft light-purple background on the left side (matches loneliness-assessment theme)
                  const Positioned.fill(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              AppColors.primarySoft,
                              AppColors.lavenderBg,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  // Full-height right-side editorial photograph
                  Positioned(
                    top: 0,
                    bottom: 0,
                    right: 0,
                    left: constraints.maxWidth * 0.36,
                    child: heroPhoto,
                  ),
                  // Single continuous seamless light-purple fade across the whole banner (zero middle seam)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.centerLeft,
                            end: Alignment.centerRight,
                            colors: [
                              AppColors.primarySoft,
                              AppColors.lavenderBg,
                              AppColors.lavenderBg,
                              AppColors.lavenderBg.withValues(alpha: 0.78),
                              AppColors.lavenderBg.withValues(alpha: 0.16),
                              Colors.transparent,
                            ],
                            stops: const [0.0, 0.28, 0.40, 0.52, 0.64, 0.76],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 28,
                      vertical: 20,
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: constraints.maxWidth * 0.54,
                      ),
                      child: textBlock,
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

  Widget _heroInfoPill({
    required IconData icon,
    required String label,
    required Color fg,
    required Color bg,
    required Color border,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14.5, color: fg),
          const SizedBox(width: 7),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13.2,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader({
    required IconData icon,
    required Color iconFg,
    required Color iconBg,
    required Color iconBorder,
    required String title,
    required String subtitle,
    String? countLabel,
    Color countFg = _ElderActivitiesPalette.lavenderDeep,
    Color countBg = _ElderActivitiesPalette.lavenderTint,
    Color countBorder = _ElderActivitiesPalette.lavenderBorder,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: iconBg,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: iconBorder),
          ),
          child: Icon(icon, color: iconFg, size: 22),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                      color: _ElderActivitiesPalette.textPrimary,
                      letterSpacing: -0.2,
                      height: 1.25,
                    ),
                  ),
                  if (countLabel != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 4.5,
                      ),
                      decoration: BoxDecoration(
                        color: countBg,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: countBorder),
                      ),
                      child: Text(
                        countLabel,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: countFg,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 15,
                  color: _ElderActivitiesPalette.textBody,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFriendlyEmptyToday(bool isSi) {
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: _ElderActivitiesPalette.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _ElderActivitiesPalette.border, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: _ElderActivitiesPalette.textPrimary.withValues(alpha: 0.035),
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
              color: _ElderActivitiesPalette.peachBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _ElderActivitiesPalette.peachBorder),
            ),
            child: const Icon(
              LucideIcons.sun,
              color: _ElderActivitiesPalette.peach,
              size: 25,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isSi ? 'සන්සුන්ව විවේක ගන්න' : 'Take a Peaceful Moment',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: _ElderActivitiesPalette.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  isSi
                      ? 'අද දවස සඳහා ඔබගේ භාරකරු විසින් තවම ක්‍රියාකාරකම් නිර්දේශ කර නොමැත — නිර්දේශ කළ විට ඒවා මෙහි දිස්වනු ඇත.'
                      : 'No activities have been recommended for today yet — when your caregiver shares an activity for you, it will appear right here.',
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w500,
                    color: _ElderActivitiesPalette.textBody,
                    height: 1.48,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildElderScheduledCard(ElderScheduledActivityItem item, bool isSi) {
    final auth = ref.read(authProvider).state;
    final resId = _resolveResidentId();
    final String? assetPath = _resolveActivityImageAsset(item);

    final Color cardSurface = item.isCompleted
        ? _ElderActivitiesPalette.sageSurface
        : (item.isDeclined
              ? _ElderActivitiesPalette.neutralSurface
              : (item.isInProgress
                    ? _ElderActivitiesPalette.skySurface
                    : _ElderActivitiesPalette.surface));
    final Color cardBorder = item.isCompleted
        ? _ElderActivitiesPalette.sageBorder
        : (item.isDeclined
              ? _ElderActivitiesPalette.neutralBorder
              : (item.isInProgress
                    ? _ElderActivitiesPalette.skyBorder
                    : _ElderActivitiesPalette.lavenderBorder));
    final Color hoverAccent = item.isCompleted
        ? _ElderActivitiesPalette.sage
        : (item.isInProgress
              ? _ElderActivitiesPalette.sky
              : _ElderActivitiesPalette.lavender);

    final IconData statusIcon = item.isCompleted
        ? LucideIcons.circleCheck
        : (item.isDeclined
              ? LucideIcons.clock
              : (item.isInProgress ? LucideIcons.sparkles : LucideIcons.sun));
    final String statusLabel = item.isCompleted
        ? (isSi ? 'සම්පූර්ණයි ✓' : 'Completed ✓')
        : (item.isDeclined
              ? (isSi ? 'පසුවට කල් තැබුවා' : 'Declined for Now')
              : (item.isInProgress
                    ? (isSi ? 'දැන් සිදු වෙමින් පවතී' : 'In Progress')
                    : (isSi ? 'ඔබ වෙනුවෙන් සූදානම්' : 'Ready for You')));
    final Color statusFg = item.isCompleted
        ? _ElderActivitiesPalette.sage
        : (item.isDeclined
              ? _ElderActivitiesPalette.neutral
              : (item.isInProgress
                    ? _ElderActivitiesPalette.sky
                    : _ElderActivitiesPalette.peach));
    final Color statusBg = item.isCompleted
        ? _ElderActivitiesPalette.sageBg
        : (item.isDeclined
              ? _ElderActivitiesPalette.neutralBg
              : (item.isInProgress
                    ? _ElderActivitiesPalette.skyBg
                    : _ElderActivitiesPalette.peachBg));
    final Color statusBorder = item.isCompleted
        ? _ElderActivitiesPalette.sageBorder
        : (item.isDeclined
              ? _ElderActivitiesPalette.neutralBorder
              : (item.isInProgress
                    ? _ElderActivitiesPalette.skyBorder
                    : _ElderActivitiesPalette.peachBorder));

    return _InteractiveElderActivityCard(
      surfaceColor: cardSurface,
      borderColor: cardBorder,
      hoverAccent: hoverAccent,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final bool wide = constraints.maxWidth >= 780;

          final photo = ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: SizedBox(
              width: wide ? 216 : double.infinity,
              height: wide ? 156 : 192,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  assetPath != null
                      ? Image.asset(
                          assetPath,
                          fit: BoxFit.cover,
                          alignment: Alignment.center,
                          errorBuilder: (_, _, _) =>
                              _photoFallback(item.iconKey),
                        )
                      : _photoFallback(item.iconKey),
                  // Subtle bottom scrim + category icon badge for quick recognition
                  Positioned(
                    left: 10,
                    bottom: 10,
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.12),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Icon(
                        _iconForKey(item.iconKey),
                        size: 16,
                        color: item.isCompleted
                            ? _ElderActivitiesPalette.sage
                            : _ElderActivitiesPalette.lavenderDeep,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );

          final infoCol = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 5.5,
                    ),
                    decoration: BoxDecoration(
                      color: _ElderActivitiesPalette.skyBg,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: _ElderActivitiesPalette.skyBorder,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          LucideIcons.clock,
                          size: 13.5,
                          color: _ElderActivitiesPalette.sky,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            '${item.timeSlot.label(isSinhala: isSi)}${item.plannedTimeLabel != null ? ' • ${item.plannedTimeLabel}' : ''} • ${isSi ? 'මිනිත්තු ${item.plannedDurationMinutes}' : '${item.plannedDurationMinutes} min'}',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: _ElderActivitiesPalette.sky,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: Container(
                      key: ValueKey<String>(statusLabel),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 5.5,
                      ),
                      decoration: BoxDecoration(
                        color: statusBg,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: statusBorder),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(statusIcon, size: 13.5, color: statusFg),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              statusLabel,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: statusFg,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                item.title(isSinhala: isSi),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: _ElderActivitiesPalette.textPrimary,
                  height: 1.25,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                item.description(isSinhala: isSi),
                style: const TextStyle(
                  fontSize: 15.5,
                  color: _ElderActivitiesPalette.textBody,
                  height: 1.48,
                ),
              ),
              if (item.elderFeedbackOption != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 7.5,
                  ),
                  decoration: BoxDecoration(
                    color: _ElderActivitiesPalette.lavenderTint,
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(
                      color: _ElderActivitiesPalette.lavenderBorder,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        LucideIcons.heart,
                        size: 14.5,
                        color: _ElderActivitiesPalette.lavender,
                      ),
                      const SizedBox(width: 7),
                      Flexible(
                        child: Text(
                          '${isSi ? 'ඔබගේ අදහස: ' : 'Your Feedback: '}${item.elderFeedbackOption!.label(isSinhala: isSi)}',
                          style: const TextStyle(
                            fontSize: 13.8,
                            fontWeight: FontWeight.w700,
                            color: _ElderActivitiesPalette.lavenderDeep,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          );

          final isCallActivity = _isWhatsAppCallActivity(
            item.activityCode,
            item.iconKey,
          );
          final isMemoryGame = _isMemoryGameActivity(
            item.activityCode,
            item.iconKey,
          );

          final buttonsCol = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (item.isAwaitingChoice) ...[
                _GentlePressButton(
                  child: FilledButton.icon(
                    onPressed: () async {
                      if (isCallActivity) {
                        _openWhatsAppContactPicker(isSi);
                      }
                      await LonelinessInterventionService.elderRespondToActivity(
                        residentId: resId,
                        scheduledId: item.id,
                        accept: true,
                        token: auth.token,
                      );
                      if (isCallActivity || isMemoryGame) {
                        await LonelinessInterventionService.elderUpdateActivityProgress(
                          residentId: resId,
                          scheduledId: item.id,
                          complete: false,
                          token: auth.token,
                        );
                      }
                      _bumpAndReload();
                      if (isMemoryGame) {
                        _navigateToMemoryGames();
                      }
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: _ElderActivitiesPalette.lavender,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      minimumSize: const Size(0, 52),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 14,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                    icon: const Icon(LucideIcons.thumbsUp, size: 18),
                    label: Text(
                      isSi ? 'ඔව්, මම කැමතියි' : "Yes, I'd Like This",
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 15.2,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                _GentlePressButton(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      await LonelinessInterventionService.elderRespondToActivity(
                        residentId: resId,
                        scheduledId: item.id,
                        accept: false,
                        token: auth.token,
                      );
                      _bumpAndReload();
                    },
                    style: OutlinedButton.styleFrom(
                      backgroundColor: _ElderActivitiesPalette.surface,
                      foregroundColor: _ElderActivitiesPalette.textBody,
                      minimumSize: const Size(0, 48),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      side: const BorderSide(
                        color: _ElderActivitiesPalette.neutralBorder,
                        width: 1.2,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                    icon: const Icon(LucideIcons.clock, size: 17),
                    label: Text(
                      isSi ? 'දැන් අවශ්‍ය නැත' : 'Not Right Now',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ] else if (item.isDeclined) ...[
                _GentlePressButton(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      if (isCallActivity) {
                        _openWhatsAppContactPicker(isSi);
                      }
                      await LonelinessInterventionService.elderRespondToActivity(
                        residentId: resId,
                        scheduledId: item.id,
                        accept: true,
                        token: auth.token,
                      );
                      if (isCallActivity || isMemoryGame) {
                        await LonelinessInterventionService.elderUpdateActivityProgress(
                          residentId: resId,
                          scheduledId: item.id,
                          complete: false,
                          token: auth.token,
                        );
                      }
                      _bumpAndReload();
                      if (isMemoryGame) {
                        _navigateToMemoryGames();
                      }
                    },
                    style: OutlinedButton.styleFrom(
                      backgroundColor: _ElderActivitiesPalette.lavenderTint,
                      foregroundColor: _ElderActivitiesPalette.lavenderDeep,
                      minimumSize: const Size(0, 50),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 13,
                      ),
                      side: const BorderSide(
                        color: _ElderActivitiesPalette.lavenderBorder,
                        width: 1.3,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                    icon: const Icon(LucideIcons.rotateCcw, size: 17),
                    label: Text(
                      isSi ? 'නැවත තෝරාගන්න' : 'Choose Again',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ] else if (!item.isCompleted) ...[
                _GentlePressButton(
                  child: FilledButton.icon(
                    onPressed: () async {
                      final finishing = item.isInProgress;
                      if (!finishing && isCallActivity) {
                        _openWhatsAppContactPicker(isSi);
                      }
                      final updated =
                          await LonelinessInterventionService.elderUpdateActivityProgress(
                            residentId: resId,
                            scheduledId: item.id,
                            complete: finishing,
                            token: auth.token,
                          );
                      _bumpAndReload();
                      if (!finishing && isMemoryGame) {
                        _navigateToMemoryGames();
                        return;
                      }
                      if (finishing && mounted) {
                        await _openFeedbackDialog(updated, isSi);
                      }
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: item.isInProgress
                          ? _ElderActivitiesPalette.sageButton
                          : _ElderActivitiesPalette.lavender,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      minimumSize: const Size(0, 54),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 14,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                    icon: Icon(
                      item.isInProgress
                          ? LucideIcons.circleCheck
                          : (isCallActivity
                                ? LucideIcons.phoneCall
                                : LucideIcons.play),
                      size: 18,
                    ),
                    label: Text(
                      item.isInProgress
                          ? (isSi
                                ? 'අවසන් කර අදහස දෙන්න'
                                : 'Finish Activity & Give Feedback')
                          : (isSi ? 'ආරම්භ කරන්න' : 'Start Activity'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        height: 1.25,
                      ),
                    ),
                  ),
                ),
                if (isCallActivity) ...[
                  const SizedBox(height: 10),
                  _GentlePressButton(
                    child: OutlinedButton.icon(
                      onPressed: () => _openWhatsAppContactPicker(isSi),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: _ElderActivitiesPalette.sageBg,
                        foregroundColor: _ElderActivitiesPalette.sage,
                        minimumSize: const Size(0, 48),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        side: const BorderSide(
                          color: _ElderActivitiesPalette.sageBorder,
                          width: 1.3,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15),
                        ),
                      ),
                      icon: const Icon(LucideIcons.phoneCall, size: 17),
                      label: Text(
                        isSi ? 'WhatsApp හරහා අමතන්න' : 'Call via WhatsApp',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ] else if (item.inAppRoute != null &&
                    item.inAppRoute!.trim().isNotEmpty) ...[
                  const SizedBox(height: 10),
                  _GentlePressButton(
                    child: OutlinedButton.icon(
                      onPressed: () => context.go(item.inAppRoute!),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: _ElderActivitiesPalette.lavenderTint,
                        foregroundColor: _ElderActivitiesPalette.lavenderDeep,
                        minimumSize: const Size(0, 48),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        side: const BorderSide(
                          color: _ElderActivitiesPalette.lavenderBorder,
                          width: 1.3,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15),
                        ),
                      ),
                      icon: const Icon(LucideIcons.arrowRight, size: 17),
                      label: Text(
                        isSi ? 'ක්‍රියාකාරකම විවෘත කරන්න' : 'Open Activity',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ] else ...[
                _GentlePressButton(
                  child: OutlinedButton.icon(
                    onPressed: () => _openFeedbackDialog(item, isSi),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: _ElderActivitiesPalette.surface,
                      foregroundColor: _ElderActivitiesPalette.lavenderDeep,
                      minimumSize: const Size(0, 50),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 13,
                      ),
                      side: const BorderSide(
                        color: _ElderActivitiesPalette.lavenderBorder,
                        width: 1.3,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                    icon: const Icon(LucideIcons.messageSquareHeart, size: 18),
                    label: Text(
                      item.elderFeedbackOption == null
                          ? (isSi ? 'අදහස සටහන් කරන්න' : 'Share How It Felt')
                          : (isSi ? 'අදහස වෙනස් කරන්න' : 'Update Feedback'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 14.8,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          );

          if (wide) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                photo,
                const SizedBox(width: 20),
                Expanded(child: infoCol),
                const SizedBox(width: 22),
                ConstrainedBox(
                  constraints: const BoxConstraints(
                    minWidth: 220,
                    maxWidth: 268,
                  ),
                  child: buttonsCol,
                ),
              ],
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              photo,
              const SizedBox(height: 16),
              infoCol,
              const SizedBox(height: 16),
              buttonsCol,
            ],
          );
        },
      ),
    );
  }

  Widget _buildCompletedHistoryGrid(
    List<ElderScheduledActivityItem> history,
    bool isSi,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final double width = constraints.maxWidth;
        final int columns = width >= 980 ? 3 : (width >= 620 ? 2 : 1);
        final double spacing = 14;
        final double cardWidth = columns == 1
            ? width
            : (width - (spacing * (columns - 1))) / columns;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: history.map((item) {
            return SizedBox(
              width: cardWidth,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: _ElderActivitiesPalette.sageSurface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: _ElderActivitiesPalette.sageBorder,
                    width: 1.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: _ElderActivitiesPalette.sage.withValues(
                        alpha: 0.04,
                      ),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: _ElderActivitiesPalette.sageBg,
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(
                          color: _ElderActivitiesPalette.sageBorder,
                        ),
                      ),
                      child: const Icon(
                        LucideIcons.circleCheck,
                        color: _ElderActivitiesPalette.sage,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.title(isSinhala: isSi),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: _ElderActivitiesPalette.textPrimary,
                              height: 1.3,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              const Icon(
                                LucideIcons.calendar,
                                size: 13.5,
                                color: _ElderActivitiesPalette.sage,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  item.scheduledDate,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13.2,
                                    fontWeight: FontWeight.w700,
                                    color: _ElderActivitiesPalette.sage,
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
            );
          }).toList(),
        );
      },
    );
  }

  Widget _photoFallback(String iconKey) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            _ElderActivitiesPalette.lavenderTint,
            _ElderActivitiesPalette.peachBg,
          ],
        ),
      ),
      alignment: Alignment.center,
      child: Container(
        width: 60,
        height: 60,
        decoration: BoxDecoration(
          color: _ElderActivitiesPalette.surface.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Icon(
          _iconForKey(iconKey),
          size: 30,
          color: _ElderActivitiesPalette.lavender,
        ),
      ),
    );
  }
}

/// Finite, reduced-motion-aware entrance animation (fade + gentle upward slide).
class _SmoothFadeSlide extends StatelessWidget {
  const _SmoothFadeSlide({
    required this.child,
    required this.delayMs,
    required this.reduceMotion,
  });

  final Widget child;
  final int delayMs;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) {
    if (reduceMotion) return child;
    final int totalMs = 280 + delayMs;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: Duration(milliseconds: totalMs),
      curve: Curves.easeOutCubic,
      builder: (context, value, widgetChild) {
        final double startFrac = totalMs == 0 ? 0.0 : (delayMs / totalMs);
        final double progress = startFrac >= 1.0
            ? 1.0
            : ((value - startFrac) / (1.0 - startFrac)).clamp(0.0, 1.0);
        return Opacity(
          opacity: progress,
          child: Transform.translate(
            offset: Offset(0, (1.0 - progress) * 10),
            child: widgetChild,
          ),
        );
      },
      child: child,
    );
  }
}

/// Interactive desktop hover elevation + smooth state transitions for elder
/// activity cards without using any infinite animations.
class _InteractiveElderActivityCard extends StatefulWidget {
  const _InteractiveElderActivityCard({
    required this.surfaceColor,
    required this.borderColor,
    required this.hoverAccent,
    required this.child,
  });

  final Color surfaceColor;
  final Color borderColor;
  final Color hoverAccent;
  final Widget child;

  @override
  State<_InteractiveElderActivityCard> createState() =>
      _InteractiveElderActivityCardState();
}

class _InteractiveElderActivityCardState
    extends State<_InteractiveElderActivityCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final bool reduceMotion = MediaQuery.disableAnimationsOf(context);
    final Color effectiveBorder = _hovered
        ? Color.lerp(widget.borderColor, widget.hoverAccent, 0.55)!
        : widget.borderColor;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 210),
        curve: Curves.easeOutCubic,
        transform: reduceMotion || !_hovered
            ? Matrix4.identity()
            : Matrix4.translationValues(0, -2, 0),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: widget.surfaceColor,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: effectiveBorder,
            width: _hovered ? 1.7 : 1.35,
          ),
          boxShadow: [
            BoxShadow(
              color: _hovered
                  ? widget.hoverAccent.withValues(alpha: 0.11)
                  : _ElderActivitiesPalette.textPrimary.withValues(alpha: 0.04),
              blurRadius: _hovered ? 22 : 14,
              offset: Offset(0, _hovered ? 8 : 4),
            ),
          ],
        ),
        child: widget.child,
      ),
    );
  }
}

/// Subtle tactile press-scale wrapper for primary and secondary action buttons.
class _GentlePressButton extends StatefulWidget {
  const _GentlePressButton({required this.child});

  final Widget child;

  @override
  State<_GentlePressButton> createState() => _GentlePressButtonState();
}

class _GentlePressButtonState extends State<_GentlePressButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final bool reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Listener(
      onPointerDown: (_) {
        if (!_pressed) setState(() => _pressed = true);
      },
      onPointerUp: (_) {
        if (_pressed) setState(() => _pressed = false);
      },
      onPointerCancel: (_) {
        if (_pressed) setState(() => _pressed = false);
      },
      child: AnimatedScale(
        scale: (!reduceMotion && _pressed) ? 0.985 : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}
