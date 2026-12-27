import 'package:carevora/core/localization/app_language.dart';
import 'package:carevora/features/assessment/application/loneliness_assessment_service.dart';
import 'package:carevora/features/assessment/application/loneliness_intervention_service.dart';
import 'package:carevora/features/assessment/presentation/elder_loneliness_activities_page.dart';
import 'package:carevora/features/auth/application/auth_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  _TestAuthNotifier(this._state);
  final AuthState _state;

  @override
  AuthState get state => _state;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() {
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
  });

  testWidgets(
    'ElderLonelinessActivitiesPage supports Accept, Decline, Start, Finish & 5-option feedback with ZERO clinical risk or UCLA-3 leakage and zero score mutation',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final todayKey = LonelinessAssessmentService.dateKeyFor(DateTime.now());

      // Seed high-risk check-in (5/6) and UCLA-3 (8/9) to prove Elder page NEVER leaks them or modifies them
      await LonelinessAssessmentService.submitDailyCheckIn(
        residentId: 77,
        slot: LonelinessTimeSlot.morning,
        answers: const {
          'M1': DailyLonelinessOption.rarely, // 2
          'M2': DailyLonelinessOption.often, // 2
          'M3': DailyLonelinessOption.sometimes, // 1 -> total 5/6
        },
      );
      await LonelinessAssessmentService.submitFormalUcla3(
        residentId: 77,
        q1LackCompanionship: 3,
        q2FeelLeftOut: 3,
        q3FeelIsolated: 2, // rawScore 8/9
      );

      // Caregiver schedules an activity with private clinical note
      await LonelinessInterventionService.caregiverScheduleActivity(
        residentId: 77,
        catalogActivityId: 10, // Listen to Favourite Songs & Calming Melodies
        scheduledDate: todayKey,
        timeSlot: LonelinessTimeSlot.morning,
        caregiverInstructionNote:
            'STAFF-SECRET: High Risk 5/6 and UCLA-3 8/9 follow-up',
        elderFriendlyNote: 'Relax with your favourite classic songs!',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith(
              (ref) => _TestAuthNotifier(
                const AuthState(
                  isAuthenticated: true,
                  role: UserRole.elder,
                  residentId: 77,
                  userName: 'Kumara',
                ),
              ),
            ),
            languageProvider.overrideWith(
              (ref) => _TestLanguageNotifier(AppLanguage.english),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(body: ElderLonelinessActivitiesPage(residentId: 77)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Friendly Elder copy renders
      expect(find.text('Brighten Your Day, Kumara!'), findsOneWidget);
      expect(
        find.text('Listen to Favourite Songs & Calming Melodies'),
        findsWidgets,
      );

      // CRITICAL PRIVACY ASSERTIONS: Zero clinical labels, scores, or staff notes
      expect(find.textContaining('High Risk'), findsNothing);
      expect(find.textContaining('Moderate Risk'), findsNothing);
      expect(find.textContaining('Low Risk'), findsNothing);
      expect(find.textContaining('UCLA-3'), findsNothing);
      expect(find.textContaining('8/9'), findsNothing);
      expect(find.textContaining('5/6'), findsNothing);
      expect(find.textContaining('STAFF-SECRET'), findsNothing);

      // 1. Respect right to decline ("Not Right Now") and re-accept ("Choose Again")
      await tester.tap(find.text('Not Right Now'));
      await tester.pumpAndSettle();
      expect(find.text('Declined for Now'), findsOneWidget);

      await tester.tap(find.text('Choose Again'));
      await tester.pumpAndSettle();
      expect(find.text('Start Activity'), findsOneWidget);

      // 2. Start Activity -> Finish Activity -> 5-option feedback dialog
      await tester.tap(find.text('Start Activity'));
      await tester.pumpAndSettle();
      expect(find.text('Finish Activity ✓'), findsOneWidget);

      await tester.tap(find.text('Finish Activity ✓'));
      await tester.pumpAndSettle();

      expect(find.text('How Did This Activity Feel for You?'), findsOneWidget);
      expect(find.text('I enjoyed this activity'), findsOneWidget);
      expect(find.text('I feel more connected'), findsOneWidget);
      expect(find.text('I feel a little better'), findsOneWidget);
      expect(find.text('No noticeable change'), findsOneWidget);
      expect(find.text('I did not enjoy this activity'), findsOneWidget);

      await tester.tap(find.text('I feel more connected'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save Feedback'));
      await tester.pumpAndSettle();

      expect(find.text('Your Feedback: I feel more connected'), findsOneWidget);
      expect(find.text('Completed Activities'), findsOneWidget);

      // CRITICAL IMMUTABILITY ASSERTION: Morning check-in (5/6) and UCLA-3 (8/9) remain untouched!
      final summaryAfter =
          await LonelinessAssessmentService.fetchResidentSummary(
            residentId: 77,
          );
      expect(
        summaryAfter.todayCheckIns[LonelinessTimeSlot.morning]?.totalScore,
        5,
      );
      expect(summaryAfter.latestFormalUcla3?.rawScore, 8);
    },
  );

  testWidgets(
    'ElderLonelinessActivitiesPage renders cleanly in Sinhala on narrow mobile (375px) and allows choosing an activity independently',
    (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith(
              (ref) => _TestAuthNotifier(
                const AuthState(
                  isAuthenticated: true,
                  role: UserRole.elder,
                  residentId: 88,
                  userName: 'සෝමා',
                ),
              ),
            ),
            languageProvider.overrideWith(
              (ref) => _TestLanguageNotifier(AppLanguage.sinhala),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(body: ElderLonelinessActivitiesPage(residentId: 88)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('අද ඔබ වෙනුවෙන් තෝරාගත් ක්‍රියාකාරකම්'), findsOneWidget);
      expect(find.text('ඔබ කැමති ක්‍රියාකාරකමක් තෝරාගන්න'), findsOneWidget);

      // Tap first "Choose for Today" button in Sinhala
      final chooseFinder = find.textContaining('අද දවසට එක් කරන්න').first;
      await tester.ensureVisible(chooseFinder);
      await tester.pumpAndSettle();
      await tester.tap(chooseFinder);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('ආරම්භ කරන්න'), findsOneWidget);
    },
  );
}
