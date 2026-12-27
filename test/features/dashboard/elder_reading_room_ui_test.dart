import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:carevora/features/dashboard/presentation/elder_reading_room_page.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Widget buildTestApp() {
    return const ProviderScope(
      child: MaterialApp(
        home: ElderReadingRoomPage(),
      ),
    );
  }

  testWidgets(
    'ElderReadingRoomPage renders editorial UI cleanly on desktop with zero duplicate emojis and preserves all reading features',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildTestApp());
      await tester.pumpAndSettle();

      // Verify zero raw duplicate-icon emojis appear in rendered Text widgets
      const forbiddenEmojis = ['📖', '📚', '📰', '✨', '🔄', '🧩', '📅', '🌤️'];
      final allTexts = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data ?? '')
          .join('\n');
      for (final emoji in forbiddenEmojis) {
        expect(
          allTexts.contains(emoji),
          isFalse,
          reason: 'Found forbidden duplicate emoji "$emoji" in Reading Room UI',
        );
      }

      // Verify font size toggle (A+) works cleanly
      await tester.tap(find.text('A+'));
      await tester.pumpAndSettle();

      // Switch to Newspaper tab and verify zero duplicate emojis + riddle toggle
      final newspaperTab = find.textContaining('Newspaper').evaluate().isNotEmpty
          ? find.textContaining('Newspaper')
          : find.textContaining('දවසේ පත්තරේ');
      expect(newspaperTab, findsOneWidget);
      await tester.tap(newspaperTab);
      await tester.pumpAndSettle();

      final paperTexts = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data ?? '')
          .join('\n');
      for (final emoji in forbiddenEmojis) {
        expect(
          paperTexts.contains(emoji),
          isFalse,
          reason: 'Found forbidden emoji "$emoji" in Newspaper UI',
        );
      }

      final showAnswerBtn = find.text('Show Answer').evaluate().isNotEmpty
          ? find.text('Show Answer')
          : find.text('පිළිතුර බලන්න');
      await tester.ensureVisible(showAnswerBtn);
      await tester.tap(showAnswerBtn);
      await tester.pumpAndSettle();

      final hideAnswerBtn = find.text('Hide').evaluate().isNotEmpty
          ? find.text('Hide')
          : find.text('සඟවන්න');
      expect(hideAnswerBtn, findsOneWidget);

      // Switch back to Books tab and open a book into the Book Reader
      final booksTab = find.textContaining('Book Shelves').evaluate().isNotEmpty
          ? find.textContaining('Book Shelves')
          : find.textContaining('පොත් රාක්ක');
      await tester.ensureVisible(booksTab);
      await tester.tap(booksTab);
      await tester.pumpAndSettle();

      final readBookBtn = find.text('Read Full Book').evaluate().isNotEmpty
          ? find.text('Read Full Book').first
          : find.text('සම්පූර්ණ පොත කියවන්න').first;
      await tester.ensureVisible(readBookBtn);
      await tester.tap(readBookBtn);
      await tester.pumpAndSettle();

      // Advance to Page 2 in Book Reader
      final nextPageBtn = find.text('Next Page').evaluate().isNotEmpty
          ? find.text('Next Page')
          : find.text('ඊළඟ පිටුව');
      await tester.ensureVisible(nextPageBtn);
      await tester.tap(nextPageBtn);
      await tester.pumpAndSettle();

      // Navigate back to shelves via Library / පොත් වෙත button
      final backToLibraryBtn = find.text('Library').evaluate().isNotEmpty
          ? find.text('Library')
          : find.text('පොත් වෙත');
      await tester.ensureVisible(backToLibraryBtn);
      await tester.tap(backToLibraryBtn);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'ElderReadingRoomPage renders cleanly on compact mobile width without overflow',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildTestApp());
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'ElderReadingRoomPage supports Tablet layout, Riddle Corner tab, Individual Article reader, Sinhala mode, and genuine Recently Read history',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(900, 1024);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildTestApp());
      await tester.pumpAndSettle();

      // Genuine reading history must NOT appear before a book is opened
      expect(find.text('Continue Reading'), findsNothing);

      // Switch to Riddle Corner tab and verify answer reveal + hide + zero forbidden emojis
      final riddleTab = find.text('Riddle Corner');
      expect(riddleTab, findsOneWidget);
      await tester.tap(riddleTab);
      await tester.pumpAndSettle();

      const forbiddenEmojis = ['📖', '📚', '📰', '✨', '🔄', '🧩', '📅', '🌤️'];
      final riddleTexts = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data ?? '')
          .join('\n');
      for (final emoji in forbiddenEmojis) {
        expect(riddleTexts.contains(emoji), isFalse);
      }

      await tester.ensureVisible(find.text('Show Answer'));
      await tester.tap(find.text('Show Answer'));
      await tester.pumpAndSettle();
      expect(find.text('Hide'), findsOneWidget);

      await tester.tap(find.text('Hide'));
      await tester.pumpAndSettle();
      expect(find.text('Show Answer'), findsOneWidget);

      // Switch to Newspaper and open an individual article reader
      final newspaperTabBtn = find.text("Today's Newspaper");
      await tester.ensureVisible(newspaperTabBtn);
      await tester.tap(newspaperTabBtn);
      await tester.pumpAndSettle();

      final readArticleBtn = find.text('Read Article').first;
      await tester.ensureVisible(readArticleBtn);
      await tester.tap(readArticleBtn);
      await tester.pumpAndSettle();
      expect(find.text('Back to Edition'), findsOneWidget);

      await tester.ensureVisible(find.text('Back to Edition'));
      await tester.tap(find.text('Back to Edition'));
      await tester.pumpAndSettle();

      // Switch back to Book Shelves, open a book, return, and confirm genuine Continue Reading appears
      final shelvesTabBtn = find.text('Book Shelves');
      await tester.ensureVisible(shelvesTabBtn);
      await tester.tap(shelvesTabBtn);
      await tester.pumpAndSettle();

      final readFullBtn = find.text('Read Full Book').first;
      await tester.ensureVisible(readFullBtn);
      await tester.tap(readFullBtn);
      await tester.pumpAndSettle();

      final libraryBtn = find.text('Library');
      await tester.ensureVisible(libraryBtn);
      await tester.tap(libraryBtn);
      await tester.pumpAndSettle();

      expect(find.text('Continue Reading'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'ElderReadingRoomPage renders cleanly in Sinhala across tabs and Book Reader',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({'carevora_app_language': 'si'});
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildTestApp());
      await tester.pumpAndSettle();

      expect(
        find.text('ඔබේ සොඳුරු කියවීම් ලෝකයට සාදරයෙන් පිළිගනිමු'),
        findsOneWidget,
      );
      expect(find.text('පොත් රාක්ක'), findsOneWidget);
      expect(find.text('දවසේ පත්තරේ'), findsOneWidget);
      expect(find.text('තේරවිලි මැදිරිය'), findsOneWidget);

      await tester.tap(find.text('තේරවිලි මැදිරිය'));
      await tester.pumpAndSettle();
      expect(find.text('පිළිතුර බලන්න'), findsOneWidget);

      expect(tester.takeException(), isNull);
    },
  );
}
