import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../../../core/theme/app_colors.dart';
import '../../../application/behaviour_patterns_service.dart';
import '../../../data/behaviour_patterns_catalog.dart';
import '../../../domain/behaviour_patterns_models.dart';

/// Scenario-based educational quiz & category-wise mastery tracker
/// for Caregivers and Doctors. Educational readiness only (not clinical diagnosis).
class BehaviourQuizMasteryView extends StatefulWidget {
  final Map<String, int> quizAnswers;
  final void Function(String scenarioId, int optionIndex) onAnswerSelected;
  final VoidCallback onResetQuiz;
  final bool isSinhala;

  const BehaviourQuizMasteryView({
    super.key,
    required this.quizAnswers,
    required this.onAnswerSelected,
    required this.onResetQuiz,
    required this.isSinhala,
  });

  @override
  State<BehaviourQuizMasteryView> createState() =>
      _BehaviourQuizMasteryViewState();
}

class _BehaviourQuizMasteryViewState extends State<BehaviourQuizMasteryView> {
  BehaviourCategory? _filterCategory;

  @override
  Widget build(BuildContext context) {
    final si = widget.isSinhala;
    final allScenarios = BehaviourPatternsCatalog.quizScenarios;
    final visibleScenarios = BehaviourPatternsCatalog.quizzesFor(_filterCategory);
    final masteryMap =
        BehaviourPatternsService.computeCategoryMastery(widget.quizAnswers);

    final totalCount = allScenarios.length;
    final answeredCount =
        allScenarios.where((q) => widget.quizAnswers.containsKey(q.id)).length;
    final correctCount = allScenarios
        .where((q) => widget.quizAnswers[q.id] == q.correctIndex)
        .length;
    final scorePct = answeredCount > 0
        ? ((correctCount / totalCount) * 100).round()
        : 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Score, Completion Progress & Category-Wise Mastery Card
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppColors.border, width: 1.4),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.05),
                blurRadius: 16,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 10,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: AppColors.primarySoft,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          LucideIcons.graduationCap,
                          color: AppColors.primary,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              si
                                  ? 'අවස්ථා පාදක පුහුණුව සහ ප්‍රගති මැනුම (Mastery Tracker)'
                                  : 'Scenario-Based Learning & Mastery Tracker',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: AppColors.navy,
                              ),
                            ),
                            Text(
                              si
                                  ? 'සැබෑ වැඩිහිටි සත්කාර අවස්ථා හඳුනාගැනීමේ පුහුණුව (වෛද්‍ය රෝග විනිශ්චයක් නොවේ).'
                                  : 'Educational scenarios to sharpen caregiver observation skills (not a clinical diagnosis tool).',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.body,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _MetricPill(
                        label: si ? 'ලකුණු' : 'Score',
                        value: '$correctCount / $totalCount ($scorePct%)',
                        color: AppColors.primary,
                      ),
                      _MetricPill(
                        label: si ? 'සම්පූර්ණයි' : 'Progress',
                        value: '$answeredCount / $totalCount',
                        color: const Color(0xFF0D9488),
                      ),
                      if (answeredCount > 0)
                        OutlinedButton.icon(
                          onPressed: widget.onResetQuiz,
                          icon: const Icon(LucideIcons.rotateCcw, size: 14),
                          label: Text(
                            si ? 'නැවත අරඹන්න' : 'Reset',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.primaryDeep,
                            side: const BorderSide(color: AppColors.border),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Category-Wise Mastery Grid
              LayoutBuilder(
                builder: (context, c) {
                  final wide = c.maxWidth >= 700;
                  final tiles = BehaviourCategory.values.map((cat) {
                    final stats = masteryMap[cat]!;
                    final ratio =
                        stats.total > 0 ? stats.correct / stats.total : 0.0;
                    return Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceSecondary,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(cat.icon, size: 15, color: cat.accentColor),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  cat.titleFor(si),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.navy,
                                  ),
                                ),
                              ),
                              Text(
                                '${(ratio * 100).round()}%',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: cat.accentColor,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(99),
                            child: LinearProgressIndicator(
                              value: ratio,
                              minHeight: 7,
                              backgroundColor: AppColors.border,
                              valueColor:
                                  AlwaysStoppedAnimation<Color>(cat.accentColor),
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            si
                                ? 'නිවැරදි: ${stats.correct}/${stats.total} • පිළිතුරු: ${stats.answered}/${stats.total}'
                                : '${stats.correct}/${stats.total} correct • ${stats.answered}/${stats.total} completed',
                            style: const TextStyle(
                              fontSize: 10.5,
                              color: AppColors.muted,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList();

                  if (!wide) {
                    return Column(
                      children: tiles
                          .map(
                            (t) => Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: t,
                            ),
                          )
                          .toList(),
                    );
                  }
                  return Row(
                    children: [
                      for (int i = 0; i < tiles.length; i++) ...[
                        Expanded(child: tiles[i]),
                        if (i < tiles.length - 1) const SizedBox(width: 10),
                      ],
                    ],
                  );
                },
              ),
              const SizedBox(height: 14),

              // Category filter pills
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    selected: _filterCategory == null,
                    label: Text(
                      si
                          ? 'සියලු අවස්ථා (${allScenarios.length})'
                          : 'All Scenarios (${allScenarios.length})',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: _filterCategory == null
                            ? Colors.white
                            : AppColors.navy,
                      ),
                    ),
                    selectedColor: AppColors.primary,
                    backgroundColor: AppColors.surfaceSecondary,
                    onSelected: (_) => setState(() => _filterCategory = null),
                  ),
                  ...BehaviourCategory.values.map((cat) {
                    final active = _filterCategory == cat;
                    return ChoiceChip(
                      selected: active,
                      label: Text(
                        '${cat.shortCode()}. ${cat.title}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: active ? Colors.white : AppColors.navy,
                        ),
                      ),
                      selectedColor: cat.accentColor,
                      backgroundColor: AppColors.surfaceSecondary,
                      onSelected: (_) =>
                          setState(() => _filterCategory = cat),
                    );
                  }),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 2. Scenario Quiz Cards
        ...List.generate(visibleScenarios.length, (idx) {
          final item = visibleScenarios[idx];
          final chosen = widget.quizAnswers[item.id];
          final isAnswered = chosen != null;
          final isCorrect = chosen == item.correctIndex;
          final options = item.options(si);

          return Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isAnswered
                    ? (isCorrect
                        ? const Color(0xFF86EFAC)
                        : const Color(0xFFFCD34D))
                    : AppColors.border,
                width: 1.4,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: item.category.accentColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        item.category.titleFor(si),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: item.category.accentColor,
                        ),
                      ),
                    ),
                    if (isAnswered)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: isCorrect
                              ? const Color(0xFFDCFCE7)
                              : const Color(0xFFFEF3C7),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          isCorrect
                              ? (si ? '✓ නිවැරදියි' : '✓ Correct')
                              : (si ? 'සමාලෝචනය' : 'Review Explanation'),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: isCorrect
                                ? const Color(0xFF15803D)
                                : const Color(0xFFB45309),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),

                // Realistic Scenario Box
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.lavenderBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.lilac),
                  ),
                  child: Text(
                    item.scenario(si),
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.navy,
                      height: 1.45,
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                Text(
                  item.question(si),
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                  ),
                ),
                const SizedBox(height: 10),

                ...List.generate(options.length, (optIdx) {
                  final selected = chosen == optIdx;
                  final correctOpt = optIdx == item.correctIndex;
                  Color border = AppColors.border;
                  Color bg = AppColors.surfaceSecondary;
                  Color textClr = AppColors.navy;

                  if (isAnswered) {
                    if (correctOpt) {
                      border = const Color(0xFF16A34A);
                      bg = const Color(0xFFF0FDF4);
                      textClr = const Color(0xFF166534);
                    } else if (selected && !correctOpt) {
                      border = const Color(0xFFDC2626);
                      bg = const Color(0xFFFEF2F2);
                      textClr = const Color(0xFF991B1B);
                    }
                  }

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: InkWell(
                      onTap: () => widget.onAnswerSelected(item.id, optIdx),
                      borderRadius: BorderRadius.circular(12),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          color: bg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: border,
                            width: (selected || (isAnswered && correctOpt))
                                ? 1.6
                                : 1.0,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              isAnswered && correctOpt
                                  ? LucideIcons.circleCheck
                                  : (selected
                                      ? LucideIcons.circleX
                                      : LucideIcons.circle),
                              size: 16,
                              color: isAnswered && correctOpt
                                  ? const Color(0xFF16A34A)
                                  : (selected
                                      ? const Color(0xFFDC2626)
                                      : AppColors.muted),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                options[optIdx],
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: (selected ||
                                          (isAnswered && correctOpt))
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: textClr,
                                  height: 1.35,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),

                if (isAnswered) ...[
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0FDF4),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFF86EFAC)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          LucideIcons.lightbulb,
                          size: 16,
                          color: Color(0xFF15803D),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            item.explanation(si),
                            style: const TextStyle(
                              fontSize: 12.2,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF166534),
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          );
        }),
      ],
    );
  }
}

class _MetricPill extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _MetricPill({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
            ),
          ),
        ],
      ),
    );
  }
}
