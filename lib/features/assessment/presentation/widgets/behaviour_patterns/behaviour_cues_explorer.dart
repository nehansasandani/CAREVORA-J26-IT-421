import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../../../core/theme/app_colors.dart';
import '../../../data/behaviour_patterns_catalog.dart';
import '../../../domain/behaviour_patterns_models.dart';

/// Displays the 4 Behaviour Pattern categories with custom local illustrations
/// and dedicated Look-for Care Cues guidance for every sub-behaviour.
class BehaviourCuesExplorer extends StatefulWidget {
  final BehaviourCategory selectedCategory;
  final ValueChanged<BehaviourCategory> onCategoryChanged;
  final void Function(BehaviourCategory category, String behaviourId)
      onQuickRecord;
  final bool isSinhala;

  const BehaviourCuesExplorer({
    super.key,
    required this.selectedCategory,
    required this.onCategoryChanged,
    required this.onQuickRecord,
    required this.isSinhala,
  });

  @override
  State<BehaviourCuesExplorer> createState() => _BehaviourCuesExplorerState();
}

class _BehaviourCuesExplorerState extends State<BehaviourCuesExplorer> {
  String? _selectedBehaviourId;

  BehaviourCueGuide _activeGuide(List<BehaviourCueGuide> guides) {
    return guides.firstWhere(
      (g) => g.id == _selectedBehaviourId,
      orElse: () => guides.first,
    );
  }

  @override
  Widget build(BuildContext context) {
    final si = widget.isSinhala;
    final guides = BehaviourPatternsCatalog.guidesFor(widget.selectedCategory);
    final activeGuide = _activeGuide(guides);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Responsive 4 Category Overview Cards (2x2 desktop, stacked mobile)
        LayoutBuilder(
          builder: (context, constraints) {
            final isTwoCol = constraints.maxWidth >= 760;
            if (!isTwoCol) {
              return Column(
                children: BehaviourCategory.values.map((cat) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _buildCategoryCard(cat, si),
                  );
                }).toList(),
              );
            }
            return Column(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _buildCategoryCard(
                        BehaviourCategory.bodyPosture,
                        si,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: _buildCategoryCard(
                        BehaviourCategory.gestureMovement,
                        si,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _buildCategoryCard(
                        BehaviourCategory.socialInteraction,
                        si,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: _buildCategoryCard(
                        BehaviourCategory.nonVerbalEmotional,
                        si,
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 20),

        // 2. Dedicated Look-for Care Cues Explorer for Active Category
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: widget.selectedCategory.accentColor.withValues(alpha: 0.30),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.06),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Section Header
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
                          color: widget.selectedCategory.accentColor
                              .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          LucideIcons.searchCheck,
                          color: widget.selectedCategory.accentColor,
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
                                  ? 'නිරීක්ෂණ ඉඟි (Look-for Care Cues) — ${widget.selectedCategory.shortCode()}'
                                  : 'Look-for Care Cues — ${widget.selectedCategory.title}',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: AppColors.navy,
                              ),
                            ),
                            Text(
                              si
                                  ? 'එක් එක් හැසිරීම සඳහා සාමාන්‍ය vs වෙනස් වූ ලක්ෂණ හඳුනාගන්න (රෝග විනිශ්චයක් නොවේ).'
                                  : 'Select any behaviour below to view structured observation cues & context (non-diagnostic).',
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
                  ElevatedButton.icon(
                    onPressed: () => widget.onQuickRecord(
                      widget.selectedCategory,
                      activeGuide.id,
                    ),
                    icon: const Icon(LucideIcons.plus, size: 15),
                    label: Text(
                      si
                          ? 'මෙම හැසිරීම සටහන් කරන්න'
                          : 'Record This Behaviour',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 0,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Behaviour selector pills
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: guides.map((g) {
                  final selected = g.id == activeGuide.id;
                  return ChoiceChip(
                    selected: selected,
                    label: Text(
                      g.title(si),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight:
                            selected ? FontWeight.w800 : FontWeight.w600,
                        color: selected ? Colors.white : AppColors.navy,
                      ),
                    ),
                    selectedColor: widget.selectedCategory.accentColor,
                    backgroundColor: AppColors.surfaceSecondary,
                    side: BorderSide(
                      color: selected
                          ? widget.selectedCategory.accentColor
                          : AppColors.border,
                    ),
                    onSelected: (_) =>
                        setState(() => _selectedBehaviourId = g.id),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),

              // 5 Structured Care Cue Cards
              LayoutBuilder(
                builder: (context, c) {
                  final twoCols = c.maxWidth >= 700;
                  final cards = [
                    _CueDetailTile(
                      icon: LucideIcons.eye,
                      tint: AppColors.primary,
                      bgTint: AppColors.lavenderBg,
                      heading: si
                          ? '1. සත්කාරකයින් නිරීක්ෂණය කළ යුතු දේ'
                          : '1. What Caregivers Should Observe',
                      body: activeGuide.whatToObserve(si),
                    ),
                    _CueDetailTile(
                      icon: LucideIcons.circleCheck,
                      tint: const Color(0xFF16A34A),
                      bgTint: const Color(0xFFF0FDF4),
                      heading: si
                          ? '2. සාමාන්‍ය රටාව කෙබඳු විය හැකිද'
                          : '2. What a Normal Pattern Looks Like',
                      body: activeGuide.normalPattern(si),
                    ),
                    _CueDetailTile(
                      icon: LucideIcons.alertCircle,
                      tint: const Color(0xFFD97706),
                      bgTint: const Color(0xFFFFFBEB),
                      heading: si
                          ? '3. අසාමාන්‍ය හෝ වෙනස් වූ රටාවක්'
                          : '3. Unusual or Changed Pattern Cues',
                      body: activeGuide.unusualPattern(si),
                    ),
                    _CueDetailTile(
                      icon: LucideIcons.clipboardCheck,
                      tint: const Color(0xFF2563EB),
                      bgTint: const Color(0xFFEFF6FF),
                      heading: si
                          ? '4. නිරීක්ෂණයක් සටහන් කළ යුතු අවස්ථාව'
                          : '4. When to Record an Observation',
                      body: activeGuide.whenToRecord(si),
                    ),
                    _CueDetailTile(
                      icon: LucideIcons.sparkles,
                      tint: const Color(0xFF7C3AED),
                      bgTint: const Color(0xFFFAF5FF),
                      heading: si
                          ? '5. වැදගත් පසුබිම් සාධක (Contextual Factors)'
                          : '5. Important Contextual Factors',
                      body: activeGuide.contextualFactors(si),
                    ),
                  ];

                  if (!twoCols) {
                    return Column(
                      children: cards
                          .map(
                            (w) => Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: w,
                            ),
                          )
                          .toList(),
                    );
                  }
                  return Column(
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: cards[0]),
                          const SizedBox(width: 10),
                          Expanded(child: cards[1]),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: cards[2]),
                          const SizedBox(width: 10),
                          Expanded(child: cards[3]),
                        ],
                      ),
                      const SizedBox(height: 10),
                      cards[4],
                    ],
                  );
                },
              ),
              const SizedBox(height: 12),

              // Non-diagnostic clinical reminder
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      LucideIcons.shieldAlert,
                      size: 15,
                      color: AppColors.primaryDeep,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        si
                            ? 'වැදගත්: මෙම නිරීක්ෂණ ඉඟි සත්කාරක අවධානය සඳහා පමණි; කිසිදු හැසිරීමක් ස්වයංක්‍රීයව වෛද්‍ය රෝග තත්ත්වයක් ලෙස වර්ග නොකරයි.'
                            : 'Care Integrity Note: These cues support structured care awareness only—never classify an isolated behaviour change as a medical condition.',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.body,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCategoryCard(BehaviourCategory cat, bool si) {
    final isSelected = widget.selectedCategory == cat;
    final guides = BehaviourPatternsCatalog.guidesFor(cat);

    return InkWell(
      onTap: () {
        widget.onCategoryChanged(cat);
        setState(() => _selectedBehaviourId = guides.first.id);
      },
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? cat.accentColor : AppColors.border,
            width: isSelected ? 2.0 : 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: (isSelected ? cat.accentColor : AppColors.primary)
                  .withValues(alpha: isSelected ? 0.14 : 0.04),
              blurRadius: isSelected ? 18 : 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Local Custom Illustration Banner (16:9 clean frame)
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.asset(
                      cat.localIllustrationAsset,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(
                        color: AppColors.lavenderBg,
                        child: Center(
                          child: Icon(
                            cat.icon,
                            size: 42,
                            color: cat.accentColor,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 10,
                      left: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: cat.accentColor.withValues(alpha: 0.92),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          'Category ${cat.shortCode()}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                    if (isSelected)
                      Positioned(
                        top: 10,
                        right: 10,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.94),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                LucideIcons.checkCircle2,
                                size: 12,
                                color: cat.accentColor,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                si ? 'තෝරා ඇත' : 'Viewing Cues',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: cat.accentColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            Row(
              children: [
                Icon(cat.icon, size: 18, color: cat.accentColor),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    cat.titleFor(si),
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.navy,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              cat.summaryFor(si),
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.body,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 10),

            // Sub-behaviours compact pills
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: guides.map((g) {
                return InkWell(
                  onTap: () {
                    widget.onCategoryChanged(cat);
                    setState(() => _selectedBehaviourId = g.id);
                  },
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.lavenderBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.lilac),
                    ),
                    child: Text(
                      g.titleEn,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.navy,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }
}

class _CueDetailTile extends StatelessWidget {
  final IconData icon;
  final Color tint;
  final Color bgTint;
  final String heading;
  final String body;

  const _CueDetailTile({
    required this.icon,
    required this.tint,
    required this.bgTint,
    required this.heading,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: bgTint,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tint.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: tint),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  heading,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: tint,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            body,
            style: const TextStyle(
              fontSize: 12.2,
              color: AppColors.navy,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}
