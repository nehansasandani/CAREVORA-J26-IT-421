import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'reading_room_palette.dart';
import 'reading_sanctuary_controls.dart';

/// Distraction-free, senior-accessible Full Book Reader.
/// Supports comfortable Warm Ivory / Paper surfaces, smooth font-size
/// transitions, page-jump pills, keyboard Left/Right navigation, voice
/// reading, bookmarking, and continuation page loading.
class SanctuaryBookReader extends StatelessWidget {
  final ReadingCategoryVisual visual;
  final String bookId;
  final String title;
  final String author;
  final List<String> pages;
  final int currentPageIndex;
  final double readerFontSize;
  final bool isSaved;
  final bool isSpeakingThisBook;
  final bool isLoadingMorePages;
  final bool isSinhala;
  final ValueChanged<double> onFontSizeChanged;
  final VoidCallback onToggleBookmark;
  final VoidCallback onReadAloud;
  final VoidCallback onStopVoice;
  final ValueChanged<int> onSelectPage;
  final VoidCallback onPreviousPage;
  final VoidCallback onNextPage;
  final VoidCallback onFinishBook;
  final VoidCallback onLoadMorePages;
  final VoidCallback onReturnToLibrary;

  const SanctuaryBookReader({
    super.key,
    required this.visual,
    required this.bookId,
    required this.title,
    required this.author,
    required this.pages,
    required this.currentPageIndex,
    required this.readerFontSize,
    required this.isSaved,
    required this.isSpeakingThisBook,
    required this.isLoadingMorePages,
    required this.isSinhala,
    required this.onFontSizeChanged,
    required this.onToggleBookmark,
    required this.onReadAloud,
    required this.onStopVoice,
    required this.onSelectPage,
    required this.onPreviousPage,
    required this.onNextPage,
    required this.onFinishBook,
    required this.onLoadMorePages,
    required this.onReturnToLibrary,
  });

  @override
  Widget build(BuildContext context) {
    final safeTotal = pages.isEmpty ? 1 : pages.length;
    final clampedIndex = currentPageIndex.clamp(0, safeTotal - 1);
    final currentText = pages.isEmpty ? '' : pages[clampedIndex];
    final progress = (clampedIndex + 1) / safeTotal;
    final reduceMotion = ReadingTypography.reduceMotion(context);

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () {
          if (clampedIndex > 0) onPreviousPage();
        },
        const SingleActivator(LogicalKeyboardKey.arrowRight): () {
          if (clampedIndex < safeTotal - 1) onNextPage();
        },
      },
      child: Focus(
        autofocus: false,
        child: SanctuaryEntrance(
          child: Container(
            decoration: BoxDecoration(
              color: ReadingRoomPalette.paperSurface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: ReadingRoomPalette.hairline,
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: ReadingRoomPalette.navy.withValues(alpha: 0.05),
                  blurRadius: 20,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isCompact = constraints.maxWidth < 680;
                final horizontalPad = isCompact ? 18.0 : 32.0;

                return Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: horizontalPad,
                    vertical: isCompact ? 20 : 28,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Reader Header: Book Identity + Primary Controls
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 16,
                        runSpacing: 14,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 58,
                                height: 58,
                                child: SanctuaryPhotoFrame(
                                  assetPath: visual.assetPath,
                                  borderRadius: 12,
                                  fallbackColor: visual.softTint,
                                  fallbackIcon: visual.icon,
                                ),
                              ),
                              const SizedBox(width: 14),
                              ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: isCompact ? 230 : 480,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      title,
                                      style: ReadingTypography.sectionTitle(
                                        isSinhala: isSinhala,
                                        fontSize: isCompact ? 20 : 24,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      isSinhala
                                          ? '$author • පිටුව ${clampedIndex + 1} / $safeTotal'
                                          : '$author • Page ${clampedIndex + 1} of $safeTotal',
                                      style: ReadingTypography.label(
                                        isSinhala: isSinhala,
                                        fontSize: 14.5,
                                        color: ReadingRoomPalette.mutedText,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              SanctuaryActionButton(
                                label: isSpeakingThisBook
                                    ? (isSinhala ? 'නවතන්න' : 'Stop')
                                    : (isSinhala ? 'හඬින් අසන්න' : 'Read Aloud'),
                                variant: isSpeakingThisBook
                                    ? SanctuaryButtonVariant.danger
                                    : SanctuaryButtonVariant.primary,
                                minHeight: 48,
                                horizontalPadding: 18,
                                customLeading: SanctuaryAudioWave(
                                  isActive: isSpeakingThisBook,
                                  color: Colors.white,
                                  size: 17,
                                ),
                                onTap: isSpeakingThisBook
                                    ? onStopVoice
                                    : onReadAloud,
                              ),
                              SanctuaryActionButton(
                                icon: isSaved
                                    ? Icons.bookmark
                                    : Icons.bookmark_border,
                                label: isSaved
                                    ? (isSinhala ? 'සුරැකි' : 'Saved')
                                    : (isSinhala ? 'සුරකින්න' : 'Save'),
                                variant: isSaved
                                    ? SanctuaryButtonVariant.subtle
                                    : SanctuaryButtonVariant.secondary,
                                minHeight: 48,
                                horizontalPadding: 16,
                                onTap: onToggleBookmark,
                              ),
                            ],
                          ),
                        ],
                      ),

                      const SizedBox(height: 16),

                      // Animated Reading Progress Bar
                      Row(
                        children: [
                          Expanded(
                            child: TweenAnimationBuilder<double>(
                              tween: Tween(begin: 0.0, end: progress),
                              duration: reduceMotion
                                  ? Duration.zero
                                  : const Duration(milliseconds: 300),
                              curve: Curves.easeOutCubic,
                              builder: (context, value, _) {
                                return ClipRRect(
                                  borderRadius: BorderRadius.circular(99),
                                  child: LinearProgressIndicator(
                                    value: value,
                                    minHeight: 7,
                                    backgroundColor:
                                        ReadingRoomPalette.softCream,
                                    valueColor:
                                        const AlwaysStoppedAnimation<Color>(
                                      ReadingRoomPalette.primary,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          const SizedBox(width: 14),
                          Text(
                            '${(progress * 100).round()}%',
                            style: ReadingTypography.label(
                              isSinhala: isSinhala,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: ReadingRoomPalette.primaryDeep,
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 16),

                      // Page / Chapter Jump Strip + Inline Font Controls
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 12,
                        runSpacing: 10,
                        children: [
                          ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: isCompact
                                  ? constraints.maxWidth
                                  : constraints.maxWidth - 260,
                            ),
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: List.generate(safeTotal, (idx) {
                                  final active = idx == clampedIndex;
                                  return Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: Semantics(
                                      button: true,
                                      selected: active,
                                      label: isSinhala
                                          ? 'පිටුව ${idx + 1}'
                                          : 'Page ${idx + 1}',
                                      child: Material(
                                        color: Colors.transparent,
                                        child: InkWell(
                                          onTap: () => onSelectPage(idx),
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          child: AnimatedContainer(
                                            duration: reduceMotion
                                                ? Duration.zero
                                                : const Duration(
                                                    milliseconds: 180,
                                                  ),
                                            constraints: const BoxConstraints(
                                              minHeight: 44,
                                              minWidth: 74,
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 14,
                                              vertical: 10,
                                            ),
                                            decoration: BoxDecoration(
                                              color: active
                                                  ? ReadingRoomPalette.primary
                                                  : ReadingRoomPalette
                                                      .softCream,
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                              border: Border.all(
                                                color: active
                                                    ? ReadingRoomPalette
                                                        .primaryDeep
                                                    : ReadingRoomPalette
                                                        .hairline,
                                                width: active ? 1.5 : 1.0,
                                              ),
                                            ),
                                            alignment: Alignment.center,
                                            child: Text(
                                              isSinhala
                                                  ? 'පිටුව ${idx + 1}'
                                                  : 'Page ${idx + 1}',
                                              style: TextStyle(
                                                fontSize: 14,
                                                fontWeight: active
                                                    ? FontWeight.w800
                                                    : FontWeight.w600,
                                                color: active
                                                    ? Colors.white
                                                    : ReadingRoomPalette.navy,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                }),
                              ),
                            ),
                          ),
                          SanctuaryFontSizeBar(
                            currentSize: readerFontSize,
                            onSelectSize: onFontSizeChanged,
                            isSinhala: isSinhala,
                          ),
                        ],
                      ),

                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 20),
                        child: Divider(
                          height: 1,
                          color: ReadingRoomPalette.hairline,
                        ),
                      ),

                      // Distraction-Free Editorial Reading Canvas
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 820),
                          child: Container(
                            width: double.infinity,
                            padding: EdgeInsets.symmetric(
                              horizontal: isCompact ? 18 : 34,
                              vertical: isCompact ? 22 : 32,
                            ),
                            decoration: BoxDecoration(
                              color: ReadingRoomPalette.warmIvory,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: ReadingRoomPalette.hairline,
                                width: 1.0,
                              ),
                            ),
                            child: AnimatedSwitcher(
                              duration: reduceMotion
                                  ? Duration.zero
                                  : const Duration(milliseconds: 240),
                              transitionBuilder: (child, animation) =>
                                  FadeTransition(
                                opacity: animation,
                                child: child,
                              ),
                              child: AnimatedDefaultTextStyle(
                                key: ValueKey('${bookId}_$clampedIndex'),
                                duration: reduceMotion
                                    ? Duration.zero
                                    : const Duration(milliseconds: 180),
                                style: ReadingTypography.readingBody(
                                  isSinhala: isSinhala,
                                  fontSize: readerFontSize,
                                ),
                                child: SelectableText(currentText),
                              ),
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(height: 26),

                      // Large Accessible Footer Navigation Controls
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          SanctuaryActionButton(
                            icon: LucideIcons.arrowLeft,
                            label: isSinhala ? 'පෙර පිටුව' : 'Previous',
                            variant: SanctuaryButtonVariant.secondary,
                            minHeight: 50,
                            horizontalPadding: 20,
                            onTap: clampedIndex > 0 ? onPreviousPage : null,
                          ),
                          if (clampedIndex < safeTotal - 1)
                            SanctuaryActionButton(
                              label: isSinhala ? 'ඊළඟ පිටුව' : 'Next Page',
                              variant: SanctuaryButtonVariant.primary,
                              showArrow: true,
                              minHeight: 50,
                              horizontalPadding: 24,
                              onTap: onNextPage,
                            )
                          else
                            Wrap(
                              spacing: 12,
                              runSpacing: 12,
                              children: [
                                SanctuaryActionButton(
                                  icon: LucideIcons.checkCircle2,
                                  label: isSinhala
                                      ? 'පොත් රාක්කයට'
                                      : 'Back to Shelves',
                                  variant: SanctuaryButtonVariant.secondary,
                                  minHeight: 50,
                                  horizontalPadding: 20,
                                  onTap: onFinishBook,
                                ),
                                SanctuaryActionButton(
                                  label: isSinhala
                                      ? 'මෙම පොතේම ඊළඟ පිටු කියවන්න (පිටුව ${safeTotal + 1}...)'
                                      : 'Read Next Pages of This Book (Page ${safeTotal + 1}...)',
                                  variant: SanctuaryButtonVariant.primary,
                                  minHeight: 50,
                                  horizontalPadding: 22,
                                  showArrow: !isLoadingMorePages,
                                  customLeading: isLoadingMorePages
                                      ? const SizedBox(
                                          width: 17,
                                          height: 17,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2.2,
                                            color: Colors.white,
                                          ),
                                        )
                                      : const Icon(
                                          LucideIcons.bookPlus,
                                          size: 18,
                                          color: Colors.white,
                                        ),
                                  onTap: isLoadingMorePages
                                      ? null
                                      : onLoadMorePages,
                                ),
                              ],
                            ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
