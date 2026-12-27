import 'package:carevora/features/assessment/application/emotional_assessment_service.dart';
import 'package:carevora/features/assessment/application/loneliness_assessment_service.dart';
import 'package:carevora/features/assessment/presentation/loneliness_assessment_page.dart';
import 'package:carevora/features/assessment/presentation/widgets/resident_loneliness_indicator_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('LonelinessAssessmentService - Option B Scoring & Integrity', () {
    test('Morning, Afternoon, and Night have 3 distinct questions each with proper reverse scoring', () {
      final morning = LonelinessAssessmentService.questionsForSlot(
        LonelinessTimeSlot.morning,
      );
      final afternoon = LonelinessAssessmentService.questionsForSlot(
        LonelinessTimeSlot.afternoon,
      );
      final night = LonelinessAssessmentService.questionsForSlot(
        LonelinessTimeSlot.night,
      );

      expect(morning.length, 3);
      expect(afternoon.length, 3);
      expect(night.length, 3);

      // Verify exact reverse vs direct direction on Morning
      // M1 (protective): Often -> 0, Rarely -> 2
      expect(
        LonelinessAssessmentService.scoreDailyItem(
          morning[0],
          DailyLonelinessOption.often,
        ),
        0,
      );
      expect(
        LonelinessAssessmentService.scoreDailyItem(
          morning[0],
          DailyLonelinessOption.rarely,
        ),
        2,
      );
      // M2 (direct loneliness): Rarely -> 0, Often -> 2
      expect(
        LonelinessAssessmentService.scoreDailyItem(
          morning[1],
          DailyLonelinessOption.rarely,
        ),
        0,
      );
      expect(
        LonelinessAssessmentService.scoreDailyItem(
          morning[1],
          DailyLonelinessOption.often,
        ),
        2,
      );
      // M3 (protective): Often -> 0, Rarely -> 2
      expect(
        LonelinessAssessmentService.scoreDailyItem(
          morning[2],
          DailyLonelinessOption.often,
        ),
        0,
      );
      expect(
        LonelinessAssessmentService.scoreDailyItem(
          morning[2],
          DailyLonelinessOption.rarely,
        ),
        2,
      );
    });

    test('Incomplete Daily Check-in never assigns 0 score', () {
      final partial = LonelinessAssessmentService.evaluateDailyCheckIn(
        residentId: 5,
        slot: LonelinessTimeSlot.afternoon,
        answers: {
          'A1': DailyLonelinessOption.often,
          'A2': null,
          'A3': DailyLonelinessOption.sometimes,
        },
        date: DateTime(2026, 12, 25),
      );

      expect(partial.completionStatus, 'INCOMPLETE');
      expect(partial.answeredCount, 2);
      expect(partial.totalScore, isNull);
      expect(partial.normalizedScore, isNull);
    });

    test('Formal UCLA-3 uses verified Hughes et al. (2004) 3-9 scoring and handles missing responses', () {
      expect(
        LonelinessAssessmentService.ucla3Questions
            .map((q) => q.originalEnglish)
            .toList(),
        [
          'How often do you feel that you lack companionship?',
          'How often do you feel left out?',
          'How often do you feel isolated from others?',
        ],
      );

      final low = LonelinessAssessmentService.evaluateFormalUcla3(
        residentId: 5,
        q1LackCompanionship: 1,
        q2FeelLeftOut: 2,
        q3FeelIsolated: 1,
      );
      expect(low.isCompleted, isTrue);
      expect(low.rawScore, 4);
      expect(low.category, 'NOT_LONELY');
      expect(low.normalizedIndicator, 16.7);

      final high = LonelinessAssessmentService.evaluateFormalUcla3(
        residentId: 5,
        q1LackCompanionship: 3,
        q2FeelLeftOut: 3,
        q3FeelIsolated: 3,
      );
      expect(high.isCompleted, isTrue);
      expect(high.rawScore, 9);
      expect(high.category, 'LONELY');
      expect(high.normalizedIndicator, 100.0);

      final incomplete = LonelinessAssessmentService.evaluateFormalUcla3(
        residentId: 5,
        q1LackCompanionship: 2,
        q2FeelLeftOut: null,
        q3FeelIsolated: 3,
      );
      expect(incomplete.isCompleted, isFalse);
      expect(incomplete.completionStatus, 'INCOMPLETE');
      expect(incomplete.rawScore, isNull);
      expect(incomplete.normalizedIndicator, isNull);
      expect(incomplete.category, 'PENDING');
    });

    test(
      'Duplicate Daily Check-in and UCLA-3 submissions are rejected cleanly',
      () async {
        final date = DateTime(2026, 12, 25);
        await LonelinessAssessmentService.submitDailyCheckIn(
          residentId: 77,
          slot: LonelinessTimeSlot.morning,
          answers: {
            'M1': DailyLonelinessOption.often,
            'M2': DailyLonelinessOption.rarely,
            'M3': DailyLonelinessOption.often,
          },
          date: date,
        );

        await expectLater(
          () => LonelinessAssessmentService.submitDailyCheckIn(
            residentId: 77,
            slot: LonelinessTimeSlot.morning,
            answers: {
              'M1': DailyLonelinessOption.rarely,
              'M2': DailyLonelinessOption.often,
              'M3': DailyLonelinessOption.rarely,
            },
            date: date,
          ),
          throwsA(
            isA<LonelinessAssessmentException>().having(
              (e) => e.isDuplicate,
              'isDuplicate',
              isTrue,
            ),
          ),
        );

        await LonelinessAssessmentService.submitFormalUcla3(
          residentId: 77,
          q1LackCompanionship: 2,
          q2FeelLeftOut: 2,
          q3FeelIsolated: 2,
          date: date,
        );

        await expectLater(
          () => LonelinessAssessmentService.submitFormalUcla3(
            residentId: 77,
            q1LackCompanionship: 3,
            q2FeelLeftOut: 3,
            q3FeelIsolated: 3,
            date: date,
          ),
          throwsA(
            isA<LonelinessAssessmentException>().having(
              (e) => e.isDuplicate,
              'isDuplicate',
              isTrue,
            ),
          ),
        );
      },
    );

    test('Existing Overall Emotional Wellness 4-modality formula remains completely unchanged', () {
      final fusion = EmotionalAssessmentService.computeMultimodalFusion(
        questionnaireScore: 50.0,
        socialScore: 79.9,
        facialScore: 65.8,
        vocalScore: 36.7,
      );
      expect(fusion.wellnessScore, 58.6);
      expect(fusion.effWeightQ, closeTo(0.40, 0.001));
      expect(fusion.effWeightS, closeTo(0.25, 0.001));
      expect(fusion.effWeightF, closeTo(0.20, 0.001));
      expect(fusion.effWeightV, closeTo(0.15, 0.001));
    });
  });

  group('Loneliness UI Widgets', () {
    testWidgets(
      'LonelinessAssessmentPage renders Daily Check-in and Formal UCLA-3 tabs cleanly',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(
              home: LonelinessAssessmentPage(residentId: 5, initialTab: 0),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Daily Loneliness Check-in'), findsOneWidget);
        expect(find.text('UCLA-3 Loneliness Assessment'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('UCLA-3 Loneliness Assessment'));
        await tester.pumpAndSettle();

        expect(
          find.text('1. How often do you feel that you lack companionship?'),
          findsOneWidget,
        );
        expect(find.text('2. How often do you feel left out?'), findsOneWidget);
        expect(
          find.text('3. How often do you feel isolated from others?'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'ResidentLonelinessIndicatorCard separates Wellness, Loneliness (Pending), and Social Isolation',
      (tester) async {
        tester.view.physicalSize = const Size(1000, 700);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: ResidentLonelinessIndicatorCard(
                  residentId: 88,
                  residentName: 'Kumara',
                  overallWellnessScore: 58.6,
                  socialScore: 79.9,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Overall Emotional Wellness'), findsOneWidget);
        expect(find.text('58.6%'), findsOneWidget);
        expect(find.text('Loneliness (Formal UCLA-3)'), findsOneWidget);
        expect(find.text('Pending'), findsOneWidget);
        expect(find.text('Social Isolation'), findsOneWidget);
        expect(find.text('20.1%'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
