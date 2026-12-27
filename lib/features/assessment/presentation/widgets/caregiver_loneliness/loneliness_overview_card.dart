import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'caregiver_loneliness_theme.dart';

/// Quick overview KPI section displaying strictly real, derived metrics for
/// the caregiver's residents (never static or fabricated values).
class LonelinessOverviewSection extends StatelessWidget {
  const LonelinessOverviewSection({
    super.key,
    required this.totalResidents,
    required this.highRiskCount,
    required this.moderateRiskCount,
    required this.completedDailyCheckIns,
    required this.pendingDailyCheckIns,
    required this.ucla3DueCount,
    required this.isSinhala,
  });

  final int totalResidents;
  final int highRiskCount;
  final int moderateRiskCount;
  final int completedDailyCheckIns;
  final int pendingDailyCheckIns;
  final int ucla3DueCount;
  final bool isSinhala;

  @override
  Widget build(BuildContext context) {
    final items = <LonelinessOverviewMetric>[
      LonelinessOverviewMetric(
        icon: LucideIcons.users,
        accent: CaregiverLonelinessTheme.primaryTeal,
        iconBg: CaregiverLonelinessTheme.primaryTealTint,
        title: isSinhala ? 'මුළු නේවාසිකයින්' : 'Total Residents',
        value: '$totalResidents',
        subtitle: isSinhala ? 'නිරීක්ෂණය යටතේ' : 'Under active care',
      ),
      LonelinessOverviewMetric(
        icon: LucideIcons.triangleAlert,
        accent: CaregiverLonelinessTheme.highRiskFg,
        iconBg: CaregiverLonelinessTheme.highRiskBg,
        title: isSinhala ? 'ඉහළ අවදානම්' : 'High-Risk Residents',
        value: '$highRiskCount',
        subtitle: moderateRiskCount > 0
            ? (isSinhala
                  ? '+ මධ්‍යම අවදානම් $moderateRiskCount'
                  : '+ $moderateRiskCount moderate risk')
            : (isSinhala ? 'ප්‍රමුඛ අවධානය අවශ්‍යයි' : 'Priority follow-up'),
        emphasize: highRiskCount > 0,
      ),
      LonelinessOverviewMetric(
        icon: LucideIcons.circleCheck,
        accent: CaregiverLonelinessTheme.lowRiskFg,
        iconBg: CaregiverLonelinessTheme.lowRiskBg,
        title: isSinhala ? 'සම්පූර්ණ පරීක්ෂා' : 'Completed Check-ins',
        value: '$completedDailyCheckIns',
        subtitle: isSinhala
            ? 'තෝරාගත් දින සම්පූර්ණ වේල්'
            : 'Morning / Afternoon / Night',
      ),
      LonelinessOverviewMetric(
        icon: LucideIcons.clock,
        accent: CaregiverLonelinessTheme.moderateRiskFg,
        iconBg: CaregiverLonelinessTheme.moderateRiskBg,
        title: isSinhala ? 'ඉතිරි පරීක්ෂා' : 'Pending Check-ins',
        value: '$pendingDailyCheckIns',
        subtitle: isSinhala
            ? 'තවම සම්පූර්ණ නොවූ වේල්'
            : 'Remaining slots today',
      ),
      LonelinessOverviewMetric(
        icon: LucideIcons.clipboardCheck,
        accent: CaregiverLonelinessTheme.primaryTealDark,
        iconBg: CaregiverLonelinessTheme.softSageBg,
        title: isSinhala ? 'නියමිත UCLA-3' : 'UCLA-3 Due',
        value: '$ucla3DueCount',
        subtitle: isSinhala
            ? 'විධිමත් ඇගයීම් අවශ්‍ය'
            : 'Scheduled assessments due',
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final double w = constraints.maxWidth;
        final int columns = w >= 1120 ? 5 : (w >= 760 ? 3 : (w >= 460 ? 2 : 1));
        const double spacing = 12;
        final double cardWidth = (w - spacing * (columns - 1)) / columns;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: List.generate(items.length, (i) {
            return SizedBox(
              width: cardWidth,
              child: LonelinessSectionEntrance(
                delayMs: i * 45,
                child: LonelinessOverviewCard(metric: items[i]),
              ),
            );
          }),
        );
      },
    );
  }
}

class LonelinessOverviewMetric {
  const LonelinessOverviewMetric({
    required this.icon,
    required this.accent,
    required this.iconBg,
    required this.title,
    required this.value,
    required this.subtitle,
    this.emphasize = false,
  });

  final IconData icon;
  final Color accent;
  final Color iconBg;
  final String title;
  final String value;
  final String subtitle;
  final bool emphasize;
}

class LonelinessOverviewCard extends StatefulWidget {
  const LonelinessOverviewCard({super.key, required this.metric});

  final LonelinessOverviewMetric metric;

  @override
  State<LonelinessOverviewCard> createState() => _LonelinessOverviewCardState();
}

class _LonelinessOverviewCardState extends State<LonelinessOverviewCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final bool disableAnim =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final m = widget.metric;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: disableAnim
            ? Duration.zero
            : const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        transform: Matrix4.translationValues(
          0,
          (!disableAnim && _hovered) ? -2.0 : 0.0,
          0,
        ),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: CaregiverLonelinessTheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: _hovered
                ? m.accent.withValues(alpha: 0.45)
                : (m.emphasize
                      ? CaregiverLonelinessTheme.highRiskBorder
                      : CaregiverLonelinessTheme.border),
            width: _hovered ? 1.3 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: CaregiverLonelinessTheme.textPrimary.withValues(
                alpha: _hovered ? 0.07 : 0.03,
              ),
              blurRadius: _hovered ? 16 : 10,
              offset: Offset(0, _hovered ? 5 : 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: m.iconBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(m.icon, size: 20, color: m.accent),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    m.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: CaregiverLonelinessTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    m.value,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: m.emphasize
                          ? m.accent
                          : CaregiverLonelinessTheme.textPrimary,
                      height: 1.15,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    m.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: CaregiverLonelinessTheme.textSecondary,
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
