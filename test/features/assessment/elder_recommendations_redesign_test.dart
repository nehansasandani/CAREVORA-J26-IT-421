import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:carevora/core/localization/app_language.dart';
import 'package:carevora/features/assessment/application/elder_reason_recommendation_service.dart';
import 'package:carevora/features/assessment/application/emotional_assessment_service.dart';
import 'package:carevora/features/assessment/presentation/elder_recommendations_page.dart';
import 'package:carevora/features/auth/application/auth_controller.dart';

class _TestLanguageNotifier extends LanguageNotifier {
  _TestLanguageNotifier(this._lang);
  final AppLanguage _lang;

  @override
  AppLanguage get currentLanguage => _lang;

  @override
  bool get isSinhala => _lang == AppLanguage.sinhala;

  @override
  bool get isEnglish => _lang == AppLanguage.english;
}

class _TestAuthNotifier extends AuthNotifier {
  @override
  AuthState get state => const AuthState(
    isAuthenticated: true,
    role: UserRole.elder,
    userName: 'Kumara Perera',
    residentId: 1,
    elderHomeId: 1,
    elderHomeName: 'Serene Valley Senior Living',
  );
}

Widget _buildRecsApp({AppLanguage language = AppLanguage.english}) {
  return ProviderScope(
    overrides: [
      authProvider.overrideWith((ref) => _TestAuthNotifier()),
      languageProvider.overrideWith((ref) => _TestLanguageNotifier(language)),
    ],
    child: const MaterialApp(home: Scaffold(body: ElderRecommendationsPage())),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    EmotionalAssessmentService.liveElderSummariesNotifier.value = [];
    ElderReasonRecommendationService.activityLogsNotifier.value = {};
    ElderReasonRecommendationService.approvedKeysNotifier.value =
        const <String>{};
  });

  tearDown(() {
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
  });

  testWidgets(
    'ElderRecommendationsPage renders hero and empty state on desktop without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(_buildRecsApp());
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Your Daily Wellness Journey'), findsOneWidget);
      expect(find.text('CAREVORA | DAILY WELLNESS'), findsOneWidget);
      expect(find.text('Your Wellness Journey Starts Here'), findsOneWidget);
      expect(find.text('Welcome, Kumara Perera'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'ElderRecommendationsPage renders cleanly in Sinhala on mobile viewport',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(_buildRecsApp(language: AppLanguage.sinhala));
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('අද ඔබේ සුවතා ගමන'), findsOneWidget);
      expect(find.text('CAREVORA | දෛනික සුවතාව'), findsOneWidget);
      expect(find.text('ඔබේ සුවතා ගමන ආරම්භ කරමු'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'ElderRecommendationsPage supports Start -> In Progress -> Finish -> Completed flow on desktop & tablet',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final summary = {
        'summaryKey': 'elder_1_redesign_test',
        'residentId': 1,
        'residentName': 'Kumara Perera',
        'wellnessScore': 42.0,
        'lonelinessRisk': 58.0,
        'timestamp': DateTime.now().toIso8601String(),
        'negativeReasons': {'1': 'Miss Family\nFeeling Sad'},
      };
      EmotionalAssessmentService.liveElderSummariesNotifier.value = [summary];
      for (final r in ElderReasonRecommendationService.generateFromSummary(
        summary,
      )) {
        await ElderReasonRecommendationService.approveKey(
          'elder_1_redesign_test::${r.id}',
        );
      }

      await tester.pumpWidget(_buildRecsApp(language: AppLanguage.english));
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text("Today's Wellness Progress"), findsOneWidget);
      expect(find.text('Recommended for You'), findsOneWidget);
      expect(find.text('0%'), findsOneWidget);
      expect(find.text('Not Started'), findsNWidgets(2));
      expect(find.text('Start Activity'), findsNWidgets(2));

      // Start first activity
      await tester.tap(find.text('Start Activity').first);
      await tester.pumpAndSettle();

      expect(find.text('In Progress'), findsOneWidget);
      expect(find.text('Finish Activity'), findsOneWidget);
      expect(find.textContaining('Started:'), findsOneWidget);

      // Finish first activity
      await tester.tap(find.text('Finish Activity'));
      await tester.pumpAndSettle();

      expect(find.text('50%'), findsOneWidget);
      expect(find.text('Completed'), findsOneWidget);
      expect(find.text('Completed: 1'), findsOneWidget);
      expect(find.textContaining('Duration:'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'ElderRecommendationsPage supports Sinhala deadline, Start/Finish flow, and All Completed state on tablet viewport',
    (tester) async {
      tester.view.physicalSize = const Size(820, 1024);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final summary = {
        'summaryKey': 'elder_1_sinhala_flow',
        'residentId': 1,
        'residentName': 'Kumara Perera',
        'wellnessScore': 35.0,
        'lonelinessRisk': 65.0,
        'timestamp': DateTime.now().toIso8601String(),
        'negativeReasons': {
          '1': '👨‍👩‍👧‍👦 දරුවන් සහ පවුල මතක් වෙනවා (Miss Family)',
        },
      };
      EmotionalAssessmentService.liveElderSummariesNotifier.value = [summary];
      for (final r in ElderReasonRecommendationService.generateFromSummary(
        summary,
      )) {
        await ElderReasonRecommendationService.approveKey(
          'elder_1_sinhala_flow::${r.id}',
        );
      }

      await tester.pumpWidget(_buildRecsApp(language: AppLanguage.sinhala));
      await tester.pump(const Duration(milliseconds: 500));

      expect(
        find.textContaining('දරුවන්ට හෝ පවුලේ අයට ඇමතුමක් ගෙන කතා කරන්න'),
        findsOneWidget,
      );
      expect(find.textContaining('ට පෙර කරන්න'), findsOneWidget);
      expect(find.text('ආරම්භ කරන්න'), findsOneWidget);

      await tester.ensureVisible(find.text('ආරම්භ කරන්න'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ආරම්භ කරන්න'));
      await tester.pumpAndSettle();

      expect(find.textContaining('ආරම්භ කළ වේලාව:'), findsOneWidget);
      expect(find.text('අවසන් කළා ✓'), findsOneWidget);

      await tester.ensureVisible(find.text('අවසන් කළා ✓'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('අවසන් කළා ✓'));
      await tester.pumpAndSettle();

      expect(find.textContaining('අවසන් කළ වේලාව:'), findsOneWidget);
      expect(find.text('100%'), findsOneWidget);
      expect(
        find.text('අද ඔබේ සියලුම සුවතා ක්‍රියාකාරකම් සම්පූර්ණයි!'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'ElderRecommendationsPage renders simplified cards cleanly on 375px mobile without technical wording or duplicate completion badges',
    (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final summary = {
        'summaryKey': 'elder_1_mobile375',
        'residentId': 1,
        'residentName': 'Kumara Perera',
        'wellnessScore': 48.0,
        'lonelinessRisk': 52.0,
        'timestamp': DateTime.now().toIso8601String(),
        'negativeReasons': {
          '1': 'Hesitant to join',
          '2':
              'AI-generated Notification sent to Dr. Nimal Fernando for Room 101',
        },
      };
      EmotionalAssessmentService.liveElderSummariesNotifier.value = [summary];
      for (final r in ElderReasonRecommendationService.generateFromSummary(
        summary,
      )) {
        await ElderReasonRecommendationService.approveKey(
          'elder_1_mobile375::${r.id}',
        );
      }

      await tester.pumpWidget(_buildRecsApp(language: AppLanguage.english));
      await tester.pump(const Duration(milliseconds: 500));

      // No technical/AI wording exposed on elder-facing cards
      expect(find.textContaining('AI-generated'), findsNothing);
      expect(find.textContaining('Notification'), findsNothing);
      expect(find.text('Start Activity'), findsNWidgets(2));
      expect(find.text('Not Started'), findsNWidgets(2));

      // Start & Finish first card -> deadline guidance hidden once completed
      await tester.ensureVisible(find.text('Start Activity').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start Activity').first);
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Finish Activity'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Finish Activity'));
      await tester.pumpAndSettle();

      expect(find.text('Completed for today'), findsNothing);
      expect(find.text('Completed'), findsOneWidget);
      expect(find.textContaining('Duration:'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
