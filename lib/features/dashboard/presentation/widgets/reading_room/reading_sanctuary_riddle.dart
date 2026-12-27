import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'reading_room_palette.dart';
import 'reading_sanctuary_controls.dart';

/// Dedicated Riddle Corner sanctuary view featuring the calm sunlit reading
/// environment photograph, large accessible typography, voice reading, and
/// smooth animated answer reveal.
class SanctuaryRiddleCornerView extends StatelessWidget {
  final bool isSinhala;
  final double readerFontSize;
  final bool showAnswer;
  final bool isReadingRiddle;
  final VoidCallback onToggleAnswer;
  final VoidCallback onListenRiddle;
  final VoidCallback onStopVoice;

  const SanctuaryRiddleCornerView({
    super.key,
    required this.isSinhala,
    required this.readerFontSize,
    required this.showAnswer,
    required this.isReadingRiddle,
    required this.onToggleAnswer,
    required this.onListenRiddle,
    required this.onStopVoice,
  });

  @override
  Widget build(BuildContext context) {
    final reduceMotion = ReadingTypography.reduceMotion(context);

    final riddleQuestion = isSinhala
        ? '“පාද නැතත් ඇවිදියි, කට නැතත් කතා කරයි — ඔබට ලෝකයේ විස්තර කියා දෙයි. මම කවුද?”'
        : '"I have pages instead of wings, yet carry stories across the world. What am I?"';

    final riddleAnswer =
        isSinhala ? 'පිළිතුර: පුවත්පත හෝ පොත' : 'Answer: A Book or Newspaper';

    final riddleHint = isSinhala
        ? 'උදෑසන තේ කෝප්පය සමඟ අපි හැමදාම රසවිඳින දැනුමේ මිතුරා.'
        : 'A timeless morning companion enjoyed alongside a warm cup of tea.';

    return SanctuaryEntrance(
      child: Container(
        decoration: BoxDecoration(
          color: ReadingRoomPalette.paperSurface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: ReadingRoomPalette.hairline, width: 1.2),
          boxShadow: [
            BoxShadow(
              color: ReadingRoomPalette.navy.withValues(alpha: 0.04),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 860;
            final isCompact = constraints.maxWidth < 560;

            final visualPanel = Padding(
              padding: EdgeInsets.fromLTRB(
                isCompact ? 16 : 24,
                isCompact ? 16 : 24,
                isWide ? 10 : (isCompact ? 16 : 24),
                isWide ? 24 : 0,
              ),
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: ReadingRoomPalette.softCream,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: ReadingRoomPalette.hairline),
                ),
                child: const AspectRatio(
                  aspectRatio: 16 / 10,
                  child: SanctuaryPhotoFrame(
                    assetPath: ReadingRoomPalette.readingEnvironmentAsset,
                    borderRadius: 13,
                    fallbackColor: ReadingRoomPalette.softCream,
                    fallbackIcon: LucideIcons.lightbulb,
                  ),
                ),
              ),
            );

            final contentPanel = Padding(
              padding: EdgeInsets.fromLTRB(
                isWide ? 18 : (isCompact ? 18 : 26),
                isCompact ? 18 : 28,
                isCompact ? 18 : 28,
                isCompact ? 20 : 28,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: ReadingRoomPalette.softLavender,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          LucideIcons.lightbulb,
                          size: 16,
                          color: ReadingRoomPalette.primaryDeep,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          isSinhala
                              ? 'දවසේ සිතුවිලි තේරවිල්ල'
                              : 'DAILY RIDDLE CORNER',
                          style: ReadingTypography.label(
                            isSinhala: isSinhala,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: ReadingRoomPalette.primaryDeep,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    isSinhala
                        ? 'මනසට ප්‍රබෝධයක් ගෙනෙන තේරවිල්ල'
                        : 'A Gentle Riddle for a Bright Mind',
                    style: ReadingTypography.sectionTitle(
                      isSinhala: isSinhala,
                      fontSize: isCompact ? 18 : 20,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: ReadingRoomPalette.warmIvory,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: ReadingRoomPalette.hairline),
                    ),
                    child: Text(
                      riddleQuestion,
                      style: ReadingTypography.readingBody(
                        isSinhala: isSinhala,
                        fontSize: (readerFontSize - 0.5).clamp(15.0, 20.0),
                        color: ReadingRoomPalette.navy,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 3),
                        child: Icon(
                          LucideIcons.info,
                          size: 15,
                          color: ReadingRoomPalette.mutedText,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          riddleHint,
                          style: ReadingTypography.body(
                            isSinhala: isSinhala,
                            fontSize: 13.5,
                            color: ReadingRoomPalette.mutedText,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  AnimatedSwitcher(
                    duration: reduceMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 240),
                    child: showAnswer
                        ? Container(
                            key: const ValueKey('riddle_answer_visible'),
                            width: double.infinity,
                            margin: const EdgeInsets.only(bottom: 18),
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: ReadingRoomPalette.sageTint,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: ReadingRoomPalette.sageGreen,
                                width: 1.3,
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  LucideIcons.checkCircle2,
                                  size: 22,
                                  color: ReadingRoomPalette.sageDark,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    riddleAnswer,
                                    style: ReadingTypography.cardTitle(
                                      isSinhala: isSinhala,
                                      fontSize: 18,
                                      color: ReadingRoomPalette.sageDark,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          )
                        : const SizedBox.shrink(
                            key: ValueKey('riddle_answer_hidden'),
                          ),
                  ),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      SanctuaryActionButton(
                        icon: showAnswer ? LucideIcons.eyeOff : LucideIcons.eye,
                        label: showAnswer
                            ? (isSinhala ? 'සඟවන්න' : 'Hide')
                            : (isSinhala ? 'පිළිතුර බලන්න' : 'Show Answer'),
                        variant: SanctuaryButtonVariant.primary,
                        minHeight: 50,
                        horizontalPadding: 22,
                        onTap: onToggleAnswer,
                      ),
                      SanctuaryActionButton(
                        label: isReadingRiddle
                            ? (isSinhala ? 'නවතන්න' : 'Stop')
                            : (isSinhala ? 'හඬින් අසන්න' : 'Read Aloud'),
                        variant: isReadingRiddle
                            ? SanctuaryButtonVariant.danger
                            : SanctuaryButtonVariant.secondary,
                        minHeight: 50,
                        horizontalPadding: 20,
                        customLeading: SanctuaryAudioWave(
                          isActive: isReadingRiddle,
                          color: isReadingRiddle
                              ? Colors.white
                              : ReadingRoomPalette.primary,
                          size: 17,
                        ),
                        onTap: isReadingRiddle ? onStopVoice : onListenRiddle,
                      ),
                    ],
                  ),
                ],
              ),
            );

            if (isWide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(flex: 5, child: visualPanel),
                  Expanded(flex: 6, child: contentPanel),
                ],
              );
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                visualPanel,
                contentPanel,
              ],
            );
          },
        ),
      ),
    );
  }
}
