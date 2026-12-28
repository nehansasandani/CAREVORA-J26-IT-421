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
          backgroundColor: const Color(0xFF15803D),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          duration: const Duration(seconds: 3),
        ),
      );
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

  Future<void> _openFeedbackDialog(
    ElderScheduledActivityItem item,
    bool isSi,
  ) async {
    ElderActivityFeedbackOption? picked =
        item.elderFeedbackOption ?? ElderActivityFeedbackOption.enjoyedActivity;

    final confirmed = await showDialog<ElderActivityFeedbackOption>(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return Dialog(
              backgroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: AppColors.lavenderBg,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Icon(
                              LucideIcons.heart,
                              color: AppColors.primary,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              isSi
                                  ? 'මෙම ක්‍රියාකාරකම ඔබට දැනුණේ කෙසේද?'
                                  : 'How Did This Activity Feel for You?',
                              style: const TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                                color: AppColors.navy,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        item.title(isSinhala: isSi),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppColors.body,
                        ),
                      ),
                      const SizedBox(height: 16),
                      for (final opt in ElderActivityFeedbackOption.values) ...[
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () => setDialogState(() => picked = opt),
                            child: Container(
                              constraints: const BoxConstraints(minHeight: 54),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 13,
                              ),
                              decoration: BoxDecoration(
                                color: picked == opt
                                    ? AppColors.primary
                                    : AppColors.lavenderBg.withValues(
                                        alpha: 0.55,
                                      ),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: picked == opt
                                      ? AppColors.primaryDeep
                                      : AppColors.lilac,
                                  width: picked == opt ? 1.8 : 1.1,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    picked == opt
                                        ? LucideIcons.circleCheck
                                        : LucideIcons.circleDashed,
                                    size: 20,
                                    color: picked == opt
                                        ? Colors.white
                                        : AppColors.primary,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      opt.label(isSinhala: isSi),
                                      style: TextStyle(
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w700,
                                        color: picked == opt
                                            ? Colors.white
                                            : AppColors.navy,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TextButton(
                            onPressed: () => Navigator.of(dialogCtx).pop(),
                            child: Text(
                              isSi ? 'පසුව' : 'Later',
                              style: const TextStyle(fontSize: 15),
                            ),
                          ),
                          const SizedBox(width: 10),
                          FilledButton.icon(
                            onPressed: picked == null
                                ? null
                                : () => Navigator.of(dialogCtx).pop(picked),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
                              minimumSize: const Size(140, 48),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            icon: const Icon(LucideIcons.check, size: 18),
                            label: Text(
                              isSi ? 'යවන්න' : 'Save Feedback',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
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

  @override
  Widget build(BuildContext context) {
    final isSi = ref.watch(languageProvider).isSinhala;
    final auth = ref.watch(authProvider).state;
    final feed = _feed;

    return ColoredBox(
      color: AppColors.page,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 36),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1380),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildHeroBanner(isSi, auth.userName ?? ''),
                const SizedBox(height: 20),
                if (_loading || feed == null)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 48),
                    child: Center(
                      child: CircularProgressIndicator(
                        color: AppColors.primary,
                      ),
                    ),
                  )
                else ...[
                  // 1. TODAY'S CAREGIVER-RECOMMENDED ACTIVITIES
                  _buildSectionHeader(
                    icon: LucideIcons.sparkles,
                    title: isSi
                        ? 'අද ඔබ වෙනුවෙන් තෝරාගත් ක්‍රියාකාරකම්'
                        : 'Activities Chosen for Your Day',
                    subtitle: feed.encouragement(isSinhala: isSi),
                  ),
                  const SizedBox(height: 12),
                  if (feed.todayActivities.isEmpty)
                    _buildFriendlyEmptyToday(isSi)
                  else
                    for (int i = 0; i < feed.todayActivities.length; i++) ...[
                      if (i > 0) const SizedBox(height: 14),
                      _buildElderScheduledCard(feed.todayActivities[i], isSi),
                    ],

                  // 2. COMPLETED ACTIVITIES SECTION
                  if (feed.completedHistory.isNotEmpty) ...[
                    const SizedBox(height: 28),
                    _buildSectionHeader(
                      icon: LucideIcons.circleCheck,
                      title: isSi
                          ? 'ඔබ සම්පූර්ණ කළ ක්‍රියාකාරකම්'
                          : 'Completed Activities',
                      subtitle: isSi
                          ? 'ඔබ සහභාගී වූ සතුටුදායක අවස්ථා'
                          : 'Moments of connection and joy you completed',
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: feed.completedHistory.map((item) {
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF0FDF4),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFFBBF7D0)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                LucideIcons.circleCheck,
                                color: Color(0xFF15803D),
                                size: 18,
                              ),
                              const SizedBox(width: 10),
                              Flexible(
                                child: Text(
                                  '${item.title(isSinhala: isSi)} (${item.scheduledDate})',
                                  style: const TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.navy,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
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

  Widget _buildHeroBanner(bool isSi, String userName) {
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFF4F0FF), Color(0xFFFAF8FF)],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.lilac, width: 1.3),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(21),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final bool wide = constraints.maxWidth >= 780;
            final textCol = Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => context.go('/dashboard/elder-home'),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: AppColors.primary,
                          side: const BorderSide(color: AppColors.lilac),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                        icon: const Icon(LucideIcons.arrowLeft, size: 16),
                        label: Text(
                          isSi ? 'මුල් පිටුවට' : 'Back to Home',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          isSi
                              ? 'CAREVORA • සුහද ක්‍රියාකාරකම්'
                              : 'CAREVORA • JOY & CONNECTION',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    isSi
                        ? 'ආයුබෝවන්${userName.trim().isNotEmpty ? ', $userName' : ''}! ඔබ කැමති ක්‍රියාකාරකමක් තෝරාගන්න'
                        : 'Brighten Your Day${userName.trim().isNotEmpty ? ', $userName' : ''}!',
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                      color: AppColors.navy,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    isSi
                        ? 'මිතුරන් සමඟ කතාබහ කිරීමට, පවුලේ අයට ඇමතුමක් ගැනීමට හෝ ඔබ කැමතිම විනෝදාංශයක නිරත වීමට නිදහසේ තෝරාගන්න.'
                        : 'Enjoy warm moments with friends, family, or your favourite peaceful hobbies — always at your own comfortable pace.',
                    style: const TextStyle(
                      fontSize: 15.5,
                      color: AppColors.body,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            );

            final imageBox = SizedBox(
              width: wide ? 340 : double.infinity,
              height: wide ? 210 : 180,
              child: Image.asset(
                'assets/images/emotional_wellness/hero_senior_wellness.jpg',
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                  color: AppColors.lavenderBg,
                  alignment: Alignment.center,
                  child: const Icon(
                    LucideIcons.heartHandshake,
                    size: 44,
                    color: AppColors.primary,
                  ),
                ),
              ),
            );

            if (wide) {
              return Row(
                children: [
                  Expanded(child: textCol),
                  imageBox,
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [textCol, imageBox],
            );
          },
        ),
      ),
    );
  }

  Widget _buildSectionHeader({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: AppColors.lavenderBg,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: AppColors.primary, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 19.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(fontSize: 14.5, color: AppColors.body),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFriendlyEmptyToday(bool isSi) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Text(
        isSi
            ? 'අද දවස සඳහා ඔබගේ භාරකරු විසින් තවම ක්‍රියාකාරකම් නිර්දේශ කර නොමැත — නිර්දේශ කළ විට ඒවා මෙහි දිස්වනු ඇත.'
            : 'No activities have been recommended for today yet — when your caregiver shares an activity for you, it will appear right here.',
        style: const TextStyle(
          fontSize: 15.5,
          fontWeight: FontWeight.w600,
          color: AppColors.body,
        ),
      ),
    );
  }

  Widget _buildElderScheduledCard(ElderScheduledActivityItem item, bool isSi) {
    final auth = ref.read(authProvider).state;
    final resId = _resolveResidentId();

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: item.isCompleted ? const Color(0xFFF4FBF6) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: item.isCompleted ? const Color(0xFF86EFAC) : AppColors.lilac,
          width: 1.5,
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final bool wide = constraints.maxWidth >= 740;

          final photo = ClipRRect(
            borderRadius: BorderRadius.circular(15),
            child: SizedBox(
              width: wide ? 170 : double.infinity,
              height: wide ? 132 : 165,
              child: item.imageAssetPath != null
                  ? Image.asset(
                      item.imageAssetPath!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => _photoFallback(item.iconKey),
                    )
                  : _photoFallback(item.iconKey),
            ),
          );

          final infoCol = Column(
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
                      color: AppColors.lavenderBg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${item.timeSlot.label(isSinhala: isSi)}${item.plannedTimeLabel != null ? ' • ${item.plannedTimeLabel}' : ''} • ${isSi ? 'මිනිත්තු ${item.plannedDurationMinutes}' : '${item.plannedDurationMinutes} min'}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primaryDeep,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: item.isCompleted
                          ? const Color(0xFFDCFCE7)
                          : (item.isDeclined
                                ? const Color(0xFFF1F5F9)
                                : AppColors.primarySoft),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      item.isCompleted
                          ? (isSi ? 'සම්පූර්ණයි ✓' : 'Completed ✓')
                          : (item.isDeclined
                                ? (isSi
                                      ? 'පසුවට කල් තැබුවා'
                                      : 'Declined for Now')
                                : (item.isInProgress
                                      ? (isSi
                                            ? 'දැන් සිදු වෙමින් පවතී'
                                            : 'In Progress')
                                      : (isSi
                                            ? 'ඔබ වෙනුවෙන් සූදානම්'
                                            : 'Ready for You'))),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: item.isCompleted
                            ? const Color(0xFF15803D)
                            : AppColors.navy,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                item.title(isSinhala: isSi),
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                item.description(isSinhala: isSi),
                style: const TextStyle(
                  fontSize: 15,
                  color: AppColors.body,
                  height: 1.4,
                ),
              ),
              if (item.elderFeedbackOption != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.lavenderBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${isSi ? 'ඔබගේ අදහස: ' : 'Your Feedback: '}${item.elderFeedbackOption!.label(isSinhala: isSi)}',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primaryDeep,
                    ),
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
            crossAxisAlignment: wide
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.stretch,
            children: [
              if (item.isAwaitingChoice) ...[
                FilledButton.icon(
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
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(195, 50),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(LucideIcons.thumbsUp, size: 18),
                  label: Text(
                    isSi ? 'ඔව්, මම කැමතියි' : "Yes, I'd Like This",
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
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
                    foregroundColor: AppColors.body,
                    minimumSize: const Size(195, 46),
                    side: const BorderSide(color: AppColors.border),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(LucideIcons.clock, size: 17),
                  label: Text(
                    isSi ? 'දැන් අවශ්‍ය නැත' : 'Not Right Now',
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ] else if (item.isDeclined) ...[
                OutlinedButton.icon(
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
                    foregroundColor: AppColors.primary,
                    minimumSize: const Size(195, 48),
                    side: const BorderSide(color: AppColors.lilac),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(LucideIcons.rotateCcw, size: 17),
                  label: Text(
                    isSi ? 'නැවත තෝරාගන්න' : 'Choose Again',
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ] else if (!item.isCompleted) ...[
                FilledButton.icon(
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
                        ? const Color(0xFF15803D)
                        : AppColors.primary,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(195, 52),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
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
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (isCallActivity) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () => _openWhatsAppContactPicker(isSi),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF15803D),
                      minimumSize: const Size(195, 46),
                      side: const BorderSide(color: Color(0xFF86EFAC)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(LucideIcons.phoneCall, size: 17),
                    label: Text(
                      isSi ? 'WhatsApp හරහා අමතන්න' : 'Call via WhatsApp',
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ] else if (item.inAppRoute != null &&
                    item.inAppRoute!.trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () => context.go(item.inAppRoute!),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primaryDeep,
                      minimumSize: const Size(195, 46),
                      side: const BorderSide(color: AppColors.lilac),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(LucideIcons.arrowRight, size: 17),
                    label: Text(
                      isSi ? 'ක්‍රියාකාරකම විවෘත කරන්න' : 'Open Activity',
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ] else ...[
                OutlinedButton.icon(
                  onPressed: () => _openFeedbackDialog(item, isSi),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primary,
                    minimumSize: const Size(195, 48),
                    side: const BorderSide(color: AppColors.lilac),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(LucideIcons.messageSquareHeart, size: 18),
                  label: Text(
                    item.elderFeedbackOption == null
                        ? (isSi ? 'අදහස සටහන් කරන්න' : 'Share How It Felt')
                        : (isSi ? 'අදහස වෙනස් කරන්න' : 'Update Feedback'),
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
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
                const SizedBox(width: 18),
                Expanded(child: infoCol),
                const SizedBox(width: 18),
                buttonsCol,
              ],
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              photo,
              const SizedBox(height: 14),
              infoCol,
              const SizedBox(height: 14),
              buttonsCol,
            ],
          );
        },
      ),
    );
  }

  Widget _photoFallback(String iconKey) {
    return Container(
      color: AppColors.lavenderBg,
      alignment: Alignment.center,
      child: Icon(_iconForKey(iconKey), size: 36, color: AppColors.primary),
    );
  }
}
