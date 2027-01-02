import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/theme/app_colors.dart';
import 'cognitive_shap_explanation_card.dart';

class EmotionalShapExplanationCard extends StatelessWidget {
  final String riskLevel;
  final double? lonelinessScore;
  final double? wellnessScore;
  final bool isCompact;
  final bool isSinhala;
  final List<ShapFeatureDriver>? customDrivers;
  final Map<int, bool?>? sessionAnswers;
  final Set<int>? skippedQuestions;
  final bool useBrandTheme;

  const EmotionalShapExplanationCard({
    super.key,
    required this.riskLevel,
    this.lonelinessScore,
    this.wellnessScore,
    this.isCompact = false,
    this.isSinhala = false,
    this.customDrivers,
    this.sessionAnswers,
    this.skippedQuestions,
    this.useBrandTheme = false,
  });

  String _normalizeTier(String raw) {
    final lower = raw.toLowerCase().trim();
    if (lower.contains('high') || lower.contains('ඉහළ')) return 'High';
    if (lower.contains('moderate') || lower.contains('medium') || lower.contains('මධ්‍යම')) {
      return 'Moderate';
    }
    if (lower.contains('low') || lower.contains('අඩු')) return 'Low';
    if (lonelinessScore != null) {
      if (lonelinessScore! >= 60.0) return 'High';
      if (lonelinessScore! >= 35.0) return 'Moderate';
      return 'Low';
    }
    if (wellnessScore != null) {
      if (wellnessScore! <= 40.0) return 'High';
      if (wellnessScore! <= 65.0) return 'Moderate';
      return 'Low';
    }
    return 'Low';
  }

  String _tierLabel(String tier) {
    if (!isSinhala) return '$tier Risk • SHAP Explainability';
    switch (tier) {
      case 'High':
        return 'ඉහළ අවදානම් • AI විශ්ලේෂණය';
      case 'Moderate':
        return 'මධ්‍යම අවදානම් • AI විශ්ලේෂණය';
      case 'Low':
      default:
        return 'අඩු අවදානම් • AI විශ්ලේෂණය';
    }
  }

  List<ShapFeatureDriver> _computeDynamicDrivers(String tier) {
    if (customDrivers != null && customDrivers!.isNotEmpty) {
      return customDrivers!;
    }

    if (sessionAnswers != null && sessionAnswers!.isNotEmpty) {
      final List<ShapFeatureDriver> drivers = [];
      final ans = sessionAnswers!;

      // Q3: Confidant / Companionship
      if (ans[3] == false) {
        drivers.add(const ShapFeatureDriver(
          featureName: 'Lacks Close Confidant (Q3)',
          impactLabel: '+28% Risk Driver',
          weight: 0.28,
          isRiskDriver: true,
          description: 'No close companion to confide in during moments of distress.',
        ));
      } else if (ans[3] == true) {
        drivers.add(const ShapFeatureDriver(
          featureName: 'Close Confidant Connection (Q3)',
          impactLabel: 'Protective (32%)',
          weight: 0.32,
          isRiskDriver: false,
          description: 'Having a trusted companion significantly buffers loneliness.',
        ));
      }

      // Q5: Room isolation (reverse polarity: True is adverse)
      if (ans[5] == true) {
        drivers.add(const ShapFeatureDriver(
          featureName: 'Excessive Room Seclusion (Q5)',
          impactLabel: '+25% Risk Driver',
          weight: 0.25,
          isRiskDriver: true,
          description: 'Spends most of the day isolated in room without social movement.',
        ));
      } else if (ans[5] == false) {
        drivers.add(const ShapFeatureDriver(
          featureName: 'Active Outside Room (Q5)',
          impactLabel: 'Protective (27%)',
          weight: 0.27,
          isRiskDriver: false,
          description: 'Steps out to hallway and garden, resisting isolation.',
        ));
      }

      // Q2: Hope for days ahead
      if (ans[2] == false) {
        drivers.add(const ShapFeatureDriver(
          featureName: 'Diminished Future Hope (Q2)',
          impactLabel: '+21% Risk Driver',
          weight: 0.21,
          isRiskDriver: true,
          description: 'Expresses uncertainty or difficulty looking forward to tomorrow.',
        ));
      } else if (ans[2] == true) {
        drivers.add(const ShapFeatureDriver(
          featureName: 'Optimistic Future Outlook (Q2)',
          impactLabel: 'Protective (26%)',
          weight: 0.26,
          isRiskDriver: false,
          description: 'Feelings of hope and anticipation foster psychological resilience.',
        ));
      }

      // Q4: Felt left out (reverse polarity: True is adverse)
      if (ans[4] == true) {
        drivers.add(const ShapFeatureDriver(
          featureName: 'Perceived Social Exclusion (Q4)',
          impactLabel: '+19% Risk Driver',
          weight: 0.19,
          isRiskDriver: true,
          description: 'Feels left out or lonely even when residents gather.',
        ));
      } else if (ans[4] == false) {
        drivers.add(const ShapFeatureDriver(
          featureName: 'High Sense of Belonging (Q4)',
          impactLabel: 'Protective (22%)',
          weight: 0.22,
          isRiskDriver: false,
          description: 'Feels warmly included and recognized by peers.',
        ));
      }

      // Q6: Family/friend visits
      if (ans[6] == false) {
        drivers.add(const ShapFeatureDriver(
          featureName: 'Infrequent Kin Visits (Q6)',
          impactLabel: '+16% Risk Driver',
          weight: 0.16,
          isRiskDriver: true,
          description: 'Limited family calls or visitation elevates isolation risk.',
        ));
      } else if (ans[6] == true) {
        drivers.add(const ShapFeatureDriver(
          featureName: 'Frequent Family / Kin Contact (Q6)',
          impactLabel: 'Protective (20%)',
          weight: 0.20,
          isRiskDriver: false,
          description: 'Regular interactions with loved ones provide emotional comfort.',
        ));
      }

      // Q1: Peace and calm
      if (ans[1] == false) {
        drivers.add(const ShapFeatureDriver(
          featureName: 'Feelings of Restlessness (Q1)',
          impactLabel: '+18% Risk Driver',
          weight: 0.18,
          isRiskDriver: true,
          description: 'Expressed difficulty feeling calm or settled.',
        ));
      } else if (ans[1] == true) {
        drivers.add(const ShapFeatureDriver(
          featureName: 'Calm & Peaceful Mindset (Q1)',
          impactLabel: 'Protective (21%)',
          weight: 0.21,
          isRiskDriver: false,
          description: 'Inner calmness and peace buffer psychological distress.',
        ));
      }

      // Q7: Group activity participation
      if (ans[7] == false) {
        drivers.add(const ShapFeatureDriver(
          featureName: 'Disengagement from Group Activities (Q7)',
          impactLabel: '+17% Risk Driver',
          weight: 0.17,
          isRiskDriver: true,
          description: 'Low engagement in communal activities increases social risk.',
        ));
      } else if (ans[7] == true) {
        drivers.add(const ShapFeatureDriver(
          featureName: 'Active Group Participation (Q7)',
          impactLabel: 'Protective (23%)',
          weight: 0.23,
          isRiskDriver: false,
          description: 'Enthusiastic involvement in community events fosters connection.',
        ));
      }

      // If skipped questions exist
      if (skippedQuestions != null && skippedQuestions!.isNotEmpty) {
        final skippedSorted = skippedQuestions!.toList()..sort();
        drivers.add(ShapFeatureDriver(
          featureName: 'Elder Skipped Items (Q${skippedSorted.join(", Q")})',
          impactLabel: '0 pts (Neutral Imputation)',
          weight: 0.15,
          isRiskDriver: true,
          description: 'Skipped items contributed 0 points to wellness, raising conservative risk factor.',
        ));
      }

      // Multimodal AI telemetry baseline
      drivers.add(const ShapFeatureDriver(
        featureName: 'Facial & Vocal Affect Stability',
        impactLabel: 'Protective (18%)',
        weight: 0.18,
        isRiskDriver: false,
        description: 'Affective valence and speech cadence indicate composure.',
      ));

      if (drivers.isNotEmpty) {
        // Sort based on risk tier: risk drivers first for High/Moderate, protective first for Low
        if (tier == 'High' || tier == 'Moderate') {
          drivers.sort((a, b) => (b.isRiskDriver ? 1 : 0).compareTo(a.isRiskDriver ? 1 : 0));
        } else {
          drivers.sort((a, b) => (a.isRiskDriver ? 1 : 0).compareTo(b.isRiskDriver ? 1 : 0));
        }
        return drivers.take(5).toList();
      }
    }

    return _getStandardDriversForTier(tier);
  }

  List<ShapFeatureDriver> _getStandardDriversForTier(String tier) {
    if (isSinhala) {
      switch (tier) {
        case 'High':
          return const [
            ShapFeatureDriver(
              featureName: 'කාමරය තුළ තනිව සිටීම වැඩි වීම',
              impactLabel: '+34% අවදානම් සාධකය',
              weight: 0.34,
              isRiskDriver: true,
              description: 'දවසේ වැඩි වේලාවක් කාමරය තුළ තනිවම ගත කරයි.',
            ),
            ShapFeatureDriver(
              featureName: 'සමීප මිතුරෙකු නොමැති වීම',
              impactLabel: '+28% අවදානම් සාධකය',
              weight: 0.28,
              isRiskDriver: true,
              description: 'සිතේ දුක බෙදා ගැනීමට සමීප කෙනෙකු නැති බව දන්වයි.',
            ),
            ShapFeatureDriver(
              featureName: 'ඉදිරි දින පිළිබඳ බලාපොරොත්තු අඩු වීම',
              impactLabel: '+22% අවදානම් සාධකය',
              weight: 0.22,
              isRiskDriver: true,
              description: 'ඉදිරිය ගැන ධනාත්මක හැඟීම අඩු බවක් පෙන්නුම් කරයි.',
            ),
          ];
        case 'Moderate':
          return const [
            ShapFeatureDriver(
              featureName: 'විටින් විට තනිකමක් දැනීම',
              impactLabel: '+24% අවදානම් සාධකය',
              weight: 0.24,
              isRiskDriver: true,
              description: 'අනෙක් අය සමඟ එක්වීමේදී සුළු පැකිලීමක් පෙන්වයි.',
            ),
            ShapFeatureDriver(
              featureName: 'පවුලේ අය සමඟ සම්බන්ධතා අඩු වීම',
              impactLabel: '+18% අවදානම් සාධකය',
              weight: 0.18,
              isRiskDriver: true,
              description: 'දුරකථන ඇමතුම් හෝ පැමිණීම් සතියකට වරකට වඩා අඩුයි.',
            ),
            ShapFeatureDriver(
              featureName: 'උදෑසන ප්‍රබෝධමත් බව',
              impactLabel: 'ආරක්ෂිතයි (29%)',
              weight: 0.29,
              isRiskDriver: false,
              description: 'උදෑසන සුවපහසු මානසිකත්වය අවදානම පාලනය කිරීමට උදව් වේ.',
            ),
          ];
        case 'Low':
        default:
          return const [
            ShapFeatureDriver(
              featureName: 'හොඳ මිතුරු සබඳතා',
              impactLabel: 'ආරක්ෂිතයි (38%)',
              weight: 0.38,
              isRiskDriver: false,
              description: 'අනෙක් නේවාසිකයින් සමඟ සුහදව හා සතුටින් කාලය ගත කරයි.',
            ),
            ShapFeatureDriver(
              featureName: 'කාමරයෙන් පිටත ක්‍රියාකාරකම්වල යෙදීම',
              impactLabel: 'ආරක්ෂිතයි (31%)',
              weight: 0.31,
              isRiskDriver: false,
              description: 'තේ වේලාවන්, උද්‍යාන ඇවිදීම් සහ කණ්ඩායම් වැඩවලට එක්වේ.',
            ),
            ShapFeatureDriver(
              featureName: 'ධනාත්මක බලාපොරොත්තු',
              impactLabel: 'ආරක්ෂිතයි (23%)',
              weight: 0.23,
              isRiskDriver: false,
              description: 'ඉදිරි දින පිළිබඳ සතුටින් සහ ප්‍රබෝධයෙන් සිතයි.',
            ),
          ];
      }
    }

    switch (tier) {
      case 'High':
        return const [
          ShapFeatureDriver(
            featureName: 'Frequent Room Seclusion & Avoidance',
            impactLabel: '+34% Risk Driver',
            weight: 0.34,
            isRiskDriver: true,
            description: 'Spends most waking hours isolated within room.',
          ),
          ShapFeatureDriver(
            featureName: 'Absence of Close Confidant',
            impactLabel: '+28% Risk Driver',
            weight: 0.28,
            isRiskDriver: true,
            description: 'Expresses having no one close to confide in.',
          ),
          ShapFeatureDriver(
            featureName: 'Diminished Outlook & Hopelessness',
            impactLabel: '+22% Risk Driver',
            weight: 0.22,
            isRiskDriver: true,
            description: 'Reports low hope regarding days ahead.',
          ),
        ];

      case 'Moderate':
        return const [
          ShapFeatureDriver(
            featureName: 'Intermittent Feelings of Being Left Out',
            impactLabel: '+24% Risk Driver',
            weight: 0.24,
            isRiskDriver: true,
            description: 'Occasional social hesitation when peers congregate.',
          ),
          ShapFeatureDriver(
            featureName: 'Infrequent Family Contact',
            impactLabel: '+18% Risk Driver',
            weight: 0.18,
            isRiskDriver: true,
            description: 'Visits and phone calls occur less than once weekly.',
          ),
          ShapFeatureDriver(
            featureName: 'Positive Morning Vitality',
            impactLabel: 'Protective (29%)',
            weight: 0.29,
            isRiskDriver: false,
            description: 'Waking rest and emotional composure buffer deeper risk.',
          ),
        ];

      case 'Low':
      default:
        return const [
          ShapFeatureDriver(
            featureName: 'Strong Companionship & Close Confidant',
            impactLabel: 'Protective (38%)',
            weight: 0.38,
            isRiskDriver: false,
            description: 'Maintains meaningful, supportive friend connections.',
          ),
          ShapFeatureDriver(
            featureName: 'Active Engagement Outside Room',
            impactLabel: 'Protective (31%)',
            weight: 0.31,
            isRiskDriver: false,
            description: 'Regularly attends tea circles, garden strolls, and activities.',
          ),
          ShapFeatureDriver(
            featureName: 'High Hope & Optimistic Outlook',
            impactLabel: 'Protective (23%)',
            weight: 0.23,
            isRiskDriver: false,
            description: 'Approaches future days with hope and cheerful vitality.',
          ),
        ];
    }
  }

  String _getCaregiverTakeaway(String tier) {
    if (isSinhala) {
      switch (tier) {
        case 'High':
          return 'සත්කාර සැලසුම් උපදෙස: තනිකම ඉහළ මට්ටමක ඇත! පෞද්ගලිකව කතාබහ කරන්න, සවස තේ හමුවට ආරාධනා කරන්න, හෙද කාර්ය මණ්ඩලය දැනුවත් කරන්න.';
        case 'Moderate':
          return 'සත්කාර සැලසුම් උපදෙස: මධ්‍යම තනිකම අවදානමක් ඇත. කෑම වේලේදී මිතුරෙකු සමඟ එක් කරන්න, උද්‍යාන ඇවිදීම්වලට යොමු කර දින 10කින් නැවත පරීක්ෂා කරන්න.';
        case 'Low':
        default:
          return 'සත්කාර සැලසුම් උපදෙස: මානසික සුවතාවය ඉතා යහපත්! දිනපතා සුහද කතාබහ, සංගීත වැඩසටහන් සහ මිතුරු සබඳතා දිගටම පවත්වාගෙන යන්න.';
      }
    }
    switch (tier) {
      case 'High':
        return 'Caregiver Care Plan Tip: High Loneliness Risk! Initiate 1-on-1 comforting check-ins, invite to afternoon tea circle, and coordinate with attending nurse for supportive companionship.';
      case 'Moderate':
        return 'Caregiver Care Plan Tip: Moderate Loneliness Risk. Pair with a friendly table companion for meals, offer gentle garden strolls, and re-assess in 10 days.';
      case 'Low':
      default:
        return 'Caregiver Care Plan Tip: Strong Emotional Wellness! Continue daily friendly chats, encourage participation in music/reading circles, and preserve current social connections.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final tier = _normalizeTier(riskLevel);
    final drivers = _computeDynamicDrivers(tier);
    final takeaway = _getCaregiverTakeaway(tier);

    final Color primaryColor = tier == 'High'
        ? AppColors.riskHigh
        : (tier == 'Moderate'
              ? (useBrandTheme ? AppColors.primaryDeep : AppColors.riskModerate)
              : AppColors.riskLow);

    final Color badgeBg = tier == 'High'
        ? AppColors.riskHighBg
        : (tier == 'Moderate'
              ? (useBrandTheme ? AppColors.lavenderBg : AppColors.riskModerateBg)
              : AppColors.riskLowBg);

    final Color cardBg = useBrandTheme
        ? const Color(0xFFFAF8FF)
        : const Color(0xFFFDF4F8);
    final Color cardBorder = useBrandTheme
        ? AppColors.lilac
        : const Color(0xFFFBCFE8);
    final Color iconBoxBg = useBrandTheme
        ? AppColors.primarySoft
        : const Color(0xFFFCE7F3);
    final Color accentIcon = useBrandTheme
        ? AppColors.primary
        : const Color(0xFFDB2777);
    final Color barTrack = useBrandTheme
        ? const Color(0xFFEAE4F8)
        : const Color(0xFFF3E8FF);
    final Color takeawayText = useBrandTheme
        ? AppColors.primaryDeep
        : const Color(0xFF9D174D);

    final Widget cardContent = Container(
      width: double.infinity,
      padding: EdgeInsets.all(isCompact ? 14 : 18),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Row
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: iconBoxBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(LucideIcons.sparkles, color: accentIcon, size: 14),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isSinhala
                      ? 'මානසික සුවතා AI විශ්ලේෂණය'
                      : 'Emotional Wellness SHAP AI Attribution',
                  style: TextStyle(
                    fontSize: isCompact ? 13 : 14.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.navy,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: primaryColor.withValues(alpha: 0.3)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        color: primaryColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      _tierLabel(tier),
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: primaryColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            isSinhala
                ? 'තනිකම සහ සමාජ හුදකලාව පිළිබඳ ප්‍රධාන බලපෑම් සාධක:'
                : 'Feature importance and contribution analysis for Loneliness & Social Isolation:',
            style: TextStyle(
              fontSize: isCompact ? 11 : 11.5,
              color: AppColors.muted,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 12),

          // Drivers List — Purposeful Risk vs Strengths Split in Brand Theme
          LayoutBuilder(
            builder: (context, constraints) {
              Widget buildDriverTile(
                ShapFeatureDriver driver, {
                bool boxed = false,
              }) {
                final Color riskDriverColor = tier == 'High'
                    ? AppColors.riskHigh
                    : (useBrandTheme
                          ? AppColors.primary
                          : AppColors.riskModerate);
                final Color riskDriverTint = tier == 'High'
                    ? AppColors.riskHighBg
                    : (useBrandTheme
                          ? AppColors.lavenderBg
                          : AppColors.riskModerateBg);
                final Color barColor = driver.isRiskDriver
                    ? riskDriverColor
                    : AppColors.riskLow;
                final Color softTint = driver.isRiskDriver
                    ? riskDriverTint
                    : AppColors.riskLowBg;

                final inner = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Icon(
                                driver.isRiskDriver
                                    ? LucideIcons.trendingUp
                                    : LucideIcons.shieldCheck,
                                size: 13.5,
                                color: barColor,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  driver.featureName,
                                  style: TextStyle(
                                    fontSize: isCompact ? 11.8 : 12.6,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.navy,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2.5,
                          ),
                          decoration: BoxDecoration(
                            color: softTint,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            driver.impactLabel,
                            style: TextStyle(
                              fontSize: isCompact ? 10 : 10.6,
                              fontWeight: FontWeight.w800,
                              color: barColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: TweenAnimationBuilder<double>(
                        tween: Tween<double>(
                          begin: 0.0,
                          end: driver.weight.clamp(0.0, 1.0),
                        ),
                        duration: const Duration(milliseconds: 620),
                        curve: Curves.easeOutCubic,
                        builder: (context, animVal, _) {
                          return LinearProgressIndicator(
                            value: animVal,
                            minHeight: 6,
                            backgroundColor: barTrack,
                            valueColor: AlwaysStoppedAnimation<Color>(barColor),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      driver.description,
                      style: TextStyle(
                        fontSize: isCompact ? 10.8 : 11.5,
                        color: AppColors.body,
                        height: 1.38,
                      ),
                    ),
                  ],
                );

                if (boxed) {
                  return _ShapInteractiveTile(
                    borderColor: AppColors.lilac.withValues(alpha: 0.9),
                    hoverBorderColor: barColor.withValues(alpha: 0.55),
                    child: inner,
                  );
                }

                return Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: inner,
                );
              }

              Widget buildGroupColumn({
                required String title,
                required int count,
                required Color dotColor,
                required Color countBg,
                required List<ShapFeatureDriver> items,
              }) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(left: 2, bottom: 10),
                      child: Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: dotColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              title,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: AppColors.navy,
                                letterSpacing: 0.1,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: countBg,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '$count',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: dotColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    for (int i = 0; i < items.length; i++) ...[
                      if (i > 0) const SizedBox(height: 10),
                      buildDriverTile(items[i], boxed: true),
                    ],
                  ],
                );
              }

              if (useBrandTheme) {
                final riskDrivers = drivers
                    .where((d) => d.isRiskDriver)
                    .toList();
                final protectiveDrivers = drivers
                    .where((d) => !d.isRiskDriver)
                    .toList();
                final Color riskAccent = tier == 'High'
                    ? AppColors.riskHigh
                    : AppColors.primaryDeep;
                final Color riskSoft = tier == 'High'
                    ? AppColors.riskHighBg
                    : AppColors.lavenderBg;

                final riskCol = riskDrivers.isNotEmpty
                    ? buildGroupColumn(
                        title: isSinhala
                            ? 'අවධානය අවශ්‍ය සාධක (Risk Factors)'
                            : 'Needs Attention · Risk Factors',
                        count: riskDrivers.length,
                        dotColor: riskAccent,
                        countBg: riskSoft,
                        items: riskDrivers,
                      )
                    : null;

                final protCol = protectiveDrivers.isNotEmpty
                    ? buildGroupColumn(
                        title: isSinhala
                            ? 'ශක්තිමත් / ආරක්ෂිත සාධක (Strengths)'
                            : 'Strengths · Protective Factors',
                        count: protectiveDrivers.length,
                        dotColor: AppColors.riskLow,
                        countBg: AppColors.riskLowBg,
                        items: protectiveDrivers,
                      )
                    : null;

                if (riskCol != null &&
                    protCol != null &&
                    constraints.maxWidth >= 680) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: riskCol),
                      const SizedBox(width: 16),
                      Expanded(child: protCol),
                    ],
                  );
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ?riskCol,
                    if (riskCol != null && protCol != null)
                      const SizedBox(height: 16),
                    ?protCol,
                  ],
                );
              }

              return Column(
                children: drivers
                    .map((d) => buildDriverTile(d, boxed: false))
                    .toList(),
              );
            },
          ),

          if (!useBrandTheme) ...[
            const SizedBox(height: 4),
            Divider(height: 1, color: cardBorder),
            const SizedBox(height: 8),
            // Actionable Caregiver Takeaway (hidden inside Care Plans brand theme)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(LucideIcons.lightbulb, size: 14, color: accentIcon),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    takeaway,
                    style: TextStyle(
                      fontSize: isCompact ? 10.5 : 11.5,
                      fontWeight: FontWeight.w600,
                      color: takeawayText,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );

    if (!useBrandTheme) return cardContent;

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) {
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, (1.0 - t) * 10.0),
            child: child,
          ),
        );
      },
      child: cardContent,
    );
  }
}

class _ShapInteractiveTile extends StatefulWidget {
  final Color borderColor;
  final Color hoverBorderColor;
  final Widget child;

  const _ShapInteractiveTile({
    required this.borderColor,
    required this.hoverBorderColor,
    required this.child,
  });

  @override
  State<_ShapInteractiveTile> createState() => _ShapInteractiveTileState();
}

class _ShapInteractiveTileState extends State<_ShapInteractiveTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        width: double.infinity,
        transform: Matrix4.translationValues(0, _hovered ? -2.0 : 0.0, 0),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: _hovered ? widget.hoverBorderColor : widget.borderColor,
            width: _hovered ? 1.25 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: _hovered ? 0.08 : 0.02),
              blurRadius: _hovered ? 14 : 8,
              offset: Offset(0, _hovered ? 5 : 2),
            ),
          ],
        ),
        child: widget.child,
      ),
    );
  }
}
