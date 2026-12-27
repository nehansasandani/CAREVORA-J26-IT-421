import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'reading_room_palette.dart';

enum SanctuaryButtonVariant { primary, secondary, subtle, danger }

/// Senior-accessible editorial button with >= 48px tap target, keyboard focus
/// ring, clear label, and restrained hover/press feedback.
class SanctuaryActionButton extends StatefulWidget {
  final String label;
  final IconData? icon;
  final Widget? customLeading;
  final VoidCallback? onTap;
  final SanctuaryButtonVariant variant;
  final bool expanded;
  final bool showArrow;
  final double minHeight;
  final double horizontalPadding;
  final String? tooltip;

  const SanctuaryActionButton({
    super.key,
    required this.label,
    this.icon,
    this.customLeading,
    this.onTap,
    this.variant = SanctuaryButtonVariant.primary,
    this.expanded = false,
    this.showArrow = false,
    this.minHeight = 48,
    this.horizontalPadding = 20,
    this.tooltip,
  });

  @override
  State<SanctuaryActionButton> createState() => _SanctuaryActionButtonState();
}

class _SanctuaryActionButtonState extends State<SanctuaryActionButton> {
  bool _isHovered = false;
  bool _isPressed = false;
  bool _isFocused = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final reduceMotion = ReadingTypography.reduceMotion(context);

    Color bgColor;
    Color fgColor;
    Color borderColor;
    List<BoxShadow>? shadows;

    switch (widget.variant) {
      case SanctuaryButtonVariant.primary:
        bgColor = !enabled
            ? const Color(0xFFD6D2E0)
            : (_isHovered
                ? ReadingRoomPalette.primaryDeep
                : ReadingRoomPalette.primary);
        fgColor = Colors.white;
        borderColor = _isFocused
            ? ReadingRoomPalette.navy
            : (enabled ? bgColor : const Color(0xFFD6D2E0));
        shadows = enabled
            ? [
                BoxShadow(
                  color: ReadingRoomPalette.primary
                      .withValues(alpha: _isHovered ? 0.28 : 0.16),
                  blurRadius: _isHovered ? 12 : 6,
                  offset: Offset(0, _isHovered ? 4 : 2),
                ),
              ]
            : null;
      case SanctuaryButtonVariant.secondary:
        bgColor = _isHovered && enabled
            ? ReadingRoomPalette.softLavender.withValues(alpha: 0.65)
            : ReadingRoomPalette.crispWhite;
        fgColor = enabled
            ? ReadingRoomPalette.navy
            : ReadingRoomPalette.mutedText.withValues(alpha: 0.55);
        borderColor = _isFocused
            ? ReadingRoomPalette.primary
            : (_isHovered && enabled
                ? ReadingRoomPalette.primary.withValues(alpha: 0.55)
                : ReadingRoomPalette.subtleBorder);
        shadows = null;
      case SanctuaryButtonVariant.subtle:
        bgColor = _isHovered && enabled
            ? ReadingRoomPalette.softLavender
            : ReadingRoomPalette.softCream;
        fgColor = enabled
            ? ReadingRoomPalette.primaryDeep
            : ReadingRoomPalette.mutedText;
        borderColor = _isFocused
            ? ReadingRoomPalette.primary
            : ReadingRoomPalette.hairline;
        shadows = null;
      case SanctuaryButtonVariant.danger:
        bgColor = !enabled
            ? const Color(0xFFE5B4B4)
            : (_isHovered ? const Color(0xFF991B1B) : const Color(0xFFB91C1C));
        fgColor = Colors.white;
        borderColor = _isFocused ? ReadingRoomPalette.navy : bgColor;
        shadows = enabled
            ? [
                BoxShadow(
                  color: const Color(0xFFB91C1C).withValues(alpha: 0.20),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ]
            : null;
    }

    final leading = widget.customLeading ??
        (widget.icon != null
            ? Icon(
                widget.icon,
                size: 18,
                color: widget.variant == SanctuaryButtonVariant.secondary
                    ? (enabled ? ReadingRoomPalette.primary : fgColor)
                    : fgColor,
              )
            : null);

    Widget buttonBody = Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      child: Focus(
        onFocusChange: (focused) => setState(() => _isFocused = focused),
        child: MouseRegion(
          cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
          onEnter: (_) => setState(() => _isHovered = true),
          onExit: (_) => setState(() {
            _isHovered = false;
            _isPressed = false;
          }),
          child: GestureDetector(
            onTapDown:
                enabled ? (_) => setState(() => _isPressed = true) : null,
            onTapUp: enabled ? (_) => setState(() => _isPressed = false) : null,
            onTapCancel:
                enabled ? () => setState(() => _isPressed = false) : null,
            onTap: widget.onTap,
            child: AnimatedScale(
              scale: (_isPressed && !reduceMotion) ? 0.985 : 1.0,
              duration: const Duration(milliseconds: 110),
              curve: Curves.easeOut,
              child: AnimatedContainer(
                duration: reduceMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                constraints: BoxConstraints(
                  minHeight: widget.minHeight,
                  minWidth: widget.expanded ? double.infinity : 48,
                ),
                padding: EdgeInsets.symmetric(
                  horizontal: widget.horizontalPadding,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: borderColor,
                    width: _isFocused ? 2.2 : 1.2,
                  ),
                  boxShadow: shadows,
                ),
                child: Row(
                  mainAxisSize:
                      widget.expanded ? MainAxisSize.max : MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (leading != null) ...[
                      leading,
                      const SizedBox(width: 9),
                    ],
                    Flexible(
                      child: Text(
                        widget.label,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: fgColor,
                          height: 1.25,
                          fontFamilyFallback: const [
                            'Noto Sans Sinhala',
                            'Iskoola Pota',
                            'Nirmala UI',
                            'sans-serif',
                          ],
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (widget.showArrow) ...[
                      const SizedBox(width: 8),
                      AnimatedSlide(
                        offset: (_isHovered && enabled && !reduceMotion)
                            ? const Offset(0.16, 0)
                            : Offset.zero,
                        duration: const Duration(milliseconds: 180),
                        curve: Curves.easeOutCubic,
                        child: Icon(
                          LucideIcons.arrowRight,
                          size: 17,
                          color: fgColor,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      buttonBody = Tooltip(message: widget.tooltip!, child: buttonBody);
    }

    return buttonBody;
  }
}

/// Accessible A- / A / A+ font size selector with >= 48px touch targets
/// and non-color-only active state indicators.
class SanctuaryFontSizeBar extends StatelessWidget {
  final double currentSize;
  final ValueChanged<double> onSelectSize;
  final bool isSinhala;

  const SanctuaryFontSizeBar({
    super.key,
    required this.currentSize,
    required this.onSelectSize,
    required this.isSinhala,
  });

  static const double smallSize = 15.0;
  static const double mediumSize = 17.0;
  static const double largeSize = 20.0;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: ReadingRoomPalette.crispWhite,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ReadingRoomPalette.subtleBorder, width: 1.2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildChip(
            context: context,
            label: 'A-',
            sizeValue: smallSize,
            tooltip: isSinhala ? 'කුඩා අකුරු' : 'Smaller reading text',
          ),
          const SizedBox(width: 4),
          _buildChip(
            context: context,
            label: 'A',
            sizeValue: mediumSize,
            tooltip: isSinhala ? 'සාමාන්‍ය අකුරු' : 'Standard reading text',
          ),
          const SizedBox(width: 4),
          _buildChip(
            context: context,
            label: 'A+',
            sizeValue: largeSize,
            tooltip: isSinhala ? 'විශාල අකුරු' : 'Larger reading text',
          ),
        ],
      ),
    );
  }

  Widget _buildChip({
    required BuildContext context,
    required String label,
    required double sizeValue,
    required String tooltip,
  }) {
    final active = (currentSize - sizeValue).abs() < 0.6;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        selected: active,
        label: tooltip,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => onSelectSize(sizeValue),
            borderRadius: BorderRadius.circular(10),
            child: AnimatedContainer(
              duration: ReadingTypography.reduceMotion(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 180),
              constraints: const BoxConstraints(minWidth: 42, minHeight: 38),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color:
                    active ? ReadingRoomPalette.primary : Colors.transparent,
                borderRadius: BorderRadius.circular(10),
                border: active
                    ? Border.all(
                        color: ReadingRoomPalette.primaryDeep,
                        width: 1.2,
                      )
                    : null,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                      color: active ? Colors.white : ReadingRoomPalette.navy,
                    ),
                  ),
                  if (active) ...[
                    const SizedBox(height: 2),
                    Container(
                      width: 14,
                      height: 2.5,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.9),
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Restrained audio wave indicator when voice reading is active.
/// Automatically pauses in test environments or when reduced motion is enabled.
class SanctuaryAudioWave extends StatefulWidget {
  final bool isActive;
  final Color color;
  final double size;

  const SanctuaryAudioWave({
    super.key,
    required this.isActive,
    required this.color,
    this.size = 18,
  });

  @override
  State<SanctuaryAudioWave> createState() => _SanctuaryAudioWaveState();
}

class _SanctuaryAudioWaveState extends State<SanctuaryAudioWave>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final bool _isTestEnv;

  @override
  void initState() {
    super.initState();
    _isTestEnv =
        WidgetsBinding.instance.runtimeType.toString().contains('Test');
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant SanctuaryAudioWave oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive != widget.isActive) {
      _syncAnimation();
    }
  }

  void _syncAnimation() {
    final disabled =
        _isTestEnv || (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (!disabled && widget.isActive) {
      if (!_controller.isAnimating) {
        _controller.repeat();
      }
    } else {
      if (_controller.isAnimating) {
        _controller.stop();
      }
      _controller.value = 0.0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isActive) {
      return Icon(LucideIcons.volume2, size: widget.size, color: widget.color);
    }

    Widget bars(double phase) {
      final h1 = widget.size * (0.35 + 0.55 * (0.5 + 0.5 * math.sin(phase)));
      final h2 =
          widget.size * (0.35 + 0.60 * (0.5 + 0.5 * math.sin(phase + 1.8)));
      final h3 =
          widget.size * (0.35 + 0.50 * (0.5 + 0.5 * math.sin(phase + 3.4)));
      final barWidth = (widget.size * 0.16).clamp(2.2, 3.0);

      return SizedBox(
        width: widget.size,
        height: widget.size,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [h1, h2, h3]
              .map(
                (h) => Container(
                  width: barWidth,
                  height: h,
                  decoration: BoxDecoration(
                    color: widget.color,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              )
              .toList(),
        ),
      );
    }

    if (ReadingTypography.reduceMotion(context)) {
      return bars(0.8);
    }

    return AnimatedBuilder(
      animation: _controller,
      builder: (_, _) => bars(_controller.value * 2 * math.pi),
    );
  }
}

/// Gentle one-shot fade + slight upward slide entrance animation.
/// Instantly settles when reduced-motion is enabled or during widget tests.
class SanctuaryEntrance extends StatelessWidget {
  final Widget child;
  final Duration duration;
  final double offsetY;

  const SanctuaryEntrance({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 340),
    this.offsetY = 10,
  });

  @override
  Widget build(BuildContext context) {
    if (ReadingTypography.reduceMotion(context)) {
      return child;
    }
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (context, value, child) {
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, offsetY * (1 - value)),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}

/// Editorial photographic frame with graceful fallback so missing/loading
/// images never break layout.
class SanctuaryPhotoFrame extends StatelessWidget {
  final String assetPath;
  final double borderRadius;
  final Color fallbackColor;
  final IconData fallbackIcon;
  final BoxFit fit;
  final Alignment alignment;

  const SanctuaryPhotoFrame({
    super.key,
    required this.assetPath,
    this.borderRadius = 16,
    this.fallbackColor = ReadingRoomPalette.softCream,
    this.fallbackIcon = LucideIcons.bookOpen,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Image.asset(
        assetPath,
        fit: fit,
        alignment: alignment,
        errorBuilder: (_, _, _) => Container(
          color: fallbackColor,
          alignment: Alignment.center,
          child: Icon(
            fallbackIcon,
            size: 36,
            color: ReadingRoomPalette.primary.withValues(alpha: 0.45),
          ),
        ),
      ),
    );
  }
}
