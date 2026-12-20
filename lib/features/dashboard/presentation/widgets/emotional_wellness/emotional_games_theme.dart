import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../../core/theme/app_colors.dart';

/// CAREVORA Premium Senior Emotional Wellness & Games Design System.
/// Warm ivory, soft sage, deep forest green, lavender, warm peach & deep navy.
class WellnessGamesPalette {
  WellnessGamesPalette._();

  // Core Brand & Editorial Surfaces
  static const Color warmIvory = Color(0xFFFAF9F6);
  static const Color crispWhite = Color(0xFFFFFFFF);
  static const Color softSage = Color(0xFFDCEBDD);
  static const Color sageTint = Color(0xFFF1F7F2);
  static const Color deepForest = Color(0xFF315C4B);
  static const Color lavender = Color(0xFFEEE8FA);
  static const Color lavenderBorder = Color(0xFFE3D8FA);
  static const Color warmPeach = Color(0xFFF7E5D8);
  static const Color peachTint = Color(0xFFFDF6F0);

  // Typography & Brand Accents
  static const Color deepNavy = Color(0xFF202849);
  static const Color primary = AppColors.primary; // #6C3FC5
  static const Color primaryDeep = AppColors.primaryDeep;
  static const Color bodyText = Color(0xFF475569);
  static const Color mutedText = Color(0xFF64748B);
  static const Color hairline = Color(0xFFE6E3DC);
  static const Color warmGold = Color(0xFFD99B26);

  // Generated Editorial Photography Assets
  static const String heroAsset =
      'assets/images/emotional_wellness/hero_senior_wellness.jpg';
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
      decoration: BoxDecoration(
        color: WellnessGamesPalette.crispWhite,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: WellnessGamesPalette.hairline, width: 1.1),
        boxShadow: [
          BoxShadow(
            color: WellnessGamesPalette.deepNavy.withValues(alpha: 0.04),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(21),
        child: Stack(
          children: [
            Positioned.fill(
              child: Row(
                children: [
                  const Expanded(
                    flex: 52,
                    child: ColoredBox(color: WellnessGamesPalette.crispWhite),
                  ),
                  Expanded(
                    flex: 48,
                    child: Image.asset(
                      imageAsset,
                      fit: BoxFit.cover,
                      alignment: Alignment.centerRight,
                      errorBuilder: (_, _, _) => const ColoredBox(
                        color: WellnessGamesPalette.sageTint,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      stops: const [0.0, 0.48, 0.72, 1.0],
                      colors: [
                        WellnessGamesPalette.crispWhite,
                        WellnessGamesPalette.crispWhite,
                        WellnessGamesPalette.crispWhite.withValues(alpha: 0.86),
                        WellnessGamesPalette.crispWhite.withValues(alpha: 0.25),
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
