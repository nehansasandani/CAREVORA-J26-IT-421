import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:carevora/core/router/app_router.dart';
import 'package:carevora/features/assessment/application/elder_reason_recommendation_service.dart';
import 'package:carevora/features/assessment/application/emotional_assessment_service.dart';
import 'package:carevora/features/assessment/presentation/caregiver_recommendations_page.dart';
import 'package:carevora/features/assessment/presentation/elder_recommendations_page.dart';
import 'package:carevora/features/dashboard/presentation/reports_analytics_page.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({
      'carevora_app_language': 'si',
    });
    EmotionalAssessmentService.liveElderSummariesNotifier.value = [];
    ElderReasonRecommendationService.activityLogsNotifier.value = {};
  });

  group('ElderReasonRecommendationService', () {
    test('Maps all 6 screenshot quick chips to prioritized caregiver actions', () {
      final summary = {
        'summaryKey': 'elder_10_test',
        'residentId': 10,
        'residentName': 'Mr. Kumara',
        'negativeReasons': {
          '1': '👨‍👩‍👧‍👦 දරුවන් සහ පවුල මතක් වෙනවා (Miss Family)\n'
              '🏡 තනිකම සහ පාළුව දැනෙනවා (Feel Lonely)\n'
              '🌧️ සිතට දුකක් සහ බරක් තියෙනවා (Feeling Sad)',
          '2': '🕊️ සිතට බයක් සහ චකිතයක් තියෙනවා (Anxious)\n'
              '🩺 ඇඟට අමාරු නිසා නොසන්සුන් (Physical Discomfort)\n'
              '🌸 සිතට සතුටක් සහ සැනසීමක් අවශ්‍යයි (Need Peace)',
        },
      };

      final recs = ElderReasonRecommendationService.generateFromSummary(summary);
      final ids = recs.map((r) => r.id).toList();

      expect(ids, contains('physical_discomfort'));
      expect(ids, contains('miss_family'));
      expect(ids, contains('feel_lonely'));
      expect(ids, contains('feeling_sad'));
      expect(ids, contains('anxious'));
      expect(ids, contains('need_peace_quiet'));

      // Urgent priority (physical_discomfort) comes first
      expect(recs.first.id, 'physical_discomfort');
      expect(recs.first.priority, RecommendationPriority.urgent);
    });

    test('Deduplicates matching categories across multiple questions', () {
      final summary = {
        'negativeReasons': {
          '1': '👨‍👩‍👧‍👦 දරුවන් සහ පවුල මතක් වෙනවා (Miss Family)',
          '6': '📞 දිගු කලකින් දුරකථන ඇමතුමක් හෝ පණිවිඩයක් ලැබුණේ නැහැ (No Calls Recently)',
        },
      };

      final recs = ElderReasonRecommendationService.generateFromSummary(summary);
      expect(recs.length, 1);
      expect(recs.first.id, 'miss_family');
      expect(recs.first.questionIds, [1, 6]);
      expect(recs.first.matchedReasons.length, 2);
    });

    test('Creates fallback follow-up card for custom spoken/typed notes', () {
      final summary = {
        'negativeReasons': {
          '4': 'රාත්‍රී ආහාරය ගැනීමට ප්‍රිය නැත',
        },
      };

      final recs = ElderReasonRecommendationService.generateFromSummary(summary);
      expect(recs.length, 1);
      expect(recs.first.id.startsWith('custom_'), isTrue);
      expect(recs.first.actionSi, contains('රාත්‍රී ආහාරය ගැනීමට ප්‍රිය නැත'));
    });

    test('Persists and toggles completed recommendation keys', () async {
      final afterAdd = await ElderReasonRecommendationService.toggleCompletedKey(
        'elder_10::miss_family',
      );
      expect(afterAdd.contains('elder_10::miss_family'), isTrue);

      final loaded = await ElderReasonRecommendationService.loadCompletedKeys();
      expect(loaded.contains('elder_10::miss_family'), isTrue);

      final afterRemove =
          await ElderReasonRecommendationService.toggleCompletedKey(
        'elder_10::miss_family',
      );
      expect(afterRemove.contains('elder_10::miss_family'), isFalse);
    });
  });

  testWidgets('CaregiverRecommendationsPage filters by elder name and displays recommendations',
      (tester) async {
    EmotionalAssessmentService.liveElderSummariesNotifier.value = [
      {
        'summaryKey': 'elder_101_s1',
        'residentId': 101,
        'residentName': 'Mrs. Malini Fernando',
        'wellnessScore': 45.0,
        'lonelinessRisk': 55.0,
        'timestamp': DateTime.now().toIso8601String(),
        'negativeReasons': {
          '1': '👨‍👩‍👧‍👦 දරුවන් සහ පවුල මතක් වෙනවා (Miss Family)',
        },
      },
      {
        'summaryKey': 'elder_102_s1',
        'residentId': 102,
        'residentName': 'Mr. Kamal Silva',
        'wellnessScore': 35.0,
        'lonelinessRisk': 65.0,
        'timestamp': DateTime.now().toIso8601String(),
        'negativeReasons': {
          '2': '🩺 ඇඟට අමාරු නිසා නොසන්සුන් (Physical Discomfort)',
        },
      },
    ];

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: CaregiverRecommendationsPage(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Search for Kamal
    await tester.enterText(find.byType(TextField), 'Kamal');
    await tester.pumpAndSettle();

    expect(find.text('Mr. Kamal Silva'), findsWidgets);
    expect(find.textContaining('ශාරීරික අපහසුතා'), findsWidgets);
  });

  testWidgets('AppRouter navigates cleanly to /dashboard/recommendations',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    AppRouter.reload();
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp.router(
          routerConfig: AppRouter.router,
        ),
      ),
    );
    AppRouter.router.go('/dashboard/recommendations');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(CaregiverRecommendationsPage), findsOneWidget);
    expect(find.textContaining('Page Not Found'), findsNothing);
  });

  test('Computes realistic today deadlines and Sinhala labels', () {
    final anchor = DateTime(2026, 12, 8, 8, 41);
    final summary = {
      'negativeReasons': {
        '1': '👨‍👩‍👧‍👦 දරුවන් සහ පවුල මතක් වෙනවා (Miss Family)',
        '2': '🩺 ඇඟට අමාරු නිසා නොසන්සුන් (Physical Discomfort)',
      },
    };
    final recs = ElderReasonRecommendationService.generateFromSummary(summary);
    final urgentDeadline =
        ElderReasonRecommendationService.computeTodayDeadline(
      recs[0],
      anchor,
      slotIndex: 0,
      nowOverride: anchor,
    );
    final highDeadline = ElderReasonRecommendationService.computeTodayDeadline(
      recs[1],
      anchor,
      slotIndex: 1,
      nowOverride: anchor,
    );

    expect(
      ElderReasonRecommendationService.formatTodayDeadline(urgentDeadline, true),
      'අද පෙ.ව. 9:15 ට පෙර',
    );
    expect(
      ElderReasonRecommendationService.formatTodayDeadline(highDeadline, true),
      'අද පෙ.ව. 10:15 ට පෙර',
    );
    expect(
      ElderReasonRecommendationService.deadlineStatusCue(
        urgentDeadline,
        true,
        nowOverride: anchor,
      ),
      'තව විනාඩි 34 ක් ඇත',
    );
  });

  testWidgets('ElderRecommendationsPage shows today deadlines for logged-in elder',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'carevora_app_language': 'si',
      'carevora_auth': true,
      'carevora_role': 'elder',
      'carevora_resident_id': 135,
      'carevora_user_name': 'kumara',
    });

    final now = DateTime.now();
    EmotionalAssessmentService.liveElderSummariesNotifier.value = [
      {
        'summaryKey': 'elder_135_today',
        'residentId': 135,
        'residentName': 'kumara',
        'wellnessScore': 30.0,
        'lonelinessRisk': 70.0,
        'timestamp': now.toIso8601String(),
        'negativeReasons': {
          '1': '👨‍👩‍👧‍👦 දරුවන් සහ පවුල මතක් වෙනවා (Miss Family)',
        },
      },
    ];

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: ElderRecommendationsPage(),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      find.textContaining('දරුවන්ට හෝ පවුලේ අයට ඇමතුමක් ගෙන කතා කරන්න'),
      findsOneWidget,
    );
    expect(find.textContaining('ට පෙර කරන්න'), findsOneWidget);
  });

  testWidgets('AppRouter navigates cleanly to /dashboard/elder-recommendations',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    AppRouter.reload();
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp.router(
          routerConfig: AppRouter.router,
        ),
      ),
    );
    AppRouter.router.go('/dashboard/elder-recommendations');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(ElderRecommendationsPage), findsOneWidget);
    expect(find.textContaining('Page Not Found'), findsNothing);
  });

  testWidgets('Records activity start and finish times and shows them to caregiver',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 960);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({
      'carevora_app_language': 'si',
      'carevora_auth': true,
      'carevora_role': 'elder',
      'carevora_resident_id': 135,
      'carevora_user_name': 'kumara',
    });

    final now = DateTime.now();
    EmotionalAssessmentService.liveElderSummariesNotifier.value = [
      {
        'summaryKey': 'elder_135_log_test',
        'residentId': 135,
        'residentName': 'kumara',
        'wellnessScore': 30.0,
        'lonelinessRisk': 70.0,
        'timestamp': now.toIso8601String(),
        'negativeReasons': {
          '1': '👨‍👩‍👧‍👦 දරුවන් සහ පවුල මතක් වෙනවා (Miss Family)',
        },
      },
    ];

    // 1. Elder starts and finishes the activity on ElderRecommendationsPage
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(body: ElderRecommendationsPage()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('ආරම්භ කරන්න'), findsOneWidget);
    await tester.tap(find.text('ආරම්භ කරන්න'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.textContaining('ආරම්භ කළ වේලාව:'), findsOneWidget);
    expect(find.text('අවසන් කළා ✓'), findsOneWidget);

    await tester.tap(find.text('අවසන් කළා ✓'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.textContaining('අවසන් කළ වේලාව:'), findsOneWidget);

    // 2. Caregiver views the exact start and finish times on CaregiverRecommendationsPage
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(body: CaregiverRecommendationsPage()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.textContaining('ආරම්භ කළ වේලාව:'), findsOneWidget);
    expect(find.textContaining('අවසන් කළ වේලාව:'), findsOneWidget);
    expect(find.textContaining('කාලය:'), findsOneWidget);
  });

  test('computeLast7DaysAverage includes only last 7 days and averages per elder',
      () {
    final now = DateTime(2026, 12, 8, 12, 0);
    final entries = <({DateTime? timestamp, double? score})>[
      (timestamp: DateTime(2026, 12, 1, 11, 59), score: 10.0), // > 7 days ago (excluded)
      (timestamp: DateTime(2026, 12, 1, 12, 0), score: 60.0), // exact 7 days ago (included)
      (timestamp: DateTime(2026, 12, 8, 9, 0), score: 80.0), // today (included)
      (timestamp: null, score: 100.0), // null timestamp (excluded)
    ];

    expect(
      computeLast7DaysAverage(entries, nowOverride: now),
      closeTo(70.0, 0.001),
    );

    expect(
      computeLast7DaysAverage(
        [(timestamp: DateTime(2026, 11, 20), score: 90.0)],
        nowOverride: now,
      ),
      isNull,
    );
  });
}
