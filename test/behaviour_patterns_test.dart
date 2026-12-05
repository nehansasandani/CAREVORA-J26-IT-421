import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:carevora/core/router/app_router.dart';
import 'package:carevora/features/assessment/application/behaviour_patterns_service.dart';
import 'package:carevora/features/assessment/data/behaviour_patterns_catalog.dart';
import 'package:carevora/features/assessment/domain/behaviour_patterns_models.dart';
import 'package:carevora/features/assessment/presentation/behaviour_patterns_page.dart';
import 'package:carevora/shared/widgets/desktop_sidebar.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({
      'carevora_app_language': 'en',
    });
  });

  group('1. Domain, Catalog & Mastery Math Verification', () {
    test('All 4 categories and all 17 exact behaviours have full 5-part care cues in EN & SI', () {
      expect(BehaviourCategory.values.length, 4);
      expect(
        BehaviourPatternsCatalog.guidesFor(BehaviourCategory.bodyPosture)
            .map((e) => e.titleEn)
            .toList(),
        [
          'Normally sitting',
          'Unusual prolonged sitting',
          'Head-down posture',
          'Reduced body movement',
          'Changes in usual posture',
        ],
      );
      expect(
        BehaviourPatternsCatalog.guidesFor(BehaviourCategory.gestureMovement)
            .map((e) => e.titleEn)
            .toList(),
        [
          'Hand gestures',
          'Reduced gestures during conversations',
          'Repeated movements',
          'Changes in usual movement patterns',
        ],
      );
      expect(
        BehaviourPatternsCatalog.guidesFor(BehaviourCategory.socialInteraction)
            .map((e) => e.titleEn)
            .toList(),
        [
          'Frequency of conversations',
          'Participation in group activities',
          'Interaction with other residents',
          'Social withdrawal',
        ],
      );
      expect(
        BehaviourPatternsCatalog.guidesFor(BehaviourCategory.nonVerbalEmotional)
            .map((e) => e.titleEn)
            .toList(),
        [
          'Facial expression changes',
          'Eye gaze changes',
          'Head movement',
          'Facial and body-language changes during conversations',
        ],
      );
      expect(BehaviourPatternsCatalog.cueGuides.length, 17);
      for (final g in BehaviourPatternsCatalog.cueGuides) {
        expect(g.titleSi.isNotEmpty, true);
        expect(g.whatToObserveEn.isNotEmpty, true);
        expect(g.whatToObserveSi.isNotEmpty, true);
        expect(g.normalPatternEn.isNotEmpty, true);
        expect(g.normalPatternSi.isNotEmpty, true);
        expect(g.unusualPatternEn.isNotEmpty, true);
        expect(g.unusualPatternSi.isNotEmpty, true);
        expect(g.whenToRecordEn.isNotEmpty, true);
        expect(g.whenToRecordSi.isNotEmpty, true);
        expect(g.contextualFactorsEn.isNotEmpty, true);
        expect(g.contextualFactorsSi.isNotEmpty, true);
      }
    });

    test('All 8 quiz scenarios (2 per category) compute exact mastery breakdown', () async {
      expect(BehaviourPatternsCatalog.quizScenarios.length, 8);
      for (final cat in BehaviourCategory.values) {
        expect(BehaviourPatternsCatalog.quizzesFor(cat).length, 2);
      }
      for (final q in BehaviourPatternsCatalog.quizScenarios) {
        expect(q.optionsEn.length, 4);
        expect(q.optionsSi.length, 4);
        expect(q.explanationEn.isNotEmpty, true);
        expect(q.explanationSi.isNotEmpty, true);
      }

      // Simulate answering all 8: posture 2/2, gesture 1/2, social 2/2, nonverbal 0/2
      final answers = <String, int>{
        'q_posture_1': 0,
        'q_posture_2': 0,
        'q_gesture_1': 0,
        'q_gesture_2': 2, // wrong
        'q_social_1': 1,
        'q_social_2': 0,
        'q_nonverbal_1': 3, // wrong
        'q_nonverbal_2': 1, // wrong
      };
      await BehaviourPatternsService.saveQuizAnswers(answers);
      final reloaded = await BehaviourPatternsService.loadQuizAnswers();
      expect(reloaded.length, 8);

      final mastery = BehaviourPatternsService.computeCategoryMastery(reloaded);
      expect(mastery[BehaviourCategory.bodyPosture], (answered: 2, correct: 2, total: 2));
      expect(mastery[BehaviourCategory.gestureMovement], (answered: 2, correct: 1, total: 2));
      expect(mastery[BehaviourCategory.socialInteraction], (answered: 2, correct: 2, total: 2));
      expect(mastery[BehaviourCategory.nonVerbalEmotional], (answered: 2, correct: 0, total: 2));
    });

    test('Observation save, edit and SharedPreferences reload behavior verification', () async {
      final initial = await BehaviourPatternsService.loadObservations();
      expect(initial.length, 4);

      final created = BehaviourObservationRecord(
        id: 'obs-verify-1',
        residentId: 1,
        residentName: 'Sarah Jenkins',
        category: BehaviourCategory.bodyPosture,
        behaviourId: 'posture_head_down',
        behaviourTitle: 'Head-down posture',
        status: ObservationStatus.changed,
        observedAt: DateTime(2026, 12, 5, 14, 15),
        notes: 'Looking downward throughout afternoon tea.',
        contextualInfo: 'Poor Sleep / Fatigue',
        recordedBy: 'Seetha N.',
        recordedByRole: 'Caregiver',
      );
      await BehaviourPatternsService.upsertObservation(created);

      final prefs = await SharedPreferences.getInstance();
      final rawObs = prefs.getString('carevora_behaviour_observations_v1');
      expect(rawObs, isNotNull);
      expect(rawObs!.contains('obs-verify-1'), true);

      final reloaded = await BehaviourPatternsService.loadObservations();
      expect(reloaded.length, 5);
      expect(reloaded.firstWhere((o) => o.id == 'obs-verify-1').notes,
          'Looking downward throughout afternoon tea.');
    });
  });

  group('2. Router, Sidebar & Role-Based Access Verification', () {
    test('AppRouter registers /dashboard/behaviour-patterns route cleanly', () {
      final matches = AppRouter.router.configuration.findMatch(
        Uri.parse('/dashboard/behaviour-patterns?residentId=2'),
      );
      expect(matches.matches.isNotEmpty, true);
    });

    testWidgets('Caregiver & Doctor sidebars show Behaviour Patterns; Elder sidebar hides it',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      // Caregiver
      SharedPreferences.setMockInitialValues({
        'carevora_app_language': 'en',
        'carevora_auth': true,
        'carevora_role': 'caregiver',
      });
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          child: const MaterialApp(
            home: Scaffold(
              body: DesktopSidebar(currentRoute: '/dashboard/behaviour-patterns'),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Behaviour Patterns'), findsOneWidget);

      // Doctor
      SharedPreferences.setMockInitialValues({
        'carevora_app_language': 'en',
        'carevora_auth': true,
        'carevora_role': 'doctor',
      });
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          child: const MaterialApp(
            home: Scaffold(
              body: DesktopSidebar(currentRoute: '/dashboard/behaviour-patterns'),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Behaviour Patterns'), findsOneWidget);

      // Elder
      SharedPreferences.setMockInitialValues({
        'carevora_app_language': 'en',
        'carevora_role': 'elder',
        'carevora_auth': true,
      });
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          child: const MaterialApp(
            home: Scaffold(
              body: DesktopSidebar(currentRoute: '/dashboard/elder-home'),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Behaviour Patterns'), findsNothing);
    });

    testWidgets('Elder and Admin accounts cannot access Caregiver/Doctor BehaviourPatternsPage workspace',
        (WidgetTester tester) async {
      for (final role in ['elder', 'admin']) {
        SharedPreferences.setMockInitialValues({
          'carevora_app_language': 'en',
          'carevora_auth': true,
          'carevora_role': role,
        });
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            child: const MaterialApp(
              home: Scaffold(body: BehaviourPatternsPage()),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pumpAndSettle();
        expect(find.text('Caregiver & Doctor Access Only'), findsOneWidget);
        expect(find.text('Observation Checklist & History (4)'), findsNothing);
      }
    });
  });

  group('3. End-to-End UI Interactions, Filtering, Resident Isolation, Bilingual & Responsive Checks', () {
    testWidgets('Caregiver save/edit/filter + Resident data isolation + Fresh reload persistence',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({
        'carevora_app_language': 'en',
        'carevora_auth': true,
        'carevora_role': 'caregiver',
      });
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          child: const MaterialApp(
            home: Scaffold(body: BehaviourPatternsPage()),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();

      // Switch through all 4 categories on Tab 0
      final gCard = find.text('Gesture & Movement Patterns').first;
      await tester.ensureVisible(gCard);
      await tester.tap(gCard);
      await tester.pumpAndSettle();
      expect(find.text('Look-for Care Cues — Gesture & Movement Patterns'), findsOneWidget);

      final sCard = find.text('Social Interaction Patterns').first;
      await tester.ensureVisible(sCard);
      await tester.tap(sCard);
      await tester.pumpAndSettle();
      expect(find.text('Look-for Care Cues — Social Interaction Patterns'), findsOneWidget);

      final nCard = find.text('Non-Verbal Emotional Patterns').first;
      await tester.ensureVisible(nCard);
      await tester.tap(nCard);
      await tester.pumpAndSettle();
      expect(find.text('Look-for Care Cues — Non-Verbal Emotional Patterns'), findsOneWidget);

      // Go to Checklist & History tab
      final checklistTab = find.textContaining('Observation Checklist & History');
      await tester.ensureVisible(checklistTab);
      await tester.tap(checklistTab);
      await tester.pumpAndSettle();
      expect(find.text('Observation History (4)'), findsOneWidget);

      // Save new observation for Sarah Jenkins
      final recordBtn = find.text('Record Observation').last;
      await tester.ensureVisible(recordBtn);
      await tester.tap(recordBtn);
      await tester.pumpAndSettle();
      final changedInDialog = find.descendant(
        of: find.byType(Dialog),
        matching: find.text('Changed'),
      );
      await tester.ensureVisible(changedInDialog);
      await tester.tap(changedInDialog);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.byType(TextField),
        ).first,
        'Verified shift note for Sarah Jenkins',
      );
      await tester.tap(find.text('Save Observation'));
      await tester.pumpAndSettle();
      expect(find.text('Observation History (5)'), findsOneWidget);
      expect(find.text('Verified shift note for Sarah Jenkins'), findsOneWidget);

      // Edit existing observation in-place
      final editBtn = find.byIcon(LucideIcons.pencil).first;
      await tester.ensureVisible(editBtn);
      await tester.tap(editBtn);
      await tester.pumpAndSettle();
      expect(find.text('Edit Behaviour Observation'), findsOneWidget);
      await tester.enterText(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.byType(TextField),
        ).first,
        'Updated note after reassurance',
      );
      await tester.tap(find.text('Update Observation'));
      await tester.pumpAndSettle();
      expect(find.text('Updated note after reassurance'), findsOneWidget);

      // Status filter verification (Reduced => only Arthur's seeded reduced entry)
      final reducedChip = find.widgetWithText(FilterChip, 'Reduced');
      await tester.ensureVisible(reducedChip);
      await tester.pumpAndSettle();
      await tester.tap(reducedChip);
      await tester.pumpAndSettle();
      expect(find.text('Observation History (1)'), findsOneWidget);

      // Clear status filter
      final allStatusesChip = find.widgetWithText(FilterChip, 'All Statuses');
      await tester.ensureVisible(allStatusesChip);
      await tester.tap(allStatusesChip);
      await tester.pumpAndSettle();
      expect(find.text('Observation History (5)'), findsOneWidget);

      // Resident-specific data isolation: filter to Sarah Jenkins => hides Arthur & James
      final dropdown = find.byType(DropdownButton<int?>);
      await tester.ensureVisible(dropdown);
      await tester.tap(dropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sarah Jenkins (Rm 102)').last);
      await tester.pumpAndSettle();
      expect(find.text('Observation History (2)'), findsOneWidget);
      expect(find.text('Updated note after reassurance'), findsOneWidget);
      expect(find.text('Arthur Pendelton'), findsNothing);

      // Fresh Doctor session reload on same device verifies persisted note + Doctor view
      SharedPreferences.setMockInitialValues({
        'carevora_app_language': 'en',
        'carevora_auth': true,
        'carevora_role': 'doctor',
        'carevora_behaviour_observations_v1':
            (await SharedPreferences.getInstance())
                .getString('carevora_behaviour_observations_v1')!,
      });
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          child: const MaterialApp(
            home: Scaffold(body: BehaviourPatternsPage()),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      expect(find.text('Doctor Observation Summary & Category Patterns'), findsOneWidget);
      await tester.tap(find.textContaining('Observation Checklist & History'));
      await tester.pumpAndSettle();
      expect(find.text('Updated note after reassurance'), findsOneWidget);
    });

    testWidgets('Sinhala language rendering & mobile 390x844 responsiveness across all 3 tabs',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({
        'carevora_app_language': 'si',
        'carevora_auth': true,
        'carevora_role': 'doctor',
      });
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          child: const MaterialApp(
            home: Scaffold(body: BehaviourPatternsPage()),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();

      expect(find.text('හැසිරීම් රටා (Behaviour Patterns)'), findsOneWidget);
      expect(find.textContaining('වෛද්‍ය සමාලෝචන සාරාංශය'), findsOneWidget);

      // Tab 2 (Checklist & History in Sinhala on mobile)
      final tab2 = find.textContaining('නිරීක්ෂණ Checklist');
      await tester.ensureVisible(tab2);
      await tester.tap(tab2);
      await tester.pumpAndSettle();
      expect(find.textContaining('ව්‍යුහගත නිරීක්ෂණ පිරික්සුම් ලැයිස්තුව'), findsOneWidget);

      // Tab 3 (Scenario Quiz & Mastery in Sinhala on mobile)
      final tab3 = find.textContaining('අවස්ථා පුහුණු ප්‍රශ්නාවලිය');
      await tester.ensureVisible(tab3);
      await tester.tap(tab3);
      await tester.pumpAndSettle();
      expect(find.textContaining('අවස්ථා පාදක පුහුණුව'), findsOneWidget);

      expect(tester.takeException(), isNull);
    });
  });
}
