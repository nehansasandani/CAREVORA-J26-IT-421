import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/localization/app_language.dart';
import '../../../core/services/tts_service.dart';
import '../../../core/theme/app_colors.dart';

enum _ReadingLoungeTab { books, newspaper }

class _ElderBook {
  final String id;
  final String categorySi;
  final String categoryEn;
  final String titleSi;
  final String titleEn;
  final String authorSi;
  final String authorEn;
  final String readTimeSi;
  final String readTimeEn;
  final String summarySi;
  final String summaryEn;
  final String emoji;
  final List<Color> coverGradient;
  final bool isRecommended;
  final List<String> pagesSi;
  final List<String> pagesEn;

  const _ElderBook({
    required this.id,
    required this.categorySi,
    required this.categoryEn,
    required this.titleSi,
    required this.titleEn,
    required this.authorSi,
    required this.authorEn,
    required this.readTimeSi,
    required this.readTimeEn,
    required this.summarySi,
    required this.summaryEn,
    required this.emoji,
    required this.coverGradient,
    required this.isRecommended,
    required this.pagesSi,
    required this.pagesEn,
  });
}

class _NewspaperArticle {
  final String id;
  final String sectionSi;
  final String sectionEn;
  final String headlineSi;
  final String headlineEn;
  final String bodySi;
  final String bodyEn;
  final IconData icon;
  final Color accent;
  final Color bgTint;

  const _NewspaperArticle({
    required this.id,
    required this.sectionSi,
    required this.sectionEn,
    required this.headlineSi,
    required this.headlineEn,
    required this.bodySi,
    required this.bodyEn,
    required this.icon,
    required this.accent,
    required this.bgTint,
  });
}

class ElderReadingRoomPage extends ConsumerStatefulWidget {
  const ElderReadingRoomPage({super.key});

  @override
  ConsumerState<ElderReadingRoomPage> createState() =>
      _ElderReadingRoomPageState();
}

class _ElderReadingRoomPageState extends ConsumerState<ElderReadingRoomPage> {
  _ReadingLoungeTab _activeTab = _ReadingLoungeTab.books;
  String _selectedCategoryKey = 'all';
  _ElderBook? _openBook;
  int _openPageIndex = 0;
  double _readerFontSize = 18.0;
  Set<String> _bookmarkedIds = <String>{};
  // Nullable for safe Flutter Web Hot Reload across existing State instances.
  Set<String>? _completedBookIds;
  List<_ElderBook>? _discoveredBooks;
  List<_NewspaperArticle>? _liveNewsArticles;
  TextEditingController? _discoverSearchController;
  bool? _isLoadingFreshBooks;
  bool? _isLoadingFreshNews;
  String? _discoverStatusNote;
  bool _isSpeaking = false;
  bool _showRiddleAnswer = false;
  String? _readingArticleId;

  Set<String> get _safeCompletedIds => _completedBookIds ?? const <String>{};
  List<_ElderBook> get _safeDiscoveredBooks =>
      _discoveredBooks ?? const <_ElderBook>[];
  List<_NewspaperArticle> get _safeLiveNews =>
      _liveNewsArticles ?? const <_NewspaperArticle>[];
  bool get _safeLoadingBooks => _isLoadingFreshBooks ?? false;
  bool get _safeLoadingNews => _isLoadingFreshNews ?? false;
  TextEditingController get _safeSearchController =>
      _discoverSearchController ??= TextEditingController();

  static const List<_ElderBook> _libraryBooks = [
    _ElderBook(
      id: 'wannupatha',
      categorySi: 'ආදර්ශවත් කතා',
      categoryEn: 'Wisdom Tales',
      titleSi: 'වණ්ණුපථ ජාතකය',
      titleEn: 'The Caravan Across the Desert',
      authorSi: 'පැරණි ජාතක කතා පොත',
      authorEn: 'Classic Wisdom Treasury',
      readTimeSi: 'විනාඩි 3 කියවීම',
      readTimeEn: '3 min read',
      summarySi:
          'ඉවසීම, උත්සාහය සහ කණ්ඩායම් හැඟීමෙන් ඕනෑම අභියෝගයක් ජයගත හැකි බව කියාදෙන සුන්දර කතාවකි.',
      summaryEn:
          'A timeless story about patience, steady effort, and finding hope even when the journey feels hard.',
      emoji: '🐪',
      coverGradient: [Color(0xFF6D28D9), Color(0xFF8B5CF6)],
      isRecommended: true,
      pagesSi: [
        'පෙර කල බරණැස් නුවර ධෛර්යවන්ත වෙළඳ නායකයෙක් විසුවේය. ඔහු තම පිරිස සමඟ ගැල් පන්සියයක් රැගෙන දුර කතර හරහා ගමන් ආරම්භ කළේය.\n\nරාත්‍රී කාලයේ සිසිල් බව නිසා ඔවුහු තරු එළියෙන් ගමන් කළ අතර, දහවල් උණුසුම් කාලයේ ගැල් නවතා විවේක ගත්හ.',
        'ගමන අවසානයට ආසන්න වෙද්දී දර හා ජලය අවසන් වූ අතර පිරිස වෙහෙසට පත්විය. එහෙත් නායකයා කලබල නොවී, වැලි තලාව අතර වැවී තිබූ කුඩා කුස තණ පඳුරක් දුටුවේය.\n\n“මේ තණ පඳුර යට ජලය ඇතැයි” විශ්වාසයෙන් ඔවුහු එතැන කැණීම ආරම්භ කළහ.',
        'යට තිබූ දැඩි ගල් තට්ටුව දුටු විට පිරිස බලාපොරොත්තු අත්හැරියත්, තරුණ අතවැසියා නොපසුබට උත්සාහයෙන් ගල බිඳ දැමීය. එවිටම පිරිසිදු සිසිල් දිය දහරක් උඩට විහිදී ගියේය.\n\nපණිවිඩය: ඉවසීමෙන් හා ධෛර්යයෙන් ඉදිරියට යන විට සෑම ගැටලුවකටම සුබ විසඳුමක් ලැබේ.',
      ],
      pagesEn: [
        'Long ago, a wise merchant led five hundred carts across a wide sunlit desert. Knowing the midday heat, the group rested calmly during the day and traveled together under cool starry skies.',
        'Near the end of the journey, water ran low and tiredness set in. Yet the leader stayed hopeful and spotted a small tuft of fresh green grass thriving on the sandy ground — a clear sign of hidden water beneath.',
        'When the group hit solid stone beneath the sand, one determined companion struck gently and steadily until the rock gave way, releasing a cool, refreshing spring of water for everyone.\n\nReflection: Steady patience and hopeful hearts unlock help right when we need it most.',
      ],
    ),
    _ElderBook(
      id: 'garden_morning',
      categorySi: 'සොබාදහම',
      categoryEn: 'Nature & Calm',
      titleSi: 'මල් වත්තේ උදෑසන',
      titleEn: 'Morning in the Flower Garden',
      authorSi: 'සොබාදහම් සටහන්',
      authorEn: 'Serene Nature Notes',
      readTimeSi: 'විනාඩි 2 කියවීම',
      readTimeEn: '2 min read',
      summarySi:
          'උදෑසන පින්නෙන් නැහැවුණු මල් පෙති, කුරුළු හඬ සහ සන්සුන් සුළඟ පිළිබඳ මනස නිවන සටහන් පෙළක්.',
      summaryEn:
          'Peaceful reflections on dewy petals, morning birdsong, and the quiet joy of tending a garden.',
      emoji: '🌸',
      coverGradient: [Color(0xFF059669), Color(0xFF0D9488)],
      isRecommended: true,
      pagesSi: [
        'උදෑසන හිරු රැස් පළමුව වැටෙන්නේ වත්තේ පිපී ඇති සමන්පිච්ච හා සේපාලිකා මල් මතය. රාත්‍රී පින්නෙන් දිලිසෙන මල් පෙති දෙස බලා සිටීම සිතට මහත් සැනසිල්ලක් ගෙන එයි.',
        'කුඩා පොල්කිච්චෙකු අත්තක වසා ගයන මිහිරි නාදය අතර, උණුසුම් තේ කෝප්පයක් අතැතිව මද වේලාවක් සුළඟ විඳීම දවස පුරා ප්‍රබෝධය රඳවා ගැනීමට උදව් වේ.',
        'සෑම දිනකම අප අවට ඇති පුංචි සුන්දර දේවල් දකින්නට මොහොතක් නතර වීම — ජීවිතය සැහැල්ලු හා සතුටුදායක කරන සරලම රහසයි.',
      ],
      pagesEn: [
        'Early golden sunlight rests gently on jasmine and frangipani petals still sparkling with morning dew. Watching a garden wake up calms every hurried thought.',
        'Listening to a cheerful robin sing from a branch while holding a warm cup of tea brings a quiet sense of gratitude that stays all day.',
        'Pausing each morning to notice one small beauty around us — a blooming flower, a cool breeze, a smile — keeps the heart young and peaceful.',
      ],
    ),
    _ElderBook(
      id: 'healthy_living',
      categorySi: 'සුවබර දිවිය',
      categoryEn: 'Senior Wellness',
      titleSi: 'සුවබර දිවියක රහස්',
      titleEn: 'Gentle Habits for Everyday Vitality',
      authorSi: 'වෛද්‍ය හා පෝෂණ උපදෙස්',
      authorEn: 'Carevora Wellness Desk',
      readTimeSi: 'විනාඩි 3 කියවීම',
      readTimeEn: '3 min read',
      summarySi:
          'වැඩිහිටි සෞඛ්‍යය, ජල පානය, සැහැල්ලු හුස්ම ගැනීම සහ සුව නින්ද සඳහා සරල දෛනික පුරුදු.',
      summaryEn:
          'Practical, joyful habits covering hydration, gentle movement, balanced meals, and restful sleep.',
      emoji: '🌿',
      coverGradient: [Color(0xFF0284C7), Color(0xFF2563EB)],
      isRecommended: true,
      pagesSi: [
        '1. උදෑසන අවදි වූ පසු සුළු උණුසුම් ජල වීදුරුවක් පානය කිරීම ශරීරයේ ප්‍රබෝධය සහ ආහාර ජීර්ණය සඳහා ඉතා ගුණදායක වේ.\n\nදවස පුරා වරින් වර ජලය පානය කිරීම තෙහෙට්ටුව අඩු කරයි.',
        '2. හෙමින් ඇවිදීම හා අත් පා සැහැල්ලුවෙන් දිග හැරීම සන්ධිවල නම්‍යශීලී බව රැක දෙයි. වෙහෙස දැනෙන ඕනෑම මොහොතක මද විවේකයක් ගැනීම ඉතා වැදගත්ය.',
        '3. හිතවතුන් සමඟ සිනහවෙන් කතා කිරීම, ප්‍රියතම සංගීතයට සවන් දීම සහ රාත්‍රියට සැහැල්ලු ආහාර ගැනීම සුවදායක නින්දකට මඟ පාදයි.',
      ],
      pagesEn: [
        '1. Starting the morning with a small glass of warm water refreshes digestion and lifts daytime energy. Small sips throughout the day prevent tiredness.',
        '2. Unhurried walking and gentle arm stretches keep joints comfortable and steady. Always rest warmly whenever your body asks for a pause.',
        '3. Friendly chats, soothing melodies, and a light, comforting evening meal set the stage for peaceful sleep.',
      ],
    ),
    _ElderBook(
      id: 'temple_evening',
      categorySi: 'පැරණි මතක',
      categoryEn: 'Nostalgia',
      titleSi: 'ගමේ පන්සල සහ සන්ධ්‍යාව',
      titleEn: 'Village Bells at Twilight',
      authorSi: 'සංස්කෘතික මතක සටහන්',
      authorEn: 'Heritage Reflections',
      readTimeSi: 'විනාඩි 3 කියවීම',
      readTimeEn: '3 min read',
      summarySi:
          'සන්ධ්‍යා ගණ්ඨා නාදය, සුදු නෙළුම් මල් සහ අතීත ගැමි දිවියේ සුන්දර මතකයන් සිහිගන්වන කෘතියකි.',
      summaryEn:
          'Warm nostalgic reflections of evening temple bells, lotus blossoms, and friendly village evenings.',
      emoji: '🪷',
      coverGradient: [Color(0xFFD97706), Color(0xFFB45309)],
      isRecommended: false,
      pagesSi: [
        'හිරු බැස යන සන්ධ්‍යාවේ ඈත ගම්මානයෙන් ඇසෙන ගණ්ඨා නාදය සිතට ගෙන එන්නේ අමුතුම ශාන්ත බවකි. සුදු වතින් සැරසුණු වැඩිහිටියන් මල් වට්ටි රැගෙන යන දසුන හදවතට ඉතා සමීපය.',
        'වැලි මළුව පුරා විහිදෙන සඳ එළිය යට, බෝ මළුව අසල හිඳ කළ සුහද කතාබහ අදටත් සුන්දර මතකයක් ලෙස සිතේ රැඳී තිබේ.',
        'අප ගත කළ ඒ සුන්දර මතකයන් සිහිපත් කිරීම මනසට සැනසීමක් මෙන්ම ජීවිතය ගැන කෘතඥතාවයක් ඇති කරයි.',
      ],
      pagesEn: [
        'As golden twilight settles, the distant chime of evening bells brings deep stillness. White blossoms arranged in woven trays recall peaceful gatherings of family and neighbors.',
        'Under silver moonlight across the quiet courtyard, friendly conversations shared beneath old trees remain treasured in memory.',
        'Revisiting joyful memories from earlier years nurtures warmth, belonging, and gratitude.',
      ],
    ),
    _ElderBook(
      id: 'birdsong_river',
      categorySi: 'සොබාදහම',
      categoryEn: 'Nature & Calm',
      titleSi: 'කුරුළු ගීත සහ ගං තීරය',
      titleEn: 'By the Quiet Riverbank',
      authorSi: 'රසකතා එකතුව',
      authorEn: 'Peaceful Short Stories',
      readTimeSi: 'විනාඩි 2 කියවීම',
      readTimeEn: '2 min read',
      summarySi:
          'ගලායන නිසල ගංගාවක් අසල ගත කළ සුන්දර දවසක් පිළිබඳ සිත් ඇදගන්නා කෙටිකතාවකි.',
      summaryEn:
          'A gentle short story set beside a tranquil river filled with morning songbirds.',
      emoji: '🕊️',
      coverGradient: [Color(0xFF0D9488), Color(0xFF0891B2)],
      isRecommended: false,
      pagesSi: [
        'කුඩා දිය පහර ගල් කැට අතරින් සෙමින් ගලා යන හඬ සංගීතයක් මෙනි. ඉවුරේ උණ පඳුරු සෙවණේ හිඳ පරිසරයේ නිහඬතාව විඳීම සිතට පුදුම සුවයකි.',
        'දිය මත පාවෙන පුංචි මල් පෙති දෙස බලා සිටින විට, ජීවිතයේ සියලු කලබලකාරී සිතුවිලි ඒ දිය දහර සමඟම ඈතට ගලා යන්නා සේ දැනේ.',
      ],
      pagesEn: [
        'Water murmurs gently over smooth river stones like an unhurried song. Beneath swaying bamboo shade, the air feels cool and restorative.',
        'Watching tiny blossoms drift peacefully downstream reminds the mind to let worries float gently away.',
      ],
    ),
    _ElderBook(
      id: 'joy_of_mind',
      categorySi: 'සුවබර දිවිය',
      categoryEn: 'Senior Wellness',
      titleSi: 'සිතේ සතුට රැකගන්නා කලාව',
      titleEn: 'The Art of a Joyful Heart',
      authorSi: 'මනෝ සුවතා අත්පොත',
      authorEn: 'Carevora Mindful Guide',
      readTimeSi: 'විනාඩි 2 කියවීම',
      readTimeEn: '2 min read',
      summarySi:
          'කුඩා දේවල් අගය කිරීමෙන් සහ සුහද සබඳතා රැකගැනීමෙන් සතුටින් සිටින ආකාරය.',
      summaryEn:
          'Finding lasting happiness through appreciation, friendly connection, and gentle humor.',
      emoji: '💛',
      coverGradient: [Color(0xFF9333EA), Color(0xFFDB2777)],
      isRecommended: false,
      pagesSi: [
        'සතුට යනු මහා දේවල් පසුපස හඹා යෑම නොව, අද අපට ලැබී ඇති ආදරය, සිනහව සහ සුවපහසුව ආදරයෙන් පිළිගැනීමයි.',
        'දවසට එක් වරක් හෝ මිතුරෙකුට හෝ රැකබලා ගන්නාට සිනහවකින් “සුබ දවසක්” පැවසීම ඔබේ මෙන්ම අනෙකාගේත් දවස ආලෝකමත් කරයි.',
      ],
      pagesEn: [
        'True joy rarely hides in grand plans — it blooms in warm smiles, comfortable moments, and sharing a quiet laugh with someone nearby.',
        'Saying one kind word to a friend or caregiver each day brightens two hearts at once.',
      ],
    ),
    _ElderBook(
      id: 'andare_tales',
      categorySi: 'ආදර්ශවත් කතා',
      categoryEn: 'Wisdom Tales',
      titleSi: 'අන්දරේගේ හාස්‍ය රසකතා',
      titleEn: 'Classic Folk Humour & Wit',
      authorSi: 'ශ්‍රී ලංකා ජනකතා එකතුව',
      authorEn: 'Sri Lankan Folk Treasury',
      readTimeSi: 'විනාඩි 3 කියවීම',
      readTimeEn: '3 min read',
      summarySi:
          'රජ මැදුරේ රසවත් සිදුවීම් සහ සිනහව උපදවන අන්දරේගේ බුද්ධිමත් විහිළු කතා එකතුවකි.',
      summaryEn:
          'Lighthearted classic folk tales filled with clever humor and gentle smiles.',
      emoji: '😄',
      coverGradient: [Color(0xFFEA580C), Color(0xFFF59E0B)],
      isRecommended: false,
      pagesSi: [
        'එක් දිනක් රජතුමා සමඟ උදෑසන සක්මන් කරමින් සිටි අන්දරේ රජුගේ සිත සතුටු කිරීමට සුන්දර උපායක් කල්පනා කළේය. සිනහව මිනිස් සිතේ බර සැහැල්ලු කරන හොඳම ඔසුව බව ඔහු නිතර විශ්වාස කළේය.',
        'සෑම ගැටලුවක් දෙසම සිනහවකින් හා සුබවාදීව බැලීමට හැකි නම්, ජීවිතයේ කුඩා අපහසුතා පවා මිහිරි මතකයන් බවට පත්වන බව මෙම ජනකතා අපට මතක් කර දෙයි.',
      ],
      pagesEn: [
        'Once during a quiet palace garden walk, the royal court jester Andare crafted a cheerful puzzle that turned solemn silence into warm laughter.',
        'These classic folk tales remind us that gentle humor brightens every room and keeps the mind playful and agile.',
      ],
    ),
    _ElderBook(
      id: 'kelani_heritage',
      categorySi: 'පැරණි මතක',
      categoryEn: 'Nostalgia',
      titleSi: 'කැලණි පුරාවෘත්තය හා සැනසීම',
      titleEn: 'Heritage Reflections by the Kelani',
      authorSi: 'ලංකා ඉතිහාස සටහන්',
      authorEn: 'Island Heritage Series',
      readTimeSi: 'විනාඩි 3 කියවීම',
      readTimeEn: '3 min read',
      summarySi:
          'පැරණි සිතුවම්, නදී තීරය සහ ශාන්ත පරිසරය පිළිබඳ හදවතට සමීප සටහන් පෙළක්.',
      summaryEn:
          'Timeless stories of ancient temple murals, serene river breezes, and cultural heritage.',
      emoji: '🏛️',
      coverGradient: [Color(0xFF4F46E5), Color(0xFF7C3AED)],
      isRecommended: false,
      pagesSi: [
        'සන්ධ්‍යා සුළඟ හමා යන කැලණි නදී තීරයේ සිට බලන විට පුරාණ විහාර මන්දිරය ගෙන එන්නේ සිත නිවන ශාන්ත දසුනකි. සියවස් ගණනාවක් පුරා පැවත එන සිතුවම් අපේ උරුමයේ අභිමානය කියාපායි.',
        'පැරණි සිදුවීම් හා ශාන්ත කලා නිර්මාණ සිහිපත් කිරීම මනසට ගැඹුරු සැනසීමක් සහ සන්සුන් භාවයක් ගෙනදෙයි.',
      ],
      pagesEn: [
        'Along the quiet banks of the Kelani River at dusk, ancient murals and peaceful courtyards reflect centuries of serenity and artistry.',
        'Remembering shared cultural traditions brings comfort, pride, and peaceful continuity.',
      ],
    ),
    _ElderBook(
      id: 'siripa_pilgrimage',
      categorySi: 'සොබාදහම',
      categoryEn: 'Nature & Calm',
      titleSi: 'සිරිපා කඳුකරයේ හිමිදිරිය',
      titleEn: 'Dawn Above the Misty Peaks',
      authorSi: 'සංචාරක මතක පොත',
      authorEn: 'Mountain Dawn Chronicles',
      readTimeSi: 'විනාඩි 2 කියවීම',
      readTimeEn: '2 min read',
      summarySi:
          'මීදුමෙන් වැසුණු කඳු මුදුන්, හිමිදිරි හිරු උදාව සහ සමනල අඩවියේ සුන්දරත්වය.',
      summaryEn:
          'Cozy memories of cool misty hills, golden sunrise rays, and peaceful highland forests.',
      emoji: '🌄',
      coverGradient: [Color(0xFF0F766E), Color(0xFF10B981)],
      isRecommended: false,
      pagesSi: [
        'මීදුම් වළාකුළු අතරින් මතුවන හිමිදිරි හිරු රැස් කඳුකරය රන්වන් පැහැයෙන් බබළවයි. සීතල සුළඟ මැද උණුසුම් ඉඟුරු තේ කෝප්පයක රසය කිසිදා අමතක නොවන මතකයකි.',
        'පිරිසක් සමඟ කරුණාවෙන් හා සුහදව බෙදාගත් ඒ සුන්දර අත්දැකීම් අදත් සිතට සතුට ගෙන එයි.',
      ],
      pagesEn: [
        'Golden morning light breaks softly across cool mist-draped ridges while warm spiced tea warms chilled hands.',
        'Shared journeys filled with patience and kindness remain uplifting memories for a lifetime.',
      ],
    ),
    _ElderBook(
      id: 'kindness_letters',
      categorySi: 'සුවබර දිවිය',
      categoryEn: 'Senior Wellness',
      titleSi: 'කෘතඥතා හා සුබ පැතුම් සටහන්',
      titleEn: 'Letters of Gratitude & Peace',
      authorSi: 'හදවතේ සටහන්',
      authorEn: 'Mindful Reflections',
      readTimeSi: 'විනාඩි 2 කියවීම',
      readTimeEn: '2 min read',
      summarySi:
          'දිනපතා සිතට සතුට දැනෙන සුළු සිදුවීම් සිහිපත් කරමින් මනස සැහැල්ලු කරන ආකාරය.',
      summaryEn:
          'Discover how appreciating small everyday blessings nurtures deep inner contentment.',
      emoji: '✉️',
      coverGradient: [Color(0xFFBE185D), Color(0xFFF43F5E)],
      isRecommended: false,
      pagesSi: [
        'සෑම සවසකම ඔබට සතුට ගෙන දුන් කරුණු තුනක් සිහිපත් කරන්න — රසවත් ආහාරයක්, සුහද සිනහවක්, හෝ සුවබර විවේකයක් විය හැකිය.',
        'කෘතඥතාවය පුරුදු කළ සිත කිසිදා තනිකමක් නොදැනෙන අතර සෑම දිනකම අලුත් බලාපොරොත්තුවක් සොයා ගනී.',
      ],
      pagesEn: [
        'Each evening, recall three simple blessings from your day — a comforting meal, a warm conversation, or a peaceful breeze.',
        'A grateful heart turns ordinary moments into lasting joy.',
      ],
    ),
  ];

  static const List<_NewspaperArticle> _newspaperArticles = [
    _NewspaperArticle(
      id: 'positive_community',
      sectionSi: 'රටේ යහපත් පුවත්',
      sectionEn: 'POSITIVE COMMUNITY',
      headlineSi: 'වැඩිහිටි ප්‍රජා උද්‍යාන හා සුහද හමු ව්‍යාප්ත වෙයි',
      headlineEn: 'Senior Garden Clubs & Morning Tea Gatherings Flourish',
      bodySi:
          'ප්‍රදේශ කිහිපයකම වැඩිහිටි සුහද සමාජ මගින් උදෑසන මල් වගා හා කතාබහ වැඩසටහන් සාර්ථකව පවත්වා ඇත. එමගින් මානසික සතුට හා මිත්‍රශීලී බව ඉහළ ගොස් ඇති බව වාර්තා වේ.',
      bodyEn:
          'Neighborhood senior clubs report wonderful smiles and stronger friendships thanks to morning garden walks and storytelling tea circles.',
      icon: LucideIcons.sprout,
      accent: Color(0xFF059669),
      bgTint: Color(0xFFECFDF5),
    ),
    _NewspaperArticle(
      id: 'health_column',
      sectionSi: 'සෞඛ්‍ය හා පෝෂණ තීරුව',
      sectionEn: 'HEALTH & NUTRITION',
      headlineSi: 'උදෑසන කොළ කැඳ සහ සමබර ජල පානයේ ගුණ',
      headlineEn: 'Herbal Porridge & Steady Hydration Boost Morning Energy',
      bodySi:
          'කරපිංචා, හාතාවාරිය හෝ ගොටුකොළ කැඳ කෝප්පයක් උදෑසන ආහාරයට එක් කරගැනීම ප්‍රතිශක්තිය හා ජීර්ණ සුවය සඳහා ඉතා හිතකර බව පෝෂණවේදීන් පෙන්වා දෙයි.',
      bodyEn:
          'Nutritionists highlight that traditional leafy herbal porridge and regular glasses of water support steady digestion and alertness.',
      icon: LucideIcons.heartPulse,
      accent: Color(0xFF0284C7),
      bgTint: Color(0xFFF0F9FF),
    ),
    _NewspaperArticle(
      id: 'nature_weather',
      sectionSi: 'කාලගුණය හා පරිසරය',
      sectionEn: 'NATURE WATCH',
      headlineSi: 'සෞම්‍ය හිරු එළිය හා ප්‍රසන්න සුළං ප්‍රවාහයක්',
      headlineEn: 'Mild Morning Sunshine & Gentle Breezes Expected',
      bodySi:
          'අද දිනය පුරා ප්‍රසන්න උදෑසන කාලගුණයක් පවතින අතර උදේ වරුවේ මද වේලාවක් එළිමහනේ සිටීම විටමින් D ලබා ගැනීමට ඉතා සුදුසු බව සඳහන් වේ.',
      bodyEn:
          'Calm morning sunshine makes today ideal for a few peaceful minutes near a window or garden bench.',
      icon: LucideIcons.sun,
      accent: Color(0xFFD97706),
      bgTint: Color(0xFFFFFBEB),
    ),
  ];

  @override
  void initState() {
    super.initState();
    _loadBookmarks();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final isSinhala = ref.read(languageProvider).isSinhala;
      _speak(
        isSinhala
            ? 'සිත සනසන කියවීම් මැදිරියට සාදරයෙන් පිළිගන්නවා. ඔබට කැමති පොතක් හෝ අද දවසේ පත්තරේ තෝරාගෙන කියවන්න.'
            : 'Welcome to the reading lounge. Choose a suggested book or read today\'s morning newspaper.',
        isSinhala: isSinhala,
      );
    });
  }

  @override
  void dispose() {
    _discoverSearchController?.dispose();
    TtsService.instance.stop();
    super.dispose();
  }

  List<_ElderBook> get _allAvailableBooks => [
        ..._safeDiscoveredBooks,
        ..._libraryBooks,
      ];

  Future<void> _loadBookmarks() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList('carevora_bookmarked_books') ?? [];
      final completed = prefs.getStringList('carevora_completed_books') ?? [];
      final discoveredJson = prefs.getString('carevora_discovered_books_v1');
      final loadedDiscovered = <_ElderBook>[];
      if (discoveredJson != null && discoveredJson.isNotEmpty) {
        final list = jsonDecode(discoveredJson) as List<dynamic>;
        for (final item in list) {
          if (item is Map<String, dynamic>) {
            loadedDiscovered.add(_bookFromJson(item));
          }
        }
      }
      if (mounted) {
        setState(() {
          _bookmarkedIds = saved.toSet();
          _completedBookIds = completed.toSet();
          _discoveredBooks = loadedDiscovered;
        });
      }
    } catch (_) {}
  }

  Map<String, dynamic> _bookToJson(_ElderBook book) => {
        'id': book.id,
        'categorySi': book.categorySi,
        'categoryEn': book.categoryEn,
        'titleSi': book.titleSi,
        'titleEn': book.titleEn,
        'authorSi': book.authorSi,
        'authorEn': book.authorEn,
        'readTimeSi': book.readTimeSi,
        'readTimeEn': book.readTimeEn,
        'summarySi': book.summarySi,
        'summaryEn': book.summaryEn,
        'emoji': book.emoji,
        'pagesSi': book.pagesSi,
        'pagesEn': book.pagesEn,
      };

  _ElderBook _bookFromJson(Map<String, dynamic> m) => _ElderBook(
        id: (m['id'] ?? '').toString(),
        categorySi: (m['categorySi'] ?? 'නව පොත').toString(),
        categoryEn: (m['categoryEn'] ?? 'Fresh Read').toString(),
        titleSi: (m['titleSi'] ?? '').toString(),
        titleEn: (m['titleEn'] ?? '').toString(),
        authorSi: (m['authorSi'] ?? 'විශ්ව දැනුම් එකතුව').toString(),
        authorEn: (m['authorEn'] ?? 'Online Library').toString(),
        readTimeSi: (m['readTimeSi'] ?? 'විනාඩි 3 කියවීම').toString(),
        readTimeEn: (m['readTimeEn'] ?? '3 min read').toString(),
        summarySi: (m['summarySi'] ?? '').toString(),
        summaryEn: (m['summaryEn'] ?? '').toString(),
        emoji: (m['emoji'] ?? '📘').toString(),
        coverGradient: const [Color(0xFF6D28D9), Color(0xFF0D9488)],
        isRecommended: false,
        pagesSi: (m['pagesSi'] as List<dynamic>? ?? [])
            .map((e) => e.toString())
            .toList(),
        pagesEn: (m['pagesEn'] as List<dynamic>? ?? [])
            .map((e) => e.toString())
            .toList(),
      );

  Future<void> _saveDiscoveredBooks() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(
        _safeDiscoveredBooks.take(12).map(_bookToJson).toList(),
      );
      await prefs.setString('carevora_discovered_books_v1', encoded);
    } catch (_) {}
  }

  Future<void> _markBookCompleted(String id) async {
    final current = _safeCompletedIds;
    if (current.contains(id)) return;
    final updated = {...current, id};
    setState(() => _completedBookIds = updated);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        'carevora_completed_books',
        updated.toList(),
      );
    } catch (_) {}
  }

  List<String> _splitTextIntoPages(String rawText) {
    final clean = rawText
        .replaceAll(RegExp(r'\s+\n'), '\n')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
    if (clean.isEmpty) return [''];
    if (clean.length <= 540) return [clean];

    final pages = <String>[];
    final paragraphs = clean.split(RegExp(r'\n+'));
    final buffer = StringBuffer();
    for (final para in paragraphs) {
      final p = para.trim();
      if (p.isEmpty) continue;
      if (buffer.isNotEmpty && buffer.length + p.length > 540) {
        pages.add(buffer.toString().trim());
        buffer.clear();
      }
      if (buffer.isNotEmpty) buffer.write('\n\n');
      buffer.write(p);
    }
    if (buffer.isNotEmpty) {
      pages.add(buffer.toString().trim());
    }
    return pages.isEmpty ? [clean] : pages;
  }

  Future<void> _fetchFreshBooks({
    required String query,
    required bool isSinhala,
    bool isSurprise = false,
  }) async {
    if (_safeLoadingBooks) return;
    setState(() {
      _isLoadingFreshBooks = true;
      _discoverStatusNote = null;
    });

    final added = <_ElderBook>[];
    final langCode = isSinhala ? 'si' : 'en';
    final existingIds = _allAvailableBooks.map((b) => b.id).toSet();

    try {
      if (isSurprise) {
        for (int i = 0; i < 3; i++) {
          final uri = Uri.parse(
            'https://$langCode.wikipedia.org/api/rest_v1/page/random/summary',
          );
          final res = await http.get(uri).timeout(const Duration(seconds: 8));
          if (res.statusCode == 200) {
            final data = jsonDecode(res.body) as Map<String, dynamic>;
            final title = (data['title'] ?? '').toString().trim();
            final extract = (data['extract'] ?? '').toString().trim();
            final id = 'wiki_${langCode}_${data['pageid'] ?? title.hashCode}';
            if (title.isNotEmpty &&
                extract.length > 80 &&
                !existingIds.contains(id)) {
              existingIds.add(id);
              final pages = _splitTextIntoPages(extract);
              added.add(
                _ElderBook(
                  id: id,
                  categorySi: 'නව දැනුම',
                  categoryEn: 'Fresh Discovery',
                  titleSi: title,
                  titleEn: title,
                  authorSi: 'විකිපීඩියා දැනුම් එකතුව',
                  authorEn: 'Wikipedia Library',
                  readTimeSi: 'විනාඩි ${pages.length + 1} කියවීම',
                  readTimeEn: '${pages.length + 1} min read',
                  summarySi: extract.length > 140
                      ? '${extract.substring(0, 140)}...'
                      : extract,
                  summaryEn: extract.length > 140
                      ? '${extract.substring(0, 140)}...'
                      : extract,
                  emoji: '✨',
                  coverGradient: const [Color(0xFF4F46E5), Color(0xFF0D9488)],
                  isRecommended: false,
                  pagesSi: pages,
                  pagesEn: pages,
                ),
              );
            }
          }
        }
      } else {
        final searchUri = Uri.parse(
          'https://$langCode.wikipedia.org/w/api.php'
          '?action=query&generator=search&gsrsearch=${Uri.encodeQueryComponent(query)}'
          '&gsrlimit=4&prop=extracts&exintro=0&explaintext=1&exchars=1600'
          '&format=json&origin=*',
        );
        final res =
            await http.get(searchUri).timeout(const Duration(seconds: 10));
        if (res.statusCode == 200) {
          final jsonMap = jsonDecode(res.body) as Map<String, dynamic>;
          final pagesMap =
              (jsonMap['query'] as Map<String, dynamic>?)?['pages']
                  as Map<String, dynamic>?;
          if (pagesMap != null) {
            for (final entry in pagesMap.values) {
              final page = entry as Map<String, dynamic>;
              final title = (page['title'] ?? '').toString().trim();
              final extract = (page['extract'] ?? '').toString().trim();
              final id = 'wiki_${langCode}_${page['pageid'] ?? title.hashCode}';
              if (title.isNotEmpty &&
                  extract.length > 80 &&
                  !existingIds.contains(id)) {
                existingIds.add(id);
                final splitPages = _splitTextIntoPages(extract);
                added.add(
                  _ElderBook(
                    id: id,
                    categorySi: 'නව දැනුම',
                    categoryEn: 'Fresh Discovery',
                    titleSi: title,
                    titleEn: title,
                    authorSi: 'විකිපීඩියා දැනුම් එකතුව',
                    authorEn: 'Wikipedia Library',
                    readTimeSi: 'විනාඩි ${splitPages.length + 1} කියවීම',
                    readTimeEn: '${splitPages.length + 1} min read',
                    summarySi: extract.length > 140
                        ? '${extract.substring(0, 140)}...'
                        : extract,
                    summaryEn: extract.length > 140
                        ? '${extract.substring(0, 140)}...'
                        : extract,
                    emoji: '📘',
                    coverGradient: const [
                      Color(0xFF6D28D9),
                      Color(0xFF0284C7),
                    ],
                    isRecommended: false,
                    pagesSi: splitPages,
                    pagesEn: splitPages,
                  ),
                );
              }
            }
          }
        }
      }
    } catch (_) {}

    if (mounted) {
      setState(() {
        _isLoadingFreshBooks = false;
        if (added.isNotEmpty) {
          _discoveredBooks = [...added, ..._safeDiscoveredBooks];
          _selectedCategoryKey = 'all';
          _discoverStatusNote = isSinhala
              ? '✨ අලුත් පොත්/ලිපි ${added.length} ක් සාර්ථකව එකතු කළා!'
              : '✨ Added ${added.length} fresh books to your shelf!';
        } else {
          _discoverStatusNote = isSinhala
              ? 'දැනට අන්තර්ජාලයෙන් අලුත් ලිපි ලැබුණේ නැත — පහළ තිබෙන නවතම පොත් කියවන්න.'
              : 'Offline or no new matches found — browse our built-in library below.';
        }
      });
      if (added.isNotEmpty) {
        _saveDiscoveredBooks();
        _speak(
          isSinhala
              ? 'ඔබ වෙනුවෙන් අලුත් පොත් ${added.length} ක් එකතු කළා.'
              : 'Added ${added.length} fresh books to read.',
          isSinhala: isSinhala,
        );
      }
    }
  }

  Future<void> _fetchLiveNewspaperStories(bool isSinhala) async {
    if (_safeLoadingNews) return;
    setState(() => _isLoadingFreshNews = true);

    final fetched = <_NewspaperArticle>[];
    try {
      final now = DateTime.now().toUtc();
      final y = now.year.toString().padLeft(4, '0');
      final m = now.month.toString().padLeft(2, '0');
      final d = now.day.toString().padLeft(2, '0');
      final uri = Uri.parse(
        'https://en.wikipedia.org/api/rest_v1/feed/featured/$y/$m/$d',
      );
      final res = await http.get(uri).timeout(const Duration(seconds: 9));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final tfa = data['tfa'] as Map<String, dynamic>?;
        if (tfa != null) {
          final title = (tfa['normalizedtitle'] ?? tfa['title'] ?? '')
              .toString()
              .trim();
          final extract = (tfa['extract'] ?? '').toString().trim();
          if (title.isNotEmpty && extract.isNotEmpty) {
            fetched.add(
              _NewspaperArticle(
                id: 'live_tfa',
                sectionSi: 'ලෝක විශේෂාංගය (අද)',
                sectionEn: 'FEATURED TODAY',
                headlineSi: title,
                headlineEn: title,
                bodySi: extract,
                bodyEn: extract,
                icon: LucideIcons.globe,
                accent: const Color(0xFF7C3AED),
                bgTint: const Color(0xFFFAF5FF),
              ),
            );
          }
        }
        final onThisDay = data['onthisday'] as List<dynamic>?;
        if (onThisDay != null && onThisDay.isNotEmpty) {
          final firstEvent = onThisDay.first as Map<String, dynamic>;
          final year = (firstEvent['year'] ?? '').toString();
          final eventText = (firstEvent['text'] ?? '').toString().trim();
          if (eventText.isNotEmpty) {
            fetched.add(
              _NewspaperArticle(
                id: 'live_onthisday',
                sectionSi: 'ඉතිහාසයේ අද දවස',
                sectionEn: 'ON THIS DAY IN HISTORY',
                headlineSi: year.isNotEmpty
                    ? '$year වසරේ අද වැනි දිනක'
                    : 'Today in History',
                headlineEn:
                    year.isNotEmpty ? 'In $year On This Day' : 'On This Day',
                bodySi: eventText,
                bodyEn: eventText,
                icon: LucideIcons.landmark,
                accent: const Color(0xFF0D9488),
                bgTint: const Color(0xFFF0FDFA),
              ),
            );
          }
        }
      }
    } catch (_) {}

    if (mounted) {
      setState(() {
        _isLoadingFreshNews = false;
        if (fetched.isNotEmpty) {
          _liveNewsArticles = fetched;
        }
      });
      if (fetched.isNotEmpty) {
        _speak(
          isSinhala
              ? 'අද දවසේ නවතම විශේෂාංග පුවත් එකතු කළා.'
              : 'Today\'s live featured stories updated.',
          isSinhala: isSinhala,
        );
      }
    }
  }

  Future<void> _toggleBookmark(String id) async {
    setState(() {
      if (_bookmarkedIds.contains(id)) {
        _bookmarkedIds.remove(id);
      } else {
        _bookmarkedIds.add(id);
      }
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        'carevora_bookmarked_books',
        _bookmarkedIds.toList(),
      );
    } catch (_) {}
  }

  Future<void> _speak(String text, {bool? isSinhala, String? articleId}) async {
    final si = isSinhala ?? ref.read(languageProvider).isSinhala;
    if (mounted) {
      setState(() {
        _isSpeaking = true;
        _readingArticleId = articleId;
      });
    }
    await TtsService.instance.speak(text, isSinhala: si);
    if (mounted) {
      setState(() {
        _isSpeaking = false;
        _readingArticleId = null;
      });
    }
  }

  void _stopVoice() {
    TtsService.instance.stop();
    if (mounted) {
      setState(() {
        _isSpeaking = false;
        _readingArticleId = null;
      });
    }
  }

  String _formatTodayDate(bool isSinhala) {
    final now = DateTime.now();
    if (isSinhala) {
      const months = [
        'ජනවාරි',
        'පෙබරවාරි',
        'මාර්තු',
        'අප්‍රේල්',
        'මැයි',
        'ජූනි',
        'ජූලි',
        'අගෝස්තු',
        'සැප්තැම්බර්',
        'ඔක්තෝබර්',
        'නොවැම්බර්',
        'දෙසැම්බර්',
      ];
      return '${now.year} ${months[now.month - 1]} ${now.day}';
    }
    const monthsEn = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return '${monthsEn[now.month - 1]} ${now.day}, ${now.year}';
  }

  @override
  Widget build(BuildContext context) {
    final isSinhala = ref.watch(languageProvider).isSinhala;

    return Scaffold(
      backgroundColor: AppColors.page,
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1160),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildHeroHeader(context, isSinhala),
                const SizedBox(height: 18),
                if (_openBook != null)
                  _buildBookReaderView(_openBook!, isSinhala)
                else ...[
                  _buildModeSwitcher(isSinhala),
                  const SizedBox(height: 20),
                  if (_activeTab == _ReadingLoungeTab.books)
                    _buildBooksLibraryView(isSinhala)
                  else
                    _buildNewspaperView(isSinhala),
                ],
                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // =========================================================================
  // HERO HEADER
  // =========================================================================
  Widget _buildHeroHeader(BuildContext context, bool isSinhala) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF2E1065),
            Color(0xFF5B21B6),
            Color(0xFF7C3AED),
            Color(0xFF0F766E),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF4C1D95).withValues(alpha: 0.24),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 16,
        runSpacing: 14,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Material(
                color: Colors.white.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  onTap: () {
                    _stopVoice();
                    if (_openBook != null) {
                      setState(() => _openBook = null);
                    } else {
                      context.go('/dashboard/elder-home');
                    }
                  },
                  borderRadius: BorderRadius.circular(14),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          LucideIcons.arrowLeft,
                          color: Colors.white,
                          size: 18,
                        ),
                        const SizedBox(width: 7),
                        Text(
                          _openBook != null
                              ? (isSinhala ? 'පොත් වෙත' : 'Library')
                              : (isSinhala ? 'මුල් පිටුවට' : 'Home'),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isSinhala
                        ? '📖 සිත සනසන කියවීම් මැදිරිය'
                        : '📖 Calm Reading & Morning Paper',
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    isSinhala
                        ? 'ඔබට ගැළපෙන සුන්දර පොත් කියවන්න — නැතිනම් අද දවසේ පත්තරේ බලන්න'
                        : 'Pick a curated story book or browse today\'s uplifting newspaper',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                      color: Colors.white.withValues(alpha: 0.90),
                    ),
                  ),
                ],
              ),
            ],
          ),

          // Font size + Voice stop controls
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.30),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _fontSizeChip('A-', 16.0),
                    _fontSizeChip('A', 18.0),
                    _fontSizeChip('A+', 22.0),
                  ],
                ),
              ),
              if (_isSpeaking) ...[
                const SizedBox(width: 10),
                ElevatedButton.icon(
                  onPressed: _stopVoice,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFEF4444),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                  icon: const Icon(LucideIcons.volumeX, size: 16),
                  label: Text(
                    isSinhala ? 'නවතන්න' : 'Stop',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _fontSizeChip(String label, double size) {
    final active = _readerFontSize == size;
    return InkWell(
      onTap: () => setState(() => _readerFontSize = size),
      borderRadius: BorderRadius.circular(99),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: active ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(99),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
            color: active ? AppColors.primaryDeep : Colors.white,
          ),
        ),
      ),
    );
  }

  // =========================================================================
  // MODE SWITCHER: BOOKS LIBRARY VS TODAY'S NEWSPAPER
  // =========================================================================
  Widget _buildModeSwitcher(bool isSinhala) {
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border, width: 1.4),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.06),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: _buildModeTabButton(
              selected: _activeTab == _ReadingLoungeTab.books,
              icon: LucideIcons.bookOpen,
              label: isSinhala
                  ? '📚 යෝජිත පොත් හා කතා'
                  : '📚 Suggested Books & Stories',
              onTap: () {
                _stopVoice();
                setState(() => _activeTab = _ReadingLoungeTab.books);
              },
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _buildModeTabButton(
              selected: _activeTab == _ReadingLoungeTab.newspaper,
              icon: LucideIcons.newspaper,
              label: isSinhala
                  ? '📰 දවසේ පත්තරේ (Daily Paper)'
                  : "📰 Today's Morning Newspaper",
              onTap: () {
                _stopVoice();
                setState(() => _activeTab = _ReadingLoungeTab.newspaper);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModeTabButton({
    required bool selected,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(15),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        decoration: BoxDecoration(
          gradient: selected ? AppColors.primaryGradient : null,
          color: selected ? null : Colors.transparent,
          borderRadius: BorderRadius.circular(15),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 18,
              color: selected ? Colors.white : AppColors.body,
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: selected ? Colors.white : AppColors.navy,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // =========================================================================
  // TAB 1: SUGGESTED BOOKS + FILTERED LIBRARY GRID
  // =========================================================================
  Widget _buildBooksLibraryView(bool isSinhala) {
    final allBooks = _allAvailableBooks;
    final completedIds = _safeCompletedIds;
    final unreadBooks =
        allBooks.where((b) => !completedIds.contains(b.id)).toList();
    final recommended = (unreadBooks.isNotEmpty ? unreadBooks : allBooks)
        .take(3)
        .toList(growable: false);

    final categories = <String, String>{
      'all': isSinhala
          ? 'සියලුම පොත් (${allBooks.length})'
          : 'All Books (${allBooks.length})',
      'unread': isSinhala
          ? 'තවම නොකියවූ (${unreadBooks.length})'
          : 'Unread (${unreadBooks.length})',
      'wisdom': isSinhala ? 'ආදර්ශවත් කතා' : 'Wisdom Tales',
      'nature': isSinhala ? 'සොබාදහම' : 'Nature & Calm',
      'wellness': isSinhala ? 'සුවබර දිවිය' : 'Senior Wellness',
      'nostalgia': isSinhala ? 'පැරණි මතක' : 'Nostalgia',
      'saved': isSinhala
          ? 'සුරැකි පොත් (${_bookmarkedIds.length})'
          : 'Saved (${_bookmarkedIds.length})',
    };

    final filtered = allBooks.where((book) {
      if (_selectedCategoryKey == 'all') return true;
      if (_selectedCategoryKey == 'unread') {
        return !completedIds.contains(book.id);
      }
      if (_selectedCategoryKey == 'saved') {
        return _bookmarkedIds.contains(book.id);
      }
      if (_selectedCategoryKey == 'wisdom') {
        return book.categoryEn == 'Wisdom Tales';
      }
      if (_selectedCategoryKey == 'nature') {
        return book.categoryEn == 'Nature & Calm';
      }
      if (_selectedCategoryKey == 'wellness') {
        return book.categoryEn == 'Senior Wellness';
      }
      if (_selectedCategoryKey == 'nostalgia') {
        return book.categoryEn == 'Nostalgia';
      }
      return true;
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Recommended Banner Strip (Automatically prioritizes unread books!)
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFFFAF5FF), Color(0xFFF0FDF4)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppColors.lilac, width: 1.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: AppColors.primarySoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      LucideIcons.sparkles,
                      color: AppColors.primary,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isSinhala
                              ? (unreadBooks.isEmpty
                                  ? '🎉 ඔබ සියලුම පොත් කියවා අවසන්! පහළින් අලුත් පොත් ගෙන්වන්න'
                                  : '✨ අද ඔබට විශේෂයෙන් යෝජිත නව පොත්')
                              : (unreadBooks.isEmpty
                                  ? '🎉 All current books read! Discover fresh reads below'
                                  : '✨ Suggested Unread Books for You'),
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: AppColors.navy,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isSinhala
                              ? 'පොතක් කියවා අවසන් වූ විට ඊළඟ නොකියවූ පොත් ස්වයංක්‍රීයව මෙතැනට යෝජනා වේ'
                              : 'Automatically rotates to new unread books as you finish reading',
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.body,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth >= 860) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: recommended
                          .map(
                            (b) => Expanded(
                              child: Padding(
                                padding: EdgeInsets.only(
                                  right: b == recommended.last ? 0 : 14,
                                ),
                                child: _buildFeaturedBookTile(b, isSinhala),
                              ),
                            ),
                          )
                          .toList(),
                    );
                  }
                  return Column(
                    children: recommended
                        .map(
                          (b) => Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _buildFeaturedBookTile(b, isSinhala),
                          ),
                        )
                        .toList(),
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // 1B. Live Unlimited Discovery Card (Fetch fresh Sinhala / English reads online!)
        _buildDiscoverFreshBooksCard(isSinhala),
        const SizedBox(height: 18),

        // 2. Filter Pills
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: categories.entries.map((entry) {
            final selected = _selectedCategoryKey == entry.key;
            return InkWell(
              onTap: () => setState(() => _selectedCategoryKey = entry.key),
              borderRadius: BorderRadius.circular(99),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding:
                    const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
                decoration: BoxDecoration(
                  color: selected ? AppColors.primary : Colors.white,
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(
                    color: selected ? AppColors.primary : AppColors.border,
                    width: 1.4,
                  ),
                ),
                child: Text(
                  entry.value,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : AppColors.navy,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 18),

        // 3. Full Book Collection Grid
        if (filtered.isEmpty)
          Container(
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: AppColors.border),
            ),
            alignment: Alignment.center,
            child: Text(
              isSinhala
                  ? 'තවම පොත් කිසිවක් සුරැකි ලැයිස්තුවට එකතු කර නැත. කැමති පොතක ❤️ සලකුණ ඔබන්න.'
                  : 'No saved books yet. Tap the heart icon on any book you enjoy.',
              style: const TextStyle(fontSize: 15, color: AppColors.body),
            ),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 940
                  ? 3
                  : (constraints.maxWidth >= 600 ? 2 : 1);
              const spacing = 16.0;
              final tileWidth =
                  (constraints.maxWidth - spacing * (cols - 1)) / cols;
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: filtered
                    .map(
                      (book) => SizedBox(
                        width: tileWidth,
                        child: _buildLibraryBookCard(book, isSinhala),
                      ),
                    )
                    .toList(),
              );
            },
          ),
      ],
    );
  }

  Widget _buildDiscoverFreshBooksCard(bool isSinhala) {
    final quickTopics = isSinhala
        ? [
            ('සිංහල සාහිත්‍යය', '📚 සාහිත්‍යය'),
            ('බෞද්ධ කතා', '🪷 බෞද්ධ කතා'),
            ('ශ්‍රී ලංකාවේ ඉතිහාසය', '🏛️ ලංකා ඉතිහාසය'),
            ('සොබාදහම', '🌿 සොබාදහම'),
          ]
        : [
            ('Classic Literature', '📚 Classics'),
            ('Nature & Gardening', '🌿 Nature'),
            ('Sri Lanka Heritage', '🏛️ Heritage'),
            ('Short Stories', '📖 Stories'),
          ];

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.border, width: 1.4),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0D9488).withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFCCFBF1),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: const Icon(
                      LucideIcons.globe,
                      size: 19,
                      color: Color(0xFF0F766E),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isSinhala
                            ? 'පොත් කියවා අවසන්ද? අලුත් පොත් හා කතා ගෙන්වන්න!'
                            : 'Finished reading? Discover fresh stories anytime!',
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.navy,
                        ),
                      ),
                      Text(
                        isSinhala
                            ? 'ඔබ කැමති මාතෘකාවක් තෝරන්න හෝ type කර අලුත් පොත් එකතු කරගන්න'
                            : 'Tap any topic or search below to load unlimited new reads',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              ElevatedButton.icon(
                onPressed: _safeLoadingBooks
                    ? null
                    : () => _fetchFreshBooks(
                          query: '',
                          isSinhala: isSinhala,
                          isSurprise: true,
                        ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0F766E),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 11,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                icon: _safeLoadingBooks
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(LucideIcons.shuffle, size: 16),
                label: Text(
                  isSinhala
                      ? '🎲 අලුත් පොත් ගෙන්වන්න'
                      : '🎲 Discover New Books',
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _safeSearchController,
                  decoration: InputDecoration(
                    hintText: isSinhala
                        ? 'මාතෘකාවක් ලියන්න (උදා: සීගිරිය, මල්, ගැමි කතා)...'
                        : 'Type a topic (e.g. Sigiriya, Flowers, Poetry)...',
                    prefixIcon: const Icon(LucideIcons.search, size: 18),
                    filled: true,
                    fillColor: AppColors.page,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                  ),
                  onSubmitted: (val) {
                    if (val.trim().isNotEmpty) {
                      _fetchFreshBooks(
                        query: val.trim(),
                        isSinhala: isSinhala,
                      );
                    }
                  },
                ),
              ),
              const SizedBox(width: 10),
              ElevatedButton(
                onPressed: _safeLoadingBooks
                    ? null
                    : () {
                        final q = _safeSearchController.text.trim();
                        _fetchFreshBooks(
                          query: q.isEmpty
                              ? (isSinhala ? 'සිංහල කතා' : 'Story')
                              : q,
                          isSinhala: isSinhala,
                        );
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 14,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(
                  isSinhala ? 'සොයන්න' : 'Search',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: quickTopics.map((topic) {
              return ActionChip(
                backgroundColor: AppColors.lavenderBg,
                side: const BorderSide(color: AppColors.lilac),
                label: Text(
                  topic.$2,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primaryDeep,
                  ),
                ),
                onPressed: _safeLoadingBooks
                    ? null
                    : () => _fetchFreshBooks(
                          query: topic.$1,
                          isSinhala: isSinhala,
                        ),
              );
            }).toList(),
          ),
          if (_discoverStatusNote != null) ...[
            const SizedBox(height: 10),
            Text(
              _discoverStatusNote!,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: Color(0xFF0F766E),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFeaturedBookTile(_ElderBook book, bool isSinhala) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: book.coverGradient.first.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _openBookForReading(book, isSinhala),
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 58,
                  height: 74,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: book.coverGradient,
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: Text(book.emoji, style: const TextStyle(fontSize: 28)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isSinhala ? book.categorySi : book.categoryEn,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: book.coverGradient.first,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        isSinhala ? book.titleSi : book.titleEn,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.navy,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 5),
                      Text(
                        isSinhala ? 'කියවන්න →' : 'Read now →',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLibraryBookCard(_ElderBook book, bool isSinhala) {
    final isSaved = _bookmarkedIds.contains(book.id);
    final isCompleted = _safeCompletedIds.contains(book.id);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.border, width: 1.4),
        boxShadow: [
          BoxShadow(
            color: book.coverGradient.first.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Book Spine/Cover Header
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: book.coverGradient,
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(21)),
            ),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.20),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  alignment: Alignment.center,
                  child: Text(book.emoji, style: const TextStyle(fontSize: 28)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isSinhala ? book.categorySi : book.categoryEn,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white.withValues(alpha: 0.90),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        isSinhala ? book.titleSi : book.titleEn,
                        style: const TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => _toggleBookmark(book.id),
                  icon: Icon(
                    isSaved ? Icons.favorite : Icons.favorite_border,
                    color: isSaved ? const Color(0xFFFECDD3) : Colors.white,
                  ),
                  tooltip: isSinhala ? 'සුරකින්න' : 'Save book',
                ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      LucideIcons.clock,
                      size: 13,
                      color: AppColors.muted,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      isSinhala ? book.readTimeSi : book.readTimeEn,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.muted,
                      ),
                    ),
                    const Spacer(),
                    if (isCompleted)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFDCFCE7),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          isSinhala ? 'කියවා අවසන් ✓' : 'Read ✓',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF15803D),
                          ),
                        ),
                      )
                    else
                      Text(
                        isSinhala ? book.authorSi : book.authorEn,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.muted,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  isSinhala ? book.summarySi : book.summaryEn,
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: AppColors.body,
                    height: 1.45,
                  ),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () => _openBookForReading(book, isSinhala),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: book.coverGradient.first,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(LucideIcons.bookOpen, size: 16),
                    label: Text(
                      isSinhala ? 'පොත කියවන්න' : 'Read Book',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _openBookForReading(_ElderBook book, bool isSinhala) {
    _stopVoice();
    setState(() {
      _openBook = book;
      _openPageIndex = 0;
    });
    final title = isSinhala ? book.titleSi : book.titleEn;
    _speak(
      isSinhala ? '$title පොත විවෘත කළා.' : 'Opened $title.',
      isSinhala: isSinhala,
    );
  }

  // =========================================================================
  // INTERACTIVE IVORY PAPER BOOK READER
  // =========================================================================
  Widget _buildBookReaderView(_ElderBook book, bool isSinhala) {
    final pages = isSinhala ? book.pagesSi : book.pagesEn;
    final currentText = pages[_openPageIndex.clamp(0, pages.length - 1)];
    final isSaved = _bookmarkedIds.contains(book.id);

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFFFFDF7), // Warm eye-comfort paper tone
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: const Color(0xFFE7DEC8), width: 1.8),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.08),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(26),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Book Reader Top Controls
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 12,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(book.emoji, style: const TextStyle(fontSize: 32)),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isSinhala ? book.titleSi : book.titleEn,
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            color: AppColors.navy,
                          ),
                        ),
                        Text(
                          isSinhala
                              ? '${book.authorSi} • පිටුව ${_openPageIndex + 1} / ${pages.length}'
                              : '${book.authorEn} • Page ${_openPageIndex + 1} of ${pages.length}',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ElevatedButton.icon(
                      onPressed: () =>
                          _speak(currentText, isSinhala: isSinhala),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 11,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                      icon: const Icon(LucideIcons.volume2, size: 17),
                      label: Text(
                        isSinhala ? 'හඬින් අසන්න' : 'Read Aloud',
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      onPressed: () => _toggleBookmark(book.id),
                      icon: Icon(
                        isSaved ? Icons.favorite : Icons.favorite_border,
                        color: isSaved
                            ? const Color(0xFFE11D48)
                            : AppColors.muted,
                        size: 26,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Divider(color: Color(0xFFE7DEC8)),
            ),

            // Story Page Body
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 240),
              child: Container(
                key: ValueKey('${book.id}_$_openPageIndex'),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                child: Text(
                  currentText,
                  style: TextStyle(
                    fontSize: _readerFontSize,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF1E293B),
                    height: 1.75,
                  ),
                ),
              ),
            ),

            const SizedBox(height: 24),

            // Page Turn Footer Controls
            Row(
              children: [
                OutlinedButton.icon(
                  onPressed: _openPageIndex > 0
                      ? () {
                          _stopVoice();
                          setState(() => _openPageIndex--);
                        }
                      : null,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(LucideIcons.arrowLeft, size: 17),
                  label: Text(
                    isSinhala ? 'පෙර පිටුව' : 'Previous',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                const Spacer(),
                if (_openPageIndex < pages.length - 1)
                  ElevatedButton.icon(
                    onPressed: () {
                      _stopVoice();
                      setState(() => _openPageIndex++);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: book.coverGradient.first,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(LucideIcons.arrowRight, size: 17),
                    label: Text(
                      isSinhala ? 'ඊළඟ පිටුව' : 'Next Page',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  )
                else
                  ElevatedButton.icon(
                    onPressed: () {
                      _stopVoice();
                      _markBookCompleted(book.id);
                      setState(() => _openBook = null);
                      _speak(
                        isSinhala
                            ? 'ඉතා විශිෂ්ටයි! ඔබ මෙම පොත කියවා අවසන් කළා. දැන් ඊළඟ නව පොත් බලන්න.'
                            : 'Wonderful! You finished reading this book. Fresh suggestions are ready.',
                        isSinhala: isSinhala,
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF16A34A),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(LucideIcons.checkCircle2, size: 17),
                    label: Text(
                      isSinhala
                          ? 'කියවීම සම්පූර්ණයි • පොත් වෙත'
                          : 'Finished • Back to Library',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // =========================================================================
  // TAB 2: TODAY'S MORNING NEWSPAPER (දවසේ පත්තරේ)
  // =========================================================================
  Widget _buildNewspaperView(bool isSinhala) {
    final dateText = _formatTodayDate(isSinhala);
    const leadHeadlineSi =
        'සතුටින් හා නිරෝගීව දවස ගත කරන වැඩිහිටියන්ගෙන් ප්‍රජාවට ආදර්ශයක්';
    const leadHeadlineEn =
        'Active Seniors Inspire Joy & Connection Across Community Care Homes';
    const leadBodySi =
        'උදෑසන සැහැල්ලු ව්‍යායාම, මිහිරි සංගීතය, සහ හිතවතුන් සමඟ කරන සුහද කතාබහ මගින් වැඩිහිටියන්ගේ මානසික සුවය ඉතා ඉහළ මට්ටමක පවතින බව නවතම සුවතා සමීක්ෂණ වලින් තහවුරු වී ඇත.\n\nදවසට මිනිත්තු කිහිපයක් පොත් කියවීම හා ප්‍රවෘත්ති බැලීම මතක ශක්තිය ප්‍රබෝධමත්ව තබා ගැනීමට මහත් පිටුවහලක් වේ.';
    const leadBodyEn =
        'Recent elder-care studies highlight that gentle morning chats, reading uplifting stories, and light music significantly boost emotional peace and daily clarity.\n\nSpending ten calm minutes reading each morning keeps memory pathways lively and bright.';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Broadsheet Masthead
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: const Color(0xFFFFFCF5),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: const Color(0xFFD6CBB5), width: 1.6),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    isSinhala ? '📅 $dateText' : '📅 $dateText',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.body,
                    ),
                  ),
                  Text(
                    isSinhala
                        ? '🌤️ ප්‍රසන්න උදෑසනක් • 27°C'
                        : '🌤️ Pleasant Morning • 27°C',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFD97706),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextButton.icon(
                onPressed: _safeLoadingNews
                    ? null
                    : () => _fetchLiveNewspaperStories(isSinhala),
                icon: _safeLoadingNews
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(LucideIcons.refreshCw, size: 15),
                label: Text(
                  isSinhala
                      ? '🔄 අද නවතම විශේෂාංග පුවත් ගෙන්වන්න'
                      : '🔄 Refresh Today\'s Live Edition',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(height: 10),
              const Divider(color: Color(0xFF1E1B4B), thickness: 2),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  isSinhala
                      ? 'සුවබර දවස • දිනපතා පුවත්පත'
                      : 'CAREVORA DAILY • MORNING GAZETTE',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w900,
                    color: AppColors.navy,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              const Divider(color: Color(0xFFD6CBB5), thickness: 1.2),
              const SizedBox(height: 12),

              // Lead Story
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: const Color(0xFFE7DEC8)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primarySoft,
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            isSinhala ? 'ප්‍රධාන පුවත' : 'LEAD STORY',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primaryDeep,
                            ),
                          ),
                        ),
                        const Spacer(),
                        TextButton.icon(
                          onPressed: () => _speak(
                            isSinhala
                                ? '$leadHeadlineSi. $leadBodySi'
                                : '$leadHeadlineEn. $leadBodyEn',
                            isSinhala: isSinhala,
                            articleId: 'lead',
                          ),
                          icon: Icon(
                            _readingArticleId == 'lead'
                                ? LucideIcons.volumeX
                                : LucideIcons.volume2,
                            size: 16,
                          ),
                          label: Text(
                            isSinhala ? 'පුවත අසන්න' : 'Listen',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      isSinhala ? leadHeadlineSi : leadHeadlineEn,
                      style: TextStyle(
                        fontSize: _readerFontSize + 3,
                        fontWeight: FontWeight.w900,
                        color: AppColors.navy,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      isSinhala ? leadBodySi : leadBodyEn,
                      style: TextStyle(
                        fontSize: _readerFontSize - 2,
                        color: const Color(0xFF334155),
                        height: 1.65,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // Newspaper Columns Grid
        LayoutBuilder(
          builder: (context, constraints) {
            final cols = constraints.maxWidth >= 900 ? 3 : 1;
            const spacing = 16.0;
            final cardWidth =
                (constraints.maxWidth - spacing * (cols - 1)) / cols;
            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: [..._safeLiveNews, ..._newspaperArticles]
                  .map(
                    (article) => SizedBox(
                      width: cardWidth,
                      child: _buildNewspaperColumnCard(article, isSinhala),
                    ),
                  )
                  .toList(),
            );
          },
        ),
        const SizedBox(height: 18),

        // Interactive Daily Mind Teaser / Proverb Box
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFFFAF5FF), Color(0xFFECFDF5)],
            ),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppColors.lilac, width: 1.5),
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  LucideIcons.lightbulb,
                  color: Color(0xFFD97706),
                  size: 24,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isSinhala
                          ? '🧩 අද දවසේ පත්තරේ තේරවිල්ල'
                          : '🧩 Morning Paper Riddle',
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.navy,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isSinhala
                          ? '“පාද නැතත් ඇවිදියි, කට නැතත් කතා කරයි — ඔබට ලෝකයේ විස්තර කියා දෙයි. මම කවුද?”'
                          : '"I have pages instead of wings, yet carry stories across the world. What am I?"',
                      style: TextStyle(
                        fontSize: _readerFontSize - 3,
                        color: AppColors.body,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (_showRiddleAnswer) ...[
                      const SizedBox(height: 6),
                      Text(
                        isSinhala
                            ? 'පිළිතුර: පුවත්පත / පොත 📖'
                            : 'Answer: A Book or Newspaper 📖',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF15803D),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              ElevatedButton(
                onPressed: () {
                  setState(() => _showRiddleAnswer = !_showRiddleAnswer);
                  if (_showRiddleAnswer) {
                    _speak(
                      isSinhala
                          ? 'නිවැරදි පිළිතුර පුවත්පත හෝ පොතයි!'
                          : 'The answer is a book or newspaper!',
                      isSinhala: isSinhala,
                    );
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  _showRiddleAnswer
                      ? (isSinhala ? 'සඟවන්න' : 'Hide')
                      : (isSinhala ? 'පිළිතුර බලන්න' : 'Show Answer'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildNewspaperColumnCard(
    _NewspaperArticle article,
    bool isSinhala,
  ) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border, width: 1.4),
        boxShadow: [
          BoxShadow(
            color: article.accent.withValues(alpha: 0.06),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: article.bgTint,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(article.icon, size: 18, color: article.accent),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isSinhala ? article.sectionSi : article.sectionEn,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: article.accent,
                  ),
                ),
              ),
              IconButton(
                onPressed: () {
                  final text = isSinhala
                      ? '${article.headlineSi}. ${article.bodySi}'
                      : '${article.headlineEn}. ${article.bodyEn}';
                  _speak(text, isSinhala: isSinhala, articleId: article.id);
                },
                icon: Icon(
                  _readingArticleId == article.id
                      ? LucideIcons.volumeX
                      : LucideIcons.volume2,
                  size: 18,
                  color: article.accent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            isSinhala ? article.headlineSi : article.headlineEn,
            style: TextStyle(
              fontSize: _readerFontSize - 1,
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            isSinhala ? article.bodySi : article.bodyEn,
            style: TextStyle(
              fontSize: _readerFontSize - 3,
              color: AppColors.body,
              height: 1.55,
            ),
          ),
        ],
      ),
    );
  }
}
