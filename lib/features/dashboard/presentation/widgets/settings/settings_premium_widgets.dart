import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../../core/theme/app_colors.dart';

/// Refined international elder-care palette for CAREVORA Settings.
class SettingsEditorialPalette {
  SettingsEditorialPalette._();

  static const Color primary = AppColors.primary; // #6C3FC5
  static const Color primaryDeep = AppColors.primaryDeep; // #5B2FB0
  static const Color softLavender = AppColors.lavenderBg; // #F4F0FF
  static const Color lavenderBorder = Color(0xFFE9E1FF);

  // Unified with Elder Home CAREVORA violet theme (no extra teal/peach/blue rainbow)
  static const Color teal = AppColors.primary;
  static const Color tealTint = AppColors.lavenderBg;

  static const Color warmOffWhite = AppColors.page;
  static const Color crispWhite = Color(0xFFFFFFFF);
  static const Color hairline = Color(0xFFE5E0F3);
  static const Color subtleBorder = Color(0xFFE5E0F3);

  static const Color mintTint = Color(0xFFF0FDF4);
  static const Color mintDark = Color(0xFF15803D);
  static const Color softBlueTint = AppColors.lavenderBg;
  static const Color softBlueDark = AppColors.primary;
  static const Color peachTint = AppColors.lavenderBg;
  static const Color peachDark = AppColors.primary;
  static const Color dangerTint = Color(0xFFFEF2F2);
  static const Color danger = Color(0xFFDC2626);

  static const Color navy = AppColors.navy; // #1A1445
  static const Color bodyText = AppColors.body;
  static const Color mutedText = AppColors.muted;

  static const String heroAsset = 'assets/images/settings/settings_hero.jpg';
  static const String careSupportAsset =
      'assets/images/settings/care_support.jpg';
  static const String accessibilityAsset =
      'assets/images/settings/accessibility_comfort.jpg';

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

/// Gentle one-shot entrance animation (fade + slight upward slide).
class SettingsEntrance extends StatelessWidget {
  final Widget child;
  final Duration duration;

  const SettingsEntrance({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 320),
  });

  @override
  Widget build(BuildContext context) {
    if (SettingsEditorialPalette.reduceMotion(context)) {
      return child;
    }
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (context, val, child) => Opacity(
        opacity: val,
        child: Transform.translate(
          offset: Offset(0, 10 * (1 - val)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

/// Crisp white surface card with subtle desktop hover elevation.
class SettingsInteractiveCard extends StatefulWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? borderColor;

  const SettingsInteractiveCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(22),
    this.borderColor,
  });

  @override
  State<SettingsInteractiveCard> createState() =>
      _SettingsInteractiveCardState();
}

class _SettingsInteractiveCardState extends State<SettingsInteractiveCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = SettingsEditorialPalette.reduceMotion(context);
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 190),
        curve: Curves.easeOutCubic,
        padding: widget.padding,
        decoration: BoxDecoration(
          color: SettingsEditorialPalette.crispWhite,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: _hovered
                ? SettingsEditorialPalette.primary.withValues(alpha: 0.34)
                : (widget.borderColor ?? SettingsEditorialPalette.hairline),
            width: 1.1,
          ),
          boxShadow: [
            BoxShadow(
              color: SettingsEditorialPalette.navy.withValues(
                alpha: _hovered ? 0.07 : 0.03,
              ),
              blurRadius: _hovered ? 18 : 10,
              offset: Offset(0, _hovered ? 5 : 2),
            ),
          ],
        ),
        child: widget.child,
      ),
    );
  }
}

/// Premium full-bleed editorial Hero Banner for SettingsPage.
class SettingsHeroBanner extends StatelessWidget {
  final bool isSi;
  final bool isElder;
  final bool preferencesSavedConfirmed;

  const SettingsHeroBanner({
    super.key,
    required this.isSi,
    required this.isElder,
    required this.preferencesSavedConfirmed,
  });

  @override
  Widget build(BuildContext context) {
    final heading = isElder
        ? (isSi ? 'ඔබේ පහසුව, ඔබට කැමති ලෙස' : 'Your Comfort, Your Way')
        : (isSi ? 'සත්කාරක සැකසුම් මධ්‍යස්ථානය' : 'Care Specialist Settings');

    final description = isElder
        ? (isSi
              ? 'අකුරු ප්‍රමාණය, භාෂාව, තිර පහසුකම් සහ ආරක්ෂාව ඔබේ කැමැත්ත අනුව පහසුවෙන් සකසා ගන්න.'
              : 'Personalize text size, language, display comfort, and sign-in security in one calm space.')
        : (isSi
              ? 'සායනික දැනුම්දීම්, භාෂාව සහ ගිණුම් ආරක්ෂක සැකසුම් කළමනාකරණය කරන්න.'
              : 'Manage clinical alert preferences, display comfort, language, and account security.');

    if (!isElder) {
      return SettingsEntrance(
        child: Container(
          width: double.infinity,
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
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 235),
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  Positioned.fill(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: FractionallySizedBox(
                        widthFactor: 0.72,
                        heightFactor: 1.0,
                        child: ClipRect(
                          child: Transform.scale(
                            scale: 1.28,
                            alignment: const Alignment(0.80, -0.30),
                            child: Image.asset(
                              SettingsEditorialPalette.heroAsset,
                              fit: BoxFit.cover,
                              alignment: const Alignment(0.0, 0.44),
                              filterQuality: FilterQuality.high,
                              errorBuilder: (_, _, _) => const ColoredBox(
                                color: SettingsEditorialPalette.softLavender,
                              ),
                            ),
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
                      vertical: 24,
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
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
                                      LucideIcons.shieldCheck,
                                      size: 12,
                                      color: AppColors.primary,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      isSi
                                          ? 'CAREVORA • සැකසුම්'
                                          : 'CAREVORA • CAREGIVER SETTINGS',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.primary,
                                        letterSpacing: isSi ? 0.0 : 0.2,
                                        fontFamilyFallback:
                                            SettingsEditorialPalette
                                                .fontFallback,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (preferencesSavedConfirmed)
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
                                            ? 'සැකසුම් සුරැකේ'
                                            : 'Preferences Saved',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFF047857),
                                          fontFamilyFallback:
                                              SettingsEditorialPalette
                                                  .fontFallback,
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
                                  LucideIcons.settings,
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
                                        SettingsEditorialPalette.fontFallback,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 440),
                            child: Text(
                              description,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w500,
                                color: AppColors.body,
                                height: 1.45,
                                fontFamilyFallback:
                                    SettingsEditorialPalette.fontFallback,
                              ),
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
        ),
      );
    }

    Widget buildContent({required bool isCompact}) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: SettingsEditorialPalette.softLavender,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: SettingsEditorialPalette.lavenderBorder,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isElder
                          ? LucideIcons.slidersHorizontal
                          : LucideIcons.shieldCheck,
                      size: 14,
                      color: SettingsEditorialPalette.primaryDeep,
                    ),
                    const SizedBox(width: 7),
                    Text(
                      isSi ? 'CAREVORA සැකසුම්' : 'CAREVORA SETTINGS',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: SettingsEditorialPalette.primaryDeep,
                        letterSpacing: isSi ? 0.0 : 0.9,
                        fontFamilyFallback:
                            SettingsEditorialPalette.fontFallback,
                      ),
                    ),
                  ],
                ),
              ),
              if (preferencesSavedConfirmed)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: SettingsEditorialPalette.mintTint,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: SettingsEditorialPalette.mintDark.withValues(
                        alpha: 0.25,
                      ),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        LucideIcons.checkCircle2,
                        size: 14,
                        color: SettingsEditorialPalette.mintDark,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        isSi ? 'සැකසුම් සුරැකේ' : 'Preferences saved',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: SettingsEditorialPalette.mintDark,
                          fontFamilyFallback:
                              SettingsEditorialPalette.fontFallback,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            heading,
            style: TextStyle(
              fontSize: isCompact ? 22 : 26,
              fontWeight: FontWeight.w700,
              color: SettingsEditorialPalette.navy,
              letterSpacing: isSi ? 0.0 : -0.4,
              height: isSi ? 1.38 : 1.22,
              fontFamilyFallback: SettingsEditorialPalette.fontFallback,
            ),
          ),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Text(
              description,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w400,
                color: SettingsEditorialPalette.bodyText,
                height: isSi ? 1.62 : 1.52,
                fontFamilyFallback: SettingsEditorialPalette.fontFallback,
              ),
            ),
          ),
        ],
      );
    }

    return SettingsEntrance(
      child: Container(
        decoration: BoxDecoration(
          color: SettingsEditorialPalette.crispWhite,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: SettingsEditorialPalette.hairline,
            width: 1.1,
          ),
          boxShadow: [
            BoxShadow(
              color: SettingsEditorialPalette.navy.withValues(alpha: 0.05),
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
                            SettingsEditorialPalette.heroAsset,
                            fit: BoxFit.cover,
                            alignment: Alignment.centerRight,
                            errorBuilder: (_, _, _) => const ColoredBox(
                              color: SettingsEditorialPalette.softLavender,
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
                                    SettingsEditorialPalette.crispWhite
                                        .withValues(alpha: 0.0),
                                    SettingsEditorialPalette.crispWhite,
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
                constraints: const BoxConstraints(minHeight: 225),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Image.asset(
                        SettingsEditorialPalette.heroAsset,
                        fit: BoxFit.cover,
                        alignment: const Alignment(0.5, 0.08),
                        filterQuality: FilterQuality.high,
                        errorBuilder: (_, _, _) => const ColoredBox(
                          color: SettingsEditorialPalette.softLavender,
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
                              stops: const [0.0, 0.26, 0.38, 0.48, 1.0],
                              colors: [
                                SettingsEditorialPalette.crispWhite.withValues(
                                  alpha: 0.90,
                                ),
                                SettingsEditorialPalette.crispWhite.withValues(
                                  alpha: 0.78,
                                ),
                                SettingsEditorialPalette.crispWhite.withValues(
                                  alpha: 0.32,
                                ),
                                Colors.transparent,
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(32, 28, 32, 28),
                      child: FractionallySizedBox(
                        widthFactor: 0.55,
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

/// Accessible >= 54px selectable choice tile (Language, Theme).
class SettingsChoiceCard extends StatelessWidget {
  final bool selected;
  final IconData icon;
  final Color accent;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const SettingsChoiceCard({
    super.key,
    required this.selected,
    required this.icon,
    required this.accent,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final reduceMotion = SettingsEditorialPalette.reduceMotion(context);
    return Semantics(
      button: true,
      selected: selected,
      label: '$title. $subtitle',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(15),
          child: AnimatedContainer(
            duration: reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 190),
            constraints: const BoxConstraints(minHeight: 68),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: selected
                  ? accent.withValues(alpha: 0.08)
                  : SettingsEditorialPalette.warmOffWhite,
              borderRadius: BorderRadius.circular(15),
              border: Border.all(
                color: selected ? accent : SettingsEditorialPalette.hairline,
                width: selected ? 1.8 : 1.1,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: selected
                        ? accent
                        : SettingsEditorialPalette.crispWhite,
                    borderRadius: BorderRadius.circular(12),
                    border: selected
                        ? null
                        : Border.all(color: SettingsEditorialPalette.hairline),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    icon,
                    size: 20,
                    color: selected ? Colors.white : accent,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          color: selected
                              ? accent
                              : SettingsEditorialPalette.navy,
                          fontFamilyFallback:
                              SettingsEditorialPalette.fontFallback,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w400,
                          color: SettingsEditorialPalette.mutedText,
                          height: 1.4,
                          fontFamilyFallback:
                              SettingsEditorialPalette.fontFallback,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Icon(
                  selected
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 22,
                  color: selected ? accent : const Color(0xFFCBD5E1),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Accessible pill action button with >= 48px tap target and press feedback.
class SettingsActionPill extends StatefulWidget {
  final String label;
  final IconData? icon;
  final bool loading;
  final VoidCallback? onTap;
  final bool isOutlined;
  final bool isDanger;
  final Color? customColor;

  const SettingsActionPill({
    super.key,
    required this.label,
    this.icon,
    this.loading = false,
    this.onTap,
    this.isOutlined = false,
    this.isDanger = false,
    this.customColor,
  });

  @override
  State<SettingsActionPill> createState() => _SettingsActionPillState();
}

class _SettingsActionPillState extends State<SettingsActionPill> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null && !widget.loading;
    final reduceMotion = SettingsEditorialPalette.reduceMotion(context);

    final Color bg;
    final Color fg;
    final Color border;

    if (widget.isDanger) {
      bg = SettingsEditorialPalette.dangerTint;
      fg = SettingsEditorialPalette.danger;
      border = const Color(0xFFFCA5A5);
    } else if (widget.isOutlined) {
      bg = SettingsEditorialPalette.crispWhite;
      fg = SettingsEditorialPalette.navy;
      border = SettingsEditorialPalette.subtleBorder;
    } else {
      bg = enabled
          ? (widget.customColor ?? SettingsEditorialPalette.primary)
          : const Color(0xFFCBD5E1);
      fg = Colors.white;
      border = bg;
    }

    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      child: GestureDetector(
        onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
        onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
        onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
        onTap: enabled ? widget.onTap : null,
        child: AnimatedScale(
          scale: (_pressed && !reduceMotion) ? 0.985 : 1.0,
          duration: const Duration(milliseconds: 110),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: border, width: 1.2),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (widget.loading) ...[
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2, color: fg),
                  ),
                  const SizedBox(width: 9),
                ] else if (widget.icon != null) ...[
                  Icon(widget.icon, size: 17, color: fg),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(
                    widget.label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: fg,
                      fontFamilyFallback: SettingsEditorialPalette.fontFallback,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
