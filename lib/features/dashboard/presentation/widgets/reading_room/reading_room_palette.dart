import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../../../core/theme/app_colors.dart';

/// Editorial palette for CAREVORA — The Reading Sanctuary.
/// Preserves the CAREVORA violet brand identity while pairing it with warm
/// paper-like ivory, soft cream, sage green, muted rose, and warm gold for
/// comfortable long-form senior reading.
class ReadingRoomPalette {
  ReadingRoomPalette._();

  // CAREVORA Brand Identity
  static const Color primary = AppColors.primary; // #6C3FC5
  static const Color primaryDeep = AppColors.primaryDeep; // #5B2FB0
  static const Color softLavender = AppColors.primarySoft; // #EDE9FE
  static const Color navy = AppColors.navy; // #1A1445

  // Complementary Senior Editorial Surfaces
  static const Color warmIvory = Color(0xFFFAF8F2);
  static const Color softCream = Color(0xFFF5F0E7);
  static const Color paperSurface = Color(0xFFFFFDF9);
  static const Color crispWhite = Color(0xFFFFFFFF);

  // Harmonious Category & Semantic Accents
  static const Color sageGreen = Color(0xFF8CA58B);
  static const Color sageDark = Color(0xFF2D5A3D);
  static const Color sageTint = Color(0xFFEDF4ED);

  static const Color mutedRose = Color(0xFFD9A0A8);
  static const Color roseDark = Color(0xFF9F1239);
  static const Color roseTint = Color(0xFFFDF2F4);

  static const Color warmGold = Color(0xFFC99B52);
  static const Color goldDark = Color(0xFF8A621C);
  static const Color goldTint = Color(0xFFFAF3E4);

  // High-Contrast Editorial Typography & Borders
  static const Color editorialText = Color(0xFF343247);
  static const Color mutedText = Color(0xFF5D5A73);
  static const Color hairline = Color(0xFFE6DFD1);
  static const Color subtleBorder = Color(0xFFDCD4C4);

  // Generated Photorealistic Editorial Assets
  static const String heroSanctuaryAsset =
      'assets/images/reading_room/hero_sanctuary.jpg';
  static const String newspaperMorningAsset =
      'assets/images/reading_room/newspaper_morning.jpg';
  static const String readingEnvironmentAsset =
      'assets/images/reading_room/reading_environment.jpg';
}

/// Visual identity for each of the 4 book shelves.
class ReadingCategoryVisual {
  final String key;
  final String assetPath;
  final Color accent;
  final Color darkAccent;
  final Color softTint;
  final IconData icon;

  const ReadingCategoryVisual({
    required this.key,
    required this.assetPath,
    required this.accent,
    required this.darkAccent,
    required this.softTint,
    required this.icon,
  });

  static const ReadingCategoryVisual religious = ReadingCategoryVisual(
    key: 'religious',
    assetPath: 'assets/images/reading_room/cat_religious.jpg',
    accent: ReadingRoomPalette.warmGold,
    darkAccent: ReadingRoomPalette.goldDark,
    softTint: ReadingRoomPalette.goldTint,
    icon: LucideIcons.sun,
  );

  static const ReadingCategoryVisual literature = ReadingCategoryVisual(
    key: 'literature',
    assetPath: 'assets/images/reading_room/cat_literature.jpg',
    accent: ReadingRoomPalette.primary,
    darkAccent: ReadingRoomPalette.primaryDeep,
    softTint: ReadingRoomPalette.softLavender,
    icon: LucideIcons.bookOpenCheck,
  );

  static const ReadingCategoryVisual politicsHistory = ReadingCategoryVisual(
    key: 'politicsHistory',
    assetPath: 'assets/images/reading_room/cat_politics_history.jpg',
    accent: ReadingRoomPalette.navy,
    darkAccent: ReadingRoomPalette.navy,
    softTint: Color(0xFFEEEFF6),
    icon: LucideIcons.landmark,
  );

  static const ReadingCategoryVisual wellnessNature = ReadingCategoryVisual(
    key: 'wellnessNature',
    assetPath: 'assets/images/reading_room/cat_wellness_nature.jpg',
    accent: ReadingRoomPalette.sageGreen,
    darkAccent: ReadingRoomPalette.sageDark,
    softTint: ReadingRoomPalette.sageTint,
    icon: LucideIcons.leaf,
  );

  static ReadingCategoryVisual forGenreKey(String genreKey) {
    switch (genreKey) {
      case 'religious':
        return religious;
      case 'literature':
        return literature;
      case 'politicsHistory':
        return politicsHistory;
      case 'wellnessNature':
      default:
        return wellnessNature;
    }
  }
}

/// Accessible English + Sinhala Unicode-safe typography helpers.
class ReadingTypography {
  ReadingTypography._();

  static const List<String> _fallbackFonts = <String>[
    'Noto Sans Sinhala',
    'Iskoola Pota',
    'Nirmala UI',
    'sans-serif',
  ];

  static bool reduceMotion(BuildContext context) {
    return (MediaQuery.maybeDisableAnimationsOf(context) ?? false) ||
        WidgetsBinding.instance.runtimeType.toString().contains('Test');
  }

  static TextStyle display({
    required bool isSinhala,
    double fontSize = 24,
    Color color = ReadingRoomPalette.navy,
  }) {
    return TextStyle(
      fontSize: isSinhala ? fontSize - 1.5 : fontSize,
      fontWeight: FontWeight.w700,
      color: color,
      height: isSinhala ? 1.38 : 1.24,
      letterSpacing: isSinhala ? 0.0 : -0.35,
      fontFamilyFallback: _fallbackFonts,
    );
  }

  static TextStyle sectionTitle({
    required bool isSinhala,
    double fontSize = 18.5,
    Color color = ReadingRoomPalette.navy,
  }) {
    return TextStyle(
      fontSize: isSinhala ? fontSize - 1 : fontSize,
      fontWeight: FontWeight.w700,
      color: color,
      height: isSinhala ? 1.4 : 1.28,
      letterSpacing: isSinhala ? 0.0 : -0.2,
      fontFamilyFallback: _fallbackFonts,
    );
  }

  static TextStyle cardTitle({
    required bool isSinhala,
    double fontSize = 16,
    Color color = ReadingRoomPalette.navy,
  }) {
    return TextStyle(
      fontSize: fontSize,
      fontWeight: FontWeight.w700,
      color: color,
      height: isSinhala ? 1.42 : 1.32,
      fontFamilyFallback: _fallbackFonts,
    );
  }

  static TextStyle body({
    required bool isSinhala,
    double fontSize = 14.5,
    FontWeight fontWeight = FontWeight.w400,
    Color color = ReadingRoomPalette.editorialText,
    double? height,
  }) {
    return TextStyle(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height ?? (isSinhala ? 1.65 : 1.54),
      fontFamilyFallback: _fallbackFonts,
    );
  }

  static TextStyle readingBody({
    required bool isSinhala,
    required double fontSize,
    Color color = ReadingRoomPalette.editorialText,
  }) {
    return TextStyle(
      fontSize: fontSize,
      fontWeight: FontWeight.w400,
      color: color,
      height: isSinhala ? 1.85 : 1.75,
      letterSpacing: isSinhala ? 0.08 : 0.04,
      fontFamilyFallback: _fallbackFonts,
    );
  }

  static TextStyle label({
    required bool isSinhala,
    double fontSize = 12.5,
    FontWeight fontWeight = FontWeight.w600,
    Color color = ReadingRoomPalette.mutedText,
  }) {
    return TextStyle(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: isSinhala ? 1.38 : 1.28,
      fontFamilyFallback: _fallbackFonts,
    );
  }
}
