import 'package:carevora/core/router/app_router.dart';
import 'package:carevora/features/assessment/application/elder_reason_recommendation_service.dart';
import 'package:carevora/features/dashboard/presentation/care_plans_page.dart';
import 'package:carevora/features/dashboard/presentation/widgets/care_plan_reason_recommendations_section.dart';
import 'package:carevora/shared/widgets/desktop_sidebar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final sampleSummary = <String, dynamic>{
    'summaryKey': 'elder_135_session_1',
    'residentId': '135',
    'residentName': 'kumara',
    'timestamp': '2026-12-18T09:00:00.000Z',
    'overallScore': 59.0,
    'riskLevel': 'MODERATE',
    'negativeReasons': <String, dynamic>{
      '1': 'පවුලේ අය මතක් වෙනවා • රාත්‍රී නින්ද හරියට එන්නේ නැහැ',
      '4': 'ඇඟපතේ වේදනාව නිසා සිත කනස්සල්ලෙන්',
    },
  };

  Widget buildHarness({
    required double width,
    required Set<String> completedKeys,
    required Map<String, RecommendationActivityLog> activityLogs,
    required Future<void> Function(String summaryKey, String recId) onToggle,
    VoidCallback? onRefresh,
    bool isSinhala = true,
  }) {
    return MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: SizedBox(
            width: width,
            child: CarePlanReasonRecommendationsSection(
              residentId: 135,
              residentName: 'කුමාර',
              latestSummary: sampleSummary,
              completedRecKeys: completedKeys,
              activityLogs: activityLogs,
              isLoading: false,
              isSinhala: isSinhala,
              onToggleCompleted: onToggle,
              onRefresh: onRefresh,
            ),
          ),
        ),
      ),
    );
  }

  testWidgets(
    'CarePlanReasonRecommendationsSection renders full question prompts, live Elder start/finish/duration timings, refresh button, toggles completion, and fits desktop + narrow mobile without overflow',
    (tester) async {
      final completed = <String>{};
      var refreshed = false;

      final recs = ElderReasonRecommendationService.generateFromSummary(sampleSummary);
      expect(recs, isNotEmpty);

      final firstCompositeKey = 'elder_135_session_1::${recs.first.id}';
      final logs = <String, RecommendationActivityLog>{
        firstCompositeKey: RecommendationActivityLog(
          startedAt: DateTime(2026, 12, 18, 9, 15),
          completedAt: DateTime(2026, 12, 18, 9, 35),
        ),
      };

      // 1. Desktop width (1280px)
      await tester.binding.setSurfaceSize(const Size(1280, 960));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) {
            return buildHarness(
              width: 1120,
              completedKeys: completed,
              activityLogs: logs,
              onToggle: (summaryKey, recId) async {
                setState(() {
                  final k = '$summaryKey::$recId';
                  if (completed.contains(k)) {
                    completed.remove(k);
                  } else {
                    completed.add(k);
                  }
                });
              },
              onRefresh: () => refreshed = true,
            );
          },
        ),
      );
      await tester.pumpAndSettle();

      // Verify modified production files compile cleanly
      expect(CarePlansPage, isNotNull);
      expect(DesktopSidebar, isNotNull);
      expect(AppRouter.router, isNotNull);

      expect(find.text('වැඩිහිටියාගේ හේතු අනුව භාරකරු නිර්දේශ'), findsOneWidget);
      expect(find.text('Q1'), findsOneWidget);
      expect(find.text('Q4'), findsOneWidget);

      // Verify Elder Start / Finish / Duration timing strip appears
      expect(find.textContaining('ආරම්භ කළ වේලාව:'), findsWidgets);
      expect(find.textContaining('අවසන් කළ වේලාව:'), findsWidgets);
      expect(find.textContaining('කාලය:'), findsOneWidget);

      // Verify Refresh button callback
      expect(find.text('නැවුම් කරන්න'), findsOneWidget);
      await tester.tap(find.text('නැවුම් කරන්න'));
      await tester.pump();
      expect(refreshed, isTrue);

      // Verify Caregiver no longer sees duplicate "නිර්දේශ පිටුව" shortcut
      expect(find.text('නිර්දේශ පිටුව'), findsNothing);

      // Toggle second card (not yet completed)
      final markDoneBtn = find.text('සම්පූර්ණ කරන්න').first;
      await tester.ensureVisible(markDoneBtn);
      await tester.tap(markDoneBtn);
      await tester.pumpAndSettle();
      expect(completed.length, 1);

      // 2. Narrow mobile width (375px) — verify zero layout overflows
      await tester.binding.setSurfaceSize(const Size(375, 812));
      await tester.pumpWidget(
        buildHarness(
          width: 343,
          completedKeys: completed,
          activityLogs: logs,
          onToggle: (_, _) async {},
          onRefresh: () {},
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
