import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:carevora/features/auth/application/auth_controller.dart';
import 'package:carevora/features/dashboard/presentation/settings_page.dart';

class _MockElderAuthNotifier extends AuthNotifier {
  @override
  AuthState get state => const AuthState(
    isAuthenticated: true,
    userName: 'Kumara Perera',
    email: 'kumara@carevora.lk',
    role: UserRole.elder,
    residentId: 1,
    elderHomeId: 1,
    elderHomeName: 'Serene Valley Senior Living',
    token: 'test-elder-token',
  );
}

class _MockCaregiverAuthNotifier extends AuthNotifier {
  @override
  AuthState get state => const AuthState(
    isAuthenticated: true,
    userName: 'Eleanor Vance',
    email: 'eleanor@carevora.lk',
    role: UserRole.caregiver,
    elderHomeId: 1,
    elderHomeName: 'Serene Valley Senior Living',
    token: 'test-caregiver-token',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Widget buildSettingsApp(AuthNotifier notifier) {
    return ProviderScope(
      overrides: [authProvider.overrideWith((ref) => notifier)],
      child: const MaterialApp(home: Scaffold(body: SettingsPage())),
    );
  }

  testWidgets(
    'SettingsPage renders Elder editorial layout cleanly on desktop, switches language, theme, text size, and opens Reset & Logout dialogs',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildSettingsApp(_MockElderAuthNotifier()));
      await tester.pumpAndSettle();

      expect(find.text('Your Comfort, Your Way'), findsOneWidget);
      expect(find.text('Kumara Perera'), findsOneWidget);
      expect(find.text('Display & Accessibility Centre'), findsOneWidget);
      expect(find.text('Resident Preferences & Care Support'), findsOneWidget);
      expect(find.text('Clinical Workflow Preferences'), findsNothing);

      // Toggle Dark Theme & Large Text
      final darkTheme = find.text('Dark Theme');
      await tester.ensureVisible(darkTheme);
      await tester.tap(darkTheme);
      await tester.pumpAndSettle();

      final largeText = find.text('A+  Large');
      await tester.ensureVisible(largeText);
      await tester.tap(largeText);
      await tester.pumpAndSettle();

      // Switch to Sinhala and verify Sinhala hero heading renders
      final sinhalaOption = find.text('සිංහල');
      await tester.ensureVisible(sinhalaOption);
      await tester.tap(sinhalaOption);
      await tester.pumpAndSettle();
      expect(find.text('ඔබේ පහසුව, ඔබට කැමති ලෙස'), findsOneWidget);

      // Open Reset Defaults confirmation dialog and cancel
      final resetBtn = find.text('මුල් සැකසුම් වෙත ගන්න');
      await tester.ensureVisible(resetBtn);
      await tester.tap(resetBtn);
      await tester.pumpAndSettle();
      expect(find.text('මුල් සැකසුම් වෙත යළි පිහිටුවන්නද?'), findsOneWidget);
      await tester.tap(find.text('නැත'));
      await tester.pumpAndSettle();

      // Open Logout confirmation dialog and cancel
      final logoutBtn = find.text('ගිණුමෙන් ඉවත් වන්න');
      await tester.ensureVisible(logoutBtn);
      await tester.tap(logoutBtn);
      await tester.pumpAndSettle();
      expect(find.text('ගිණුමෙන් ඉවත් වන්නද?'), findsOneWidget);
      await tester.tap(find.text('නැත'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'SettingsPage renders Staff clinical preferences for Caregiver on Tablet and Mobile without overflow',
    (tester) async {
      for (final size in const [Size(900, 1024), Size(430, 932)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;

        await tester.pumpWidget(buildSettingsApp(_MockCaregiverAuthNotifier()));
        await tester.pumpAndSettle();

        expect(find.text('Care Specialist Settings'), findsOneWidget);
        expect(find.text('Clinical Workflow Preferences'), findsOneWidget);
        expect(find.text('Resident Preferences & Care Support'), findsNothing);
        expect(tester.takeException(), isNull);
      }

      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    },
  );
}
