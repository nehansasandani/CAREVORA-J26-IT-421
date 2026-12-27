import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'caregiver_loneliness_theme.dart';

/// Premium international healthcare welcome hero banner for the
/// Caregiver Loneliness Dashboard.
class LonelinessWelcomeBanner extends StatefulWidget {
  const LonelinessWelcomeBanner({
    super.key,
    required this.caregiverName,
    required this.dateLabel,
    required this.isSelectedToday,
    required this.isSinhala,
    required this.onPreviousDay,
    required this.onNextDay,
    required this.onRefresh,
  });

  final String caregiverName;
  final String dateLabel;
  final bool isSelectedToday;
  final bool isSinhala;
  final VoidCallback onPreviousDay;
  final VoidCallback? onNextDay;
  final VoidCallback? onRefresh;

  @override
  State<LonelinessWelcomeBanner> createState() =>
      _LonelinessWelcomeBannerState();
}

class _LonelinessWelcomeBannerState extends State<LonelinessWelcomeBanner> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final bool disableAnim =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final bool isSi = widget.isSinhala;
    final String displayCaregiver = widget.caregiverName.trim().isNotEmpty
        ? widget.caregiverName.trim()
        : (isSi ? 'භාරකරු' : 'Caregiver');

    final Widget heroPhoto = AnimatedScale(
      scale: (!disableAnim && _hovered) ? 1.03 : 1.0,
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic,
      child: Image.asset(
        'assets/images/loneliness/caregiver_welcome_hero.jpg',
        fit: BoxFit.cover,
        alignment: const Alignment(0.35, -0.15),
        cacheWidth: 1024,
        filterQuality: FilterQuality.high,
        errorBuilder: (_, _, _) => Image.asset(
          'assets/images/loneliness_hero_garden.jpg',
          fit: BoxFit.cover,
          alignment: const Alignment(0.35, 0.25),
          cacheWidth: 1024,
          errorBuilder: (_, _, _) =>
              const ColoredBox(color: CaregiverLonelinessTheme.softSageBg),
        ),
      ),
    );

    Widget buildHeroCopy({required bool isCompact}) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Dynamic authenticated caregiver welcome pill
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: CaregiverLonelinessTheme.surface.withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: CaregiverLonelinessTheme.primaryTealBorder,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(
                    color: CaregiverLonelinessTheme.primaryTeal,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    isSi
                        ? 'ආයුබෝවන්, $displayCaregiver • CAREVORA සුවතා මධ්‍යස්ථානය'
                        : 'Welcome back, $displayCaregiver • CAREVORA Care Hub',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: CaregiverLonelinessTheme.primaryTeal,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 11),
          Text(
            isSi ? 'සෑම සබඳතාවක්ම වටිනවා' : 'Every Connection Matters',
            style: TextStyle(
              fontSize: isCompact ? 23 : 28,
              fontWeight: FontWeight.w800,
              color: CaregiverLonelinessTheme.textPrimary,
              letterSpacing: -0.5,
              height: 1.18,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            isSi
                ? 'ඔබේ නේවාසිකයින් සමඟ සමීපව සම්බන්ධ වී සිටින්න. ඔවුන්ගේ මානසික සුවතාවය තේරුම් ගෙන සෑම දිනක්ම වඩාත් අර්ථවත් කරන්න.'
                : 'Stay connected with your residents. Understand their emotional wellbeing and make every day more meaningful.',
            style: TextStyle(
              fontSize: isCompact ? 13.5 : 14.5,
              color: CaregiverLonelinessTheme.textBody,
              fontWeight: FontWeight.w400,
              height: 1.48,
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              // Date Navigator Pill
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: CaregiverLonelinessTheme.surface,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: CaregiverLonelinessTheme.softSageBorder,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: CaregiverLonelinessTheme.textPrimary.withValues(
                          alpha: 0.04,
                        ),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: isSi ? 'පෙර දිනය' : 'Previous day',
                        onPressed: widget.onPreviousDay,
                        constraints: const BoxConstraints.tightFor(
                          width: 30,
                          height: 30,
                        ),
                        padding: EdgeInsets.zero,
                        icon: const Icon(
                          LucideIcons.chevronLeft,
                          size: 16,
                          color: CaregiverLonelinessTheme.textPrimary,
                        ),
                      ),
                      Flexible(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 5),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                LucideIcons.calendarDays,
                                size: 14,
                                color: CaregiverLonelinessTheme.primaryTeal,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  widget.isSelectedToday
                                      ? (isSi
                                            ? 'අද • ${widget.dateLabel}'
                                            : 'Today • ${widget.dateLabel}')
                                      : widget.dateLabel,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: CaregiverLonelinessTheme.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: isSi ? 'ඊළඟ දිනය' : 'Next day',
                        onPressed: widget.onNextDay,
                        constraints: const BoxConstraints.tightFor(
                          width: 30,
                          height: 30,
                        ),
                        padding: EdgeInsets.zero,
                        icon: Icon(
                          LucideIcons.chevronRight,
                          size: 16,
                          color: widget.onNextDay == null
                              ? CaregiverLonelinessTheme.textSecondary
                                    .withValues(alpha: 0.35)
                              : CaregiverLonelinessTheme.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // Subtle Refresh Button
              OutlinedButton.icon(
                onPressed: widget.onRefresh,
                style: OutlinedButton.styleFrom(
                  backgroundColor: CaregiverLonelinessTheme.surface,
                  foregroundColor: CaregiverLonelinessTheme.primaryTeal,
                  side: const BorderSide(
                    color: CaregiverLonelinessTheme.primaryTealBorder,
                  ),
                  minimumSize: const Size(44, 40),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                icon: const Icon(LucideIcons.refreshCw, size: 14),
                label: Text(
                  isSi ? 'නැවුම් කරන්න' : 'Refresh',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ],
      );
    }

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: CaregiverLonelinessTheme.softSageBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: CaregiverLonelinessTheme.softSageBorder,
            width: 1.1,
          ),
          boxShadow: [
            BoxShadow(
              color: CaregiverLonelinessTheme.primaryTeal.withValues(
                alpha: 0.06,
              ),
              blurRadius: 20,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(19),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final bool isCompact = constraints.maxWidth < 760;
              if (isCompact) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFFEDE9FE), Color(0xFFF4F0FF)],
                        ),
                      ),
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
                      child: buildHeroCopy(isCompact: true),
                    ),
                    SizedBox(height: 184, child: heroPhoto),
                  ],
                );
              }

              return ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 204),
                child: Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    const Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFFEDE9FE), Color(0xFFF4F0FF)],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 0,
                      bottom: 0,
                      right: 0,
                      left: constraints.maxWidth * 0.38,
                      child: ClipRect(child: heroPhoto),
                    ),
                    Positioned.fill(
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.centerLeft,
                              end: Alignment.centerRight,
                              stops: const [0.0, 0.38, 0.50, 0.62, 0.74, 1.0],
                              colors: [
                                const Color(0xFFEDE9FE),
                                const Color(0xFFF4F0FF),
                                const Color(0xFFF4F0FF).withValues(alpha: 0.88),
                                const Color(0xFFF4F0FF).withValues(alpha: 0.25),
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
                        horizontal: 30,
                        vertical: 24,
                      ),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: constraints.maxWidth * 0.54,
                        ),
                        child: buildHeroCopy(isCompact: false),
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
}
