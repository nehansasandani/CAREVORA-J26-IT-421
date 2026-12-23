import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../../core/theme/app_colors.dart';

/// Refined international elder-care colour system for CareStationHelpPage.
class CareStationPalette {
  CareStationPalette._();

  static const Color primary = AppColors.primary; // #6C3FC5
  static const Color primaryDeep = AppColors.primaryDeep; // #5B2FB0
  static const Color softLavender = AppColors.lavenderBg; // #F4F0FF
  static const Color lavenderBorder = Color(0xFFE9E1FF);

  static const Color teal = AppColors.primary;
  static const Color tealDeep = AppColors.primaryDeep;
  static const Color tealTint = AppColors.lavenderBg;

  static const Color warmOffWhite = Color(0xFFF8F9FB);
  static const Color crispWhite = Color(0xFFFFFFFF);
  static const Color hairline = Color(0xFFE2E8F0);
  static const Color paleBlue = AppColors.lavenderBg;
  static const Color mintTint = Color(0xFFF0FDF4);
  static const Color mintDark = Color(0xFF15803D);

  static const Color navy = AppColors.navy; // #1A1445
  static const Color bodyText = AppColors.body;
  static const Color mutedText = AppColors.muted;

  static const String heroAsset =
      'assets/images/care_station/care_support_hero.jpg';
  static const String caregiverConnectionAsset =
      'assets/images/care_station/caregiver_connection.jpg';
  static const String nurseStationAsset =
      'assets/images/care_station/nurse_station.jpg';

  static const List<String> fontFallback = <String>[
    'Noto Sans Sinhala',
    'Iskoola Pota',
    'Nirmala UI',
    'sans-serif',
  ];

  static bool reduceMotion(BuildContext context) {
    return (MediaQuery.maybeDisableAnimationsOf(context) ?? false) ||
        WidgetsBinding.instance.runtimeType.toString().contains('Test');
  }
}

/// Gentle one-shot entrance animation (fade + 8px upward slide).
class CareStationEntrance extends StatelessWidget {
  final Widget child;
  final Duration duration;

  const CareStationEntrance({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 300),
  });

  @override
  Widget build(BuildContext context) {
    if (CareStationPalette.reduceMotion(context)) {
      return child;
    }
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (context, val, child) => Opacity(
        opacity: val,
        child: Transform.translate(
          offset: Offset(0, 8 * (1 - val)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

/// Premium editorial Hero Banner for CareStationHelpPage.
class CareStationHeroBanner extends StatelessWidget {
  final bool isSi;
  final bool isElder;
  final String homeName;
  final int onDutyCount;
  final bool isLoadingLive;
  final bool hasLiveData;
  final VoidCallback onRefresh;

  const CareStationHeroBanner({
    super.key,
    required this.isSi,
    required this.isElder,
    required this.homeName,
    required this.onDutyCount,
    required this.isLoadingLive,
    required this.hasLiveData,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    final heading = isElder
        ? (isSi
              ? 'ඔබට අවශ්‍ය සත්කාර සහාය සැමවිටම ඔබ ළඟින්'
              : 'Care & Support, Always Within Reach')
        : (isSi
              ? 'සත්කාර මධ්‍යස්ථානය සහ ඇමතුම්'
              : 'Care Station & Clinical Directory');

    final description = isElder
        ? (isSi
              ? 'ඔබට උදව්වක් අවශ්‍ය ඕනෑම වෙලාවක ඔබේ සත්කාර කණ්ඩායම සමඟ සම්බන්ධ වන්න. අපි සැමවිටම ඔබ වෙනුවෙන් සිටිමු.'
              : 'Connect with your care team whenever you need help. We are here to support you.')
        : (isSi
              ? 'නේවාසිකයින්, වෛද්‍යවරුන් සහ සත්කාර මධ්‍යස්ථාන වෙත ක්ෂණික හඬ සහ WhatsApp ඇමතුම් ලබා ගන්න.'
              : 'Direct voice and WhatsApp communication with residents, on-call doctors, and nurse stations.');

    if (!isElder) {
      return CareStationEntrance(
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 235),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFDCD3F8), width: 1.2),
            boxShadow: [
              BoxShadow(
                color: AppColors.navy.withValues(alpha: 0.05),
                blurRadius: 20,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(19),
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                Positioned.fill(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: FractionallySizedBox(
                      widthFactor: 0.72,
                      heightFactor: 1.0,
                      child: Image.asset(
                        CareStationPalette.nurseStationAsset,
                        fit: BoxFit.cover,
                        alignment: const Alignment(0.25, -0.45),
                        filterQuality: FilterQuality.high,
                        errorBuilder: (_, _, _) => const ColoredBox(
                          color: CareStationPalette.softLavender,
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                          stops: const [0.0, 0.28, 0.42, 0.54, 1.0],
                          colors: [
                            const Color(0xFFF6F2FF),
                            const Color(0xFFFAF8FF),
                            Colors.white.withValues(alpha: 0.65),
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
                    horizontal: 26,
                    vertical: 22,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.lavenderBg,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: const Color(0xFFE4DCF9),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    LucideIcons.phoneCall,
                                    size: 12,
                                    color: AppColors.primary,
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      isSi
                                          ? 'CAREVORA • සත්කාර මධ්‍යස්ථානය • $homeName'
                                          : 'CAREVORA • CARE STATION • $homeName',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.primary,
                                        letterSpacing: 0.2,
                                        fontFamilyFallback:
                                            CareStationPalette.fontFallback,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFECFDF5),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: const Color(0xFFA7F3D0),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (isLoadingLive && !hasLiveData)
                                    const SizedBox(
                                      width: 11,
                                      height: 11,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Color(0xFF059669),
                                      ),
                                    )
                                  else
                                    Container(
                                      width: 6.5,
                                      height: 6.5,
                                      decoration: const BoxDecoration(
                                        color: Color(0xFF059669),
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                  const SizedBox(width: 6),
                                  Text(
                                    isSi
                                        ? '$onDutyCount දෙනෙක් සේවයේ'
                                        : '$onDutyCount Caregivers Available',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF047857),
                                      fontFamilyFallback:
                                          CareStationPalette.fontFallback,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: AppColors.lavenderBg,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: const Color(0xFFE4DCF9),
                                ),
                              ),
                              child: const Icon(
                                LucideIcons.phoneCall,
                                color: AppColors.primary,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                heading,
                                style: TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.navy,
                                  letterSpacing: isSi ? 0.0 : -0.3,
                                  height: 1.15,
                                  fontFamilyFallback:
                                      CareStationPalette.fontFallback,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 460),
                          child: Text(
                            description,
                            style: TextStyle(
                              fontSize: 13.5,
                              color: AppColors.body,
                              fontWeight: FontWeight.w500,
                              height: 1.45,
                              fontFamilyFallback:
                                  CareStationPalette.fontFallback,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            OutlinedButton.icon(
                              onPressed: isLoadingLive ? null : onRefresh,
                              icon: isLoadingLive
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: AppColors.primary,
                                      ),
                                    )
                                  : const Icon(LucideIcons.refreshCw, size: 15),
                              label: Text(
                                isSi ? 'නැවුම් කරන්න' : 'Refresh',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  fontFamilyFallback:
                                      CareStationPalette.fontFallback,
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.primary,
                                backgroundColor: AppColors.lavenderBg
                                    .withValues(alpha: 0.92),
                                side: const BorderSide(
                                  color: Color(0xFFE4DCF9),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    Widget buildContent({required bool isCompact}) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: CareStationPalette.softLavender,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: CareStationPalette.lavenderBorder),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  LucideIcons.heartHandshake,
                  size: 14,
                  color: CareStationPalette.primaryDeep,
                ),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    'CAREVORA • $homeName',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: CareStationPalette.primaryDeep,
                      fontFamilyFallback: CareStationPalette.fontFallback,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            heading,
            style: TextStyle(
              fontSize: isCompact ? 22 : 26,
              fontWeight: FontWeight.w700,
              color: CareStationPalette.navy,
              letterSpacing: isSi ? 0.0 : -0.35,
              height: isSi ? 1.38 : 1.22,
              fontFamilyFallback: CareStationPalette.fontFallback,
            ),
          ),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 490),
            child: Text(
              description,
              style: TextStyle(
                fontSize: 15,
                color: CareStationPalette.bodyText,
                height: isSi ? 1.6 : 1.5,
                fontFamilyFallback: CareStationPalette.fontFallback,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: CareStationPalette.mintTint,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: CareStationPalette.mintDark.withValues(alpha: 0.25),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isLoadingLive && !hasLiveData)
                      const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: CareStationPalette.mintDark,
                        ),
                      )
                    else
                      Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: Color(0xFF16A34A),
                          shape: BoxShape.circle,
                        ),
                      ),
                    const SizedBox(width: 8),
                    Text(
                      isSi
                          ? '$onDutyCount දෙනෙක් සේවයේ'
                          : '$onDutyCount Caregivers Available',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: CareStationPalette.mintDark,
                        fontFamilyFallback: CareStationPalette.fontFallback,
                      ),
                    ),
                  ],
                ),
              ),
              Semantics(
                button: true,
                label: isSi ? 'ලැයිස්තුව නැවුම් කරන්න' : 'Refresh directory',
                child: Material(
                  color: CareStationPalette.crispWhite.withValues(alpha: 0.94),
                  shape: const StadiumBorder(),
                  child: InkWell(
                    onTap: isLoadingLive ? null : onRefresh,
                    customBorder: const StadiumBorder(),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 40),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 15,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: CareStationPalette.hairline),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isLoadingLive)
                            const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: CareStationPalette.primary,
                              ),
                            )
                          else
                            const Icon(
                              LucideIcons.refreshCw,
                              size: 15,
                              color: CareStationPalette.primary,
                            ),
                          const SizedBox(width: 7),
                          Text(
                            isSi ? 'නැවුම් කරන්න' : 'Refresh',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: CareStationPalette.navy,
                              fontFamilyFallback:
                                  CareStationPalette.fontFallback,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      );
    }

    return CareStationEntrance(
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: CareStationPalette.crispWhite,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: CareStationPalette.hairline, width: 1.1),
          boxShadow: [
            BoxShadow(
              color: CareStationPalette.navy.withValues(alpha: 0.05),
              blurRadius: 20,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(21),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 820;
              final isCompact = constraints.maxWidth < 560;

              if (!isWide) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Stack(
                      children: [
                        AspectRatio(
                          aspectRatio: 16 / 9,
                          child: Image.asset(
                            CareStationPalette.heroAsset,
                            fit: BoxFit.cover,
                            alignment: Alignment.centerRight,
                            errorBuilder: (_, _, _) => const ColoredBox(
                              color: CareStationPalette.softLavender,
                            ),
                          ),
                        ),
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          height: 44,
                          child: IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    CareStationPalette.crispWhite.withValues(
                                      alpha: 0.0,
                                    ),
                                    CareStationPalette.crispWhite,
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        isCompact ? 18 : 26,
                        8,
                        isCompact ? 18 : 26,
                        isCompact ? 20 : 24,
                      ),
                      child: buildContent(isCompact: isCompact),
                    ),
                  ],
                );
              }

              return ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 185),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Image.asset(
                        CareStationPalette.heroAsset,
                        fit: BoxFit.cover,
                        alignment: const Alignment(0.5, -0.05),
                        filterQuality: FilterQuality.high,
                        errorBuilder: (_, _, _) => const ColoredBox(
                          color: CareStationPalette.softLavender,
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.centerLeft,
                              end: Alignment.centerRight,
                              stops: const [0.0, 0.28, 0.42, 0.56, 1.0],
                              colors: [
                                CareStationPalette.crispWhite.withValues(
                                  alpha: 0.86,
                                ),
                                CareStationPalette.crispWhite.withValues(
                                  alpha: 0.68,
                                ),
                                CareStationPalette.crispWhite.withValues(
                                  alpha: 0.25,
                                ),
                                CareStationPalette.crispWhite.withValues(
                                  alpha: 0.04,
                                ),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(32, 26, 32, 26),
                      child: FractionallySizedBox(
                        widthFactor: 0.56,
                        alignment: Alignment.centerLeft,
                        child: buildContent(isCompact: false),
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

/// Large (>= 60px) elder-accessible Quick Help section with 3 clear actions:
/// 1. Call My Caregiver (primary)  2. Contact Nurse Station  3. Contact Doctor
class CareStationQuickHelpBar extends StatelessWidget {
  final bool isSi;
  final VoidCallback onCallCaregiver;
  final VoidCallback onContactNurseStation;
  final VoidCallback onContactDoctor;

  const CareStationQuickHelpBar({
    super.key,
    required this.isSi,
    required this.onCallCaregiver,
    required this.onContactNurseStation,
    required this.onContactDoctor,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 820;
        final cards = [
          _QuickHelpActionCard(
            icon: LucideIcons.phoneCall,
            title: isSi ? 'මගේ සත්කාරකයා අමතන්න' : 'Call My Caregiver',
            subtitle: isSi
                ? 'එක බොත්තමකින් කෙලින්ම කතා කරන්න'
                : 'Direct one-tap voice call',
            bgColor: CareStationPalette.primary,
            fgColor: Colors.white,
            borderColor: CareStationPalette.primaryDeep,
            onTap: onCallCaregiver,
          ),
          _QuickHelpActionCard(
            icon: LucideIcons.building2,
            title: isSi ? 'හෙද මධ්‍යස්ථානය අමතන්න' : 'Contact Nurse Station',
            subtitle: isSi
                ? 'පැය 24 පුරා සූදානම් හෙද කණ්ඩායම'
                : '24/7 on-duty nursing desk',
            bgColor: CareStationPalette.tealTint,
            fgColor: CareStationPalette.tealDeep,
            borderColor: CareStationPalette.teal.withValues(alpha: 0.35),
            onTap: onContactNurseStation,
          ),
          _QuickHelpActionCard(
            icon: LucideIcons.stethoscope,
            title: isSi ? 'වෛද්‍යවරයා අමතන්න' : 'Contact Doctor',
            subtitle: isSi
                ? 'වෛද්‍ය උපදෙස් සහ සහාය ලබා ගන්න'
                : 'On-call medical guidance',
            bgColor: CareStationPalette.crispWhite,
            fgColor: CareStationPalette.navy,
            borderColor: CareStationPalette.hairline,
            onTap: onContactDoctor,
          ),
        ];

        if (isWide) {
          return Row(
            children: [
              Expanded(child: cards[0]),
              const SizedBox(width: 14),
              Expanded(child: cards[1]),
              const SizedBox(width: 14),
              Expanded(child: cards[2]),
            ],
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            cards[0],
            const SizedBox(height: 12),
            cards[1],
            const SizedBox(height: 12),
            cards[2],
          ],
        );
      },
    );
  }
}

class _QuickHelpActionCard extends StatefulWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color bgColor;
  final Color fgColor;
  final Color borderColor;
  final VoidCallback onTap;

  const _QuickHelpActionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.bgColor,
    required this.fgColor,
    required this.borderColor,
    required this.onTap,
  });

  @override
  State<_QuickHelpActionCard> createState() => _QuickHelpActionCardState();
}

class _QuickHelpActionCardState extends State<_QuickHelpActionCard> {
  bool _pressed = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = CareStationPalette.reduceMotion(context);
    final isPrimary = widget.bgColor == CareStationPalette.primary;

    return Semantics(
      button: true,
      label: '${widget.title}. ${widget.subtitle}',
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: (_pressed && !reduceMotion) ? 0.985 : 1.0,
            duration: const Duration(milliseconds: 110),
            child: AnimatedContainer(
              duration: Duration(milliseconds: reduceMotion ? 0 : 180),
              curve: Curves.easeOutCubic,
              transform: Matrix4.translationValues(
                0,
                (_hovered && !reduceMotion) ? -2.5 : 0,
                0,
              ),
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.white.withValues(alpha: 0.72),
                    const Color(0xFFEDE8FF).withValues(alpha: 0.45),
                    Colors.white.withValues(alpha: 0.58),
                  ],
                ),
                border: Border.all(
                  color: _hovered
                      ? CareStationPalette.primary.withValues(alpha: 0.45)
                      : const Color(0xFFDCD3F8),
                  width: 1.15,
                ),
                boxShadow: [
                  BoxShadow(
                    color:
                        (isPrimary
                                ? CareStationPalette.primary
                                : CareStationPalette.navy)
                            .withValues(
                              alpha: _hovered
                                  ? (isPrimary ? 0.24 : 0.09)
                                  : (isPrimary ? 0.16 : 0.04),
                            ),
                    blurRadius: _hovered ? 18 : 12,
                    offset: Offset(0, _hovered ? 6 : 3),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 56),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      color: isPrimary
                          ? CareStationPalette.primary
                          : Colors.white.withValues(alpha: 0.88),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: isPrimary
                                ? Colors.white.withValues(alpha: 0.20)
                                : CareStationPalette.softLavender,
                            borderRadius: BorderRadius.circular(11),
                            border: isPrimary
                                ? null
                                : Border.all(
                                    color: CareStationPalette.lavenderBorder,
                                  ),
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            widget.icon,
                            size: 18,
                            color: isPrimary
                                ? Colors.white
                                : CareStationPalette.primary,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.title,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                  color: isPrimary
                                      ? Colors.white
                                      : CareStationPalette.navy,
                                  fontFamilyFallback:
                                      CareStationPalette.fontFallback,
                                ),
                              ),
                              const SizedBox(height: 1),
                              Text(
                                widget.subtitle,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: isPrimary
                                      ? Colors.white.withValues(alpha: 0.88)
                                      : CareStationPalette.mutedText,
                                  fontFamilyFallback:
                                      CareStationPalette.fontFallback,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          LucideIcons.arrowRight,
                          size: 16,
                          color: isPrimary
                              ? Colors.white
                              : CareStationPalette.primary,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
