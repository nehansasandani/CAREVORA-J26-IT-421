import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../caregiver_loneliness_dashboard_page.dart';
import 'caregiver_loneliness_theme.dart';

/// Aggregated daily loneliness metrics for a single calendar day in a week.
class WeeklyLonelinessDaySummary {
  const WeeklyLonelinessDaySummary({
    required this.date,
    required this.dateKey,
    required this.completedSessions,
    required this.avgPercent,
    required this.avgRawScore,
    required this.risk,
  });

  final DateTime date;
  final String dateKey;
  final int completedSessions;

  /// Average loneliness percentage (`0..100`) across completed sessions that
  /// day, or `null` if no completed session exists (never fabricated).
  final double? avgPercent;
  final double? avgRawScore;
  final CaregiverLonelinessRisk risk;

  bool get hasData => completedSessions > 0 && avgPercent != null;
}

/// Clean violet trend chart matching CAREVORA's `Daily Wellness Trend` card.
class WeeklyLonelinessTrendCard extends StatelessWidget {
  const WeeklyLonelinessTrendCard({
    super.key,
    required this.days,
    required this.selectedDayIndex,
    required this.isSinhala,
    required this.onSelectDay,
  });

  final List<WeeklyLonelinessDaySummary> days;
  final int selectedDayIndex;
  final bool isSinhala;
  final ValueChanged<int> onSelectDay;

  ({String label, IconData icon, Color fg, Color bg}) _computeTrendBadge() {
    final validDays =
        days
            .where(
              (d) =>
                  d.hasData &&
                  d.avgPercent != null &&
                  !d.avgPercent!.isNaN &&
                  d.avgPercent!.isFinite,
            )
            .toList()
          ..sort((a, b) => a.date.compareTo(b.date));

    if (validDays.length < 2) {
      return (
        label: isSinhala ? 'ප්‍රමාණවත් දත්ත නොමැත' : 'Insufficient data',
        icon: LucideIcons.info,
        fg: CaregiverLonelinessTheme.textSecondary,
        bg: const Color(0xFFF1F5F9),
      );
    }

    final double earliest = validDays.first.avgPercent!;
    final double latest = validDays.last.avgPercent!;
    final double diff = latest - earliest;
    const double eps = 1e-6;

    if (diff < -eps) {
      return (
        label: isSinhala ? 'තනිකම අඩු වෙමින් පවතී' : 'Loneliness decreasing',
        icon: LucideIcons.trendingDown,
        fg: CaregiverLonelinessTheme.lowRiskFg,
        bg: CaregiverLonelinessTheme.lowRiskBg,
      );
    }
    if (diff > eps) {
      return (
        label: isSinhala ? 'තනිකම වැඩි වෙමින් පවතී' : 'Loneliness increasing',
        icon: LucideIcons.trendingUp,
        fg: CaregiverLonelinessTheme.highRiskFg,
        bg: CaregiverLonelinessTheme.highRiskBg,
      );
    }
    return (
      label: isSinhala ? 'තනිකම ස්ථාවරයි' : 'Loneliness stable',
      icon: LucideIcons.arrowRight,
      fg: CaregiverLonelinessTheme.textSecondary,
      bg: const Color(0xFFF1F5F9),
    );
  }

  @override
  Widget build(BuildContext context) {
    final badge = _computeTrendBadge();
    final dayNames = isSinhala
        ? const ['සඳු', 'අඟ', 'බදා', 'බ්‍රහ', 'සිකු', 'සෙන', 'ඉරි']
        : const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
      decoration: BoxDecoration(
        color: CaregiverLonelinessTheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: CaregiverLonelinessTheme.border, width: 1.3),
        boxShadow: [
          BoxShadow(
            color: CaregiverLonelinessTheme.primaryTeal.withValues(alpha: 0.04),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                LucideIcons.chartColumn,
                size: 18,
                color: CaregiverLonelinessTheme.primaryTeal,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  isSinhala
                      ? 'දෛනික තනිකම ප්‍රවණතාව (අඩු % = වඩා හොඳයි)'
                      : 'Daily Loneliness Trend (Lower % = Better)',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: CaregiverLonelinessTheme.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: badge.bg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(badge.icon, size: 13, color: badge.fg),
                    const SizedBox(width: 5),
                    Text(
                      badge.label,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: badge.fg,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 185,
            child: LayoutBuilder(
              builder: (context, constraints) {
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (details) {
                    const leftPad = 42.0;
                    final chartW = (constraints.maxWidth - leftPad - 12).clamp(
                      1.0,
                      double.infinity,
                    );
                    final localX = details.localPosition.dx - leftPad;
                    if (localX < 0) return;
                    final idx = ((localX / chartW) * 7).floor().clamp(0, 6);
                    onSelectDay(idx);
                  },
                  child: CustomPaint(
                    size: Size(constraints.maxWidth, 185),
                    painter: _WeeklyTrendPainter(
                      days: days,
                      dayNames: dayNames,
                      selectedDayIndex: selectedDayIndex,
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _WeeklyTrendPainter extends CustomPainter {
  _WeeklyTrendPainter({
    required this.days,
    required this.dayNames,
    required this.selectedDayIndex,
  });

  final List<WeeklyLonelinessDaySummary> days;
  final List<String> dayNames;
  final int selectedDayIndex;

  @override
  void paint(Canvas canvas, Size size) {
    const double leftPad = 42;
    const double rightPad = 14;
    const double topPad = 24;
    const double bottomPad = 28;

    final double chartWidth = (size.width - leftPad - rightPad).clamp(
      1.0,
      double.infinity,
    );
    final double chartHeight = (size.height - topPad - bottomPad).clamp(
      1.0,
      double.infinity,
    );
    final double colW = chartWidth / 7.0;

    // 1. Horizontal grid lines (0%, 25%, 50%, 75%, 100%)
    final gridPaint = Paint()
      ..color = const Color(0xFFF1ECFD)
      ..strokeWidth = 1.0;

    for (int step = 0; step <= 4; step++) {
      final int pct = step * 25;
      final double y = topPad + chartHeight * (1 - pct / 100.0);
      canvas.drawLine(
        Offset(leftPad, y),
        Offset(leftPad + chartWidth, y),
        gridPaint,
      );

      final tp = TextPainter(
        text: TextSpan(
          text: '$pct%',
          style: const TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: CaregiverLonelinessTheme.textSecondary,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(leftPad - tp.width - 8, y - tp.height / 2));
    }

    // 2. Selected day soft lavender highlight column
    if (selectedDayIndex >= 0 && selectedDayIndex < 7) {
      final double selLeft = leftPad + (selectedDayIndex * colW);
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(selLeft + 4, topPad - 8, colW - 8, chartHeight + 12),
        const Radius.circular(10),
      );
      canvas.drawRRect(
        rect,
        Paint()
          ..color = CaregiverLonelinessTheme.primaryTeal.withValues(
            alpha: 0.06,
          ),
      );
    }

    // 3. Collect points for days with real data
    final points = <({int index, Offset offset, double pct})>[];
    for (int i = 0; i < days.length && i < 7; i++) {
      final d = days[i];
      final double x = leftPad + (i + 0.5) * colW;
      // Draw x-axis day label
      final isSel = i == selectedDayIndex;
      final dayTp = TextPainter(
        text: TextSpan(
          text: dayNames[i],
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: isSel ? FontWeight.w800 : FontWeight.w600,
            color: isSel
                ? CaregiverLonelinessTheme.primaryTeal
                : CaregiverLonelinessTheme.textSecondary,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      dayTp.paint(canvas, Offset(x - dayTp.width / 2, size.height - 18));

      if (d.hasData) {
        final pct = d.avgPercent!.clamp(0.0, 100.0);
        final y = topPad + chartHeight * (1 - pct / 100.0);
        points.add((index: i, offset: Offset(x, y), pct: pct));
      }
    }

    if (points.isEmpty) {
      final emptyTp = TextPainter(
        text: const TextSpan(
          text: '—',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: CaregiverLonelinessTheme.textSecondary,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      emptyTp.paint(
        canvas,
        Offset(
          leftPad + chartWidth / 2 - emptyTp.width / 2,
          topPad + chartHeight / 2 - emptyTp.height / 2,
        ),
      );
      return;
    }

    // 4. Soft purple area fill under the line when 2+ points exist
    if (points.length >= 2) {
      final areaPath = Path()
        ..moveTo(points.first.offset.dx, topPad + chartHeight)
        ..lineTo(points.first.offset.dx, points.first.offset.dy);
      for (int i = 1; i < points.length; i++) {
        areaPath.lineTo(points[i].offset.dx, points[i].offset.dy);
      }
      areaPath
        ..lineTo(points.last.offset.dx, topPad + chartHeight)
        ..close();

      final areaPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            CaregiverLonelinessTheme.primaryTeal.withValues(alpha: 0.16),
            CaregiverLonelinessTheme.primaryTeal.withValues(alpha: 0.01),
          ],
        ).createShader(Rect.fromLTWH(leftPad, topPad, chartWidth, chartHeight));
      canvas.drawPath(areaPath, areaPaint);

      final linePath = Path()
        ..moveTo(points.first.offset.dx, points.first.offset.dy);
      for (int i = 1; i < points.length; i++) {
        linePath.lineTo(points[i].offset.dx, points[i].offset.dy);
      }
      canvas.drawPath(
        linePath,
        Paint()
          ..color = CaregiverLonelinessTheme.primaryTeal
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    // 5. Data nodes + exact % value labels above each node
    for (final pt in points) {
      final isSel = pt.index == selectedDayIndex;
      canvas.drawCircle(
        pt.offset,
        isSel ? 5.5 : 4.5,
        Paint()..color = CaregiverLonelinessTheme.surface,
      );
      canvas.drawCircle(
        pt.offset,
        isSel ? 5.5 : 4.5,
        Paint()
          ..color = CaregiverLonelinessTheme.primaryTeal
          ..style = PaintingStyle.stroke
          ..strokeWidth = isSel ? 2.6 : 2.2,
      );

      final valTp = TextPainter(
        text: TextSpan(
          text: '${pt.pct.round()}%',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: isSel
                ? CaregiverLonelinessTheme.primaryTeal
                : CaregiverLonelinessTheme.textPrimary,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      valTp.paint(
        canvas,
        Offset(pt.offset.dx - valTp.width / 2, pt.offset.dy - 20),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _WeeklyTrendPainter oldDelegate) =>
      oldDelegate.days != days ||
      oldDelegate.selectedDayIndex != selectedDayIndex;
}

/// 7-day clickable Weekly Overview card strip matching CAREVORA's
/// `Weekly Overview` section (Mon..Sun cards with violet gradient header bar).
class WeeklyLonelinessOverviewStrip extends StatelessWidget {
  const WeeklyLonelinessOverviewStrip({
    super.key,
    required this.days,
    required this.weekRangeLabel,
    required this.selectedDayIndex,
    required this.isSinhala,
    required this.onSelectDay,
  });

  final List<WeeklyLonelinessDaySummary> days;
  final String weekRangeLabel;
  final int selectedDayIndex;
  final bool isSinhala;
  final ValueChanged<int> onSelectDay;

  String _shortDayHeader(DateTime d) {
    const enDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const siDays = ['සඳු', 'අඟ', 'බදා', 'බ්‍රහ', 'සිකු', 'සෙන', 'ඉරි'];
    const enMonths = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final dayName = isSinhala ? siDays[d.weekday - 1] : enDays[d.weekday - 1];
    return '$dayName • ${d.day} ${enMonths[d.month - 1]}';
  }

  @override
  Widget build(BuildContext context) {
    // Identify best (lowest loneliness) day in week for subtle ribbon icon
    int? lowestDayIndex;
    double? lowestVal;
    for (int i = 0; i < days.length; i++) {
      if (days[i].hasData) {
        if (lowestVal == null || days[i].avgPercent! < lowestVal) {
          lowestVal = days[i].avgPercent!;
          lowestDayIndex = i;
        }
      }
    }

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: CaregiverLonelinessTheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: CaregiverLonelinessTheme.border, width: 1.3),
        boxShadow: [
          BoxShadow(
            color: CaregiverLonelinessTheme.primaryTeal.withValues(alpha: 0.04),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Icon(
                    LucideIcons.calendarDays,
                    size: 16,
                    color: CaregiverLonelinessTheme.primaryTeal,
                  ),
                  Text(
                    isSinhala ? 'සතිපතා සාරාංශය' : 'Weekly Overview',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: CaregiverLonelinessTheme.textPrimary,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: CaregiverLonelinessTheme.primaryTealTint,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      weekRangeLabel,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: CaregiverLonelinessTheme.primaryTeal,
                      ),
                    ),
                  ),
                ],
              ),
              Text(
                isSinhala
                    ? 'සම්පූර්ණ විස්තර බැලීමට ඕනෑම දිනයක් ඔබන්න'
                    : 'Click any day to inspect full details',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: CaregiverLonelinessTheme.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final bool fitAllSeven = constraints.maxWidth >= 820;

              Widget buildDayTile(int i) {
                final d = days[i];
                final isSelected = i == selectedDayIndex;
                final riskVis = LonelinessRiskVisual.of(
                  d.risk,
                  isSinhala: isSinhala,
                );
                final isBestDay = lowestDayIndex == i;

                return Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => onSelectDay(i),
                    borderRadius: BorderRadius.circular(14),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? CaregiverLonelinessTheme.softSageBg
                            : CaregiverLonelinessTheme.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isSelected
                              ? CaregiverLonelinessTheme.primaryTeal
                              : CaregiverLonelinessTheme.primaryTealBorder,
                          width: isSelected ? 2.0 : 1.1,
                        ),
                        boxShadow: isSelected
                            ? [
                                BoxShadow(
                                  color: CaregiverLonelinessTheme.primaryTeal
                                      .withValues(alpha: 0.14),
                                  blurRadius: 12,
                                  offset: const Offset(0, 4),
                                ),
                              ]
                            : null,
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12.5),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Purple header bar
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 7,
                              ),
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    CaregiverLonelinessTheme.primaryTealDark,
                                    CaregiverLonelinessTheme.primaryVioletLight,
                                  ],
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Flexible(
                                    child: Text(
                                      _shortDayHeader(d.date),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                  if (isBestDay) ...[
                                    const SizedBox(width: 4),
                                    const Icon(
                                      LucideIcons.award,
                                      size: 12,
                                      color: Color(0xFFFDE68A),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 12,
                              ),
                              child: Column(
                                children: [
                                  Text(
                                    d.hasData
                                        ? '${d.avgPercent!.round()}%'
                                        : '—',
                                    style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w800,
                                      color: d.hasData
                                          ? CaregiverLonelinessTheme.textPrimary
                                          : CaregiverLonelinessTheme
                                                .textSecondary,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    d.hasData
                                        ? riskVis.label
                                        : (isSinhala ? 'දත්ත නැත' : 'No data'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: d.hasData
                                          ? riskVis.fg
                                          : CaregiverLonelinessTheme
                                                .textSecondary,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 3.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: CaregiverLonelinessTheme
                                          .primaryTealTint,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      d.hasData
                                          ? (isSinhala
                                                ? 'වේල් ${d.completedSessions}'
                                                : '${d.completedSessions} ${d.completedSessions == 1 ? 'session' : 'sessions'}')
                                          : (isSinhala
                                                ? 'අපේක්ෂිතයි'
                                                : 'Pending'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: CaregiverLonelinessTheme
                                            .primaryTeal,
                                      ),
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
                );
              }

              if (fitAllSeven) {
                return Row(
                  children: List.generate(7, (i) {
                    return Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(right: i == 6 ? 0 : 10),
                        child: buildDayTile(i),
                      ),
                    );
                  }),
                );
              }

              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: List.generate(7, (i) {
                    return Padding(
                      padding: EdgeInsets.only(right: i == 6 ? 0 : 10),
                      child: SizedBox(width: 124, child: buildDayTile(i)),
                    );
                  }),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
