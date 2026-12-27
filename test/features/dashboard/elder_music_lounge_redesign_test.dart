import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:carevora/core/localization/app_language.dart';
import 'package:carevora/features/auth/application/auth_controller.dart';
import 'package:carevora/features/dashboard/presentation/elder_music_lounge_page.dart';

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

Widget _buildMusicApp({AppLanguage language = AppLanguage.english}) {
  return ProviderScope(
    overrides: [
      authProvider.overrideWith((ref) => _TestAuthNotifier()),
      languageProvider.overrideWith((ref) => _TestLanguageNotifier(language)),
    ],
    child: const MaterialApp(
      home: ElderMusicLoungePage(),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('ElderMusicLoungePage renders editorial hero, studio player, and artist collections on desktop without overflow', (tester) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(_buildMusicApp());
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('THE MUSIC SANCTUARY'), findsOneWidget);
    expect(
      find.text('Rediscover Beautiful Memories Through Music'),
      findsOneWidget,
    );
    expect(find.text('Start Listening'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ElderMusicLoungePage renders cleanly in Sinhala on mobile viewport', (tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(_buildMusicApp(language: AppLanguage.sinhala));
    await tester.pump(const Duration(milliseconds: 400));

    expect(
      find.text('සංගීතයෙන් සතුටු මතකයන් නැවත සිහිපත් කරමු'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
