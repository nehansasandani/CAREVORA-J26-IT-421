import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/localization/app_language.dart';
import '../../core/localization/app_strings.dart';
import '../../core/localization/sinhala_name_transliterator.dart';
import '../../core/theme/app_colors.dart';
import '../../features/assessment/application/emotional_assessment_service.dart';
import '../../features/auth/application/auth_controller.dart';
import 'carevora_avatar.dart';

/// Completely rebuilt, clean, modern executive navigation sidebar for CAREVORA.
/// Preserves every role route, session navigation guard, bilingual label,
/// user profile identity, and logout workflow while eliminating cluttered
/// pill bubbles, floating sparkles, emojis, and rainbow icon noise.
class DesktopSidebar extends ConsumerWidget {
  final String currentRoute;
  final bool isCollapsed;

  const DesktopSidebar({
    super.key,
    required this.currentRoute,
    this.isCollapsed = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authProvider).state;
    final lang = ref.watch(languageProvider).currentLanguage;
    final strings = AppStrings(lang);
    final isSi = strings.isSinhala;
    final width = isCollapsed ? 78.0 : 264.0;

    final userName =
        authState.userName ?? (isSi ? 'නේවාසිකයා' : 'Care Specialist');
    final displayUserName = isSi
        ? SinhalaNameTransliterator.toSinhala(userName, fallback: 'නේවාසිකයා')
        : userName;
    final roleName = authState.role == UserRole.elder
        ? (isSi ? 'වැඩිහිටියා' : 'Elder')
        : (authState.role == UserRole.doctor
            ? (isSi ? 'වෛද්‍යවරයා' : 'Doctor')
            : (isSi ? 'භාරකරු' : 'Caregiver'));
    final facilityName =
        (authState.elderHomeName != null && authState.elderHomeName!.isNotEmpty)
            ? authState.elderHomeName!
            : 'Serene Valley Senior Living';

    String initials = 'CV';
    final parts = userName
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.length >= 2 && parts[0].isNotEmpty && parts[1].isNotEmpty) {
      initials = '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    } else if (parts.isNotEmpty && parts[0].isNotEmpty) {
      initials =
          parts[0].substring(0, parts[0].length >= 2 ? 2 : 1).toUpperCase();
    }

    Future<void> handleLogout() async {
      final allowed =
          await ElderAssessmentNavigationGuard.handleNavigationAttempt(
        context,
        targetRoute: '/login',
        isSinhala: isSi,
      );
      if (!allowed) return;
      await ref.read(authProvider).logout();
      if (context.mounted) context.go('/login');
    }

    return Container(
      width: width,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          right: BorderSide(color: Color(0xFFE5E7EB), width: 1.0),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Clean Executive Brand Lockup
          _buildBrandHeader(isCollapsed),
          const Divider(height: 1, thickness: 1, color: Color(0xFFF1F5F9)),

          // 2. Categorized Navigation Links
          Expanded(
            child: ListView(
              padding: EdgeInsets.symmetric(
                horizontal: isCollapsed ? 10 : 14,
                vertical: 14,
              ),
              children: authState.isElder
                  ? _buildElderMenu(context, strings, isSi)
                  : _buildStaffMenu(context, authState, strings, isSi),
            ),
          ),

          // 3. Clean Account Profile & Sign Out Footer
          const Divider(height: 1, thickness: 1, color: Color(0xFFF1F5F9)),
          _buildFooterDock(
            context: context,
            isCollapsed: isCollapsed,
            isSi: isSi,
            displayUserName: displayUserName,
            roleName: roleName,
            facilityName: facilityName,
            avatarUrl: authState.avatarUrl,
            initials: initials,
            logOutLabel: isSi ? 'ඉවත්වන්න' : strings.logOut,
            onLogout: handleLogout,
          ),
        ],
      ),
    );
  }

  Widget _buildBrandHeader(bool collapsed) {
    if (collapsed) {
      return SizedBox(
        height: 64,
        child: Center(
          child: Tooltip(
            message: 'CAREVORA',
            child: Image.asset(
              'assets/images/carevora_logo_official.png',
              width: 36,
              height: 36,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.high,
            ),
          ),
        ),
      );
    }

    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 38,
            height: 38,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: const Color(0xFFF8F7FC),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFEDE9FE)),
            ),
            child: Image.asset(
              'assets/images/carevora_logo_official.png',
              fit: BoxFit.contain,
              filterQuality: FilterQuality.high,
            ),
          ),
          const SizedBox(width: 11),
          const Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CAREVORA',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                    letterSpacing: 1.3,
                    height: 1.1,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Compassionate Care',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFF64748B),
                    letterSpacing: 0.15,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionLabel(String title) {
    if (isCollapsed) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 8, horizontal: 10),
        child: Divider(height: 1, thickness: 1, color: Color(0xFFF1F5F9)),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
      child: Text(
        title.toUpperCase(),
        style: const TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: Color(0xFF94A3B8),
          letterSpacing: 0.9,
        ),
      ),
    );
  }

  List<Widget> _buildElderMenu(
    BuildContext context,
    AppStrings strings,
    bool isSi,
  ) {
    return [
      _buildSectionLabel(isSi ? 'ප්‍රධාන' : 'Main'),
      _navItem(
        context,
        icon: LucideIcons.home,
        label: isSi ? 'මුල් පිටුව' : strings.overview,
        route: '/dashboard/elder-home',
      ),
      _navItem(
        context,
        icon: LucideIcons.brain,
        label: isSi ? 'මතක පරීක්ෂාව' : strings.cognitiveAssessment,
        route: '/dashboard/cognitive/session',
      ),
      _navItem(
        context,
        icon: LucideIcons.heart,
        label: isSi ? 'මානසික සුවතාවය' : strings.emotionalWellness,
        route: '/dashboard/emotional',
      ),
      _navItem(
        context,
        icon: LucideIcons.heartHandshake,
        label: isSi ? 'තනිකම පරීක්ෂාව' : 'Loneliness Check-in',
        route: '/dashboard/loneliness-assessment',
      ),
      _navItem(
        context,
        icon: LucideIcons.clipboardList,
        label: isSi ? 'නිර්දේශ' : 'Recommendations',
        route: '/dashboard/elder-recommendations',
      ),
      _navItem(
        context,
        icon: LucideIcons.activity,
        label: isSi ? 'සෞඛ්‍ය තොරතුරු' : strings.metabolicHealth,
        route: '/dashboard/metabolic',
      ),
      _buildSectionLabel(isSi ? 'ක්‍රියාකාරකම්' : 'Activities'),
      _navItem(
        context,
        icon: LucideIcons.gamepad2,
        label: isSi ? 'මතක ක්‍රීඩා' : strings.memoryGames,
        route: '/dashboard/memory-games',
      ),
      _navItem(
        context,
        icon: LucideIcons.smile,
        label: 'Emotional Games',
        route: '/dashboard/emotional-games',
      ),
      _buildSectionLabel(isSi ? 'සහාය' : 'Support'),
      _navItem(
        context,
        icon: LucideIcons.phoneCall,
        label: isSi ? 'සහය ලබා ගැනීම' : strings.stationHelpAndCalls,
        route: '/dashboard/station-help',
      ),
      _navItem(
        context,
        icon: LucideIcons.settings,
        label: isSi ? 'සැකසුම්' : strings.settings,
        route: '/dashboard/settings',
      ),
    ];
  }

  List<Widget> _buildStaffMenu(
    BuildContext context,
    AuthState authState,
    AppStrings strings,
    bool isSi,
  ) {
    return [
      _buildSectionLabel(isSi ? 'මූලික' : 'Overview'),
      _navItem(
        context,
        icon: LucideIcons.barChart3,
        label: isSi ? 'ප්‍රගති පුවරුව' : 'Analytics Dashboard',
        route: '/dashboard/reports',
      ),
      _navItem(
        context,
        icon: LucideIcons.users,
        label: isSi ? 'නේවාසික ලැයිස්තුව' : strings.residentDirectory,
        route: '/dashboard/residents',
      ),
      _navItem(
        context,
        icon: LucideIcons.bell,
        label: isSi ? 'දැනුම්දීම්' : strings.alertsAndNotifications,
        route: '/dashboard/alerts',
      ),
      _buildSectionLabel(isSi ? 'සුවතාවය සහ සත්කාර' : 'Wellness & Care'),
      _navItem(
        context,
        icon: LucideIcons.brain,
        label: authState.isCaregiver
            ? (isSi ? 'මතක සුවතාවය' : 'Cognitive Wellness')
            : (isSi ? 'මතක පරීක්ෂාව' : strings.cognitiveAssessment),
        route: '/dashboard/cognitive/session',
      ),
      _navItem(
        context,
        icon: LucideIcons.heart,
        label: isSi ? 'මානසික සුවතාවය' : strings.emotionalWellness,
        route: '/dashboard/emotional',
      ),
      _navItem(
        context,
        icon: LucideIcons.heartHandshake,
        label: isSi ? 'තනිකම පරීක්ෂාව' : 'Loneliness Check-in',
        route: '/dashboard/loneliness-assessment',
      ),
      if (authState.isCaregiver)
        _navItem(
          context,
          icon: LucideIcons.activity,
          label: isSi ? 'ශරීර සෞඛ්‍යය' : strings.metabolicHealth,
          route: '/dashboard/metabolic',
        ),
      _navItem(
        context,
        icon: LucideIcons.scanText,
        label: isSi ? 'රසායනාගාර වාර්තා' : 'Lab Report Scanner',
        route: '/dashboard/lab-scanner',
      ),
      _navItem(
        context,
        icon: LucideIcons.clipboardList,
        label: isSi ? 'සත්කාර සැලසුම්' : strings.carePlans,
        route: '/dashboard/care-plans',
      ),
      _buildSectionLabel(isSi ? 'වෛද්‍ය සහ සමාජ' : 'Clinical & Social'),
      _navItem(
        context,
        icon: LucideIcons.stethoscope,
        label: isSi ? 'වෛද්‍ය බෙහෙත්' : 'Doctor Prescribing',
        route: '/dashboard/doctor',
      ),
      _navItem(
        context,
        icon: LucideIcons.pill,
        label: isSi ? 'දිනපතා බෙහෙත්' : 'Live Medicine Board',
        route: '/dashboard/medicine',
      ),
      _navItem(
        context,
        icon: LucideIcons.clipboardCheck,
        label: isSi ? 'සමාජ සබඳතා' : 'Social Audit Hub',
        route: '/dashboard/social-audit',
      ),
      if (authState.isCaregiver || authState.isDoctor)
        _navItem(
          context,
          icon: LucideIcons.eye,
          label: isSi ? 'හැසිරීම් රටා' : 'Behaviour Patterns',
          route: '/dashboard/behaviour-patterns',
        ),
      if (authState.isCaregiver || authState.isDoctor)
        _navItem(
          context,
          icon: LucideIcons.scanEye,
          label: isSi ? 'AI හැසිරීම් විශ්ලේෂණය' : 'AI Behaviour Analysis',
          route: '/dashboard/ai-behaviour-analysis',
        ),
      if (!authState.isCaregiver)
        _navItem(
          context,
          icon: LucideIcons.trendingUp,
          label: isSi ? 'මානසික ප්‍රවණතා' : 'Emotional RALPA Trajectory',
          route: '/dashboard/emotional-ralpa-trajectory',
        ),
      _buildSectionLabel(isSi ? 'පරිපාලන' : 'Operations'),
      _navItem(
        context,
        icon: LucideIcons.utensils,
        label: isSi ? 'දාන හා පරිත්‍යාග' : 'Meals & Donations',
        route: '/dashboard/dana-bookings',
      ),
      _navItem(
        context,
        icon: LucideIcons.phoneCall,
        label: isSi ? 'සහාය සහ ඇමතුම්' : strings.stationHelpAndCalls,
        route: '/dashboard/station-help',
      ),
      _navItem(
        context,
        icon: LucideIcons.settings,
        label: isSi ? 'සැකසුම්' : strings.settings,
        route: '/dashboard/settings',
      ),
    ];
  }

  Widget _navItem(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String route,
  }) {
    final isActive = currentRoute == route ||
        (route != '/dashboard' && currentRoute.startsWith('$route/')) ||
        (route == '/dashboard/elder-home' &&
            (currentRoute == '/dashboard/elder-meal' ||
                currentRoute == '/dashboard/elder-reading' ||
                currentRoute == '/dashboard/elder-music' ||
                currentRoute == '/dashboard/elder-creative'));

    return ValueListenableBuilder<bool>(
      valueListenable: ElderAssessmentNavigationGuard.sessionInProgress,
      builder: (context, isSessionLocked, _) {
        final bool isRouteLocked = isSessionLocked &&
            route != '/dashboard/emotional' &&
            route != '/dashboard/elder-home';

        return _ModernSidebarNavItem(
          icon: icon,
          label: label,
          isActive: isActive,
          isCollapsed: isCollapsed,
          isLocked: isRouteLocked,
          onTap: () async {
            final isSi = ProviderScope.containerOf(context, listen: false)
                .read(languageProvider)
                .isSinhala;
            final allowed =
                await ElderAssessmentNavigationGuard.handleNavigationAttempt(
              context,
              targetRoute: route,
              isSinhala: isSi,
            );
            if (allowed && context.mounted) {
              // Close mobile Drawer automatically if open
              final scaffold = Scaffold.maybeOf(context);
              if (scaffold != null && scaffold.isDrawerOpen) {
                Navigator.of(context).pop();
              }
              context.go(route);
            }
          },
        );
      },
    );
  }

  Widget _buildFooterDock({
    required BuildContext context,
    required bool isCollapsed,
    required bool isSi,
    required String displayUserName,
    required String roleName,
    required String facilityName,
    required String? avatarUrl,
    required String initials,
    required String logOutLabel,
    required Future<void> Function() onLogout,
  }) {
    if (isCollapsed) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Tooltip(
              message: displayUserName,
              child: CarevoraAvatar(
                avatarUrl: avatarUrl,
                radius: 18,
                initials: initials,
                backgroundColor: AppColors.lavenderBg,
                foregroundColor: AppColors.primary,
              ),
            ),
            const SizedBox(height: 10),
            Tooltip(
              message: logOutLabel,
              child: IconButton(
                onPressed: onLogout,
                icon: const Icon(
                  LucideIcons.logOut,
                  size: 18,
                  color: Color(0xFFDC2626),
                ),
                style: IconButton.styleFrom(
                  backgroundColor: const Color(0xFFFEF2F2),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Clean Executive Account Card
          Material(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              onTap: () => context.go('/dashboard/settings'),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  children: [
                    CarevoraAvatar(
                      avatarUrl: avatarUrl,
                      radius: 18,
                      initials: initials,
                      backgroundColor: AppColors.lavenderBg,
                      foregroundColor: AppColors.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  displayUserName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF0F172A),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 1.5,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.lavenderBg,
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: Text(
                                  roleName,
                                  style: const TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            facilityName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: Color(0xFF64748B),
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
          const SizedBox(height: 8),

          // Understated Clean Sign Out Action
          _ModernSignOutButton(
            label: logOutLabel,
            onTap: onLogout,
          ),
        ],
      ),
    );
  }
}

/// Interactive single navigation row with crisp hover/active transitions and
/// official CAREVORA violet left indicator bar.
class _ModernSidebarNavItem extends StatefulWidget {
  final IconData icon;
  final String label;
  final bool isActive;
  final bool isCollapsed;
  final bool isLocked;
  final VoidCallback onTap;

  const _ModernSidebarNavItem({
    required this.icon,
    required this.label,
    required this.isActive,
    required this.isCollapsed,
    required this.isLocked,
    required this.onTap,
  });

  @override
  State<_ModernSidebarNavItem> createState() => _ModernSidebarNavItemState();
}

class _ModernSidebarNavItemState extends State<_ModernSidebarNavItem> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.isActive;
    final bgColor = active
        ? AppColors.lavenderBg
        : (_isHovered ? const Color(0xFFF8FAFC) : Colors.transparent);
    final iconColor = active
        ? AppColors.primary
        : (_isHovered ? const Color(0xFF0F172A) : const Color(0xFF64748B));
    final textColor = active
        ? AppColors.navy
        : (_isHovered ? const Color(0xFF0F172A) : const Color(0xFF334155));

    final itemWidget = Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Opacity(
        opacity: widget.isLocked ? 0.5 : 1.0,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _isHovered = true),
          onExit: (_) => setState(() => _isHovered = false),
          child: GestureDetector(
            onTap: widget.onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 170),
              curve: Curves.easeOutCubic,
              height: 40,
              padding: EdgeInsets.symmetric(
                horizontal: widget.isCollapsed ? 0 : 10,
              ),
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisAlignment: widget.isCollapsed
                    ? MainAxisAlignment.center
                    : MainAxisAlignment.start,
                children: [
                  // Subtle vertical brand accent indicator when active
                  if (!widget.isCollapsed) ...[
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      width: 3,
                      height: active ? 20 : 0,
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                    const SizedBox(width: 9),
                  ],
                  Icon(widget.icon, size: 18, color: iconColor),
                  if (!widget.isCollapsed) ...[
                    const SizedBox(width: 11),
                    Expanded(
                      child: AnimatedSlide(
                        offset: _isHovered && !active
                            ? const Offset(0.015, 0)
                            : Offset.zero,
                        duration: const Duration(milliseconds: 170),
                        curve: Curves.easeOutCubic,
                        child: Text(
                          widget.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight:
                                active ? FontWeight.w700 : FontWeight.w500,
                            color: textColor,
                            letterSpacing: -0.1,
                          ),
                        ),
                      ),
                    ),
                    if (widget.isLocked)
                      const Padding(
                        padding: EdgeInsets.only(left: 6),
                        child: Icon(
                          LucideIcons.lock,
                          size: 13,
                          color: Color(0xFF94A3B8),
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

    if (widget.isCollapsed) {
      return Tooltip(message: widget.label, child: itemWidget);
    }
    return itemWidget;
  }
}

class _ModernSignOutButton extends StatefulWidget {
  final String label;
  final Future<void> Function() onTap;

  const _ModernSignOutButton({
    required this.label,
    required this.onTap,
  });

  @override
  State<_ModernSignOutButton> createState() => _ModernSignOutButtonState();
}

class _ModernSignOutButtonState extends State<_ModernSignOutButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 170),
          curve: Curves.easeOutCubic,
          width: double.infinity,
          height: 38,
          decoration: BoxDecoration(
            color: _hovered ? const Color(0xFFFEF2F2) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: _hovered
                  ? const Color(0xFFFECACA)
                  : const Color(0xFFE2E8F0),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                LucideIcons.logOut,
                size: 15,
                color: _hovered
                    ? const Color(0xFFDC2626)
                    : const Color(0xFF64748B),
              ),
              const SizedBox(width: 8),
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: _hovered
                      ? const Color(0xFFDC2626)
                      : const Color(0xFF475569),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
