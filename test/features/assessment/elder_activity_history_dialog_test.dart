import 'package:carevora/features/assessment/application/social_audit_service.dart';
import 'package:carevora/features/assessment/presentation/widgets/elder_activity_history_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await ElderActivityTelemetryService.loadFromStorage(force: true);
  });

  testWidgets(
    'ElderActivityHistoryDialog displays empty state in Sinhala on desktop without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 860);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ElderActivityHistoryDialog(
              residentId: 99,
              residentName: 'Kamala Perera',
              roomNumber: '104',
              caregiverName: 'Kumari',
              isSinhala: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('වැඩිහිටි දෛනික ක්‍රියාකාරකම්'), findsOneWidget);
      expect(find.text('තවම ක්‍රියාකාරකම් වාර්තා නොමැත'), findsOneWidget);
      expect(find.text('නැවුම් කරන්න'), findsOneWidget);
      expect(find.text('වසන්න'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'ElderActivityHistoryDialog renders timeline, details, and stats cleanly on mobile and English',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final morningTime = DateTime(
        DateTime.now().year,
        DateTime.now().month,
        DateTime.now().day,
        9,
        30,
      );
      await ElderActivityTelemetryService.recordEngagedSeconds(
        residentId: 7,
        residentName: 'Arthur Pendelton',
        activity: ElderActivityType.reading,
        seconds: 120,
        details: 'Book: Madol Doova',
        timestamp: morningTime,
      );
      await ElderActivityTelemetryService.recordEngagedSeconds(
        residentId: 7,
        residentName: 'Arthur Pendelton',
        activity: ElderActivityType.meal,
        seconds: 45,
        details: 'Foods: Rice, Fish | Taste: Delicious',
        timestamp: morningTime,
      );
      await ElderActivityTelemetryService.recordSocialSignal(
        residentId: 7,
        residentName: 'Arthur Pendelton',
        mealCompany: 'friends',
        timestamp: morningTime,
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ElderActivityHistoryDialog(
              residentId: 7,
              residentName: 'Arthur Pendelton',
              roomNumber: 'Suite 112',
              caregiverName: 'Kumari',
              isSinhala: false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Elder Daily Activities'), findsOneWidget);
      expect(find.text('Arthur Pendelton'), findsOneWidget);
      expect(find.text('Book: Madol Doova'), findsOneWidget);
      expect(find.text('Foods: Rice, Fish | Taste: Delicious'), findsOneWidget);
      expect(find.text('Meals: With Friends'), findsOneWidget);
      expect(find.text('Active Days'), findsOneWidget);
      expect(find.text('Total Activities'), findsOneWidget);
      expect(find.text('Latest Auto Score'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
