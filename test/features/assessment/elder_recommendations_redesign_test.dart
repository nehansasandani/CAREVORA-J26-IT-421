import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:carevora/core/localization/app_language.dart';
import 'package:carevora/features/assessment/presentation/elder_recommendations_page.dart';
import 'package:carevora/features/auth/application/auth_controller.dart';

class _TestLanguageNotifier extends LanguageNotifier {
  _TestLanguageNotifier(this._lang);
  final AppLanguage _lang;

  @override
  AppLanguage get language => _lang;

  @override
  bool get isSinhala => _lang == AppLanguage.sinhala;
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
      expect(find.text('CAREVORA • DAILY RECOMMENDATIONS'), findsOneWidget);
      expect(
        find.text('Your wellness journey starts with a check-in'),
        findsOneWidget,
      );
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
      expect(find.text('ඔබේ සුවතා ගමන ආරම්භ කරමු'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
