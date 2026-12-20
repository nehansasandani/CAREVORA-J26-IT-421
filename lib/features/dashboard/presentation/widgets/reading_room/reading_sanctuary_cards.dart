import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'reading_room_palette.dart';
import 'reading_sanctuary_controls.dart';

/// Three visually distinct, accessible reading mode tabs:
/// 1. Book Shelves  2. Today's Newspaper  3. Riddle Corner
class SanctuaryModeBar extends StatelessWidget {
  final int activeIndex; // 0 = books, 1 = newspaper, 2 = riddles
  final bool isSinhala;
  final ValueChanged<int> onSelect;

  const SanctuaryModeBar({
    super.key,
    required this.activeIndex,
    required this.isSinhala,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final tabs = <(int, IconData, String)>[
      (
        0,
        LucideIcons.bookOpen,
        isSinhala ? 'පොත් රාක්ක' : 'Book Shelves',
      ),
      (
        1,
        LucideIcons.newspaper,
        isSinhala ? 'දවසේ පත්තරේ' : "Today's Newspaper",
      ),
      (
        2,
        LucideIcons.lightbulb,
        isSinhala ? 'තේරවිලි මැදිරිය' : 'Riddle Corner',
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: ReadingRoomPalette.softCream,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: ReadingRoomPalette.hairline, width: 1.2),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 620;
          if (isNarrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: tabs
                  .map(
                    (tab) => Padding(
                      padding: EdgeInsets.only(bottom: tab.$1 == 2 ? 0 : 6),
                      child: _buildTabButton(
                        context: context,
                        index: tab.$1,
                        icon: tab.$2,
                        label: tab.$3,
                        selected: activeIndex == tab.$1,
                      ),
                    ),
                  )
                  .toList(),
            );
          }

          return Row(
            children: tabs
                .map(
                  (tab) => Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(right: tab.$1 == 2 ? 0 : 6),
                      child: _buildTabButton(
                        context: context,
                        index: tab.$1,
                        icon: tab.$2,
                        label: tab.$3,
                        selected: activeIndex == tab.$1,
                      ),
                    ),
                  ),
                )
                .toList(),
          );
        },
      ),
    );
  }

  Widget _buildTabButton({
    required BuildContext context,
    required int index,
    required IconData icon,
    required String label,
    required bool selected,
  }) {
    final reduceMotion = ReadingTypography.reduceMotion(context);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => onSelect(index),
          borderRadius: BorderRadius.circular(13),
          child: AnimatedContainer(
            duration:
                reduceMotion ? Duration.zero : const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: selected
                  ? ReadingRoomPalette.primary
                  : ReadingRoomPalette.crispWhite.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                color: selected
                    ? ReadingRoomPalette.primaryDeep
                    : ReadingRoomPalette.hairline,
                width: selected ? 1.4 : 1.0,
              ),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: ReadingRoomPalette.primary.withValues(alpha: 0.22),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 17,
                  color: selected ? Colors.white : ReadingRoomPalette.primary,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                      color: selected ? Colors.white : ReadingRoomPalette.navy,
                      fontFamilyFallback: const [
                        'Noto Sans Sinhala',
                        'Iskoola Pota',
                        'Nirmala UI',
                        'sans-serif',
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (selected) ...[
                  const SizedBox(width: 8),
                  Container(
                    width: 7,
                    height: 7,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Visual category card showcasing each of the 4 book genres with its dedicated
/// generated photographic artwork and subtle category accent.
class SanctuaryCategoryCard extends StatefulWidget {
  final ReadingCategoryVisual visual;
  final String title;
  final String countLabel;
  final bool selected;
  final bool isSinhala;
  final VoidCallback onTap;

  const SanctuaryCategoryCard({
    super.key,
    required this.visual,
    required this.title,
    required this.countLabel,
    required this.selected,
    required this.isSinhala,
    required this.onTap,
  });

  @override
  State<SanctuaryCategoryCard> createState() => _SanctuaryCategoryCardState();
}

class _SanctuaryCategoryCardState extends State<SanctuaryCategoryCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = ReadingTypography.reduceMotion(context);
    final active = widget.selected;

    return Semantics(
      button: true,
      selected: active,
      label: '${widget.title}, ${widget.countLabel}',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            transform: Matrix4.translationValues(
              0,
              (_isHovered && !reduceMotion) ? -2 : 0,
              0,
            ),
            decoration: BoxDecoration(
              color: active
                  ? widget.visual.softTint
                  : ReadingRoomPalette.crispWhite,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: active
                    ? ReadingRoomPalette.primary
                    : (_isHovered
                        ? widget.visual.accent.withValues(alpha: 0.7)
                        : ReadingRoomPalette.hairline),
                width: active ? 2.0 : 1.1,
              ),
              boxShadow: [
                BoxShadow(
                  color: ReadingRoomPalette.navy
                      .withValues(alpha: _isHovered || active ? 0.08 : 0.03),
                  blurRadius: _isHovered || active ? 14 : 8,
                  offset: Offset(0, _isHovered ? 4 : 2),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14.5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Stack(
                    children: [
                      AspectRatio(
                        aspectRatio: 16 / 9,
                        child: SanctuaryPhotoFrame(
                          assetPath: widget.visual.assetPath,
                          borderRadius: 0,
                          fallbackColor: widget.visual.softTint,
                          fallbackIcon: widget.visual.icon,
                        ),
                      ),
                      Positioned(
                        top: 10,
                        left: 10,
                        child: Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color: ReadingRoomPalette.crispWhite
                                .withValues(alpha: 0.94),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            widget.visual.icon,
                            size: 16,
                            color: widget.visual.darkAccent,
                          ),
                        ),
                      ),
                      if (active)
                        Positioned(
                          top: 10,
                          right: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: ReadingRoomPalette.primary,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  LucideIcons.check,
                                  size: 13,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  widget.isSinhala ? 'තෝරා ඇත' : 'Selected',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 13),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.title,
                          style: ReadingTypography.cardTitle(
                            isSinhala: widget.isSinhala,
                            fontSize: 14,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          widget.countLabel,
                          style: ReadingTypography.label(
                            isSinhala: widget.isSinhala,
                            fontSize: 12,
                            color: widget.visual.darkAccent,
                          ),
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
  }
}

/// Editorial book card featuring category photography, clear typography,
/// optional genuine saved reading progress, accessible bookmark button,
/// and prominent Read Full Book CTA.
class SanctuaryBookCard extends StatefulWidget {
  final ReadingCategoryVisual visual;
  final String categoryLabel;
  final String title;
  final String author;
  final String readTime;
  final String summary;
  final bool isSaved;
  final bool isCompleted;
  final int? savedPageIndex;
  final int totalPages;
  final bool isSinhala;
  final VoidCallback onToggleBookmark;
  final VoidCallback onOpen;

  const SanctuaryBookCard({
    super.key,
    required this.visual,
    required this.categoryLabel,
    required this.title,
    required this.author,
    required this.readTime,
    required this.summary,
    required this.isSaved,
    required this.isCompleted,
    required this.savedPageIndex,
    required this.totalPages,
    required this.isSinhala,
    required this.onToggleBookmark,
    required this.onOpen,
  });

  @override
  State<SanctuaryBookCard> createState() => _SanctuaryBookCardState();
}

class _SanctuaryBookCardState extends State<SanctuaryBookCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = ReadingTypography.reduceMotion(context);
    final hasGenuineProgress =
        widget.isCompleted ||
        (widget.savedPageIndex != null && widget.totalPages > 0);
    final double progressFraction = widget.isCompleted
        ? 1.0
        : (widget.savedPageIndex != null && widget.totalPages > 0)
            ? ((widget.savedPageIndex! + 1) / widget.totalPages).clamp(0.0, 1.0)
            : 0.0;

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: AnimatedContainer(
        duration:
            reduceMotion ? Duration.zero : const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        transform: Matrix4.translationValues(
          0,
          (_isHovered && !reduceMotion) ? -3 : 0,
          0,
        ),
        decoration: BoxDecoration(
          color: ReadingRoomPalette.crispWhite,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: _isHovered
                ? ReadingRoomPalette.primary.withValues(alpha: 0.45)
                : ReadingRoomPalette.hairline,
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: ReadingRoomPalette.navy
                  .withValues(alpha: _isHovered ? 0.09 : 0.04),
              blurRadius: _isHovered ? 20 : 10,
              offset: Offset(0, _isHovered ? 7 : 3),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16.8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Category Photographic Book Cover
              Stack(
                children: [
                  AspectRatio(
                    aspectRatio: 16 / 9.5,
                    child: SanctuaryPhotoFrame(
                      assetPath: widget.visual.assetPath,
                      borderRadius: 0,
                      fallbackColor: widget.visual.softTint,
                      fallbackIcon: widget.visual.icon,
                    ),
                  ),
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: const [0.35, 1.0],
                          colors: [
                            Colors.transparent,
                            ReadingRoomPalette.navy.withValues(alpha: 0.56),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 12,
                    left: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: ReadingRoomPalette.crispWhite
                            .withValues(alpha: 0.94),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            widget.visual.icon,
                            size: 14,
                            color: widget.visual.darkAccent,
                          ),
                          const SizedBox(width: 6),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 165),
                            child: Text(
                              widget.categoryLabel,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: widget.visual.darkAccent,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Tooltip(
                      message: widget.isSaved
                          ? (widget.isSinhala
                              ? 'සුරැකි ලැයිස්තුවෙන් ඉවත් කරන්න'
                              : 'Remove bookmark')
                          : (widget.isSinhala ? 'පොත සුරකින්න' : 'Bookmark book'),
                      child: Material(
                        color: ReadingRoomPalette.crispWhite
                            .withValues(alpha: 0.94),
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: widget.onToggleBookmark,
                          child: SizedBox(
                            width: 44,
                            height: 44,
                            child: AnimatedScale(
                              scale: widget.isSaved ? 1.08 : 1.0,
                              duration: const Duration(milliseconds: 160),
                              child: Icon(
                                widget.isSaved
                                    ? Icons.bookmark
                                    : Icons.bookmark_border,
                                size: 22,
                                color: widget.isSaved
                                    ? ReadingRoomPalette.primary
                                    : ReadingRoomPalette.navy,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (widget.isCompleted)
                    Positioned(
                      bottom: 10,
                      left: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: ReadingRoomPalette.sageTint,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: ReadingRoomPalette.sageGreen,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              LucideIcons.checkCircle2,
                              size: 14,
                              color: ReadingRoomPalette.sageDark,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              widget.isSinhala ? 'කියවා අවසන්' : 'Completed',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: ReadingRoomPalette.sageDark,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),

              // Editorial Book Details
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title,
                      style: ReadingTypography.cardTitle(
                        isSinhala: widget.isSinhala,
                        fontSize: 16,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 5),
                    Wrap(
                      spacing: 12,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              LucideIcons.user,
                              size: 13,
                              color: ReadingRoomPalette.mutedText,
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                widget.author,
                                style: ReadingTypography.label(
                                  isSinhala: widget.isSinhala,
                                  fontSize: 12.5,
                                  color: ReadingRoomPalette.mutedText,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              LucideIcons.clock,
                              size: 13,
                              color: ReadingRoomPalette.mutedText,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              widget.readTime,
                              style: ReadingTypography.label(
                                isSinhala: widget.isSinhala,
                                fontSize: 12.5,
                                color: ReadingRoomPalette.mutedText,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      widget.summary,
                      style: ReadingTypography.body(
                        isSinhala: widget.isSinhala,
                        fontSize: 13.8,
                        color: ReadingRoomPalette.editorialText,
                      ),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (hasGenuineProgress) ...[
                      const SizedBox(height: 14),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            widget.isCompleted
                                ? (widget.isSinhala
                                    ? 'සම්පූර්ණයෙන් කියවා ඇත'
                                    : 'Finished reading')
                                : (widget.isSinhala
                                    ? 'පිටුව ${widget.savedPageIndex! + 1} / ${widget.totalPages}'
                                    : 'Page ${widget.savedPageIndex! + 1} of ${widget.totalPages}'),
                            style: ReadingTypography.label(
                              isSinhala: widget.isSinhala,
                              fontSize: 13.5,
                              color: widget.isCompleted
                                  ? ReadingRoomPalette.sageDark
                                  : ReadingRoomPalette.primaryDeep,
                            ),
                          ),
                          Text(
                            '${(progressFraction * 100).round()}%',
                            style: ReadingTypography.label(
                              isSinhala: widget.isSinhala,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: widget.isCompleted
                                  ? ReadingRoomPalette.sageDark
                                  : ReadingRoomPalette.primaryDeep,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(
                          value: progressFraction,
                          minHeight: 6,
                          backgroundColor: ReadingRoomPalette.softCream,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            widget.isCompleted
                                ? ReadingRoomPalette.sageGreen
                                : ReadingRoomPalette.primary,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    SanctuaryActionButton(
                      icon: LucideIcons.bookOpen,
                      label: widget.isSinhala
                          ? 'සම්පූර්ණ පොත කියවන්න'
                          : 'Read Full Book',
                      expanded: true,
                      showArrow: true,
                      minHeight: 48,
                      onTap: widget.onOpen,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Compact editorial card for Recommended Reading and genuine Recently Read strips.
class SanctuaryCompactBookTile extends StatefulWidget {
  final ReadingCategoryVisual visual;
  final String categoryLabel;
  final String title;
  final String author;
  final String readTime;
  final String? progressNote;
  final bool isSinhala;
  final VoidCallback onTap;

  const SanctuaryCompactBookTile({
    super.key,
    required this.visual,
    required this.categoryLabel,
    required this.title,
    required this.author,
    required this.readTime,
    this.progressNote,
    required this.isSinhala,
    required this.onTap,
  });

  @override
  State<SanctuaryCompactBookTile> createState() =>
      _SanctuaryCompactBookTileState();
}

class _SanctuaryCompactBookTileState extends State<SanctuaryCompactBookTile> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = ReadingTypography.reduceMotion(context);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration:
              reduceMotion ? Duration.zero : const Duration(milliseconds: 190),
          curve: Curves.easeOutCubic,
          transform: Matrix4.translationValues(
            0,
            (_isHovered && !reduceMotion) ? -2 : 0,
            0,
          ),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: ReadingRoomPalette.crispWhite,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: _isHovered
                  ? ReadingRoomPalette.primary.withValues(alpha: 0.45)
                  : ReadingRoomPalette.hairline,
              width: 1.1,
            ),
            boxShadow: [
              BoxShadow(
                color: ReadingRoomPalette.navy
                    .withValues(alpha: _isHovered ? 0.07 : 0.03),
                blurRadius: _isHovered ? 14 : 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            children: [
              SizedBox(
                width: 72,
                height: 82,
                child: SanctuaryPhotoFrame(
                  assetPath: widget.visual.assetPath,
                  borderRadius: 11,
                  fallbackColor: widget.visual.softTint,
                  fallbackIcon: widget.visual.icon,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.categoryLabel,
                      style: ReadingTypography.label(
                        isSinhala: widget.isSinhala,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: widget.visual.darkAccent,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      widget.title,
                      style: ReadingTypography.cardTitle(
                        isSinhala: widget.isSinhala,
                        fontSize: 16.5,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 5),
                    Text(
                      widget.progressNote ?? widget.readTime,
                      style: ReadingTypography.label(
                        isSinhala: widget.isSinhala,
                        fontSize: 13.5,
                        color: widget.progressNote != null
                            ? ReadingRoomPalette.primaryDeep
                            : ReadingRoomPalette.mutedText,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                LucideIcons.arrowRight,
                size: 18,
                color: _isHovered
                    ? ReadingRoomPalette.primary
                    : ReadingRoomPalette.mutedText,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
