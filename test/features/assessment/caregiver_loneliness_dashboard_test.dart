import 'package:carevora/core/localization/app_language.dart';
import 'package:carevora/features/assessment/application/loneliness_assessment_service.dart';
import 'package:carevora/features/assessment/presentation/caregiver_loneliness_dashboard_page.dart';
import 'package:carevora/features/assessment/presentation/loneliness_assessment_page.dart';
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

  List<CaregiverResidentLonelinessEntry> buildSampleEntries(String todayKey) {
    final morningRec = DailyLonelinessCheckInRecord(
      residentId: 101,
      checkInDate: todayKey,
      timeSlot: LonelinessTimeSlot.morning,
      completionStatus: 'COMPLETED',
      answeredCount: 3,
      totalScore: 1,
      normalizedScore: 16.7,
      updatedAt: '${todayKey}T09:15:00',
      responses: const [
        DailyLonelinessItemResponse(
          questionId: 'M1',
          responseOption: DailyLonelinessOption.often,
          itemScore: 0,
          reverseScored: true,
          completionStatus: 'COMPLETED',
        ),
        DailyLonelinessItemResponse(
          questionId: 'M2',
          responseOption: DailyLonelinessOption.sometimes,
          itemScore: 1,
          reverseScored: false,
          completionStatus: 'COMPLETED',
        ),
        DailyLonelinessItemResponse(
          questionId: 'M3',
          responseOption: DailyLonelinessOption.often,
          itemScore: 0,
          reverseScored: true,
          completionStatus: 'COMPLETED',
        ),
      ],
    );

    final afternoonRec = DailyLonelinessCheckInRecord(
      residentId: 101,
      checkInDate: todayKey,
      timeSlot: LonelinessTimeSlot.afternoon,
      completionStatus: 'COMPLETED',
      answeredCount: 3,
      totalScore: 5,
      normalizedScore: 83.3,
      updatedAt: '${todayKey}T14:30:00',
      responses: const [
        DailyLonelinessItemResponse(
          questionId: 'A1',
          responseOption: DailyLonelinessOption.rarely,
          itemScore: 2,
          reverseScored: true,
          completionStatus: 'COMPLETED',
        ),
        DailyLonelinessItemResponse(
          questionId: 'A2',
          responseOption: DailyLonelinessOption.often,
          itemScore: 2,
          reverseScored: false,
          completionStatus: 'COMPLETED',
        ),
        DailyLonelinessItemResponse(
          questionId: 'A3',
          responseOption: DailyLonelinessOption.sometimes,
          itemScore: 1,
          reverseScored: true,
          completionStatus: 'COMPLETED',
        ),
      ],
    );

    final uclaRec = FormalUcla3Record(
      residentId: 101,
      assessedDate: todayKey,
      q1LackCompanionship: 3,
      q2FeelLeftOut: 2,
      q3FeelIsolated: 2,
      rawScore: 7,
      normalizedIndicator: 66.7,
      category: 'LONELY',
      completionStatus: 'COMPLETED',
      assessedAt: '${todayKey}T10:00:00',
    );

    return [
      CaregiverResidentLonelinessEntry(
        residentId: 101,
        name: 'Kumara Perera',
        roomNumber: '101',
        age: 74,
        latestSocialScore: 70.0,
        summary: ResidentLonelinessSummary(
          residentId: 101,
          latestFormalUcla3: uclaRec,
          formalUcla3History: [uclaRec],
          nextRecommendedUcla3Date: '2027-01-02',
          ucla3Due: false,
          todayCheckIns: {
            LonelinessTimeSlot.morning: morningRec,
            LonelinessTimeSlot.afternoon: afternoonRec,
          },
          dailyCheckInHistory: [afternoonRec, morningRec],
          syncedFromBackend: true,
        ),
      ),
    ];
  }

  testWidgets(
    'CaregiverLonelinessDashboardPage shows separate 3-slot scores, times, UCLA-3, and risk level on desktop',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final todayKey = LonelinessAssessmentService.dateKeyFor(DateTime.now());
      final entries = buildSampleEntries(todayKey);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith(
              (ref) => _TestAuthNotifier(
                const AuthState(
                  isAuthenticated: true,
                  role: UserRole.caregiver,
                  userName: 'Kumari',
                ),
              ),
            ),
            languageProvider.overrideWith(
              (ref) => _TestLanguageNotifier(AppLanguage.english),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: CaregiverLonelinessDashboardPage(initialEntries: entries),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));

      expect(
        find.text('Resident Loneliness & Daily Check-in Hub'),
        findsOneWidget,
      );
      expect(find.text('Kumara Perera'), findsOneWidget);
      // Daily Avg is (16.7% + 83.3%) / 2 = 50.0% -> Moderate Risk (36% - 65%)
      expect(find.text('Risk: Moderate Risk'), findsOneWidget);
      expect(find.text('Daily Avg: 50.0%'), findsOneWidget);
      // Separate Morning & Afternoon scores & times + Pending Night
      expect(find.text('1 / 6'), findsOneWidget);
      expect(find.text('5 / 6'), findsOneWidget);
      expect(find.text('Completed at: 9:15 AM'), findsOneWidget);
      expect(find.text('Completed at: 2:30 PM'), findsOneWidget);
      expect(find.text('Not completed yet'), findsOneWidget);
      // Separate Formal UCLA-3 indicator (score + risk status, without Social Isolation badge)
      expect(find.textContaining('Raw Score: 7/9'), findsOneWidget);
      expect(find.text('UCLA-3: 7 / 9'), findsOneWidget);
      expect(find.textContaining('Social Isolation:'), findsNothing);

      // Clicking a session card opens the elder's marked answers dialog
      await tester.ensureVisible(find.text('1 / 6'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('1 / 6'));
      await tester.pumpAndSettle();

      expect(find.text('Morning Check-in Answers'), findsOneWidget);
      expect(
        find.text(
          'This morning, do you feel like talking or spending time with someone?',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Morning Check-in Answers'), findsNothing);

      // Expand Q&A breakdown
      await tester.ensureVisible(find.text('Answers & History'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Answers & History'));
      await tester.pumpAndSettle();

      expect(find.text('Caregiver Action Guidance'), findsOneWidget);
      expect(
        find.textContaining('Question-by-Question Responses'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'CaregiverLonelinessDashboardPage renders cleanly in Sinhala on mobile without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final todayKey = LonelinessAssessmentService.dateKeyFor(DateTime.now());
      final entries = buildSampleEntries(todayKey);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith(
              (ref) => _TestAuthNotifier(
                const AuthState(
                  isAuthenticated: true,
                  role: UserRole.caregiver,
                  userName: 'Kumari',
                ),
              ),
            ),
            languageProvider.overrideWith(
              (ref) => _TestLanguageNotifier(AppLanguage.sinhala),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: CaregiverLonelinessDashboardPage(initialEntries: entries),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('නේවාසිකයින්ගේ තනිකම සහ දෛනික පරීක්ෂා'), findsOneWidget);
      expect(find.text('අවදානම: මධ්‍යම අවදානම'), findsOneWidget);
      expect(find.text('දෛනික සාමාන්‍යය: 50.0%'), findsOneWidget);
      expect(find.text('කළ වේලාව: පෙ.ව. 9:15'), findsOneWidget);
      expect(find.text('කළ වේලාව: ප.ව. 2:30'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'LonelinessRoleRouterPage keeps Elder on untouched LonelinessAssessmentPage and routes Caregiver to CaregiverLonelinessDashboardPage',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      // 1. Elder sees untouched LonelinessAssessmentPage
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('elder_scope'),
          overrides: [
            authProvider.overrideWith(
              (ref) => _TestAuthNotifier(
                const AuthState(
                  isAuthenticated: true,
                  role: UserRole.elder,
                  userName: 'Kumara',
                  residentId: 101,
                ),
              ),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(body: LonelinessRoleRouterPage()),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(LonelinessAssessmentPage), findsOneWidget);
      expect(find.byType(CaregiverLonelinessDashboardPage), findsNothing);

      // 2. Caregiver sees CaregiverLonelinessDashboardPage
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('caregiver_scope'),
          overrides: [
            authProvider.overrideWith(
              (ref) => _TestAuthNotifier(
                const AuthState(
                  isAuthenticated: true,
                  role: UserRole.caregiver,
                  userName: 'Kumari',
                ),
              ),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(body: LonelinessRoleRouterPage()),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(CaregiverLonelinessDashboardPage), findsOneWidget);
      expect(find.byType(LonelinessAssessmentPage), findsNothing);
    },
  );
}
