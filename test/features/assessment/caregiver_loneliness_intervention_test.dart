import 'package:carevora/features/assessment/application/loneliness_assessment_service.dart';
import 'package:carevora/features/assessment/presentation/widgets/caregiver_loneliness/caregiver_loneliness_intervention_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'CaregiverLonelinessInterventionSection displays Insufficient Assessment Data guard when no assessments exist',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      const emptySummary = ResidentLonelinessSummary(
        residentId: 202,
        formalUcla3History: [],
        ucla3Due: true,
        todayCheckIns: {},
        dailyCheckInHistory: [],
      );

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: CaregiverLonelinessInterventionSection(
                  residentId: 202,
                  residentName: 'Nimal Silva',
                  selectedDateKey: '2026-12-27',
                  residentSummary: emptySummary,
                  isSinhala: false,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Personalized Activity Management & Daily Care Cycle'),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          'Insufficient assessment data for automatic recommendations',
        ),
        findsOneWidget,
      );
      expect(find.text('Recommendations (0)'), findsOneWidget);
    },
  );

  testWidgets(
    'CaregiverLonelinessInterventionSection generates explainable recommendations, approves activity, records outcome, and shows non-causal End-of-Day summary',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 1100);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      const dateKey = '2026-12-27';
      const morningHigh = DailyLonelinessCheckInRecord(
        residentId: 303,
        checkInDate: dateKey,
        timeSlot: LonelinessTimeSlot.morning,
        completionStatus: 'COMPLETED',
        answeredCount: 3,
        totalScore: 5,
        normalizedScore: 83.3,
        responses: [],
      );
      const afternoonLower = DailyLonelinessCheckInRecord(
        residentId: 303,
        checkInDate: dateKey,
        timeSlot: LonelinessTimeSlot.afternoon,
        completionStatus: 'COMPLETED',
        answeredCount: 3,
        totalScore: 2,
        normalizedScore: 33.3,
        responses: [],
      );
      const uclaElevated = FormalUcla3Record(
        residentId: 303,
        assessedDate: dateKey,
        rawScore: 7,
        normalizedIndicator: 66.7,
        category: 'LONELY',
        completionStatus: 'COMPLETED',
      );

      final summary = ResidentLonelinessSummary(
        residentId: 303,
        latestFormalUcla3: uclaElevated,
        formalUcla3History: const [uclaElevated],
        ucla3Due: false,
        todayCheckIns: const {
          LonelinessTimeSlot.morning: morningHigh,
          LonelinessTimeSlot.afternoon: afternoonLower,
        },
        dailyCheckInHistory: const [afternoonLower, morningHigh],
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: CaregiverLonelinessInterventionSection(
                  residentId: 303,
                  residentName: 'Arthur Pendelton',
                  selectedDateKey: dateKey,
                  residentSummary: summary,
                  isSinhala: false,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Explainable recommendations generated from latest completed slot (AFTERNOON 2/6 LOW + elevated UCLA-3 7/9)
      expect(find.text('Recommendations (3)'), findsOneWidget);
      expect(
        find.textContaining('Formal UCLA-3 (7/9) remains elevated'),
        findsWidgets,
      );

      // 2. Caregiver clicks "Approve for Resident" on first recommendation -> switches to Scheduled & Feedback tab
      await tester.tap(find.text('Approve for Resident').first);
      await tester.pumpAndSettle();

      expect(find.text('Scheduled & Feedback (1)'), findsOneWidget);
      expect(find.textContaining('Awaiting Elder Choice'), findsOneWidget);

      // 3. Caregiver records completion + resident feedback ("I feel more connected")
      await tester.tap(find.text('Record Completion'));
      await tester.pumpAndSettle();

      expect(find.text('Record Activity Outcome & Feedback'), findsOneWidget);
      await tester.tap(find.text('Not recorded yet'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('I feel more connected').last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Save Outcome'));
      await tester.pumpAndSettle();

      expect(find.text('Feedback: I feel more connected'), findsOneWidget);

      // 4. Open End-of-Day Summary & Next-Day Plan tab -> verify separate panels & non-causal observational phrasing
      await tester.tap(find.text('End-of-Day Summary & Next-Day Plan'));
      await tester.pumpAndSettle();

      expect(
        find.text('1. Loneliness Assessment Results (Read-Only)'),
        findsOneWidget,
      );
      expect(
        find.text('2. Activity & Feedback Outcomes (Separate)'),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          'The resident reported feeling more connected after the activity, and the subsequent assessment showed a lower loneliness score (5/6 to 2/6).',
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining('without assuming direct causation'),
        findsOneWidget,
      );
    },
  );
}
