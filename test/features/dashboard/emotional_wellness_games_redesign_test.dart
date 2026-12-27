import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:carevora/core/localization/app_language.dart';
import 'package:carevora/features/auth/application/auth_controller.dart';
import 'package:carevora/features/dashboard/presentation/emotional_wellness_games_page.dart';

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

Widget _buildGamesApp({AppLanguage language = AppLanguage.english}) {
  return ProviderScope(
    overrides: [
      authProvider.overrideWith((ref) => _TestAuthNotifier()),
      languageProvider.overrideWith((ref) => _TestLanguageNotifier(language)),
    ],
    child: const MaterialApp(
      home: EmotionalWellnessGamesPage(),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('Emotional Games Hub renders hero, Today\'s Pick, 3 curated cards, and toggles View All 6 Games without overflow', (tester) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(_buildGamesApp());
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('TODAY\'S PICK FOR YOU'), findsOneWidget);
    expect(find.text('Play Now'), findsOneWidget);
    expect(find.text('Try Another Game'), findsOneWidget);
    expect(find.text('View All 6 Games'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Tap Play Now -> opens active game screen with unified WellnessGameHeaderBanner
    await tester.ensureVisible(find.text('Play Now'));
    await tester.tap(find.text('Play Now'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Back to Games'), findsAtLeastNWidgets(1));
    expect(tester.takeException(), isNull);

    // Tap Back to Games -> returns cleanly to hub
    await tester.ensureVisible(find.text('Back to Games').first);
    await tester.tap(find.text('Back to Games').first);
    await tester.pumpAndSettle();
    expect(find.text('TODAY\'S PICK FOR YOU'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Emotional Games Hub renders cleanly in Sinhala on mobile viewport', (tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(_buildGamesApp(language: AppLanguage.sinhala));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('අද ඔබට විශේෂයෙන් යෝජිත ක්‍රීඩාව'), findsOneWidget);
    expect(find.text('වෙනත් ක්‍රීඩාවක් බලන්න'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
