import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../application/loneliness_assessment_service.dart';
import '../../../../../shared/widgets/carevora_avatar.dart';
import '../../caregiver_loneliness_dashboard_page.dart';
import 'caregiver_action_guidance_card.dart';
import 'caregiver_loneliness_theme.dart';
import 'daily_checkin_session_card.dart';
import 'ucla_assessment_card.dart';

/// International healthcare resident loneliness monitoring card displaying:
///   1. Resident identity, room, age, social score, and overall risk level
///   2. Three distinct Daily Check-in sessions (Morning / Afternoon / Night)
///   3. Formal UCLA-3 assessment summary (strictly separated)
///   4. Smoothly animated expandable Caregiver Action Guidance & Answers/History
class ResidentLonelinessCard extends StatefulWidget {
  const ResidentLonelinessCard({
    super.key,
    required this.entry,
    required this.dateKey,
    required this.isExpanded,
    required this.isSinhala,
    required this.onToggleExpand,
    required this.onOpenEmotionalView,
  });

  final CaregiverResidentLonelinessEntry entry;
  final String dateKey;
  final bool isExpanded;
  final bool isSinhala;
  final VoidCallback onToggleExpand;
  final VoidCallback onOpenEmotionalView;

  @override
  State<ResidentLonelinessCard> createState() => _ResidentLonelinessCardState();
}

class _ResidentLonelinessCardState extends State<ResidentLonelinessCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final bool disableAnim =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final entry = widget.entry;
    final dateKey = widget.dateKey;
    final isSinhala = widget.isSinhala;
    final overallRisk = entry.riskLevelForDate(dateKey);
    final riskVis = LonelinessRiskVisual.of(overallRisk, isSinhala: isSinhala);
    final completedTodayCount = entry.completedRecordsForDate(dateKey).length;

    final initials = entry.name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .take(2)
        .map((p) => p[0].toUpperCase())
        .join();

    final Color restingBorder = overallRisk == CaregiverLonelinessRisk.high
        ? CaregiverLonelinessTheme.highRiskBorder
        : (overallRisk == CaregiverLonelinessRisk.moderate
              ? CaregiverLonelinessTheme.moderateRiskBorder
              : CaregiverLonelinessTheme.border);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: disableAnim
            ? Duration.zero
            : const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: CaregiverLonelinessTheme.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: _hovered
                ? CaregiverLonelinessTheme.primaryTeal.withValues(alpha: 0.45)
                : restingBorder,
            width: overallRisk == CaregiverLonelinessRisk.high ? 1.4 : 1.1,
          ),
          boxShadow: [
            BoxShadow(
              color: CaregiverLonelinessTheme.textPrimary.withValues(
                alpha: _hovered ? 0.08 : 0.035,
              ),
              blurRadius: _hovered ? 22 : 14,
              offset: Offset(0, _hovered ? 6 : 3),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(17),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Subtle top risk accent line for immediate scannability on High Risk
              if (overallRisk == CaregiverLonelinessRisk.high)
                Container(
                  height: 3,
                  color: CaregiverLonelinessTheme.highRiskFg,
                ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 1. RESIDENT IDENTITY + RISK LEVEL + EXPAND ACTION
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final bool isCompact = constraints.maxWidth < 680;
                        final identityRow = Row(
                          children: [
                            CarevoraAvatar(
                              avatarUrl: entry.avatarUrl,
                              radius: 24,
                              initials: initials.isEmpty ? 'R' : initials,
                              backgroundColor:
                                  CaregiverLonelinessTheme.primaryTealTint,
                              foregroundColor:
                                  CaregiverLonelinessTheme.primaryTeal,
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    entry.name,
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w800,
                                      color:
                                          CaregiverLonelinessTheme.textPrimary,
                                      letterSpacing: -0.2,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Wrap(
                                    spacing: 12,
                                    runSpacing: 4,
                                    children: [
                                      if (entry.roomNumber != null &&
                                          entry.roomNumber!.isNotEmpty)
                                        _ResidentMetaItem(
                                          icon: LucideIcons.doorOpen,
                                          text: isSinhala
                                              ? 'කාමරය ${entry.roomNumber}'
                                              : 'Room ${entry.roomNumber}',
                                        ),
                                      if (entry.age != null && entry.age! > 0)
                                        _ResidentMetaItem(
                                          icon: LucideIcons.user,
                                          text: isSinhala
                                              ? 'වයස ${entry.age}'
                                              : 'Age ${entry.age}',
                                        ),
                                      _ResidentMetaItem(
                                        icon: LucideIcons.checkCheck,
                                        text: isSinhala
                                            ? 'දෛනික වේල්: $completedTodayCount / 3'
                                            : 'Daily Slots: $completedTodayCount / 3',
                                      ),
                                      if (entry.latestSocialScore != null)
                                        _ResidentMetaItem(
                                          icon: LucideIcons.users,
                                          text: isSinhala
                                              ? 'සමාජ ලකුණු: ${entry.latestSocialScore!.toStringAsFixed(0)}%'
                                              : 'Social Score: ${entry.latestSocialScore!.toStringAsFixed(0)}%',
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );

                        final actionsRow = Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            // Overall Risk Badge (always icon + text)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 13,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: riskVis.bg,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: riskVis.border),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    riskVis.icon,
                                    size: 15,
                                    color: riskVis.fg,
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      '${isSinhala ? 'අවදානම: ' : 'Risk: '}${riskVis.label}',
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                        color: riskVis.fg,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            OutlinedButton.icon(
                              onPressed: widget.onToggleExpand,
                              style: OutlinedButton.styleFrom(
                                foregroundColor:
                                    CaregiverLonelinessTheme.primaryTeal,
                                backgroundColor: widget.isExpanded
                                    ? CaregiverLonelinessTheme.primaryTealTint
                                    : CaregiverLonelinessTheme.surface,
                                side: const BorderSide(
                                  color: CaregiverLonelinessTheme
                                      .primaryTealBorder,
                                ),
                                minimumSize: const Size(44, 40),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 13,
                                  vertical: 9,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              icon: AnimatedRotation(
                                turns: widget.isExpanded ? 0.5 : 0.0,
                                duration: disableAnim
                                    ? Duration.zero
                                    : const Duration(milliseconds: 220),
                                child: const Icon(
                                  LucideIcons.chevronDown,
                                  size: 16,
                                ),
                              ),
                              label: Text(
                                widget.isExpanded
                                    ? (isSinhala
                                          ? 'විස්තර සඟවන්න'
                                          : 'Hide Details')
                                    : (isSinhala
                                          ? 'පිළිතුරු සහ ඉතිහාසය'
                                          : 'Answers & History'),
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        );

                        if (isCompact) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              identityRow,
                              const SizedBox(height: 12),
                              actionsRow,
                            ],
                          );
                        }

                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(child: identityRow),
                            const SizedBox(width: 14),
                            actionsRow,
                          ],
                        );
                      },
                    ),

                    const SizedBox(height: 16),

                    // 2. THREE SEPARATE DAILY CHECK-IN SESSIONS
                    Row(
                      children: [
                        const Icon(
                          LucideIcons.clock3,
                          size: 15,
                          color: CaregiverLonelinessTheme.primaryTeal,
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            isSinhala
                                ? 'දෛනික වේල් 3 පරීක්ෂා ලකුණු සහ කළ වේලාවන් ($dateKey)'
                                : 'Daily 3-Slot Check-in Scores & Completion Times ($dateKey)',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: CaregiverLonelinessTheme.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final bool isThreeCol = constraints.maxWidth >= 760;
                        final slotCards = LonelinessTimeSlot.values.map((slot) {
                          final rec = entry.recordForDateAndSlot(dateKey, slot);
                          return DailyCheckInSessionCard(
                            slot: slot,
                            record: rec,
                            isSinhala: isSinhala,
                          );
                        }).toList();

                        if (isThreeCol) {
                          return IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(child: slotCards[0]),
                                const SizedBox(width: 12),
                                Expanded(child: slotCards[1]),
                                const SizedBox(width: 12),
                                Expanded(child: slotCards[2]),
                              ],
                            ),
                          );
                        }

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            slotCards[0],
                            const SizedBox(height: 10),
                            slotCards[1],
                            const SizedBox(height: 10),
                            slotCards[2],
                          ],
                        );
                      },
                    ),

                    const SizedBox(height: 14),

                    // 3. FORMAL UCLA-3 ASSESSMENT CARD (SEPARATED)
                    UclaAssessmentCard(
                      summary: entry.summary,
                      latestSocialScore: entry.latestSocialScore,
                      isSinhala: isSinhala,
                    ),

                    // 4. SMOOTH ACCORDION: CAREGIVER ACTION GUIDANCE + ANSWERS & HISTORY
                    AnimatedSize(
                      duration: disableAnim
                          ? Duration.zero
                          : const Duration(milliseconds: 260),
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.topCenter,
                      child: widget.isExpanded
                          ? Padding(
                              padding: const EdgeInsets.only(top: 16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const Divider(
                                    height: 1,
                                    color: CaregiverLonelinessTheme.border,
                                  ),
                                  const SizedBox(height: 16),
                                  CaregiverActionGuidanceCard(
                                    overallRisk: overallRisk,
                                    isSinhala: isSinhala,
                                    onOpenEmotionalView:
                                        widget.onOpenEmotionalView,
                                  ),
                                  const SizedBox(height: 16),
                                  LonelinessHistorySection(
                                    entry: entry,
                                    dateKey: dateKey,
                                    isSinhala: isSinhala,
                                  ),
                                ],
                              ),
                            )
                          : const SizedBox.shrink(),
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

class _ResidentMetaItem extends StatelessWidget {
  const _ResidentMetaItem({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: CaregiverLonelinessTheme.textSecondary),
        const SizedBox(width: 4),
        Text(
          text,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: CaregiverLonelinessTheme.textSecondary,
          ),
        ),
      ],
    );
  }
}
