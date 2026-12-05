import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../../../core/theme/app_colors.dart';
import '../../../domain/ai_behaviour_models.dart';

/// Paints normalized MediaPipe Pose & Hand landmarks cleanly onto a camera preview.
class AiLandmarkSkeletonPainter extends CustomPainter {
  final AiLandmarkOverlay overlay;

  const AiLandmarkSkeletonPainter(this.overlay);

  @override
  void paint(Canvas canvas, Size size) {
    if (!overlay.poseDetected &&
        overlay.normalizedPosePoints.isEmpty &&
        overlay.normalizedLeftHandPoints.isEmpty &&
        overlay.normalizedRightHandPoints.isEmpty) {
      return;
    }

    final bonePaint = Paint()
      ..color = const Color(0xFF5EEAD4).withValues(alpha: 0.90)
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;

    final jointPaint = Paint()
      ..color = const Color(0xFF6C3FC5)
      ..style = PaintingStyle.fill;

    final jointRingPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;

    // Draw pose points & upper-body skeleton connections using landmark index metadata [idx, x, y, vis]
    final poseMap = <int, Offset>{};
    for (final pt in overlay.normalizedPosePoints) {
      if (pt.length >= 3) {
        final idx = pt[0].toInt();
        final dx = pt[1].clamp(0.0, 1.0) * size.width;
        final dy = pt[2].clamp(0.0, 1.0) * size.height;
        poseMap[idx] = Offset(dx, dy);
      }
    }

    const connections = [
      (11, 12), // shoulders
      (11, 13),
      (13, 15), // left arm
      (12, 14),
      (14, 16), // right arm
      (11, 23),
      (12, 24),
      (23, 24), // torso
      (0, 11),
      (0, 12), // head-neck cue
    ];

    for (final pair in connections) {
      final p1 = poseMap[pair.$1];
      final p2 = poseMap[pair.$2];
      if (p1 != null && p2 != null) {
        canvas.drawLine(p1, p2, bonePaint);
      }
    }

    for (final pos in poseMap.values) {
      canvas.drawCircle(pos, 4.5, jointPaint);
      canvas.drawCircle(pos, 4.5, jointRingPaint);
    }

    final handPaint = Paint()
      ..color = const Color(0xFFF59E0B)
      ..style = PaintingStyle.fill;
    for (final handPts in [
      overlay.normalizedLeftHandPoints,
      overlay.normalizedRightHandPoints,
    ]) {
      for (final pt in handPts) {
        if (pt.length >= 2) {
          final pos = Offset(
            pt[0].clamp(0.0, 1.0) * size.width,
            pt[1].clamp(0.0, 1.0) * size.height,
          );
          canvas.drawCircle(pos, 3.0, handPaint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant AiLandmarkSkeletonPainter oldDelegate) =>
      oldDelegate.overlay != overlay;
}

/// Renders quality metadata, baseline badge, and grouped posture/movement/hand indicator cards.
class AiBehaviourReportView extends StatelessWidget {
  final AiBehaviourAnalysisReport report;
  final bool isSinhala;

  const AiBehaviourReportView({
    super.key,
    required this.report,
    required this.isSinhala,
  });

  @override
  Widget build(BuildContext context) {
    final posture =
        report.indicators.where((i) => i.category == 'body_posture').toList();
    final movement =
        report.indicators.where((i) => i.category == 'body_movement').toList();
    final hands =
        report.indicators.where((i) => i.category == 'hand_gestures').toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Report Context & Non-Diagnostic Guard Banner
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border, width: 1.3),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _StatusChip(
                    label: report.baselineStatus,
                    bg: report.baselineStatus == 'DEVIATION_NOTED'
                        ? const Color(0xFFFEF3C7)
                        : AppColors.lavenderBg,
                    fg: report.baselineStatus == 'DEVIATION_NOTED'
                        ? const Color(0xFFB45309)
                        : AppColors.primaryDeep,
                  ),
                  _StatusChip(
                    label: isSinhala
                        ? 'මූලික සැසි: ${report.baselineObservationsCount}/3'
                        : 'Baseline Sessions: ${report.baselineObservationsCount}/3',
                    bg: const Color(0xFFF1F5F9),
                    fg: AppColors.navy,
                  ),
                  _StatusChip(
                    label:
                        '${report.qualityContext.framesWithPose}/${report.qualityContext.framesProcessed} Pose Frames • ${report.qualityContext.recordingDurationSec.toStringAsFixed(1)}s',
                    bg: const Color(0xFFECFDF5),
                    fg: const Color(0xFF047857),
                  ),
                  if (!report.qualityContext.rawMediaRetained)
                    _StatusChip(
                      label: isSinhala
                          ? '🔒 Raw වීඩියෝ ගබඩා නොවේ'
                          : '🔒 No Raw Video Retained',
                      bg: const Color(0xFFEFF6FF),
                      fg: const Color(0xFF1D4ED8),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                '${report.qualityContext.qualityNote} ${report.qualityContext.cameraAngleNote}',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.body,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFAF8FF),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.lilac),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      LucideIcons.shieldAlert,
                      size: 15,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${report.nonDiagnosticNotice} ${report.methodologyDisclosure}',
                        style: const TextStyle(
                          fontSize: 11.2,
                          fontWeight: FontWeight.w600,
                          color: AppColors.navy,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        if (posture.isNotEmpty) ...[
          _IndicatorCategoryGroup(
            title: isSinhala
                ? '1. ශරීර ඉරියව් දර්ශක (Body Posture Indicators)'
                : '1. Body Posture Indicators',
            icon: LucideIcons.accessibility,
            accent: AppColors.primary,
            items: posture,
            isSinhala: isSinhala,
          ),
          const SizedBox(height: 14),
        ],
        if (movement.isNotEmpty) ...[
          _IndicatorCategoryGroup(
            title: isSinhala
                ? '2. ශරීර චලන දර්ශක (Body Movement Indicators)'
                : '2. Body Movement Indicators',
            icon: LucideIcons.activity,
            accent: const Color(0xFF0D9488),
            items: movement,
            isSinhala: isSinhala,
          ),
          const SizedBox(height: 14),
        ],
        if (hands.isNotEmpty)
          _IndicatorCategoryGroup(
            title: isSinhala
                ? '3. අත් චලන දර්ශක (Hand Gesture Indicators)'
                : '3. Hand Gesture Indicators',
            icon: LucideIcons.hand,
            accent: const Color(0xFF4F46E5),
            items: hands,
            isSinhala: isSinhala,
          ),
      ],
    );
  }
}

class _IndicatorCategoryGroup extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color accent;
  final List<AiBehaviourIndicator> items;
  final bool isSinhala;

  const _IndicatorCategoryGroup({
    required this.title,
    required this.icon,
    required this.accent,
    required this.items,
    required this.isSinhala,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border, width: 1.3),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, c) {
              final twoCol = c.maxWidth >= 680;
              if (!twoCol) {
                return Column(
                  children: items
                      .map(
                        (item) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _SingleIndicatorCard(
                            item: item,
                            accent: accent,
                            isSinhala: isSinhala,
                          ),
                        ),
                      )
                      .toList(),
                );
              }
              final rows = <Widget>[];
              for (int i = 0; i < items.length; i += 2) {
                rows.add(
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _SingleIndicatorCard(
                            item: items[i],
                            accent: accent,
                            isSinhala: isSinhala,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: i + 1 < items.length
                              ? _SingleIndicatorCard(
                                  item: items[i + 1],
                                  accent: accent,
                                  isSinhala: isSinhala,
                                )
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ),
                  ),
                );
              }
              return Column(children: rows);
            },
          ),
        ],
      ),
    );
  }
}

class _SingleIndicatorCard extends StatelessWidget {
  final AiBehaviourIndicator item;
  final Color accent;
  final bool isSinhala;

  const _SingleIndicatorCard({
    required this.item,
    required this.accent,
    required this.isSinhala,
  });

  Color _statusBg(String st) {
    switch (st) {
      case 'normal':
        return const Color(0xFFDCFCE7);
      case 'reduced':
      case 'increased':
      case 'changed':
        return const Color(0xFFFEF3C7);
      case 'baseline_establishing':
        return AppColors.lavenderBg;
      default:
        return const Color(0xFFF1F5F9);
    }
  }

  Color _statusFg(String st) {
    switch (st) {
      case 'normal':
        return const Color(0xFF15803D);
      case 'reduced':
      case 'increased':
      case 'changed':
        return const Color(0xFFB45309);
      case 'baseline_establishing':
        return AppColors.primaryDeep;
      default:
        return AppColors.body;
    }
  }

  @override
  Widget build(BuildContext context) {
    final confPct = (item.detectionConfidence * 100).round();
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: AppColors.surfaceSecondary,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              Text(
                item.indicatorName,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
              _StatusChip(
                label: item.status.toUpperCase(),
                bg: _statusBg(item.status),
                fg: _statusFg(item.status),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 6,
            children: [
              _MiniStat(
                label: isSinhala ? 'මිනුම' : 'Measured',
                value: '${item.measuredMetric.toStringAsFixed(2)} ${item.metricUnit}',
              ),
              _MiniStat(
                label: isSinhala ? 'විශ්වාසය' : 'Confidence',
                value: '$confPct%',
              ),
              _MiniStat(
                label: isSinhala ? 'කාලය' : 'Duration',
                value: '${item.observationDuration.toStringAsFixed(1)}s',
              ),
              if (item.baselineValue != null)
                _MiniStat(
                  label: 'Baseline',
                  value: item.baselineValue!.toStringAsFixed(2),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            item.explanation,
            style: const TextStyle(
              fontSize: 11.8,
              color: AppColors.navy,
              height: 1.38,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${item.dataSource} • ${item.limitations}',
            style: const TextStyle(
              fontSize: 10.5,
              color: AppColors.muted,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }
}

/// Explicitly displays the 4 separate Carevora data sources side-by-side without merging them.
class SeparatedProvenanceGrid extends StatelessWidget {
  final SeparatedResidentProvenanceView view;
  final bool isSinhala;

  const SeparatedProvenanceGrid({
    super.key,
    required this.view,
    required this.isSinhala,
  });

  @override
  Widget build(BuildContext context) {
    final cards = [
      _ProvenanceSourceCard(
        title: isSinhala ? '1. Camera AI (Posture & Movement)' : '1. Camera AI (Posture & Movement)',
        badge: view.latestCameraAi != null
            ? view.latestCameraAi!.baselineStatus
            : (isSinhala ? 'දත්ත නැත (Missing)' : 'No Session Yet'),
        detail: view.latestCameraAi != null
            ? '${view.latestCameraAi!.indicators.length} indicators (${view.latestCameraAi!.qualityContext.recordingDurationSec.toStringAsFixed(1)}s)'
            : (isSinhala ? 'Live Camera හෝ Video එකක් විශ්ලේෂණය කරන්න.' : 'Run Live Camera or Upload Video to measure.'),
        accent: AppColors.primary,
        icon: LucideIcons.video,
      ),
      _ProvenanceSourceCard(
        title: isSinhala ? '2. Facial Emotion AI (Existing)' : '2. Existing Facial Emotion AI',
        badge: view.existingFacialEmotionLabel ?? (isSinhala ? 'දත්ත නැත (Missing)' : 'Not Recorded'),
        detail: view.existingFacialScore != null
            ? 'Facial/Emotional score: ${view.existingFacialScore!.toStringAsFixed(1)}'
            : (isSinhala ? 'මුහුණේ හැඟීම් පමණි (ඉරියව් නොවේ)' : 'Facial affect module only (separate from posture).'),
        accent: const Color(0xFF0D9488),
        icon: LucideIcons.smile,
      ),
      _ProvenanceSourceCard(
        title: isSinhala ? '3. Social Audit (Existing)' : '3. Existing Social Audit',
        badge: view.existingSocialAuditScore != null
            ? 'Score ${view.existingSocialAuditScore!.toStringAsFixed(0)}'
            : (isSinhala ? 'දත්ත නැත (Missing)' : 'Awaiting Audit'),
        detail: view.existingSocialAuditDate != null
            ? 'Audit date: ${view.existingSocialAuditDate}'
            : (isSinhala ? 'සමාජ සබඳතා සත්කාරක වාර්තාව' : 'Social interaction caregiver observations.'),
        accent: const Color(0xFF4F46E5),
        icon: LucideIcons.users,
      ),
      _ProvenanceSourceCard(
        title: isSinhala ? '4. Caregiver / Doctor Manual Logs' : '4. Caregiver / Doctor Manual Logs',
        badge: '${view.manualObservationsCount} logs',
        detail: isSinhala
            ? 'වෙනස්වීම් සටහන්: ${view.manualChangedCount}'
            : '${view.manualChangedCount} changed/reduced manual entries.',
        accent: const Color(0xFFD97706),
        icon: LucideIcons.clipboardCheck,
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.lilac, width: 1.3),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isSinhala
                ? 'දත්ත මූලාශ්‍ර වෙන් වෙන්ව පෙන්වීම (Data Integrity — ඒකාබද්ධ රෝග විනිශ්චයක් නොවේ)'
                : 'Separated Resident Data Sources (Distinguishes Missing Data vs Normal — Never Merged Into One Diagnosis)',
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
            ),
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, c) {
              final twoCol = c.maxWidth >= 680;
              if (!twoCol) {
                return Column(
                  children: cards
                      .map((w) => Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: w,
                          ))
                      .toList(),
                );
              }
              return Column(
                children: [
                  Row(
                    children: [
                      Expanded(child: cards[0]),
                      const SizedBox(width: 10),
                      Expanded(child: cards[1]),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: cards[2]),
                      const SizedBox(width: 10),
                      Expanded(child: cards[3]),
                    ],
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _ProvenanceSourceCard extends StatelessWidget {
  final String title;
  final String badge;
  final String detail;
  final Color accent;
  final IconData icon;

  const _ProvenanceSourceCard({
    required this.title,
    required this.badge,
    required this.detail,
    required this.accent,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceSecondary,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 16, color: accent),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 11.8,
                    fontWeight: FontWeight.w800,
                    color: accent,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  badge,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  detail,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.body,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final String label;
  final Color bg;
  final Color fg;

  const _StatusChip({required this.label, required this.bg, required this.fg});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: fg),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String label;
  final String value;

  const _MiniStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Text(
        '$label: $value',
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: AppColors.navy,
        ),
      ),
    );
  }
}
