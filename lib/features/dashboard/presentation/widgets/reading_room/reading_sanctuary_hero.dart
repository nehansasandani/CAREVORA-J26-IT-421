import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'reading_room_palette.dart';
import 'reading_sanctuary_controls.dart';

/// Modern full-bleed editorial Hero Section for CAREVORA — The Reading Sanctuary.
/// Uses a seamless horizontal dissolve from warm ivory into the sunlit library
/// photograph on desktop, and a clean edge-to-edge top photo on mobile/tablet.
class ReadingSanctuaryHero extends StatelessWidget {
  final bool isSinhala;
  final bool isBookOpen;
  final double readerFontSize;
  final bool isSpeaking;
  final VoidCallback onBack;
  final ValueChanged<double> onFontSizeChanged;
  final VoidCallback onStopVoice;

  const ReadingSanctuaryHero({
    super.key,
    required this.isSinhala,
    required this.isBookOpen,
    required this.readerFontSize,
    required this.isSpeaking,
    required this.onBack,
    required this.onFontSizeChanged,
    required this.onStopVoice,
  });

  @override
  Widget build(BuildContext context) {
    final backLabel = isBookOpen
        ? (isSinhala ? 'පොත් වෙත' : 'Library')
        : (isSinhala ? 'මුල් පිටුවට' : 'Home');

    const Color leftLavenderTop = ReadingRoomPalette.softLavender; // #EDE9FE
    const Color leftLavenderFade = Color(0xFFF4F0FF); // Soft CAREVORA lavender

    return SanctuaryEntrance(
      child: Container(
        decoration: BoxDecoration(
          color: leftLavenderFade,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE9E1FF), width: 1.0),
          boxShadow: [
            BoxShadow(
              color: ReadingRoomPalette.navy.withValues(alpha: 0.05),
              blurRadius: 22,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(15),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 860;
              final isCompact = constraints.maxWidth < 560;

              if (!isWide) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Edge-to-edge top editorial photograph
                    Stack(
                      children: [
                        const AspectRatio(
                          aspectRatio: 16 / 9,
                          child: SanctuaryPhotoFrame(
                            assetPath: ReadingRoomPalette.heroSanctuaryAsset,
                            borderRadius: 0,
                            fallbackColor: ReadingRoomPalette.softCream,
                            fallbackIcon: LucideIcons.bookOpen,
                          ),
                        ),
                        Positioned(
                          top: 14,
                          left: 14,
                          child: _buildBackPill(backLabel),
                        ),
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          height: 44,
                          child: IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    leftLavenderFade.withValues(alpha: 0.0),
                                    leftLavenderFade,
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        isCompact ? 18 : 26,
                        8,
                        isCompact ? 18 : 26,
                        isCompact ? 20 : 24,
                      ),
                      child: _buildEditorialContent(
                        isCompact: isCompact,
                        backLabel: backLabel,
                        showInlineBack: false,
                      ),
                    ),
                  ],
                );
              }

              // Desktop: Modern Seamless Full-Bleed Split-Fade Banner (matched to elder-home height)
              return ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 194),
                child: Stack(
                  children: [
                    // Right-aligned full-bleed photograph
                    Positioned.fill(
                      child: Row(
                        children: [
                          const Expanded(
                            flex: 42,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    leftLavenderTop,
                                    leftLavenderFade,
                                  ],
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 58,
                            child: Image.asset(
                              ReadingRoomPalette.heroSanctuaryAsset,
                              fit: BoxFit.cover,
                              alignment: const Alignment(0.15, -0.15),
                              errorBuilder: (_, _, _) => const ColoredBox(
                                color: leftLavenderFade,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Silky editorial left-to-transparent light-purple dissolve veil
                    Positioned.fill(
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.centerLeft,
                              end: Alignment.centerRight,
                              stops: const [0.0, 0.39, 0.56, 0.72, 1.0],
                              colors: [
                                leftLavenderTop,
                                leftLavenderFade,
                                leftLavenderFade.withValues(alpha: 0.80),
                                leftLavenderFade.withValues(alpha: 0.14),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),

                    // Foreground editorial typography & floating control dock
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 28,
                        vertical: 18,
                      ),
                      child: FractionallySizedBox(
                        widthFactor: 0.56,
                        alignment: Alignment.centerLeft,
                        child: _buildEditorialContent(
                          isCompact: false,
                          backLabel: backLabel,
                          showInlineBack: true,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildBackPill(String backLabel) {
    return Material(
      color: ReadingRoomPalette.crispWhite.withValues(alpha: 0.94),
      shape: const StadiumBorder(),
      elevation: 0,
      child: InkWell(
        onTap: onBack,
        customBorder: const StadiumBorder(),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: ReadingRoomPalette.hairline, width: 1.0),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                LucideIcons.arrowLeft,
                size: 15,
                color: ReadingRoomPalette.primary,
              ),
              const SizedBox(width: 7),
              Text(
                backLabel,
                style: ReadingTypography.label(
                  isSinhala: isSinhala,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: ReadingRoomPalette.navy,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEditorialContent({
    required bool isCompact,
    required String backLabel,
    required bool showInlineBack,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (showInlineBack) _buildBackPill(backLabel),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(
                    color: ReadingRoomPalette.primary,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  isSinhala ? 'කියවීම් මැදිරිය' : 'THE READING SANCTUARY',
                  style: ReadingTypography.label(
                    isSinhala: isSinhala,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: ReadingRoomPalette.primaryDeep,
                  ).copyWith(letterSpacing: isSinhala ? 0.0 : 1.1),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          isSinhala
              ? 'ඔබේ සොඳුරු කියවීම් ලෝකයට සාදරයෙන් පිළිගනිමු'
              : 'Welcome to Your Reading Sanctuary',
          style: ReadingTypography.display(
            isSinhala: isSinhala,
            fontSize: isCompact ? 21 : 25,
          ),
        ),
        const SizedBox(height: 5),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Text(
            isSinhala
                ? 'සුන්දර කතාන්දර, කාලානුරූපී ප්‍රඥාව සහ සිත සනසන කියවීම් අත්දැකීම් නිදහසේ විඳගන්න.'
                : 'Discover beautiful stories, timeless wisdom and moments of peaceful reading.',
            style: ReadingTypography.body(
              isSinhala: isSinhala,
              fontSize: 14,
              color: ReadingRoomPalette.mutedText,
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
              decoration: BoxDecoration(
                color: ReadingRoomPalette.crispWhite.withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: ReadingRoomPalette.hairline,
                  width: 1.0,
                ),
                boxShadow: [
                  BoxShadow(
                    color: ReadingRoomPalette.navy.withValues(alpha: 0.04),
                    blurRadius: 10,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    LucideIcons.type,
                    size: 14,
                    color: ReadingRoomPalette.primary,
                  ),
                  const SizedBox(width: 7),
                  Text(
                    isSinhala ? 'අකුරු:' : 'Text Size',
                    style: ReadingTypography.label(
                      isSinhala: isSinhala,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: ReadingRoomPalette.mutedText,
                    ),
                  ),
                  const SizedBox(width: 10),
                  SanctuaryFontSizeBar(
                    currentSize: readerFontSize,
                    onSelectSize: onFontSizeChanged,
                    isSinhala: isSinhala,
                  ),
                ],
              ),
            ),
            if (isSpeaking)
              SanctuaryActionButton(
                label: isSinhala ? 'හඬ නවතන්න' : 'Stop Voice',
                variant: SanctuaryButtonVariant.danger,
                minHeight: 44,
                horizontalPadding: 16,
                customLeading: const SanctuaryAudioWave(
                  isActive: true,
                  color: Colors.white,
                  size: 16,
                ),
                onTap: onStopVoice,
              ),
          ],
        ),
      ],
    );
  }
}
