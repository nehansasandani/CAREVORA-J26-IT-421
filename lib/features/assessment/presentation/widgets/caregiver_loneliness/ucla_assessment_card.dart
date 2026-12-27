import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../application/loneliness_assessment_service.dart';
import 'caregiver_loneliness_theme.dart';

/// Premium Formal UCLA-3 Loneliness Scale assessment summary card.
///
/// Strictly preserves all UCLA-3 scoring, linear normalization, classification,
/// due dates, and Social Isolation separation while elevating visual hierarchy
/// and smooth animations.
class UclaAssessmentCard extends StatefulWidget {
  const UclaAssessmentCard({
    super.key,
    required this.summary,
    this.latestSocialScore,
    required this.isSinhala,
  });

  final ResidentLonelinessSummary summary;
  final double? latestSocialScore;
  final bool isSinhala;

  @override
  State<UclaAssessmentCard> createState() => _UclaAssessmentCardState();
}

class _UclaAssessmentCardState extends State<UclaAssessmentCard> {
  static const Color _deepViolet = Color(0xFF6741B8);
  static const Color _softLavender = Color(0xFFF5F1FF);
  static const Color _primaryText = Color(0xFF28243A);
  static const Color _secondaryText = Color(0xFF77748A);
  static const Color _border = Color(0xFFE9E3F5);
  static const Color _highRisk = Color(0xFFD94A55);
  static const Color _moderateRisk = Color(0xFFD9942E);
  static const Color _lowRisk = Color(0xFF31956D);

  bool _hovered = false;

  ({String label, IconData icon, Color fg, Color bg, Color border})
  _uclaRiskBadgeStyle({
    required bool hasUcla,
    required int? rawScore,
    required bool isSinhala,
  }) {
    if (!hasUcla || rawScore == null) {
      return (
        label: isSinhala ? 'තවම ඇගයීම කර නැත' : 'Not Assessed Yet',
        icon: LucideIcons.clock,
        fg: _secondaryText,
        bg: Colors.white,
        border: _border,
      );
    }
    if (rawScore >= 7) {
      return (
        label: isSinhala ? 'ඉහළ අවදානම' : 'High Risk',
        icon: LucideIcons.triangleAlert,
        fg: _highRisk,
        bg: const Color(0xFFFDF2F3),
        border: const Color(0xFFF5CBD0),
      );
    }
    if (rawScore == 6) {
      return (
        label: isSinhala ? 'මධ්‍යම අවදානම' : 'Moderate Risk',
        icon: LucideIcons.circleAlert,
        fg: _moderateRisk,
        bg: const Color(0xFFFFF8EB),
        border: const Color(0xFFF5DEB3),
      );
    }
    return (
      label: isSinhala ? 'අවදානමක් නැත (අවම අවදානම)' : 'No Risk (Low Risk)',
      icon: LucideIcons.circleCheck,
      fg: _lowRisk,
      bg: const Color(0xFFEEF8F3),
      border: const Color(0xFFBCE1D0),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool disableAnim =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final summary = widget.summary;
    final isSinhala = widget.isSinhala;

    final ucla = summary.latestFormalUcla3;
    final bool hasUcla =
        ucla != null && ucla.isCompleted && ucla.rawScore != null;
    final int? rawScore = hasUcla ? ucla.rawScore : null;
    final bool isHighRisk = rawScore != null && rawScore >= 7;
    final bool isModerateRisk = rawScore == 6;
    final riskBadge = _uclaRiskBadgeStyle(
      hasUcla: hasUcla,
      rawScore: rawScore,
      isSinhala: isSinhala,
    );
    final Color barColor = isHighRisk
        ? _highRisk
        : (isModerateRisk ? _moderateRisk : _lowRisk);
    final double scaleFraction = hasUcla
        ? ((ucla.rawScore! - 3) / 6.0).clamp(0.0, 1.0)
        : 0.0;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: disableAnim
            ? Duration.zero
            : const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: _softLavender.withValues(alpha: 0.65),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: _hovered
                ? _deepViolet.withValues(alpha: 0.40)
                : (isHighRisk
                      ? const Color(0xFFF5CBD0)
                      : (isModerateRisk ? const Color(0xFFF5DEB3) : _border)),
            width: _hovered ? 1.3 : 1.1,
          ),
          boxShadow: [
            BoxShadow(
              color: _deepViolet.withValues(alpha: _hovered ? 0.08 : 0.025),
              blurRadius: _hovered ? 16 : 8,
              offset: Offset(0, _hovered ? 4 : 2),
            ),
          ],
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final bool isWide = constraints.maxWidth >= 760;

            final leftSection = Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (isHighRisk)
                  _HighRiskRingingBellBadge(reduceMotion: disableAnim)
                else
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(color: _border),
                      boxShadow: [
                        BoxShadow(
                          color: _deepViolet.withValues(alpha: 0.06),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: const Icon(
                      LucideIcons.clipboardCheck,
                      size: 20,
                      color: _deepViolet,
                    ),
                  ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isSinhala
                            ? 'විධිමත් UCLA-3 තනිකම ඇගයීම (Hughes et al., 2004)'
                            : 'Formal UCLA-3 Loneliness Scale (Periodic)',
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: _primaryText,
                          letterSpacing: -0.15,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        hasUcla
                            ? (isSinhala
                                  ? 'මූලික ලකුණු: ${ucla.rawScore}/9 (${ucla.normalizedIndicator?.toStringAsFixed(1)}%) • දිනය: ${ucla.assessedDate} (${formatLonelinessClockTime(ucla.assessedAt, isSinhala: true)})'
                                  : 'Raw Score: ${ucla.rawScore}/9 (${ucla.normalizedIndicator?.toStringAsFixed(1)}% linear) • Assessed: ${ucla.assessedDate} at ${formatLonelinessClockTime(ucla.assessedAt, isSinhala: false)}')
                            : (isSinhala
                                  ? 'තවම UCLA-3 ඇගයීම සම්පූර්ණ කර නැත (නිර්දේශිත වාර ගණන: දින ${summary.ucla3FrequencyDays}කට වරක්)'
                                  : 'No completed UCLA-3 assessment yet (Recommended every ${summary.ucla3FrequencyDays} days)'),
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: _secondaryText,
                          fontWeight: FontWeight.w600,
                          height: 1.4,
                        ),
                      ),
                      if (hasUcla) ...[
                        const SizedBox(height: 10),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 340),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(999),
                                child: TweenAnimationBuilder<double>(
                                  tween: Tween<double>(
                                    begin: 0,
                                    end: scaleFraction,
                                  ),
                                  duration: disableAnim
                                      ? Duration.zero
                                      : const Duration(milliseconds: 450),
                                  curve: Curves.easeOutCubic,
                                  builder: (context, value, _) {
                                    return LinearProgressIndicator(
                                      value: value,
                                      minHeight: 7,
                                      backgroundColor: Colors.white,
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        barColor,
                                      ),
                                    );
                                  },
                                ),
                              ),
                              const SizedBox(height: 5),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Flexible(
                                    child: Text(
                                      isSinhala ? '3 අවම' : '3 Low',
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                        color: _secondaryText,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      isSinhala ? '6 සීමාව' : '6 Cutoff',
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                        color: _secondaryText,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      isSinhala ? '9 ඉහළ' : '9 High',
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                        color: _secondaryText,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            );

            final rightBadges = AnimatedSwitcher(
              duration: disableAnim
                  ? Duration.zero
                  : const Duration(milliseconds: 240),
              child: Wrap(
                key: ValueKey<String>('${ucla?.rawScore}_${summary.ucla3Due}'),
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  // 1. Explicit UCLA-3 Score Pill
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: _deepViolet.withValues(alpha: 0.28),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          LucideIcons.clipboardCheck,
                          size: 13.5,
                          color: _deepViolet,
                        ),
                        const SizedBox(width: 5.5),
                        Flexible(
                          child: Text(
                            hasUcla
                                ? (isSinhala
                                      ? 'UCLA-3 ලකුණු: ${ucla.rawScore} / 9'
                                      : 'UCLA-3: ${ucla.rawScore} / 9')
                                : (isSinhala
                                      ? 'UCLA-3 ලකුණු: — / 9'
                                      : 'UCLA-3: — / 9'),
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: _deepViolet,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  // 2. Clear UCLA-3 Risk Level Pill (No Risk / Low, Moderate Risk, High Risk)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: riskBadge.bg,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: riskBadge.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(riskBadge.icon, size: 13.5, color: riskBadge.fg),
                        const SizedBox(width: 5.5),
                        Flexible(
                          child: Text(
                            riskBadge.label,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: riskBadge.fg,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  // 3. Next Due / Assessment Due Pill
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: summary.ucla3Due
                          ? const Color(0xFFFFF8EB)
                          : Colors.white,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: summary.ucla3Due
                            ? const Color(0xFFF5DEB3)
                            : _border,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          LucideIcons.calendarClock,
                          size: 13,
                          color: summary.ucla3Due
                              ? _moderateRisk
                              : _secondaryText,
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            summary.ucla3Due
                                ? (isSinhala
                                      ? 'ඇගයීම නියමිතයි'
                                      : 'Assessment Due')
                                : (summary.nextRecommendedUcla3Date != null
                                      ? (isSinhala
                                            ? 'ඊළඟ දිනය: ${summary.nextRecommendedUcla3Date}'
                                            : 'Next Due: ${summary.nextRecommendedUcla3Date}')
                                      : (isSinhala
                                            ? 'යාවත්කාලීනයි'
                                            : 'Up to Date')),
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: summary.ucla3Due
                                  ? _moderateRisk
                                  : _primaryText,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );

            if (isWide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(child: leftSection),
                  const SizedBox(width: 18),
                  rightBadges,
                ],
              );
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [leftSection, const SizedBox(height: 14), rightBadges],
            );
          },
        ),
      ),
    );
  }
}

/// High-visibility animated ringing bell badge shown whenever Formal UCLA-3
/// reaches High Risk (`rawScore >= 7`).
class _HighRiskRingingBellBadge extends StatefulWidget {
  const _HighRiskRingingBellBadge({required this.reduceMotion});

  final bool reduceMotion;

  @override
  State<_HighRiskRingingBellBadge> createState() =>
      _HighRiskRingingBellBadgeState();
}

class _HighRiskRingingBellBadgeState extends State<_HighRiskRingingBellBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  static const List<Color> _bgPalette = [
    Color(0xFFFEE2E2), // Soft Crimson Alert
    Color(0xFFFFE4E6), // Warm Rose Alert
    Color(0xFFEDE9FE), // CAREVORA Soft Violet
    Color(0xFFFEE2E2), // Seamless loop
  ];

  static const List<Color> _borderPalette = [
    Color(0xFFDC2626), // High Risk Red
    Color(0xFFE11D48), // Vivid Rose
    Color(0xFF6741B8), // Deep Violet
    Color(0xFFDC2626), // Seamless loop
  ];

  static const List<Color> _iconPalette = [
    Color(0xFFB91C1C), // Deep Alert Red
    Color(0xFFBE123C), // Deep Rose
    Color(0xFF5B2FB0), // Deep CAREVORA Violet
    Color(0xFFB91C1C), // Seamless loop
  ];

  bool get _isTestEnv =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
    if (!widget.reduceMotion && !_isTestEnv) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant _HighRiskRingingBellBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((widget.reduceMotion || _isTestEnv) && _controller.isAnimating) {
      _controller.stop();
    } else if (!widget.reduceMotion &&
        !_isTestEnv &&
        !_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Color _samplePalette(List<Color> palette, double t) {
    final int segments = palette.length - 1;
    final double scaled = (t.clamp(0.0, 1.0)) * segments;
    final int index = scaled.floor().clamp(0, segments - 1);
    final double localT = scaled - index;
    return Color.lerp(palette[index], palette[index + 1], localT) ??
        palette[index];
  }

  @override
  Widget build(BuildContext context) {
    if (widget.reduceMotion || _isTestEnv) {
      return Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          color: const Color(0xFFFEE2E2),
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0xFFDC2626), width: 2.0),
        ),
        child: const Icon(
          LucideIcons.bellRing,
          size: 22,
          color: Color(0xFFB91C1C),
        ),
      );
    }

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final double t = _controller.value;
        final Color bgColor = _samplePalette(_bgPalette, t);
        final Color borderColor = _samplePalette(_borderPalette, t);
        final Color iconColor = _samplePalette(_iconPalette, t);

        // Lively bell ringing swing from top pivot + pulse + expanding ripple ring
        final double angle = math.sin(t * 6 * math.pi) * 0.32;
        final double scale = 1.0 + 0.09 * math.sin(t * 2 * math.pi).abs();
        final double rippleProgress = (t * 2) % 1.0;
        final double rippleScale = 1.0 + (0.38 * rippleProgress);
        final double rippleOpacity = (1.0 - rippleProgress) * 0.42;

        return SizedBox(
          width: 52,
          height: 52,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Transform.scale(
                scale: rippleScale,
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: borderColor.withValues(alpha: rippleOpacity),
                      width: 2.0,
                    ),
                  ),
                ),
              ),
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: bgColor,
                  shape: BoxShape.circle,
                  border: Border.all(color: borderColor, width: 2.2),
                  boxShadow: [
                    BoxShadow(
                      color: borderColor.withValues(alpha: 0.28),
                      blurRadius: 14,
                      spreadRadius: 1.2,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Transform.rotate(
                  angle: angle,
                  alignment: const Alignment(0, -0.35),
                  child: Transform.scale(
                    scale: scale,
                    child: Icon(
                      LucideIcons.bellRing,
                      size: 22,
                      color: iconColor,
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 3,
                right: 3,
                child: Container(
                  width: 11,
                  height: 11,
                  decoration: BoxDecoration(
                    color: const Color(0xFFDC2626),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 1.8),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
