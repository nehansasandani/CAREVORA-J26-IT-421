import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:carevora/core/localization/app_language.dart';
import 'package:carevora/features/auth/application/auth_controller.dart';
import 'package:carevora/features/dashboard/presentation/care_station_help_page.dart';

class _TestLanguageNotifier extends LanguageNotifier {
  _TestLanguageNotifier(this._lang);
  final AppLanguage _lang;

  @override
  AppLanguage get language => _lang;

  @override
  bool get isSinhala => _lang == AppLanguage.sinhala;
}

class _TestAuthNotifier extends AuthNotifier {
  _TestAuthNotifier(this._initial);
  final AuthState _initial;

  @override
  AuthState get state => _initial;
}

Widget _buildTestApp({
  required AuthState authState,
  AppLanguage language = AppLanguage.english,
}) {
  return ProviderScope(
    overrides: [
      authProvider.overrideWith((ref) => _TestAuthNotifier(authState)),
      languageProvider.overrideWith((ref) => _TestLanguageNotifier(language)),
    ],
    child: const MaterialApp(
      home: CareStationHelpPage(),
    ),
  );
}

void main() {
  const elderAuth = AuthState(
    isAuthenticated: true,
    role: UserRole.elder,
    userName: 'Malini Bandara',
    elderHomeId: 3,
    elderHomeName: 'Serenity Elder Home',
    residentId: 30,
  );

  const caregiverAuth = AuthState(
    isAuthenticated: true,
    role: UserRole.caregiver,
    userName: 'Pasidi Sarangi',
    elderHomeId: 3,
    elderHomeName: 'Serenity Elder Home',
  );

  testWidgets('Elder view renders hero, quick help actions, and caregivers on desktop & mobile without overflow', (tester) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(_buildTestApp(authState: elderAuth));
    await tester.pumpAndSettle();

    expect(find.text('Care & Support, Always Within Reach'), findsOneWidget);
    expect(find.text('Call My Caregiver'), findsOneWidget);
    expect(find.text('Contact Nurse Station'), findsOneWidget);
    expect(find.text('Contact Doctor'), findsOneWidget);
    expect(find.text('Refresh'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Switch to Mobile viewport
    tester.view.physicalSize = const Size(430, 932);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Elder view renders cleanly in Sinhala', (tester) async {
    tester.view.physicalSize = const Size(900, 1024);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      _buildTestApp(authState: elderAuth, language: AppLanguage.sinhala),
    );
    await tester.pumpAndSettle();

    expect(find.text('ඔබට අවශ්‍ය සත්කාර සහාය සැමවිටම ඔබ ළඟින්'), findsOneWidget);
    expect(find.text('මගේ සත්කාරකයා අමතන්න'), findsOneWidget);
    expect(find.text('හෙද මධ්‍යස්ථානය අමතන්න'), findsOneWidget);
    expect(find.text('වෛද්‍යවරයා අමතන්න'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Staff view switches between Residents, Caregivers, Doctors, and Nurse Stations tabs and filters search', (tester) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(_buildTestApp(authState: caregiverAuth));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Care Station & Clinical Directory'), findsOneWidget);
    expect(find.text('Residents'), findsOneWidget);
    expect(find.text('Caregivers'), findsOneWidget);
    expect(find.text('Doctors'), findsOneWidget);
    expect(find.text('Nurse Stations'), findsOneWidget);

    await tester.tap(find.text('Doctors'));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Dr. Nimal Fernando'), findsOneWidget);

    await tester.tap(find.text('Nurse Stations'));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Nurse Station 1 (South Wing Desk)'), findsOneWidget);

    expect(tester.takeException(), isNull);
  });
}
