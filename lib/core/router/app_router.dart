import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/pages/login_page.dart';
import '../../features/auth/presentation/pages/register_page.dart';
import '../../features/landing/presentation/pages/landing_page.dart';
import '../../features/dashboard/presentation/dashboard_shell.dart';
import '../../features/dashboard/presentation/overview_page.dart';
import '../../features/dashboard/presentation/resident_directory_page.dart';
import '../../features/dashboard/presentation/reports_analytics_page.dart';
import '../../features/dashboard/presentation/alerts_notifications_page.dart';
import '../../features/dashboard/presentation/care_plans_page.dart';
import '../../features/dashboard/presentation/memory_games_page.dart';
import '../../features/dashboard/presentation/settings_page.dart';
import '../../features/dashboard/presentation/care_station_help_page.dart';
import '../../features/admin/presentation/pages/admin_dashboard_page.dart';
import '../../features/doctor/presentation/pages/doctor_dashboard_page.dart';
import '../../features/medicine/presentation/pages/live_medicine_board_page.dart';
import '../../features/medicine/presentation/pages/medicine_history_page.dart';
import '../../features/assessment/presentation/assessment_session_page.dart';
import '../../features/assessment/presentation/emotional_wellness_page.dart';
import '../../features/assessment/presentation/caregiver_loneliness_dashboard_page.dart';
import '../../features/assessment/presentation/elder_loneliness_activities_page.dart';
import '../../features/assessment/presentation/behaviour_patterns_page.dart';
import '../../features/assessment/presentation/ai_behaviour_analysis_page.dart';
import '../../features/assessment/presentation/caregiver_social_audit_dashboard_page.dart';
import '../../features/assessment/presentation/elder_recommendations_page.dart';
import '../../features/assessment/presentation/resident_social_audit_detail_page.dart';
import '../../features/splash/presentation/pages/splash_page.dart';
import '../../features/metabolic/presentation/metabolic_health_page.dart';
import '../../features/dashboard/presentation/emotional_wellness_games_page.dart';
import '../../features/assessment/presentation/emotional_ralpa_trajectory_page.dart';
import '../../features/dashboard/presentation/elder_interactive_home_page.dart';
import '../../features/dashboard/presentation/elder_meal_experience_page.dart';
import '../../features/dashboard/presentation/elder_reading_room_page.dart';
import '../../features/dashboard/presentation/elder_music_lounge_page.dart';
import '../../features/dashboard/presentation/elder_creative_studio_page.dart';
import '../../features/dashboard/presentation/dana_management_page.dart';

GlobalKey<NavigatorState> _rootNavigatorKey = GlobalKey<NavigatorState>();
GlobalKey<NavigatorState> _shellNavigatorKey = GlobalKey<NavigatorState>();

class AppRouter {
  AppRouter._();

  static GoRouter? _router;

  static GoRouter get router => _router ??= _createRouter();

  static void reload() {
    _rootNavigatorKey = GlobalKey<NavigatorState>();
    _shellNavigatorKey = GlobalKey<NavigatorState>();
    _router = _createRouter();
  }

  static GoRouter _createRouter() => GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/',
    errorBuilder: (context, state) {
      if (state.uri.toString().contains('station-help')) {
        return const DashboardShell(child: CareStationHelpPage());
      }
      if (state.uri.toString().contains('elder-meal')) {
        return const DashboardShell(child: ElderMealExperiencePage());
      }
      if (state.uri.toString().contains('elder-reading')) {
        return const DashboardShell(child: ElderReadingRoomPage());
      }
      if (state.uri.toString().contains('elder-music')) {
        return const DashboardShell(child: ElderMusicLoungePage());
      }
      if (state.uri.toString().contains('elder-creative')) {
        return const DashboardShell(child: ElderCreativeStudioPage());
      }
      if (state.uri.toString().contains('dana-bookings')) {
        return const DashboardShell(child: DanaManagementPage());
      }
      if (state.uri.toString().contains('elder-loneliness-activities')) {
        final resId = int.tryParse(
          state.uri.queryParameters['residentId'] ?? '',
        );
        return DashboardShell(
          child: ElderLonelinessActivitiesPage(residentId: resId),
        );
      }
      if (state.uri.toString().contains('loneliness-assessment')) {
        final resId = int.tryParse(
          state.uri.queryParameters['residentId'] ?? '',
        );
        final tab = int.tryParse(state.uri.queryParameters['tab'] ?? '') ?? 0;
        return DashboardShell(
          child: LonelinessRoleRouterPage(residentId: resId, initialTab: tab),
        );
      }
      if (state.uri.toString().contains('elder-recommendations')) {
        return const DashboardShell(child: ElderRecommendationsPage());
      }
      if (state.uri.toString().contains('recommendations')) {
        final resId = int.tryParse(
          state.uri.queryParameters['residentId'] ?? '',
        );
        return DashboardShell(
          child: CarePlansPage(initialResidentId: resId, initialDomain: 1),
        );
      }
      return Scaffold(
        body: Center(
          child: Text(
            'Page Not Found: ${state.uri}',
            style: const TextStyle(fontSize: 16, color: Colors.red),
          ),
        ),
      );
    },
    routes: [
      GoRoute(path: '/', builder: (context, state) => const SplashPage()),
      GoRoute(
        path: '/landing',
        builder: (context, state) => const LandingPage(),
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) {
          final reason = state.uri.queryParameters['reason'];
          return LoginPage(timeoutReason: reason);
        },
      ),
      GoRoute(
        path: '/register',
        builder: (context, state) => const RegisterPage(),
      ),
      GoRoute(
        path: '/admin/dashboard',
        builder: (context, state) => const AdminDashboardPage(),
      ),
      ShellRoute(
        navigatorKey: _shellNavigatorKey,
        builder: (context, state, child) => DashboardShell(child: child),
        routes: [
          GoRoute(
            path: '/dashboard',
            builder: (context, state) => const OverviewPage(),
          ),
          GoRoute(
            path: '/dashboard/elder-home',
            builder: (context, state) => const ElderInteractiveHomePage(),
          ),
          GoRoute(
            path: '/dashboard/elder-meal',
            builder: (context, state) => const ElderMealExperiencePage(),
          ),
          GoRoute(
            path: '/dashboard/elder-reading',
            builder: (context, state) => const ElderReadingRoomPage(),
          ),
          GoRoute(
            path: '/dashboard/elder-music',
            builder: (context, state) => const ElderMusicLoungePage(),
          ),
          GoRoute(
            path: '/dashboard/elder-creative',
            builder: (context, state) => const ElderCreativeStudioPage(),
          ),
          GoRoute(
            path: '/dashboard/dana-bookings',
            builder: (context, state) => const DanaManagementPage(),
          ),
          GoRoute(
            path: '/dashboard/residents',
            builder: (context, state) => const ResidentDirectoryPage(),
          ),
          GoRoute(
            path: '/dashboard/cognitive/session',
            builder: (context, state) => const AssessmentSessionPage(),
          ),
          GoRoute(
            path: '/dashboard/emotional',
            builder: (context, state) {
              final resId = state.uri.queryParameters['residentId'];
              return EmotionalWellnessPage(initialResidentId: resId);
            },
          ),
          GoRoute(
            path: '/dashboard/emotional/session',
            builder: (context, state) {
              final resId = state.uri.queryParameters['residentId'];
              return EmotionalWellnessPage(initialResidentId: resId);
            },
          ),
          GoRoute(
            path: '/dashboard/metabolic',
            builder: (context, state) {
              final idParam = state.uri.queryParameters['residentId'];
              return MetabolicHealthPage(
                key: ValueKey(state.uri.toString()),
                initialResidentId: idParam != null
                    ? int.tryParse(idParam)
                    : null,
                startNew: state.uri.queryParameters['new'] == '1',
                showHistory: state.uri.queryParameters['history'] == '1',
              );
            },
          ),
          GoRoute(
            path: '/dashboard/alerts',
            builder: (context, state) => const AlertsNotificationsPage(),
          ),
          GoRoute(
            path: '/dashboard/reports',
            builder: (context, state) => const ReportsAnalyticsPage(),
          ),
          GoRoute(
            path: '/dashboard/care-plans',
            builder: (context, state) {
              final idParam = state.uri.queryParameters['residentId'];
              final id = idParam != null ? int.tryParse(idParam) : null;
              final domainParam = state.uri.queryParameters['domain'];
              final domain = domainParam != null
                  ? int.tryParse(domainParam)
                  : null;
              return CarePlansPage(
                initialResidentId: id,
                initialDomain: domain,
              );
            },
          ),
          GoRoute(
            path: '/dashboard/recommendations',
            redirect: (context, state) {
              final resId = state.uri.queryParameters['residentId'];
              if (resId != null && resId.trim().isNotEmpty) {
                return '/dashboard/care-plans?residentId=${resId.trim()}&domain=1';
              }
              return '/dashboard/care-plans?domain=1';
            },
          ),
          GoRoute(
            path: '/dashboard/elder-recommendations',
            builder: (context, state) => const ElderRecommendationsPage(),
          ),
          GoRoute(
            path: '/dashboard/doctor',
            builder: (context, state) => const DoctorDashboardPage(),
          ),
          GoRoute(
            path: '/dashboard/medicine',
            builder: (context, state) => const LiveMedicineBoardPage(),
          ),
          GoRoute(
            path: '/dashboard/medicine/history',
            builder: (context, state) => const MedicineHistoryPage(),
          ),
          GoRoute(
            path: '/dashboard/social-audit',
            builder: (context, state) =>
                const CaregiverSocialAuditDashboardPage(),
          ),
          GoRoute(
            path: '/dashboard/behaviour-patterns',
            builder: (context, state) {
              final resId = state.uri.queryParameters['residentId'];
              return BehaviourPatternsPage(initialResidentId: resId);
            },
          ),
          GoRoute(
            path: '/dashboard/ai-behaviour-analysis',
            builder: (context, state) {
              final resId = state.uri.queryParameters['residentId'];
              return AiBehaviourAnalysisPage(initialResidentId: resId);
            },
          ),
          GoRoute(
            path: '/dashboard/social-audit/resident/:id',
            builder: (context, state) {
              final residentId = state.pathParameters['id'] ?? '1';
              return ResidentSocialAuditDetailPage(residentId: residentId);
            },
          ),
          GoRoute(
            path: '/dashboard/emotional-ralpa-trajectory',
            builder: (context, state) => const EmotionalRalpaTrajectoryPage(),
          ),
          GoRoute(
            path: '/dashboard/loneliness-assessment',
            builder: (context, state) {
              final resId = int.tryParse(
                state.uri.queryParameters['residentId'] ?? '',
              );
              final tab =
                  int.tryParse(state.uri.queryParameters['tab'] ?? '') ?? 0;
              return LonelinessRoleRouterPage(
                residentId: resId,
                initialTab: tab,
              );
            },
          ),
          GoRoute(
            path: '/dashboard/elder-loneliness-activities',
            builder: (context, state) {
              final resId = int.tryParse(
                state.uri.queryParameters['residentId'] ?? '',
              );
              return ElderLonelinessActivitiesPage(residentId: resId);
            },
          ),
          GoRoute(
            path: '/dashboard/caregiver-loneliness-activities',
            builder: (context, state) {
              final resId = int.tryParse(
                state.uri.queryParameters['residentId'] ?? '',
              );
              return CaregiverLonelinessDashboardPage(initialResidentId: resId);
            },
          ),
          GoRoute(
            path: '/dashboard/memory-games',
            builder: (context, state) {
              final game = state.uri.queryParameters['game'];
              final liveRoomId = state.uri.queryParameters['liveRoomId'];
              return MemoryGamesPage(
                initialGame: game == 'collaborative'
                    ? MemoryGameType.collaborative
                    : MemoryGameType.none,
                initialLiveRoomId: liveRoomId,
              );
            },
          ),
          GoRoute(
            path: '/dashboard/emotional-games',
            builder: (context, state) => const EmotionalWellnessGamesPage(),
          ),
          GoRoute(
            path: '/dashboard/station-help',
            builder: (context, state) => const CareStationHelpPage(),
          ),
          GoRoute(
            path: '/dashboard/settings',
            builder: (context, state) => const SettingsPage(),
          ),
        ],
      ),
    ],
  );
}
