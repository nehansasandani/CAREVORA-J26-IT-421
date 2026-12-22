import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../../core/theme/app_colors.dart';

/// CAREVORA Premium Senior Emotional Wellness & Games Design System.
/// Warm ivory, soft sage, deep forest green, lavender, warm peach & deep navy.
class WellnessGamesPalette {
  WellnessGamesPalette._();

  // Core Brand & Editorial Surfaces (Exact CAREVORA Elder Home Palette)
  static const Color warmIvory = Color(0xFFF8F9FB);
  static const Color crispWhite = Color(0xFFFFFFFF);
  static const Color softSage = AppColors.lavenderBg;
  static const Color sageTint = AppColors.lavenderBg;
  static const Color deepForest = AppColors.primary;
  static const Color lavender = AppColors.lavenderBg;
  static const Color lavenderBorder = Color(0xFFE9E1FF);
  static const Color warmPeach = AppColors.lavenderBg;
  static const Color peachTint = Color(0xFFFAFAFC);

  // Typography & Brand Accents
  static const Color deepNavy = AppColors.navy; // #1A1445
  static const Color primary = AppColors.primary; // #6C3FC5
  static const Color primaryDeep = AppColors.primaryDeep;
  static const Color bodyText = AppColors.body;
  static const Color mutedText = AppColors.muted;
  static const Color hairline = Color(0xFFE2E8F0);
  static const Color warmGold = AppColors.primary;

  // Generated Editorial Photography Assets
  static const String heroAsset =
      'assets/images/emotional_wellness/emotional_games_hero.jpg';
  static const String calmBubblesAsset =
      'assets/images/emotional_wellness/game_calm_bubbles.jpg';
  static const String moodMatchAsset =
      'assets/images/emotional_wellness/game_mood_match.jpg';
  static const String lanternHarmonyAsset =
      'assets/images/emotional_wellness/game_lantern_harmony.jpg';
  static const String gratitudeGardenAsset =
      'assets/images/emotional_wellness/game_gratitude_garden.jpg';
  static const String wisdomProverbsAsset =
      'assets/images/emotional_wellness/game_wisdom_proverbs.jpg';
  static const String petFriendsAsset =
      'assets/images/emotional_wellness/game_pet_friends.jpg';

  static String assetForGameId(String id) {
    switch (id) {
      case 'calm_bubbles':
        return calmBubblesAsset;
      case 'mood_match':
        return moodMatchAsset;
      case 'lantern_harmony':
        return lanternHarmonyAsset;
      case 'gratitude_garden':
        return gratitudeGardenAsset;
      case 'wisdom_match':
        return wisdomProverbsAsset;
      case 'pet_friends_joy':
        return petFriendsAsset;
      default:
        return heroAsset;
    }
  }

  static const List<String> fontFallback = <String>[
    'Noto Sans Sinhala',
    'Iskoola Pota',
    'Nirmala UI',
    'sans-serif',
  ];

  static bool reduceMotion(BuildContext context) {
    return (MediaQuery.maybeDisableAnimationsOf(context) ?? false) ||
        WidgetsBinding.instance.runtimeType.toString().contains('Test');
  }
}

/// Gentle one-shot entrance animation (fade + 8px upward slide), reduced-motion safe.
class WellnessEntrance extends StatelessWidget {
  final Widget child;
  final Duration duration;

  const WellnessEntrance({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 280),
  });

  @override
  Widget build(BuildContext context) {
    if (WellnessGamesPalette.reduceMotion(context)) {
      return child;
    }
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, 8 * (1 - value)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

/// Subtle, reduced-motion-safe desktop hover elevation & lift wrapper.
class WellnessHoverCard extends StatefulWidget {
  final Widget child;
  final double borderRadius;

  const WellnessHoverCard({
    super.key,
    required this.child,
    this.borderRadius = 20,
  });

  @override
  State<WellnessHoverCard> createState() => _WellnessHoverCardState();
}

class _WellnessHoverCardState extends State<WellnessHoverCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final reduce = WellnessGamesPalette.reduceMotion(context);
    return MouseRegion(
      onEnter: reduce ? null : (_) => setState(() => _hovered = true),
      onExit: reduce ? null : (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: reduce ? Duration.zero : const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        transform: Matrix4.translationValues(0, _hovered ? -3.0 : 0.0, 0),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(widget.borderRadius),
          boxShadow: _hovered
              ? [
                  BoxShadow(
                    color: WellnessGamesPalette.primary.withValues(alpha: 0.12),
                    blurRadius: 20,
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

/// Clean, uncluttered Elder-Home-matched Hero Banner for EmotionalWellnessGamesPage.
class WellnessElderHomeHeroBanner extends StatelessWidget {
  final bool isSi;
  final String elderName;
  final String rankEmoji;
  final String rankTitle;
  final int? totalMarks;
  final VoidCallback? onBack;
  final VoidCallback onPlayNow;

  const WellnessElderHomeHeroBanner({
    super.key,
    required this.isSi,
    required this.elderName,
    required this.rankEmoji,
    required this.rankTitle,
    this.totalMarks,
    this.onBack,
    required this.onPlayNow,
  });

  @override
  Widget build(BuildContext context) {
    return WellnessEntrance(
      child: Container(
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: 196),
        decoration: BoxDecoration(
          color: WellnessGamesPalette.crispWhite,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: WellnessGamesPalette.hairline, width: 1.0),
          boxShadow: [
            BoxShadow(
              color: WellnessGamesPalette.deepNavy.withValues(alpha: 0.04),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(15),
          child: LayoutBuilder(
            builder: (context, heroBox) {
              final isCompact = heroBox.maxWidth < 740;

              final leftContent = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (onBack != null)
                        OutlinedButton.icon(
                          onPressed: onBack,
                          icon: const Icon(LucideIcons.arrowLeft, size: 14),
                          label: Text(
                            isSi
                                ? 'මානසික සුවතාවයට'
                                : 'Back to Emotional Wellness',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              fontFamilyFallback:
                                  WellnessGamesPalette.fontFallback,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: WellnessGamesPalette.primary,
                            backgroundColor: Colors.white.withValues(
                              alpha: 0.94,
                            ),
                            side: const BorderSide(
                              color: WellnessGamesPalette.lavenderBorder,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 6,
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: WellnessGamesPalette.lavender,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: WellnessGamesPalette.lavenderBorder,
                          ),
                        ),
                        child: Text(
                          isSi ? 'ආයුබෝවන්, $elderName' : 'Hello, $elderName',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: WellnessGamesPalette.primary,
                            letterSpacing: 0.2,
                            fontFamilyFallback:
                                WellnessGamesPalette.fontFallback,
                          ),
                        ),
                      ),
                      if (totalMarks != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.94),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: WellnessGamesPalette.lavenderBorder,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                LucideIcons.award,
                                size: 14,
                                color: WellnessGamesPalette.primary,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                isSi
                                    ? 'මුළු ලකුණු: $totalMarks'
                                    : 'Total Joy Points: $totalMarks',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: WellnessGamesPalette.primary,
                                  fontFamilyFallback:
                                      WellnessGamesPalette.fontFallback,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    isSi
                        ? 'අපි සතුටින් ක්‍රීඩා කරමු!'
                        : "Let's Enjoy Some Happy Moments!",
                    style: TextStyle(
                      fontSize: isCompact ? 24 : 30,
                      fontWeight: FontWeight.w800,
                      color: WellnessGamesPalette.deepNavy,
                      letterSpacing: -0.4,
                      height: 1.15,
                      fontFamilyFallback: WellnessGamesPalette.fontFallback,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Text(
                      isSi
                          ? 'ඔබ කැමති ක්‍රීඩාවක් තෝරාගෙන සතුටින් කාලය ගත කරන්න.'
                          : 'Choose a game, relax, and enjoy a little moment of joy.',
                      style: const TextStyle(
                        fontSize: 14.5,
                        color: WellnessGamesPalette.bodyText,
                        height: 1.5,
                        fontFamilyFallback: WellnessGamesPalette.fontFallback,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      ElevatedButton.icon(
                        onPressed: onPlayNow,
                        icon: const Icon(LucideIcons.playCircle, size: 18),
                        label: Text(
                          isSi ? 'ක්‍රීඩා බලමු' : 'Explore Games',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            fontFamilyFallback:
                                WellnessGamesPalette.fontFallback,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: WellnessGamesPalette.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 14,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          elevation: 0,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.95),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: WellnessGamesPalette.hairline,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              rankEmoji,
                              style: const TextStyle(fontSize: 15),
                            ),
                            const SizedBox(width: 7),
                            Flexible(
                              child: Text(
                                rankTitle,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: WellnessGamesPalette.deepNavy,
                                  fontFamilyFallback:
                                      WellnessGamesPalette.fontFallback,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              );

              if (isCompact) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AspectRatio(
                      aspectRatio: 16 / 9,
                      child: Image.asset(
                        WellnessGamesPalette.heroAsset,
                        fit: BoxFit.cover,
                        alignment: Alignment.centerRight,
                        errorBuilder: (_, _, _) => const ColoredBox(
                          color: WellnessGamesPalette.lavender,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: leftContent,
                    ),
                  ],
                );
              }

              return Stack(
                children: [
                  Positioned.fill(
                    child: Image.asset(
                      WellnessGamesPalette.heroAsset,
                      fit: BoxFit.cover,
                      alignment: Alignment.centerRight,
                      errorBuilder: (_, _, _) => const ColoredBox(
                        color: WellnessGamesPalette.lavender,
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
                            stops: const [0.0, 0.34, 0.50, 1.0],
                            colors: [
                              WellnessGamesPalette.crispWhite.withValues(
                                alpha: 0.72,
                              ),
                              WellnessGamesPalette.crispWhite.withValues(
                                alpha: 0.38,
                              ),
                              Colors.transparent,
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 28,
                      vertical: 22,
                    ),
                    child: FractionallySizedBox(
                      widthFactor: 0.56,
                      alignment: Alignment.centerLeft,
                      child: leftContent,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Unified editorial header banner used across all 6 individual game screens.
/// Gives every game a consistent CAREVORA visual language, clear back action,
/// gentle photography backdrop, and simple elder-friendly instruction strip.
class WellnessGameHeaderBanner extends StatelessWidget {
  final String title;
  final String subtitle;
  final String imageAsset;
  final String? badgeLabel;
  final Widget? trailingStat;
  final bool isSi;
  final VoidCallback onBack;

  const WellnessGameHeaderBanner({
    super.key,
    required this.title,
    required this.subtitle,
    required this.imageAsset,
    required this.isSi,
    required this.onBack,
    this.badgeLabel,
    this.trailingStat,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 196),
      decoration: BoxDecoration(
        color: WellnessGamesPalette.crispWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: WellnessGamesPalette.hairline, width: 1.0),
        boxShadow: [
          BoxShadow(
            color: WellnessGamesPalette.deepNavy.withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(15),
        child: Stack(
          children: [
            Positioned.fill(
              child: Image.asset(
                imageAsset,
                fit: BoxFit.cover,
                alignment: const Alignment(0.35, -0.35),
                errorBuilder: (_, _, _) =>
                    const ColoredBox(color: WellnessGamesPalette.lavender),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      stops: const [0.0, 0.30, 0.50, 1.0],
                      colors: [
                        WellnessGamesPalette.crispWhite.withValues(alpha: 0.82),
                        WellnessGamesPalette.crispWhite.withValues(alpha: 0.45),
                        Colors.transparent,
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        onPressed: onBack,
                        icon: const Icon(LucideIcons.arrowLeft, size: 17),
                        label: Text(
                          isSi ? 'ක්‍රීඩා උයනට ආපසු' : 'Back to Games',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            fontFamilyFallback:
                                WellnessGamesPalette.fontFallback,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: WellnessGamesPalette.deepNavy,
                          backgroundColor: WellnessGamesPalette.crispWhite
                              .withValues(alpha: 0.95),
                          side: const BorderSide(
                            color: WellnessGamesPalette.hairline,
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 11,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                      ),
                      if (badgeLabel != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: WellnessGamesPalette.softSage,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            badgeLabel!,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: WellnessGamesPalette.deepForest,
                              fontFamilyFallback:
                                  WellnessGamesPalette.fontFallback,
                            ),
                          ),
                        ),
                      ?trailingStat,
                    ],
                  ),
                  const SizedBox(height: 14),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: WellnessGamesPalette.deepNavy,
                            letterSpacing: -0.3,
                            height: 1.2,
                            fontFamilyFallback:
                                WellnessGamesPalette.fontFallback,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          subtitle,
                          style: const TextStyle(
                            fontSize: 14,
                            color: WellnessGamesPalette.bodyText,
                            height: 1.45,
                            fontFamilyFallback:
                                WellnessGamesPalette.fontFallback,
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
    );
  }
}
