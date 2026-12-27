import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'reading_room_palette.dart';
import 'reading_sanctuary_controls.dart';

/// Immutable display model for an editorial newspaper article.
class SanctuaryNewsItem {
  final String id;
  final String section;
  final String headline;
  final String body;
  final IconData icon;

  const SanctuaryNewsItem({
    required this.id,
    required this.section,
    required this.headline,
    required this.body,
    required this.icon,
  });
}

/// Editorial Morning Newspaper experience with:
/// - Classic broadsheet masthead & morning photography
/// - Featured Lead Story with voice reading
/// - Individual focused article reader view
/// - Live refresh preservation & compact Morning Paper Riddle footer
class SanctuaryNewspaperView extends StatefulWidget {
  final bool isSinhala;
  final String dateText;
  final double readerFontSize;
  final bool isLoadingFreshNews;
  final String? readingArticleId;
  final String leadHeadline;
  final String leadBody;
  final List<SanctuaryNewsItem> articles;
  final bool showRiddleAnswer;
  final VoidCallback onRefreshLiveNews;
  final VoidCallback onListenLeadStory;
  final ValueChanged<SanctuaryNewsItem> onListenArticle;
  final VoidCallback onStopVoice;
  final VoidCallback onToggleRiddleAnswer;
  final VoidCallback onOpenRiddleCorner;

  const SanctuaryNewspaperView({
    super.key,
    required this.isSinhala,
    required this.dateText,
    required this.readerFontSize,
    required this.isLoadingFreshNews,
    required this.readingArticleId,
    required this.leadHeadline,
    required this.leadBody,
    required this.articles,
    required this.showRiddleAnswer,
    required this.onRefreshLiveNews,
    required this.onListenLeadStory,
    required this.onListenArticle,
    required this.onStopVoice,
    required this.onToggleRiddleAnswer,
    required this.onOpenRiddleCorner,
  });

  @override
  State<SanctuaryNewspaperView> createState() => _SanctuaryNewspaperViewState();
}

class _SanctuaryNewspaperViewState extends State<SanctuaryNewspaperView> {
  SanctuaryNewsItem? _focusedArticle;

  @override
  Widget build(BuildContext context) {
    if (_focusedArticle != null) {
      // Resolve updated localized article if language changed while reading.
      final activeArticle = widget.articles.firstWhere(
        (a) => a.id == _focusedArticle!.id,
        orElse: () => _focusedArticle!,
      );
      return _buildFocusedArticleReader(activeArticle);
    }

    final isSi = widget.isSinhala;
    final isReadingLead = widget.readingArticleId == 'lead';

    return SanctuaryEntrance(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Broadsheet Masthead + Lead Story
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: ReadingRoomPalette.paperSurface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: ReadingRoomPalette.hairline,
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: ReadingRoomPalette.navy.withValues(alpha: 0.04),
                  blurRadius: 16,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 10,
                  children: [
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        _metaPill(
                          icon: LucideIcons.calendar,
                          label: widget.dateText,
                          bg: ReadingRoomPalette.softCream,
                          fg: ReadingRoomPalette.navy,
                        ),
                        _metaPill(
                          icon: LucideIcons.sun,
                          label: isSi
                              ? 'ප්‍රසන්න උදෑසනක් • 27°C'
                              : 'Pleasant Morning • 27°C',
                          bg: ReadingRoomPalette.goldTint,
                          fg: ReadingRoomPalette.goldDark,
                        ),
                      ],
                    ),
                    SanctuaryActionButton(
                      label: isSi
                          ? 'අද නවතම විශේෂාංග පුවත් ගෙන්වන්න'
                          : "Refresh Today's Live Edition",
                      variant: SanctuaryButtonVariant.secondary,
                      minHeight: 46,
                      horizontalPadding: 16,
                      customLeading: widget.isLoadingFreshNews
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: ReadingRoomPalette.primary,
                              ),
                            )
                          : const Icon(
                              LucideIcons.refreshCw,
                              size: 16,
                              color: ReadingRoomPalette.primary,
                            ),
                      onTap: widget.isLoadingFreshNews
                          ? null
                          : widget.onRefreshLiveNews,
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                const Divider(
                  height: 1,
                  thickness: 2,
                  color: ReadingRoomPalette.navy,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Text(
                    isSi
                        ? 'සුවබර දවස • දිනපතා පුවත්පත'
                        : 'CAREVORA DAILY • MORNING GAZETTE',
                    textAlign: TextAlign.center,
                    style: ReadingTypography.display(
                      isSinhala: isSi,
                      fontSize: 26,
                    ),
                  ),
                ),
                const Divider(
                  height: 1,
                  thickness: 1,
                  color: ReadingRoomPalette.hairline,
                ),
                const SizedBox(height: 20),

                // Lead Story + Generated Morning Newspaper Photography
                LayoutBuilder(
                  builder: (context, constraints) {
                    final isWide = constraints.maxWidth >= 820;

                    final photo = Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: ReadingRoomPalette.softCream,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: ReadingRoomPalette.hairline),
                      ),
                      child: const AspectRatio(
                        aspectRatio: 16 / 10,
                        child: SanctuaryPhotoFrame(
                          assetPath: ReadingRoomPalette.newspaperMorningAsset,
                          borderRadius: 12,
                          fallbackColor: ReadingRoomPalette.softCream,
                          fallbackIcon: LucideIcons.newspaper,
                        ),
                      ),
                    );

                    final storyColumn = Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 12,
                          runSpacing: 10,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: ReadingRoomPalette.softLavender,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                isSi ? 'ප්‍රධාන පුවත' : 'LEAD STORY',
                                style: ReadingTypography.label(
                                  isSinhala: isSi,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: ReadingRoomPalette.primaryDeep,
                                ),
                              ),
                            ),
                            SanctuaryActionButton(
                              label: isReadingLead
                                  ? (isSi ? 'නවතන්න' : 'Stop')
                                  : (isSi ? 'පුවත අසන්න' : 'Listen'),
                              variant: isReadingLead
                                  ? SanctuaryButtonVariant.danger
                                  : SanctuaryButtonVariant.primary,
                              minHeight: 44,
                              horizontalPadding: 16,
                              customLeading: SanctuaryAudioWave(
                                isActive: isReadingLead,
                                color: Colors.white,
                                size: 16,
                              ),
                              onTap: isReadingLead
                                  ? widget.onStopVoice
                                  : widget.onListenLeadStory,
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Text(
                          widget.leadHeadline,
                          style: ReadingTypography.sectionTitle(
                            isSinhala: isSi,
                            fontSize: widget.readerFontSize + 3,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          widget.leadBody,
                          style: ReadingTypography.readingBody(
                            isSinhala: isSi,
                            fontSize: widget.readerFontSize - 1,
                          ),
                        ),
                      ],
                    );

                    if (isWide) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 5, child: photo),
                          const SizedBox(width: 24),
                          Expanded(flex: 6, child: storyColumn),
                        ],
                      );
                    }

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        photo,
                        const SizedBox(height: 18),
                        storyColumn,
                      ],
                    );
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // Individual Article Columns Grid
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 1020
                  ? 3
                  : (constraints.maxWidth >= 640 ? 2 : 1);
              const spacing = 16.0;
              final cardWidth =
                  (constraints.maxWidth - spacing * (cols - 1)) / cols;
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: widget.articles
                    .map(
                      (article) => SizedBox(
                        width: cardWidth,
                        child: _buildArticleCard(article),
                      ),
                    )
                    .toList(),
              );
            },
          ),

          const SizedBox(height: 20),

          // Compact Morning Paper Riddle Strip (Synced with Riddle Corner)
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: ReadingRoomPalette.paperSurface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: ReadingRoomPalette.hairline,
                width: 1.2,
              ),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isCompact = constraints.maxWidth < 700;

                final riddleInfo = Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: ReadingRoomPalette.softLavender,
                        borderRadius: BorderRadius.circular(13),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        LucideIcons.lightbulb,
                        size: 22,
                        color: ReadingRoomPalette.primaryDeep,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isSi
                                ? 'අද දවසේ පත්තරේ තේරවිල්ල'
                                : 'Morning Paper Riddle',
                            style: ReadingTypography.cardTitle(
                              isSinhala: isSi,
                              fontSize: 18,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            isSi
                                ? '“පාද නැතත් ඇවිදියි, කට නැතත් කතා කරයි — ඔබට ලෝකයේ විස්තර කියා දෙයි. මම කවුද?”'
                                : '"I have pages instead of wings, yet carry stories across the world. What am I?"',
                            style: ReadingTypography.body(
                              isSinhala: isSi,
                              fontSize: 17,
                            ),
                          ),
                          AnimatedSwitcher(
                            duration: ReadingTypography.reduceMotion(context)
                                ? Duration.zero
                                : const Duration(milliseconds: 220),
                            child: widget.showRiddleAnswer
                                ? Padding(
                                    key: const ValueKey('paper_riddle_answer'),
                                    padding: const EdgeInsets.only(top: 12),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 9,
                                      ),
                                      decoration: BoxDecoration(
                                        color: ReadingRoomPalette.sageTint,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: ReadingRoomPalette.sageGreen,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            LucideIcons.checkCircle2,
                                            size: 17,
                                            color: ReadingRoomPalette.sageDark,
                                          ),
                                          const SizedBox(width: 8),
                                          Flexible(
                                            child: Text(
                                              isSi
                                                  ? 'පිළිතුර: පුවත්පත / පොත'
                                                  : 'Answer: A Book or Newspaper',
                                              style: ReadingTypography.label(
                                                isSinhala: isSi,
                                                fontSize: 15.5,
                                                fontWeight: FontWeight.w700,
                                                color:
                                                    ReadingRoomPalette.sageDark,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  )
                                : const SizedBox.shrink(
                                    key: ValueKey('paper_riddle_hidden'),
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );

                final actions = Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    SanctuaryActionButton(
                      icon: widget.showRiddleAnswer
                          ? LucideIcons.eyeOff
                          : LucideIcons.eye,
                      label: widget.showRiddleAnswer
                          ? (isSi ? 'සඟවන්න' : 'Hide')
                          : (isSi ? 'පිළිතුර බලන්න' : 'Show Answer'),
                      variant: SanctuaryButtonVariant.primary,
                      minHeight: 48,
                      horizontalPadding: 18,
                      onTap: widget.onToggleRiddleAnswer,
                    ),
                    SanctuaryActionButton(
                      label: isSi ? 'තේරවිලි මැදිරියට' : 'Open Riddle Corner',
                      variant: SanctuaryButtonVariant.secondary,
                      showArrow: true,
                      minHeight: 48,
                      horizontalPadding: 16,
                      onTap: widget.onOpenRiddleCorner,
                    ),
                  ],
                );

                if (isCompact) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      riddleInfo,
                      const SizedBox(height: 16),
                      actions,
                    ],
                  );
                }

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(child: riddleInfo),
                    const SizedBox(width: 16),
                    actions,
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildArticleCard(SanctuaryNewsItem article) {
    final isSi = widget.isSinhala;
    final isReading = widget.readingArticleId == article.id;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: ReadingRoomPalette.crispWhite,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: ReadingRoomPalette.hairline, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: ReadingRoomPalette.navy.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: ReadingRoomPalette.softLavender,
                  borderRadius: BorderRadius.circular(11),
                ),
                alignment: Alignment.center,
                child: Icon(
                  article.icon,
                  size: 19,
                  color: ReadingRoomPalette.primaryDeep,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  article.section,
                  style: ReadingTypography.label(
                    isSinhala: isSi,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: ReadingRoomPalette.primaryDeep,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            article.headline,
            style: ReadingTypography.cardTitle(
              isSinhala: isSi,
              fontSize: widget.readerFontSize,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            article.body,
            style: ReadingTypography.body(
              isSinhala: isSi,
              fontSize: (widget.readerFontSize - 2).clamp(16.0, 21.0),
            ),
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              SanctuaryActionButton(
                icon: LucideIcons.bookOpen,
                label: isSi ? 'සම්පූර්ණ පුවත' : 'Read Article',
                variant: SanctuaryButtonVariant.secondary,
                minHeight: 46,
                horizontalPadding: 14,
                onTap: () => setState(() => _focusedArticle = article),
              ),
              SanctuaryActionButton(
                label: isReading
                    ? (isSi ? 'නවතන්න' : 'Stop')
                    : (isSi ? 'අසන්න' : 'Listen'),
                variant: isReading
                    ? SanctuaryButtonVariant.danger
                    : SanctuaryButtonVariant.subtle,
                minHeight: 46,
                horizontalPadding: 14,
                customLeading: SanctuaryAudioWave(
                  isActive: isReading,
                  color: isReading
                      ? Colors.white
                      : ReadingRoomPalette.primaryDeep,
                  size: 16,
                ),
                onTap: isReading
                    ? widget.onStopVoice
                    : () => widget.onListenArticle(article),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFocusedArticleReader(SanctuaryNewsItem article) {
    final isSi = widget.isSinhala;
    final isReading = widget.readingArticleId == article.id;

    return SanctuaryEntrance(
      child: Container(
        padding: const EdgeInsets.all(28),
        decoration: BoxDecoration(
          color: ReadingRoomPalette.paperSurface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: ReadingRoomPalette.hairline, width: 1.2),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 12,
              children: [
                SanctuaryActionButton(
                  icon: LucideIcons.arrowLeft,
                  label: isSi ? 'පුවත්පත වෙත' : 'Back to Edition',
                  variant: SanctuaryButtonVariant.secondary,
                  minHeight: 48,
                  horizontalPadding: 18,
                  onTap: () {
                    widget.onStopVoice();
                    setState(() => _focusedArticle = null);
                  },
                ),
                SanctuaryActionButton(
                  label: isReading
                      ? (isSi ? 'නවතන්න' : 'Stop')
                      : (isSi ? 'හඬින් අසන්න' : 'Read Aloud'),
                  variant: isReading
                      ? SanctuaryButtonVariant.danger
                      : SanctuaryButtonVariant.primary,
                  minHeight: 48,
                  horizontalPadding: 18,
                  customLeading: SanctuaryAudioWave(
                    isActive: isReading,
                    color: Colors.white,
                    size: 17,
                  ),
                  onTap: isReading
                      ? widget.onStopVoice
                      : () => widget.onListenArticle(article),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 800),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          article.icon,
                          size: 16,
                          color: ReadingRoomPalette.primaryDeep,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          article.section,
                          style: ReadingTypography.label(
                            isSinhala: isSi,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: ReadingRoomPalette.primaryDeep,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      article.headline,
                      style: ReadingTypography.display(
                        isSinhala: isSi,
                        fontSize: 26,
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 18),
                      child: Divider(
                        height: 1,
                        color: ReadingRoomPalette.hairline,
                      ),
                    ),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: ReadingRoomPalette.warmIvory,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: ReadingRoomPalette.hairline),
                      ),
                      child: SelectableText(
                        article.body,
                        style: ReadingTypography.readingBody(
                          isSinhala: isSi,
                          fontSize: widget.readerFontSize,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _metaPill({
    required IconData icon,
    required String label,
    required Color bg,
    required Color fg,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: ReadingRoomPalette.hairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: fg),
          const SizedBox(width: 7),
          Text(
            label,
            style: ReadingTypography.label(
              isSinhala: widget.isSinhala,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}
