import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/responsive/responsive_builder.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/desktop_sidebar.dart';
import '../../../shared/widgets/mobile_bottom_nav.dart';
import '../../../shared/widgets/language_selector_button.dart';
import '../../../core/localization/app_language.dart';
import '../../../core/localization/app_strings.dart';
import '../../../data/mock/mock_carevora_data.dart';
import '../../auth/application/auth_controller.dart';
import 'alerts_notifications_page.dart';
import 'widgets/elder_game_invite_notifications.dart';
import '../../../shared/widgets/carevora_ambient_backdrop.dart';

class DashboardShell extends ConsumerWidget {
  final Widget child;

  const DashboardShell({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final location = GoRouterState.of(context).matchedLocation;
    final authState = ref.watch(authProvider).state;
    final lang = ref.watch(languageProvider).currentLanguage;
    final strings = AppStrings(lang);

    return ElderInviteNotificationHost(
      enabled: authState.isElder,
      elderName: authState.userName,
      elderHomeId: authState.elderHomeId ?? 1,
      token: authState.token,
      isSinhala: strings.isSinhala,
      builder: (ctx, elderBellButton) => Scaffold(
        backgroundColor: AppColors.dashboardBg,
        drawer: Drawer(
          backgroundColor: AppColors.card,
          child: SafeArea(
            child: DesktopSidebar(currentRoute: location, isCollapsed: false),
          ),
        ),
        body: ResponsiveBuilder(
          // Keep the Stack -> Positioned.fill -> Column structure invariant
          // across mobile, tablet, and desktop breakpoints so ShellRoute's
          // child Navigator (and its GlobalKey) is never deactivated & reparented.
          mobile: (context) => _buildResponsiveShellLayout(
            context,
            authState,
            strings: strings,
            location: location,
            elderBellButton: elderBellButton,
            isMobile: true,
            isTablet: false,
          ),
          tablet: (context) => _buildResponsiveShellLayout(
            context,
            authState,
            strings: strings,
            location: location,
            elderBellButton: elderBellButton,
            isMobile: false,
            isTablet: true,
          ),
          desktop: (context) => _buildResponsiveShellLayout(
            context,
            authState,
            strings: strings,
            location: location,
            elderBellButton: elderBellButton,
            isMobile: false,
            isTablet: false,
          ),
        ),
      ),
    );
  }

  Widget _buildResponsiveShellLayout(
    BuildContext context,
    AuthState authState, {
    required AppStrings strings,
    required String location,
    Widget? elderBellButton,
    required bool isMobile,
    required bool isTablet,
  }) {
    final double sidebarWidth = isMobile ? 0.0 : (isTablet ? 78.0 : 264.0);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          left: sidebarWidth,
          child: Column(
            children: [
              _buildTopBar(
                context,
                authState,
                strings: strings,
                location: location,
                isMobile: isMobile,
                elderBellButton: elderBellButton,
              ),
              _buildContentWithBackdrop(child, location),
              if (isMobile)
                MobileBottomNav(
                  currentRoute: location,
                  isElder: authState.isElder,
                )
              else
                const SizedBox.shrink(),
            ],
          ),
        ),
        if (!isMobile)
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: sidebarWidth,
            child: DesktopSidebar(
              currentRoute: location,
              isCollapsed: isTablet,
            ),
          )
        else
          const SizedBox.shrink(),
      ],
    );
  }

  Widget _buildContentWithBackdrop(Widget content, String currentRoute) {
    // Pages that already have their own dedicated bespoke animations
    // or explicitly opt out of the global ambient backdrop
    final bool hasOwnAnimation =
        currentRoute.startsWith('/dashboard/elder-home') ||
        currentRoute.startsWith('/dashboard/cognitive') ||
        currentRoute.startsWith('/dashboard/memory-games') ||
        currentRoute.startsWith('/dashboard/settings') ||
        currentRoute.startsWith('/dashboard/alerts') ||
        currentRoute.startsWith('/dashboard/metabolic') ||
        currentRoute.startsWith('/dashboard/station-help') ||
        currentRoute.startsWith('/dashboard/care-plans') ||
        currentRoute.startsWith('/dashboard/reports') ||
        currentRoute.startsWith('/dashboard/medicine') ||
        currentRoute.startsWith('/dashboard/doctor');

    // Keep the Stack structure invariant across routes so ShellRoute's
    // child Navigator (and its GlobalKey) is never deactivated & reparented.
    return Expanded(
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: hasOwnAnimation
                  ? const SizedBox.shrink()
                  : const CarevoraAmbientBackdrop(),
            ),
          ),
          content,
        ],
      ),
    );
  }

  String _resolveElderPageTitle(String location, AppStrings strings) {
    final isSi = strings.isSinhala;
    if (location.startsWith('/dashboard/elder-meal')) {
      return isSi ? 'අද ආහාර සටහන' : "Today's Meals";
    }
    if (location.startsWith('/dashboard/elder-reading')) {
      return isSi ? 'පොත් කියවීම' : 'Story & Wisdom Corner';
    }
    if (location.startsWith('/dashboard/elder-creative')) {
      return isSi ? 'නිර්මාණාත්මක විනෝදාංශ' : 'Creative & Garden Joy';
    }
    if (location.startsWith('/dashboard/elder-music')) {
      return isSi ? 'සන්සුන් සංගීතය' : 'Calming Soundscapes';
    }
    if (location.startsWith('/dashboard/elder-recommendations')) {
      return isSi ? 'නිර්දේශ' : 'Recommendations';
    }
    if (location.startsWith('/dashboard/emotional-games')) {
      return 'Emotional Games';
    }
    if (location.startsWith('/dashboard/memory-games')) {
      return isSi ? 'මතක ක්‍රීඩා' : strings.memoryGames;
    }
    if (location.startsWith('/dashboard/loneliness-assessment')) {
      return isSi ? 'තනිකම පරීක්ෂාව (UCLA-3)' : 'Loneliness Check-in';
    }
    if (location.startsWith('/dashboard/emotional')) {
      return isSi ? 'මානසික සුවතාවය' : strings.emotionalWellness;
    }
    if (location.startsWith('/dashboard/cognitive')) {
      return isSi ? 'මතක පරීක්ෂාව' : strings.cognitiveAssessment;
    }
    if (location.startsWith('/dashboard/metabolic')) {
      return isSi ? 'සෞඛ්‍ය තොරතුරු' : strings.metabolicHealth;
    }
    if (location.startsWith('/dashboard/station-help')) {
      return isSi ? 'සහය ලබා ගැනීම' : strings.stationHelpAndCalls;
    }
    if (location.startsWith('/dashboard/settings')) {
      return isSi ? 'සැකසුම්' : strings.settings;
    }
    return isSi ? 'මුල් පිටුව' : strings.overview;
  }

  Widget _buildTopBar(
    BuildContext context,
    AuthState authState, {
    required AppStrings strings,
    required String location,
    required bool isMobile,
    Widget? elderBellButton,
  }) {
    final isSi = strings.isSinhala;
    final pageTitle = authState.isElder
        ? _resolveElderPageTitle(location, strings)
        : strings.welcomeBack;

    return Container(
      height: 64,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          bottom: BorderSide(color: Color(0xFFE5E7EB), width: 1.0),
        ),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: isMobile ? 12 : 24),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final useCompactLang = isMobile || constraints.maxWidth < 740;
            return Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (isMobile) ...[
                  Builder(
                    builder: (ctx) => IconButton(
                      icon: const Icon(
                        LucideIcons.menu,
                        color: Color(0xFF0F172A),
                        size: 20,
                      ),
                      tooltip: 'Open Navigation Menu',
                      onPressed: () => Scaffold.of(ctx).openDrawer(),
                      style: IconButton.styleFrom(
                        backgroundColor: const Color(0xFFF8FAFC),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                          side: const BorderSide(color: Color(0xFFE2E8F0)),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (authState.isElder) ...[
                            Container(
                              width: 7,
                              height: 7,
                              decoration: const BoxDecoration(
                                color: AppColors.leafGreen,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          Flexible(
                            child: Text(
                              pageTitle,
                              style: AppTextStyles.h4.copyWith(
                                fontSize: isMobile ? 15 : 16.5,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF0F172A),
                                letterSpacing: -0.25,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      if (!isMobile && !authState.isElder)
                        Text(
                          strings.residentsWellnessOverview,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: Color(0xFF64748B),
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: isMobile
                        ? constraints.maxWidth * 0.56
                        : constraints.maxWidth * 0.65,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Accessible Language Switcher (English / සිංහල)
                        LanguageSelectorButton(compact: useCompactLang),
                        const SizedBox(width: 10),
                        // Live Date and Time Pill
                        if (!isMobile) _LiveDateTimeChip(isSinhala: isSi),
                        if (!isMobile) const SizedBox(width: 10),
                        // Bell Notification Icon with Live Real Badge
                        if (authState.isElder && elderBellButton != null)
                          elderBellButton
                        else
                          _StaffAlertsBellButton(
                            authState: authState,
                            isMobile: isMobile,
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _LiveDateTimeChip extends StatefulWidget {
  final bool isSinhala;

  const _LiveDateTimeChip({required this.isSinhala});

  @override
  State<_LiveDateTimeChip> createState() => _LiveDateTimeChipState();
}

class _LiveDateTimeChipState extends State<_LiveDateTimeChip> {
  late DateTime _now;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() {
          _now = DateTime.now();
        });
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  static const _monthsEn = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
  ];

  static const _monthsSi = [
    'ජනවාරි', 'පෙබරවාරි', 'මාර්තු', 'අප්‍රේල්', 'මැයි', 'ජූනි',
    'ජූලි', 'අගෝස්තු', 'සැප්තැම්බර්', 'ඔක්තෝබර්', 'නොවැම්බර්', 'දෙසැම්බර්'
  ];

  String _formatDate(DateTime dt) {
    if (widget.isSinhala) {
      return 'අද, ${dt.year} ${_monthsSi[dt.month - 1]} ${dt.day}';
    }
    return 'Today, ${dt.day} ${_monthsEn[dt.month - 1]} ${dt.year}';
  }

  String _formatTime(DateTime dt) {
    final hour = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final minute = dt.minute.toString().padLeft(2, '0');
    if (widget.isSinhala) {
      final period = dt.hour >= 12 ? 'ප.ව.' : 'පෙ.ව.';
      return '$period ${hour.toString().padLeft(2, '0')}:$minute';
    }
    final period = dt.hour >= 12 ? 'PM' : 'AM';
    return '${hour.toString().padLeft(2, '0')}:$minute $period';
  }

  @override
  Widget build(BuildContext context) {
    final dateStr = _formatDate(_now);
    final timeStr = _formatTime(_now);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0), width: 1.0),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            LucideIcons.calendar,
            size: 14,
            color: AppColors.primary,
          ),
          const SizedBox(width: 7),
          Text(
            dateStr,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: Color(0xFF334155),
            ),
          ),
          Container(
            width: 1,
            height: 13,
            margin: const EdgeInsets.symmetric(horizontal: 10),
            color: const Color(0xFFCBD5E1),
          ),
          const Icon(
            LucideIcons.clock,
            size: 14,
            color: AppColors.primary,
          ),
          const SizedBox(width: 6),
          Text(
            timeStr,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: Color(0xFF334155),
            ),
          ),
        ],
      ),
    );
  }
}

/// Live reactive Staff/Caregiver notification bell button synced with real
/// clinical alerts. Automatically syncs on login & updates instantly whenever
/// alerts are refreshed or acknowledged.
class _StaffAlertsBellButton extends StatefulWidget {
  final AuthState authState;
  final bool isMobile;

  const _StaffAlertsBellButton({
    required this.authState,
    required this.isMobile,
  });

  @override
  State<_StaffAlertsBellButton> createState() => _StaffAlertsBellButtonState();
}

class _StaffAlertsBellButtonState extends State<_StaffAlertsBellButton> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ClinicalAlertsSync.sync(widget.authState);
    });
  }

  @override
  void didUpdateWidget(covariant _StaffAlertsBellButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.authState.elderHomeId != widget.authState.elderHomeId ||
        oldWidget.authState.token != widget.authState.token) {
      ClinicalAlertsSync.sync(widget.authState, force: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: MockCarevoraData.alertsVersion,
      builder: (context, _, _) {
        final count = MockCarevoraData.alerts
            .where(
              (a) =>
                  a.id != 'ALT-1' &&
                  a.id != 'ALT-3' &&
                  !MockCarevoraData.acknowledgedAlertIds.contains(a.id),
            )
            .length;

        return Stack(
          alignment: Alignment.topRight,
          children: [
            IconButton(
              padding: EdgeInsets.all(widget.isMobile ? 8 : 10),
              constraints: const BoxConstraints(),
              icon: const Icon(
                LucideIcons.bell,
                size: 24,
                color: AppColors.navy,
              ),
              onPressed: () => context.go('/dashboard/alerts'),
            ),
            if (count > 0)
              Positioned(
                top: widget.isMobile ? 2 : 4,
                right: widget.isMobile ? 2 : 4,
                child: IgnorePointer(
                  child: Container(
                    constraints: const BoxConstraints(
                      minWidth: 19,
                      minHeight: 19,
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    decoration: BoxDecoration(
                      color: AppColors.riskHigh,
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(color: Colors.white, width: 1.5),
                    ),
                    child: Center(
                      child: Text(
                        count > 99 ? '99+' : '$count',
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

