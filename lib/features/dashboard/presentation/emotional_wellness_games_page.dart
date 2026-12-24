import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/localization/app_language.dart';
import '../../../core/localization/sinhala_name_transliterator.dart';
import '../../../core/theme/app_colors.dart';
import '../../assessment/application/care_plans_service.dart';
import '../../assessment/application/social_audit_service.dart';
import '../../auth/application/auth_controller.dart';
import 'widgets/emotional_wellness/emotional_games_theme.dart';
import 'widgets/modern_emotional_wellness_games.dart';

enum EmotionalGameType {
  none,
  calmBubbles,
  moodMatch,
  lanternHarmony,
  gratitudeGarden,
  wisdomMatch,
  petFriendsJoy,
}

class _GameCatalogEntry {
  final EmotionalGameType type;
  final String id;
  final String category; // 'calm', 'culture', 'active'
  final String emoji;
  final String titleEn;
  final String titleSi;
  final String descEn;
  final String descSi;
  final String durationEn;
  final String durationSi;
  final String benefitEn;
  final String benefitSi;
  final String? badgeEn;
  final String? badgeSi;
  final Color accentColor;
  final List<Color> bannerGradient;

  const _GameCatalogEntry({
    required this.type,
    required this.id,
    required this.category,
    required this.emoji,
    required this.titleEn,
    required this.titleSi,
    required this.descEn,
    required this.descSi,
    required this.durationEn,
    required this.durationSi,
    required this.benefitEn,
    required this.benefitSi,
    this.badgeEn,
    this.badgeSi,
    required this.accentColor,
    required this.bannerGradient,
  });
}

class EmotionalWellnessGamesPage extends ConsumerStatefulWidget {
  final EmotionalGameType initialGame;

  const EmotionalWellnessGamesPage({
    super.key,
    this.initialGame = EmotionalGameType.none,
  });

  @override
  ConsumerState<EmotionalWellnessGamesPage> createState() =>
      _EmotionalWellnessGamesPageState();
}

class _EmotionalWellnessGamesPageState
    extends ConsumerState<EmotionalWellnessGamesPage> {
  late EmotionalGameType _activeGame;
  EmotionalGamesProgress _progress = const EmotionalGamesProgress();
  String _selectedCategory = 'all';
  int? _spotlightOffset;
  bool? _isActiveGameFinished;
  int? _completedLegacyMarks;
  int? _lastEarnedMarksBanner;
  String? _lastEarnedGameTitle;
  final bool _audioEnabled = true;
  final FlutterTts _tts = FlutterTts();
  Timer? _telemetryTimer;

  static const List<_GameCatalogEntry> _gamesCatalog = [
    _GameCatalogEntry(
      type: EmotionalGameType.calmBubbles,
      id: 'calm_bubbles',
      category: 'calm',
      emoji: '🫧',
      titleEn: 'Calm Joy Bubbles Pond',
      titleSi: 'සැනසුම් බුබුළු පොකුණ',
      descEn: 'Pop glowing joy & peace bubbles floating across a soothing night sky while following a gentle breathing lotus.',
      descSi: 'සන්සුන් හුස්ම රිද්මය අනුගමනය කරමින් අහසේ පාවෙන සතුටු, සාමය හා තරු බුබුළු මත ඔබා ඉහළ ලකුණු එකතු කරන්න.',
      durationEn: '1–5 Mins',
      durationSi: 'විනාඩි 1–5',
      benefitEn: 'Deep Calm • Stress Relief',
      benefitSi: 'සිතට සැනසුම • ආතතිය දුරු කරයි',
      badgeEn: 'NEW ✨',
      badgeSi: 'අලුත් ✨',
      accentColor: AppColors.primary,
      bannerGradient: [AppColors.primary, AppColors.primaryDeep],
    ),
    _GameCatalogEntry(
      type: EmotionalGameType.moodMatch,
      id: 'mood_match',
      category: 'calm',
      emoji: '😊',
      titleEn: 'Smile & Happy Mood Match',
      titleSi: 'සිනහව හා හැඟීම් ගැලපීම',
      descEn: 'Explore heartwarming everyday stories and match them with Joy, Peace, Love, and Gratitude to earn streak marks.',
      descSi: 'ආදරණීය ජීවිත අවස්ථා කියවා ඊට ගැළපෙන සතුට, සැනසුම, ආදරය සහ කෘතඥතා කාඩ්පත් ගලපා ප්‍රසාද ලකුණු දිනාගන්න.',
      durationEn: '3–5 Mins',
      durationSi: 'විනාඩි 3–5',
      benefitEn: 'Positivity • Emotional Warmth',
      benefitSi: 'සුබවාදී සිතුවිලි • මානසික ප්‍රබෝධය',
      badgeEn: 'NEW 💖',
      badgeSi: 'අලුත් 💖',
      accentColor: AppColors.primary,
      bannerGradient: [AppColors.primary, AppColors.primaryDeep],
    ),
    _GameCatalogEntry(
      type: EmotionalGameType.lanternHarmony,
      id: 'lantern_harmony',
      category: 'culture',
      emoji: '🏮',
      titleEn: 'Golden Lantern Harmony',
      titleSi: 'පහන් ආලෝක රිද්මය',
      descEn: 'Watch glowing cultural lotus lanterns light up in a starry courtyard and repeat the serene glowing sequence.',
      descSi: 'තරු පිරි රාත්‍රී මළුවේ නෙළුම් සහ පහන් ආලෝක දැල්වෙන පිළිවෙළ බලා සන්සුන්ව එය නැවත දල්වා මට්ටම් 5ක් ජයගන්න.',
      durationEn: '5 Mins',
      durationSi: 'විනාඩි 5',
      benefitEn: 'Peaceful Focus • Joyful Pride',
      benefitSi: 'සන්සුන් අවධානය • සංස්කෘතික සතුට',
      badgeEn: 'NEW 🏮',
      badgeSi: 'අලුත් 🏮',
      accentColor: AppColors.primary,
      bannerGradient: [AppColors.primary, AppColors.primaryDeep],
    ),
    _GameCatalogEntry(
      type: EmotionalGameType.gratitudeGarden,
      id: 'gratitude_garden',
      category: 'calm',
      emoji: '🌸',
      titleEn: 'Gratitude Blossom Garden',
      titleSi: 'සතුටු මල් උයන',
      descEn: 'Plant joyful memories and warm blessings to watch colorful garden flowers bloom with uplifting affirmations.',
      descSi: 'සුන්දර මතකයන් හා ආශිර්වාද තෝරා වර්ණවත් මල් පිපෙන සතුටු උයනක් නිර්මාණය කර ලකුණු රැස් කරන්න.',
      durationEn: '10–15 Mins',
      durationSi: 'විනාඩි 10–15',
      benefitEn: 'Uplifting • Gratitude',
      benefitSi: 'කෘතඥතාව • සතුට',
      badgeEn: 'POPULAR',
      badgeSi: 'ජනප්‍රියයි',
      accentColor: AppColors.primary,
      bannerGradient: [AppColors.primary, AppColors.primaryDeep],
    ),
    _GameCatalogEntry(
      type: EmotionalGameType.wisdomMatch,
      id: 'wisdom_match',
      category: 'culture',
      emoji: '🧩',
      titleEn: 'Wisdom & Proverbs Harmony',
      titleSi: 'ප්‍රස්ථා පිරුළු සහ මනෝ සුව රිද්මය',
      descEn: 'Match beloved Sinhala proverbs and comforting traditional sayings to spark cheerful reminiscing and smiles.',
      descSi: 'පැරණි සිංහල ප්‍රස්ථා පිරුළු සහ සැනසුම් වදන් ගලපමින් සුන්දර අතීත මතකයන් අවදි කර ලකුණු දිනාගන්න.',
      durationEn: '10–15 Mins',
      durationSi: 'විනාඩි 10–15',
      benefitEn: 'Nostalgia • Cultural Joy',
      benefitSi: 'සාම්ප්‍රදායික සතුට • බුද්ධි ප්‍රබෝධය',
      accentColor: AppColors.primary,
      bannerGradient: [AppColors.primary, AppColors.primaryDeep],
    ),
    _GameCatalogEntry(
      type: EmotionalGameType.petFriendsJoy,
      id: 'pet_friends_joy',
      category: 'active',
      emoji: '🐾',
      titleEn: 'Playful Pet Friends Garden',
      titleSi: 'සතුටු සුරතල් මිතුරු උයන',
      descEn: 'Tap cheerful puppies, purring kittens, and lucky surprise gifts popping up for joyful combos and laughter.',
      descSi: 'උයනේ මතුවන හුරතල් බලු පැටවුන්, පූස් පැටවුන් සහ තෑගි මත ඉක්මනින් ඔබා සිනහව සහ ඉහළ ලකුණු රැස් කරන්න.',
      durationEn: '5–15 Mins',
      durationSi: 'විනාඩි 5–15',
      benefitEn: 'Active Fun • Instant Laughter',
      benefitSi: 'ක්‍රියාශීලී විනෝදය • සිනහව',
      badgeEn: 'FUN ⭐',
      badgeSi: 'විනෝදයි ⭐',
      accentColor: AppColors.primary,
      bannerGradient: [AppColors.primary, AppColors.primaryDeep],
    ),
  ];

  String _resolveElderStorageKey() {
    final auth = ref.read(authProvider).state;
    if (auth.residentId != null) return 'res_${auth.residentId}';
    final name = (auth.userName ?? 'elder').trim().toLowerCase();
    return 'user_${name.replaceAll(RegExp(r'\s+'), '_')}';
  }

  @override
  void initState() {
    super.initState();
    _activeGame = widget.initialGame;
    _initTts();
    _loadProgress();
    ElderActivityTelemetryService.loadFromStorage();
    if (!WidgetsBinding.instance.runtimeType.toString().contains('Test')) {
      _telemetryTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || _activeGame == EmotionalGameType.none) return;
        final auth = ref.read(authProvider).state;
        if (auth.isElder) {
          final isSi = ref.read(languageProvider).isSinhala;
          final match = _gamesCatalog.where((g) => g.type == _activeGame);
          final gameDetail = match.isNotEmpty
              ? (isSi
                    ? '${match.first.titleSi} (තනිව)'
                    : '${match.first.titleEn} (Solo)')
              : (isSi ? 'මානසික සුවතා ක්‍රීඩා' : 'Emotional Wellness Game');
          ElderActivityTelemetryService.recordEngagedSeconds(
            residentId: auth.residentId,
            residentName: auth.userName,
            activity: ElderActivityType.games,
            details: gameDetail,
            token: auth.token,
          );
        }
      });
    }
  }

  Future<void> _loadProgress() async {
    final loaded = await EmotionalGamesProgressStore.load(
      _resolveElderStorageKey(),
    );
    if (mounted) {
      setState(() => _progress = loaded);
    }
  }

  Future<void> _initTts() async {
    try {
      await _tts.setLanguage('en-US');
      await _tts.setSpeechRate(0.42);
      await _tts.setPitch(1.0);
    } catch (_) {}
  }

  void _speak(String text) {
    if (_audioEnabled) {
      try {
        _tts.speak(text);
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    _telemetryTimer?.cancel();
    ElderActivityTelemetryService.flushToStorage();
    _tts.stop();
    super.dispose();
  }

  void _selectGame(EmotionalGameType game) {
    setState(() {
      _activeGame = game;
      _isActiveGameFinished = false;
      _completedLegacyMarks = null;
      _lastEarnedMarksBanner = null;
    });
    _speak('Starting game. Relax, enjoy, and have a wonderful time.');
  }

  void _backToHub() {
    _tts.stop();
    ElderActivityTelemetryService.flushToStorage();
    setState(() {
      _activeGame = EmotionalGameType.none;
      _isActiveGameFinished = false;
      _completedLegacyMarks = null;
    });
  }

  Future<void> _recordAndReturn({
    required EmotionalGameType type,
    required int marks,
    int? stars,
  }) async {
    final entry = _gamesCatalog.firstWhere((g) => g.type == type);
    final updated = await EmotionalGamesProgressStore.recordGameResult(
      elderKey: _resolveElderStorageKey(),
      gameId: entry.id,
      gameTitleEn: entry.titleEn,
      gameTitleSi: entry.titleSi,
      marksEarned: marks,
      starsEarned: stars,
    );
    _tts.stop();
    ElderActivityTelemetryService.flushToStorage();
    if (!mounted) return;
    final isSi = ref.read(languageProvider).isSinhala;
    setState(() {
      _progress = updated;
      _activeGame = EmotionalGameType.none;
      _lastEarnedMarksBanner = marks;
      _lastEarnedGameTitle = isSi ? entry.titleSi : entry.titleEn;
    });
  }

  Map<String, dynamic> _rankInfo(int marks, bool isSi) {
    if (marks >= 1500) {
      return {
        'emoji': '👑',
        'title': isSi ? 'සුවතා කිරුළ (Grand Joy Master)' : 'Grand Joy Master',
        'nextTarget': 1500,
        'prevTarget': 1500,
      };
    } else if (marks >= 800) {
      return {
        'emoji': '🏆',
        'title': isSi ? 'ප්‍රීති තරුව (Happiness Star)' : 'Happiness Star',
        'nextTarget': 1500,
        'prevTarget': 800,
      };
    } else if (marks >= 400) {
      return {
        'emoji': '☀️',
        'title': isSi ? 'හිරු එළිය (Sunshine Champion)' : 'Sunshine Champion',
        'nextTarget': 800,
        'prevTarget': 400,
      };
    } else if (marks >= 150) {
      return {
        'emoji': '🌸',
        'title': isSi ? 'පිපෙන මල (Blossom Friend)' : 'Blossom Friend',
        'nextTarget': 400,
        'prevTarget': 150,
      };
    }
    return {
      'emoji': '🌱',
      'title': isSi ? 'සතුටු අංකුරය (Joy Seeker)' : 'Joy Seeker',
      'nextTarget': 150,
      'prevTarget': 0,
    };
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider).state;
    final isSi = ref.watch(languageProvider).isSinhala;
    final rawName =
        authState.userName ?? (isSi ? 'හිතවත් වැඩිහිටියා' : 'Dear Friend');
    final displayName = isSi
        ? SinhalaNameTransliterator.toSinhala(rawName, fallback: rawName)
        : rawName;

    final showCompletionBackdrop = _activeGame != EmotionalGameType.none;

    return Scaffold(
      backgroundColor: WellnessGamesPalette.warmIvory,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (showCompletionBackdrop)
            const Positioned.fill(child: EmotionalCompletionPageBackdrop()),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1520),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 260),
                    child: _activeGame == EmotionalGameType.none
                        ? _buildGameHub(displayName, isSi)
                        : _buildActiveGameView(displayName, isSi),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------
  // 1. MODERN EMOTIONAL GAMES STUDIO HUB
  // -------------------------------------------------------------
  Widget _buildGameHub(String elderName, bool isSi) {
    final rank = _rankInfo(_progress.totalMarks, isSi);

    final filteredGames = _selectedCategory == 'all'
        ? _gamesCatalog
        : _gamesCatalog.where((g) => g.category == _selectedCategory).toList();

    return Column(
      key: const ValueKey('game_hub'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Celebratory Newly Earned Marks Banner
        if (_lastEarnedMarksBanner != null) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFECFDF5), Color(0xFFFFFBEB)],
              ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFF34D399), width: 1.4),
            ),
            child: Row(
              children: [
                const Text('🎉', style: TextStyle(fontSize: 24)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    isSi
                        ? 'සුබ පැතුම්! "$_lastEarnedGameTitle" ක්‍රීඩාවෙන් නව ලකුණු +$_lastEarnedMarksBanner ⭐ ඔබේ ගිණුමට එකතු විය!'
                        : 'Awesome! +$_lastEarnedMarksBanner ⭐ marks from "$_lastEarnedGameTitle" added to your scoreboard!',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF065F46),
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () =>
                      setState(() => _lastEarnedMarksBanner = null),
                  icon: const Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: Color(0xFF047857),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],

        // Clean, Uncluttered Editorial Hero Banner (Matched to Elder Home)
        WellnessElderHomeHeroBanner(
          isSi: isSi,
          elderName: elderName,
          rankEmoji: rank['emoji'] as String,
          rankTitle: rank['title'] as String,
          totalMarks: _progress.totalMarks,
          onBack: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/dashboard/emotional');
            }
          },
          onPlayNow: () {
            final offset = _spotlightOffset ?? 0;
            final quickStart =
                _gamesCatalog[(_progress.totalSessions +
                        DateTime.now().day +
                        offset) %
                    _gamesCatalog.length];
            _selectGame(quickStart.type);
          },
        ),
        const SizedBox(height: 18),

        // Section 2 — My Progress (3 clean, readable stat cards)
        LayoutBuilder(
          builder: (context, statBox) {
            final cols = statBox.maxWidth >= 680 ? 3 : 1;
            final tileW = (statBox.maxWidth - (cols - 1) * 14) / cols;
            return Wrap(
              spacing: 14,
              runSpacing: 12,
              children: [
                _buildHeroStatTile(
                  width: tileW,
                  emoji: '🏅',
                  label: isSi ? 'මුළු සතුටු ලකුණු' : 'Total Joy Points',
                  value: '${_progress.totalMarks}',
                ),
                _buildHeroStatTile(
                  width: tileW,
                  emoji: '🎮',
                  label: isSi ? 'අද ක්‍රීඩා කළ වාර' : 'Games Played Today',
                  value: isSi
                      ? 'වාර ${_progress.playedToday}'
                      : '${_progress.playedToday} games',
                ),
                _buildHeroStatTile(
                  width: tileW,
                  emoji: '⭐',
                  label: isSi ? 'ලැබූ තරු' : 'Stars Earned',
                  value:
                      '${_progress.totalStars} / ${_gamesCatalog.length * 3}',
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 36),

        // Section 3 — Choose Your Favourite Game + Category Filter Pills
        LayoutBuilder(
          builder: (context, filterBox) {
            final isNarrow = filterBox.maxWidth < 680;
            final titleWidget = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isSi
                      ? 'ඔබ කැමති ක්‍රීඩාවක් තෝරන්න'
                      : 'Choose a Game You Like',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  isSi
                      ? 'කැමති ක්‍රීඩාවක් තෝරාගෙන සතුටින් ක්‍රීඩා කරන්න!'
                      : 'Pick any game and enjoy!',
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: AppColors.muted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            );

            final pills = Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _buildCategoryPill(
                  keyId: 'all',
                  label: isSi
                      ? 'සියල්ල (${_gamesCatalog.length})'
                      : 'All (${_gamesCatalog.length})',
                  color: AppColors.primary,
                ),
                _buildCategoryPill(
                  keyId: 'calm',
                  label: isSi ? 'සැනසුම හා සතුට' : 'Calm & Joy',
                  color: AppColors.primary,
                ),
                _buildCategoryPill(
                  keyId: 'culture',
                  label: isSi ? 'සංස්කෘතික හා බුද්ධි' : 'Culture & Focus',
                  color: AppColors.primary,
                ),
                _buildCategoryPill(
                  keyId: 'active',
                  label: isSi ? 'ක්‍රියාශීලී විනෝදය' : 'Active Fun',
                  color: AppColors.primary,
                ),
              ],
            );

            if (isNarrow) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [titleWidget, const SizedBox(height: 12), pills],
              );
            }

            return Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(child: titleWidget),
                const SizedBox(width: 14),
                pills,
              ],
            );
          },
        ),
        const SizedBox(height: 18),

        // All 6 Games in a Clean, Well-Spaced Responsive Grid (3 Desktop / 2 Tablet / 1 Mobile)
        LayoutBuilder(
          builder: (context, constraints) {
            final int cols = constraints.maxWidth >= 960
                ? 3
                : (constraints.maxWidth >= 600 ? 2 : 1);
            final double cardWidth =
                (constraints.maxWidth - (cols - 1) * 20) / cols;

            return Wrap(
              spacing: 20,
              runSpacing: 20,
              children: filteredGames.map((game) {
                return _buildModernGameCard(
                  game: game,
                  width: cardWidth,
                  isSi: isSi,
                  bestScore: _progress.bestScoreFor(game.id),
                  bestStars: _progress.bestStarsFor(game.id),
                );
              }).toList(),
            );
          },
        ),
        const SizedBox(height: 26),

        // Achievements & Joy Badges Showcase
        _buildAchievementsStrip(isSi),
      ],
    );
  }

  Widget _buildHeroStatTile({
    required double width,
    required String emoji,
    required String label,
    required String value,
  }) {
    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppColors.lavenderBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Center(
              child: Text(emoji, style: const TextStyle(fontSize: 18)),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.muted,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryPill({
    required String keyId,
    required String label,
    required Color color,
  }) {
    final selected = _selectedCategory == keyId;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        onTap: () => setState(() => _selectedCategory = keyId),
        borderRadius: BorderRadius.circular(24),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? color : Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: selected ? color : const Color(0xFFE2E8F0),
            ),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: color.withValues(alpha: 0.25),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: selected ? Colors.white : AppColors.navy,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildModernGameCard({
    required _GameCatalogEntry game,
    required double width,
    required bool isSi,
    required int bestScore,
    required int bestStars,
  }) {
    return WellnessHoverCard(
      borderRadius: 20,
      child: Container(
        width: width,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFE2E8F0), width: 1.0),
          boxShadow: [
            BoxShadow(
              color: AppColors.navy.withValues(alpha: 0.04),
              blurRadius: 16,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(19),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Clean, Uncluttered 16:9 Editorial Photograph (Matched to Elder Home)
              AspectRatio(
                aspectRatio: 16 / 9,
                child: Image.asset(
                  WellnessGamesPalette.assetForGameId(game.id),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Container(
                    color: WellnessGamesPalette.sageTint,
                    child: Center(
                      child: Text(
                        game.emoji,
                        style: const TextStyle(fontSize: 38),
                      ),
                    ),
                  ),
                ),
              ),

              // Elder Home Editorial Card Body
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Eyebrow: Duration + Best Score / Stars (Elder Home style)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              LucideIcons.clock,
                              size: 13,
                              color: AppColors.primary,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              (isSi ? game.durationSi : game.durationEn)
                                  .toUpperCase(),
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.primary,
                                letterSpacing: 0.4,
                              ),
                            ),
                          ],
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: List.generate(3, (i) {
                            final earned = i < bestStars;
                            return Icon(
                              earned
                                  ? Icons.star_rounded
                                  : Icons.star_outline_rounded,
                              size: 17,
                              color: earned
                                  ? AppColors.primary
                                  : const Color(0xFFCBD5E1),
                            );
                          }),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      isSi ? game.titleSi : game.titleEn,
                      style: const TextStyle(
                        fontSize: 17.5,
                        fontWeight: FontWeight.w800,
                        color: WellnessGamesPalette.deepNavy,
                        height: 1.25,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 5),
                    Text(
                      bestScore > 0
                          ? (isSi
                                ? '${game.benefitSi} • ලකුණු: $bestScore'
                                : '${game.benefitEn} • Best: $bestScore')
                          : (isSi ? game.benefitSi : game.benefitEn),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: AppColors.muted,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 16),

                    // Full-Width Elder-Home Gradient Pill CTA Button with Right Arrow
                    InkWell(
                      onTap: () => _selectGame(game.type),
                      borderRadius: BorderRadius.circular(999),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.fromLTRB(20, 11, 12, 11),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [AppColors.primary, Color(0xFF7C3AED)],
                            begin: Alignment.centerLeft,
                            end: Alignment.centerRight,
                          ),
                          borderRadius: BorderRadius.circular(999),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.primary.withValues(alpha: 0.24),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              isSi ? 'දැන් ක්‍රීඩා කරන්න' : 'Play & Earn Marks',
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                            Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.20),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                LucideIcons.arrowRight,
                                size: 15,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAchievementsStrip(bool isSi) {
    final badges = [
      {
        'emoji': '🌱',
        'title': isSi ? 'පළමු පියවර' : 'First Play',
        'desc': isSi ? 'ක්‍රීඩා 1ක් අවසන් කරන්න' : 'Finish 1 game',
        'unlocked': _progress.totalSessions >= 1,
      },
      {
        'emoji': '💯',
        'title': isSi ? 'ලකුණු 100+ ශූරයා' : '100+ Marks Club',
        'desc': isSi ? 'මුළු ලකුණු 100ක් ගන්න' : 'Reach 100 total marks',
        'unlocked': _progress.totalMarks >= 100,
      },
      {
        'emoji': '⭐',
        'title': isSi ? 'තරු එකතු කරන්නා' : 'Star Collector',
        'desc': isSi ? 'තරු 6ක් එකතු කරන්න' : 'Earn 6+ stars',
        'unlocked': _progress.totalStars >= 6,
      },
      {
        'emoji': '👑',
        'title': isSi ? 'සතුටු ශූරයා' : 'Joy Champion',
        'desc': isSi ? 'මුළු ලකුණු 500+ ගන්න' : 'Reach 500+ marks',
        'unlocked': _progress.totalMarks >= 500,
      },
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0), width: 1.0),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.04),
            blurRadius: 16,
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
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.lavenderBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE9E1FF)),
                ),
                child: const Icon(
                  LucideIcons.trophy,
                  size: 18,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isSi
                          ? 'ඔබේ සතුටු ජයග්‍රහණ සහ ලකුණු සම්මාන'
                          : 'Your Joy Trophies & Achievements',
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.navy,
                      ),
                    ),
                    Text(
                      isSi
                          ? 'ක්‍රීඩා කරමින් ලකුණු වැඩි කරගෙන සියලුම සම්මාන දිනාගන්න!'
                          : 'Play daily to unlock cheerful medals and grow your emotional wellness!',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, box) {
              final cols = box.maxWidth >= 700 ? 4 : 2;
              final tileW = (box.maxWidth - (cols - 1) * 12) / cols;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: badges.map((b) {
                  final unlocked = b['unlocked'] as bool;
                  return Container(
                    width: tileW,
                    padding: const EdgeInsets.all(13),
                    decoration: BoxDecoration(
                      color: unlocked
                          ? AppColors.lavenderBg
                          : const Color(0xFFF8F9FB),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: unlocked
                            ? const Color(0xFFE9E1FF)
                            : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Opacity(
                              opacity: unlocked ? 1.0 : 0.4,
                              child: Text(
                                b['emoji'] as String,
                                style: const TextStyle(fontSize: 24),
                              ),
                            ),
                            Icon(
                              unlocked
                                  ? Icons.verified_rounded
                                  : Icons.lock_outline_rounded,
                              size: 16,
                              color: unlocked
                                  ? const Color(0xFFD97706)
                                  : const Color(0xFF94A3B8),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          b['title'] as String,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: unlocked ? AppColors.navy : AppColors.muted,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          b['desc'] as String,
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.muted,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  );
                }).toList(),
              );
            },
          ),
          if (_progress.recentScores.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Divider(height: 1, color: Color(0xFFE2E8F0)),
            const SizedBox(height: 12),
            Text(
              isSi ? 'මෑතකදී ලබාගත් ලකුණු:' : 'Recent Marks Earned:',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: AppColors.navy,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _progress.recentScores.take(4).map((rec) {
                final title = isSi
                    ? (rec['titleSi'] ?? rec['titleEn'] ?? '')
                    : (rec['titleEn'] ?? rec['titleSi'] ?? '');
                final m = rec['marks'] ?? 0;
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF5F3FF),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFDDD6FE)),
                  ),
                  child: Text(
                    '$title • +$m ⭐',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF5B21B6),
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }

  // -------------------------------------------------------------
  // 2. ACTIVE GAME CONTROLLER & UNIFIED EDITORIAL WRAPPER
  // -------------------------------------------------------------
  Widget _buildActiveGameView(String elderName, bool isSi) {
    final entry = _gamesCatalog.firstWhere(
      (g) => g.type == _activeGame,
      orElse: () => _gamesCatalog.first,
    );

    void handleFinishedChanged(bool done) {
      if (mounted && (_isActiveGameFinished ?? false) != done) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() => _isActiveGameFinished = done);
        });
      }
    }

    Widget gameBody;
    switch (_activeGame) {
      case EmotionalGameType.calmBubbles:
        gameBody = CalmBubblesHarmonyGame(
          key: const ValueKey('calm_bubbles'),
          elderName: elderName,
          isSinhala: isSi,
          onBack: _backToHub,
          onFinishedChanged: handleFinishedChanged,
          onComplete: (marks, stars) => _recordAndReturn(
            type: EmotionalGameType.calmBubbles,
            marks: marks,
            stars: stars,
          ),
        );
        break;
      case EmotionalGameType.moodMatch:
        gameBody = HappyMoodMatchGame(
          key: const ValueKey('mood_match'),
          elderName: elderName,
          isSinhala: isSi,
          onBack: _backToHub,
          onFinishedChanged: handleFinishedChanged,
          onComplete: (marks, stars) => _recordAndReturn(
            type: EmotionalGameType.moodMatch,
            marks: marks,
            stars: stars,
          ),
        );
        break;
      case EmotionalGameType.lanternHarmony:
        gameBody = GoldenLanternHarmonyGame(
          key: const ValueKey('lantern_harmony'),
          elderName: elderName,
          isSinhala: isSi,
          onBack: _backToHub,
          onFinishedChanged: handleFinishedChanged,
          onComplete: (marks, stars) => _recordAndReturn(
            type: EmotionalGameType.lanternHarmony,
            marks: marks,
            stars: stars,
          ),
        );
        break;
      case EmotionalGameType.gratitudeGarden:
        gameBody = (_completedLegacyMarks != null)
            ? EmotionalGameCompletionCard(
                isSinhala: isSi,
                gameTitle: isSi ? entry.titleSi : entry.titleEn,
                marks: _completedLegacyMarks!,
                stars: _completedLegacyMarks! >= 120 ? 3 : 2,
                praiseMessage: isSi
                    ? 'ඔබ සතුටු මල් උයන සාර්ථකව අවසන් කළා!'
                    : 'You completed Gratitude Blossom Garden beautifully!',
                primaryColor: AppColors.primary,
                onPlayAgain: () =>
                    _selectGame(EmotionalGameType.gratitudeGarden),
                onCollectAndReturn: () => _recordAndReturn(
                  type: EmotionalGameType.gratitudeGarden,
                  marks: _completedLegacyMarks!,
                ),
              )
            : _GratitudeGardenGame(
                key: const ValueKey('gratitude_garden'),
                elderName: elderName,
                onBack: _backToHub,
                onComplete: (points) => setState(() {
                  _completedLegacyMarks = points;
                  _isActiveGameFinished = true;
                }),
              );
        break;
      case EmotionalGameType.wisdomMatch:
        gameBody = (_completedLegacyMarks != null)
            ? EmotionalGameCompletionCard(
                isSinhala: isSi,
                gameTitle: isSi ? entry.titleSi : entry.titleEn,
                marks: _completedLegacyMarks!,
                stars: _completedLegacyMarks! >= 120
                    ? 3
                    : (_completedLegacyMarks! >= 60 ? 2 : 1),
                praiseMessage: isSi
                    ? 'ඔබ ප්‍රස්ථා පිරුළු ක්‍රීඩාව සාර්ථකව අවසන් කළා!'
                    : 'You completed Wisdom & Proverbs Harmony wonderfully!',
                primaryColor: AppColors.primary,
                onPlayAgain: () => _selectGame(EmotionalGameType.wisdomMatch),
                onCollectAndReturn: () => _recordAndReturn(
                  type: EmotionalGameType.wisdomMatch,
                  marks: _completedLegacyMarks!,
                ),
              )
            : _WisdomMatchGame(
                key: const ValueKey('wisdom_match'),
                elderName: elderName,
                onBack: _backToHub,
                onComplete: (points) => setState(() {
                  _completedLegacyMarks = points;
                  _isActiveGameFinished = true;
                }),
              );
        break;
      case EmotionalGameType.petFriendsJoy:
        gameBody = (_completedLegacyMarks != null)
            ? EmotionalGameCompletionCard(
                isSinhala: isSi,
                gameTitle: isSi ? entry.titleSi : entry.titleEn,
                marks: _completedLegacyMarks!,
                stars: _completedLegacyMarks! >= 120 ? 3 : 2,
                praiseMessage: isSi
                    ? 'ඔබ සුරතල් මිතුරු උයන සාර්ථකව අවසන් කළා!'
                    : 'You completed Playful Pet Friends Garden wonderfully!',
                primaryColor: AppColors.primary,
                onPlayAgain: () => _selectGame(EmotionalGameType.petFriendsJoy),
                onCollectAndReturn: () => _recordAndReturn(
                  type: EmotionalGameType.petFriendsJoy,
                  marks: _completedLegacyMarks!,
                ),
              )
            : _PetFriendsJoyGame(
                key: const ValueKey('pet_friends_joy'),
                elderName: elderName,
                onBack: _backToHub,
                onComplete: (points) => setState(() {
                  _completedLegacyMarks = points;
                  _isActiveGameFinished = true;
                }),
              );
        break;
      case EmotionalGameType.none:
        return const SizedBox.shrink();
    }

    return WellnessEntrance(
      key: ValueKey('active_wrapper_${entry.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!(_isActiveGameFinished ?? false)) ...[
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 960),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.78),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: const Color(0xFFDCD3F8).withValues(alpha: 0.9),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.06),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _backToHub,
                        icon: const Icon(LucideIcons.arrowLeft, size: 16),
                        label: Text(
                          isSi ? 'ක්‍රීඩා උයනට ආපසු' : 'Back to Games',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.navy,
                          backgroundColor: Colors.white.withValues(alpha: 0.92),
                          side: const BorderSide(color: Color(0xFFDCD3F8)),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            isSi ? entry.titleSi : entry.titleEn,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: AppColors.navy,
                              letterSpacing: -0.2,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.lavenderBg,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: const Color(0xFFE9E1FF),
                              ),
                            ),
                            child: Text(
                              isSi ? entry.durationSi : entry.durationEn,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),
          ] else
            const SizedBox(height: 24),
          gameBody,
        ],
      ),
    );
  }
}

// ====================================================================
// GAME 1: GRATITUDE BLOSSOM GARDEN (සතුටු මල් උයන)
// ====================================================================
class _GratitudeGardenGame extends StatefulWidget {
  final String elderName;
  final VoidCallback onBack;
  final ValueChanged<int> onComplete;

  const _GratitudeGardenGame({
    super.key,
    required this.elderName,
    required this.onBack,
    required this.onComplete,
  });

  @override
  State<_GratitudeGardenGame> createState() => _GratitudeGardenGameState();
}

class _GratitudeGardenGameState extends State<_GratitudeGardenGame> {
  int _secondsRemaining = 900; // 15 minutes = 900 seconds
  Timer? _sessionTimer;
  int _bloomedCount = 0;
  String _activeAffirmation =
      'Choose a memory or blessing to water and blossom!';
  String _activeAffirmationSinhala =
      'ඔබ කැමති ප්‍රීතිමත් මතකයක් තෝරා මල් පිබිදෙන්න සලස්වන්න!';

  final List<Map<String, dynamic>> _flowers = [
    {
      'title': 'Family Love',
      'sinhala': 'පවුලේ ආදරය සහ බැඳීම',
      'icon': LucideIcons.heart,
      'color': const Color(0xFFDB2777),
      'isBloomed': false,
      'affirmation':
          'Your family loves and cherishes your presence every single day.',
      'affSinhala': 'ඔබගේ පවුල සැමවිටම ඔබට ආදරය හා ගෞරවය දක්වයි.',
    },
    {
      'title': 'Sunny Morning Calm',
      'sinhala': 'උදෑසන මෘදු හිරු එළිය',
      'icon': LucideIcons.sun,
      'color': const Color(0xFFD97706),
      'isBloomed': false,
      'affirmation':
          'Each morning is a fresh gift of peace, health, and quiet joy.',
      'affSinhala': 'සෑම උදෑසනක්ම නැවුම් සාමකාමී ආශිර්වාදයකි.',
    },
    {
      'title': 'A Melody of Memories',
      'sinhala': 'ප්‍රියතම මිහිරි ගීතයක්',
      'icon': LucideIcons.music,
      'color': const Color(0xFF7C3AED),
      'isBloomed': false,
      'affirmation': 'Music brings timeless nostalgia and lightens your heart with serenity.',
      'affSinhala': 'සන්සුන් ගීතය සිතට අසීමිත සැනසීම හා ප්‍රීතිය ගෙනදෙයි.',
    },
    {
      'title': 'Warm Cup of Ceylon Tea',
      'sinhala': 'මිතුරෙකු සමඟ තේ පානය',
      'icon': LucideIcons.coffee,
      'color': const Color(0xFF059669),
      'isBloomed': false,
      'affirmation': 'Simple comforts and friendly conversation brighten the whole afternoon.',
      'affSinhala': 'සුහද කතාබහ සිතට ලෙන්ගතු බව හා සතුට එක් කරයි.',
    },
    {
      'title': 'Kindness Received & Given',
      'sinhala': 'කරුණාවන්ත සිතුවිලි',
      'icon': LucideIcons.smile,
      'color': const Color(0xFF0284C7),
      'isBloomed': false,
      'affirmation':
          'Your kind heart radiates warmth to everyone in your facility.',
      'affSinhala': 'ඔබගේ කාරුණික හදවත සැමට සැනසීමක් ගෙන දෙයි.',
    },
    {
      'title': 'Green Nature & Birds',
      'sinhala': 'සොබාදහමේ සුන්දරත්වය',
      'icon': LucideIcons.trees,
      'color': const Color(0xFF16A34A),
      'isBloomed': false,
      'affirmation':
          'Nature breathes life and tranquil peace into your thoughts.',
      'affSinhala': 'ගහකොළ සහ සොබාදහම මනස නිරවුල් කර සන්සුන් කරයි.',
    },
  ];

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  void _startTimer() {
    _sessionTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      if (_secondsRemaining > 0) {
        setState(() => _secondsRemaining--);
      } else {
        t.cancel();
        _celebrateCompletion();
      }
    });
  }

  @override
  void dispose() {
    _sessionTimer?.cancel();
    super.dispose();
  }

  void _bloomFlower(int index) {
    if (_flowers[index]['isBloomed'] == true) return;
    setState(() {
      _flowers[index]['isBloomed'] = true;
      _bloomedCount++;
      _activeAffirmation = _flowers[index]['affirmation'] as String;
      _activeAffirmationSinhala = _flowers[index]['affSinhala'] as String;
    });

    if (_bloomedCount == _flowers.length) {
      _celebrateCompletion();
    }
  }

  void _celebrateCompletion() {
    _sessionTimer?.cancel();
    final now = DateTime.now();
    final hour = now.hour > 12
        ? now.hour - 12
        : (now.hour == 0 ? 12 : now.hour);
    final ampm = now.hour >= 12 ? 'PM' : 'AM';
    final dateStr =
        '${now.day} Oct ${now.year}, ${hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')} $ampm';

    CarePlansService.recordCompletedSession(
      songTitle: 'Gratitude Garden Blossom (සතුටු මල් උයන)',
      songArtist: '15-Min Emotional Wellness Game',
      dateText: dateStr,
      durationText: '15 Mins',
      residentName: widget.elderName,
      residentId: 1,
    );

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(LucideIcons.flower2, size: 48, color: Color(0xFFDB2777)),
            const SizedBox(height: 12),
            const Text(
              '🌸 Garden in Full Bloom!',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppColors.navy,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'ඔබ විනාඩි 15 ක සතුටු මල් උයන සාර්ථකව අවසන් කළා! සත්කාරක වාර්තාව, සත්කාර සැලැස්ම සහ සමාජ විගණනය (Social Isolation අඩු කරමින්) යාවත්කාලීන විය.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: AppColors.body),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFCE7F3),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Text(
                '+150 Joy Points Earned! ⭐',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF831843),
                ),
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                widget.onComplete(150);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFDB2777),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: const Text('Continue (ඉදිරියට යන්න)'),
            ),
          ],
        ),
      ),
    );
  }

  String _formatTimer(int sec) {
    final m = sec ~/ 60;
    final s = sec % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Game Header Bar with 15-min countdown
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton.icon(
              onPressed: widget.onBack,
              icon: const Icon(LucideIcons.arrowLeft, size: 16),
              label: const Text(
                'Back to Games Hub',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF1F2),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFFF43F5E)),
              ),
              child: Row(
                children: [
                  const Icon(
                    LucideIcons.timer,
                    size: 16,
                    color: Color(0xFFE11D48),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '15-Min Timer: ${_formatTimer(_secondsRemaining)}',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFFBE123C),
                    ),
                  ),
                ],
              ),
            ),
            ElevatedButton.icon(
              onPressed: _celebrateCompletion,
              icon: const Icon(LucideIcons.checkCheck, size: 14),
              label: const Text('Finish Early ✓'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF059669),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Live Affirmation Banner
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFFFDF2F8), Color(0xFFFCE7F3)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFFBCFE8)),
          ),
          child: Row(
            children: [
              const Icon(
                LucideIcons.sparkles,
                color: Color(0xFFDB2777),
                size: 26,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _activeAffirmationSinhala,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF831843),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _activeAffirmation,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF475569),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // Flowers Garden Grid
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 16,
            mainAxisSpacing: 16,
            childAspectRatio: 1.3,
          ),
          itemCount: _flowers.length,
          itemBuilder: (ctx, i) {
            final f = _flowers[i];
            final bool bloomed = f['isBloomed'] as bool;
            final Color color = f['color'] as Color;

            return InkWell(
              onTap: () => _bloomFlower(i),
              borderRadius: BorderRadius.circular(18),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: bloomed ? color.withValues(alpha: 0.08) : Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: bloomed ? color : AppColors.border,
                    width: bloomed ? 2 : 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.03),
                      blurRadius: 8,
                    ),
                  ],
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      bloomed ? LucideIcons.flower2 : (f['icon'] as IconData),
                      size: 34,
                      color: bloomed ? color : AppColors.muted,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      f['sinhala'] as String,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: bloomed ? color : AppColors.navy,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      f['title'] as String,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.muted,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      bloomed ? '🌸 Bloomed (පිබිදුණි)' : '💧 Tap to Water',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: bloomed ? const Color(0xFF059669) : color,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

// ====================================================================
// GAME 2: WISDOM & PROVERBS HARMONY (ප්‍රස්ථා පිරුළු සහ මනෝ සුව රිද්මය)
// ====================================================================
class _WisdomMatchGame extends StatefulWidget {
  final String elderName;
  final VoidCallback onBack;
  final ValueChanged<int> onComplete;

  const _WisdomMatchGame({
    super.key,
    required this.elderName,
    required this.onBack,
    required this.onComplete,
  });

  @override
  State<_WisdomMatchGame> createState() => _WisdomMatchGameState();
}

class _WisdomMatchGameState extends State<_WisdomMatchGame> {
  int _secondsRemaining = 900;
  Timer? _timer;
  int _currentIndex = 0;
  int _score = 0;
  String? _feedback;
  bool _answered = false;
  String? _selectedOption;
  late List<Map<String, dynamic>> _sessionProverbs;

  final List<Map<String, dynamic>> _proverbs = [
    {
      'firstHalf': 'කළ හොඳ කවදාවත්...',
      'englishPrompt': 'Good deeds done with a pure heart...',
      'correctAnswer': 'නැතිවෙන්නේ නෑ (Are never lost)',
      'options': [
        'නැතිවෙන්නේ නෑ (Are never lost)',
        'අමතක වෙයි (Get forgotten)',
        'ආපසු එන්නේ නෑ (Never return)',
      ],
      'comfortingMessage':
          'ඉතා විශිෂ්ටයි! ඔබගේ යහපත් ක්‍රියා සදාකාලික සතුටක් ගෙන දේ.',
    },
    {
      'firstHalf': 'සිනහවෙන් පිරි මුහුණක්...',
      'englishPrompt': 'A joyful smiling face...',
      'correctAnswer': 'හදවතට සැනසීමකි (Brings peace to the heart)',
      'options': [
        'වෙහෙසකරයි (Is exhausting)',
        'හදවතට සැනසීමකි (Brings peace to the heart)',
        'කාලය නාස්තියකි (Wastes time)',
      ],
      'comfortingMessage': 'සුන්දරයි! සිනහව ඔබගේ ශරීරයටත් මනසටත් ඖෂධයකි.',
    },
    {
      'firstHalf': 'හිත හොඳ නම්...',
      'englishPrompt': 'If your heart is pure and calm...',
      'correctAnswer': 'හැමදේම යහපත් වේ (Everything turns into good)',
      'options': [
        'කරදර වැඩිවේ (Troubles increase)',
        'හැමදේම යහපත් වේ (Everything turns into good)',
        'අමාරුයි (It is difficult)',
      ],
      'comfortingMessage': 'විශිෂ්ටයි! පිරිසිදු සිත සැමවිටම ජයග්‍රහණය කරයි.',
    },
    {
      'firstHalf': 'සන්සුන් සිතක් ඇත්තා...',
      'englishPrompt': 'The one with a peaceful tranquil mind...',
      'correctAnswer': 'සුවසේ සැතපේ (Enjoys deep peaceful rest)',
      'options': [
        'සුවසේ සැතපේ (Enjoys deep peaceful rest)',
        'බියෙන් පසුවේ (Lives in fear)',
        'වෙහෙස වේ (Feels tired)',
      ],
      'comfortingMessage': 'අගෙයි! සන්සුන් සිතුවිලි සුවබර නින්දකට මඟ පාදයි.',
    },
    {
      'firstHalf': 'අත්තෙන් අත්තට පනින කුරුල්ලා...',
      'englishPrompt': 'The bird that hops from branch to branch...',
      'correctAnswer': 'තෙමී නහී (Gets drenched in the rain)',
      'options': [
        'තෙමී නහී (Gets drenched in the rain)',
        'ඉක්මනින් නිදාගනී (Falls asleep quickly)',
        'වැඩියෙන් ගී ගයයි (Sings louder)',
      ],
      'comfortingMessage': 'නියමයි! ඉවසීමෙන් එක අරමුණක සිටීම සාර්ථකත්වයයි.',
    },
    {
      'firstHalf': 'ගහේ කටු උල් කරන්න...',
      'englishPrompt': 'To sharpen the thorns on a tree...',
      'correctAnswer': 'ඕනෑ නැත (No one needs to teach nature)',
      'options': [
        'කාලය වැඩිවේ (Takes too long)',
        'ඕනෑ නැත (No one needs to teach nature)',
        'වතුර දැමිය යුතුයි (Must be watered)',
      ],
      'comfortingMessage': 'විශිෂ්ටයි! ස්වභාවික හැකියාවන් ඉබේම මතුවේ.',
    },
    {
      'firstHalf': 'වපුරන හැටියට...',
      'englishPrompt': 'As you sow in life...',
      'correctAnswer': 'අස්වැන්න ලැබේ (So shall you reap)',
      'options': [
        'අස්වැන්න ලැබේ (So shall you reap)',
        'වැස්ස වසී (The rain falls)',
        'සුළඟ හමයි (The wind blows)',
      ],
      'comfortingMessage': 'අගෙයි! යහපත් දේ වැපිරූ විට යහපත් ප්‍රතිඵල ලැබේ.',
    },
    {
      'firstHalf': 'ඉවසීමෙන් සැනසීම...',
      'englishPrompt': 'Through patience comes...',
      'correctAnswer': 'ලැබේ (True peace and comfort)',
      'options': [
        'නැතිවේ (Is lost)',
        'ලැබේ (True peace and comfort)',
        'ප්‍රමාද වේ (Is delayed)',
      ],
      'comfortingMessage': 'සුන්දරයි! ඉවසීම ජීවිතයට සැනසීම ගෙනදෙන මහඟු ගුණයකි.',
    },
    {
      'firstHalf': 'ඇඟිලි පහම...',
      'englishPrompt': 'All five fingers on a hand...',
      'correctAnswer': 'එක සමාන නැත (Are not the same length)',
      'options': [
        'එක සමාන නැත (Are not the same length)',
        'එකම පාටයි (Are the same color)',
        'එකට නැමෙන්නේ නෑ (Do not bend)',
      ],
      'comfortingMessage': 'නියමයි! සෑම කෙනෙකුටම තමන්ටම ආවේණික වටිනාකමක් ඇත.',
    },
    {
      'firstHalf': 'උත්සාහවන්තයා...',
      'englishPrompt': 'The one who keeps trying with heart...',
      'correctAnswer': 'ජය ගනී (Always succeeds)',
      'options': [
        'පසුබසී (Steps back)',
        'ජය ගනී (Always succeeds)',
        'වෙහෙස වේ (Gets tired)',
      ],
      'comfortingMessage': 'විශිෂ්ටයි! උත්සාහය ඇති තැන සැමවිටම ජයග්‍රහණය ඇත.',
    },
    {
      'firstHalf': 'නුවණැත්තාට...',
      'englishPrompt': 'For a wise and thoughtful person...',
      'correctAnswer': 'සැම තැනම මිතුරන් ඇත (Friends are everywhere)',
      'options': [
        'සැම තැනම මිතුරන් ඇත (Friends are everywhere)',
        'ගමන් අමාරුයි (Travel is hard)',
        'කතා අඩුයි (Words are few)',
      ],
      'comfortingMessage': 'අගෙයි! ප්‍රඥාව හා කරුණාව සැමගේ ආදරය දිනාගනී.',
    },
    {
      'firstHalf': 'කතාව දෝලාවෙන්...',
      'englishPrompt': 'Grand words travel by palanquin...',
      'correctAnswer': 'ගමන පයින් (While actions walk on foot)',
      'options': [
        'ගමන පයින් (While actions walk on foot)',
        'නින්ද සුවෙන් (Sleep is peaceful)',
        'ගීත රසවත් (Songs are sweet)',
      ],
      'comfortingMessage': 'හරිම නිවැරදියි! කතාවට වඩා ක්‍රියාව වටිනවා.',
    },
    {
      'firstHalf': 'බෙදා හදා ගැනීම...',
      'englishPrompt': 'Sharing kindness with others...',
      'correctAnswer': 'සතුට දෙගුණ කරයි (Doubles our happiness)',
      'options': [
        'සතුට අඩු කරයි (Reduces joy)',
        'සතුට දෙගුණ කරයි (Doubles our happiness)',
        'වෙහෙස ගෙනදෙයි (Brings tiredness)',
      ],
      'comfortingMessage': 'සුන්දරයි! ආදරය සහ සතුට බෙදාගන්නා තරමට වැඩිවේ.',
    },
    {
      'firstHalf': 'මව්පිය ආශිර්වාදය...',
      'englishPrompt': 'The blessing of loving elders...',
      'correctAnswer': 'ජීවිතයට ආලෝකයකි (Is a guiding light for life)',
      'options': [
        'ජීවිතයට ආලෝකයකි (Is a guiding light for life)',
        'ඉක්මනින් අමතක වේ (Fades quickly)',
        'කෙටි කාලීනයි (Is temporary)',
      ],
      'comfortingMessage': 'අගෙයි! වැඩිහිටි ආශිර්වාදය පවුලකට මහත් සම්පතකි.',
    },
    {
      'firstHalf': 'අලුත් දවසක් යනු...',
      'englishPrompt': 'Every new morning sunrise is...',
      'correctAnswer': 'නව බලාපොරොත්තුවකි (A fresh new hope)',
      'options': [
        'පැරණි වෙහෙසකි (An old tiredness)',
        'නව බලාපොරොත්තුවකි (A fresh new hope)',
        'නිහඬ රාත්‍රියකි (A quiet night)',
      ],
      'comfortingMessage': 'විශිෂ්ටයි! සෑම උදෑසනක්ම සතුටින් පිළිගනිමු.',
    },
    {
      'firstHalf': 'මිතුරුදම...',
      'englishPrompt': 'True and warm friendship...',
      'correctAnswer': 'හදවතට ශක්තියකි (Gives strength to the heart)',
      'options': [
        'හදවතට ශක්තියකි (Gives strength to the heart)',
        'දුරස් වේ (Grows distant)',
        'බරක් වේ (Becomes a burden)',
      ],
      'comfortingMessage':
          'සුන්දරයි! හොඳ මිතුරන් ජීවිතය සැමදා ප්‍රබෝධමත් කරයි.',
    },
  ];

  @override
  void initState() {
    super.initState();
    final pool = List<Map<String, dynamic>>.from(_proverbs)..shuffle(Random());
    _sessionProverbs = pool.take(5).toList();
    _startTimer();
  }

  void _startTimer() {
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      if (_secondsRemaining > 0) {
        setState(() => _secondsRemaining--);
      } else {
        t.cancel();
        _finishGame();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _chooseOption(String option) {
    if (_answered) return;
    final item = _sessionProverbs[_currentIndex];
    final bool correct = option == item['correctAnswer'];

    setState(() {
      _answered = true;
      _selectedOption = option;
      if (correct) {
        _score += 30;
        _feedback = item['comfortingMessage'] as String;
      } else {
        _feedback =
            'නැවත උත්සාහ කරන්න: නිවැරදි පිළිතුර — ${item['correctAnswer']}';
      }
    });

    Future.delayed(const Duration(seconds: 2), () {
      if (!mounted) return;
      if (_currentIndex < _sessionProverbs.length - 1) {
        setState(() {
          _currentIndex++;
          _answered = false;
          _selectedOption = null;
          _feedback = null;
        });
      } else {
        _finishGame();
      }
    });
  }

  void _finishGame() {
    _timer?.cancel();
    final now = DateTime.now();
    final hour = now.hour > 12
        ? now.hour - 12
        : (now.hour == 0 ? 12 : now.hour);
    final ampm = now.hour >= 12 ? 'PM' : 'AM';
    final dateStr =
        '${now.day} Oct ${now.year}, ${hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')} $ampm';

    CarePlansService.recordCompletedSession(
      songTitle: 'Wisdom & Proverbs Harmony (ප්‍රස්ථා පිරුළු)',
      songArtist: '15-Min Emotional Wellness Game',
      dateText: dateStr,
      durationText: '15 Mins',
      residentName: widget.elderName,
      residentId: 1,
    );

    widget.onComplete(_score);
  }

  String _formatTimer(int sec) {
    final m = sec ~/ 60;
    final s = sec % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final current = _sessionProverbs[_currentIndex];
    final correctAnswer = current['correctAnswer'] as String;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 740),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Compact Translucent HUD Bar (single Back button is in top bar)
            Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.lavenderBg.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFDCD3F8)),
                  ),
                  child: Text(
                    'ප්‍රස්ථා පිරුළ ${_currentIndex + 1} / ${_sessionProverbs.length}',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primary,
                    ),
                  ),
                ),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.90),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFDCD3F8)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            LucideIcons.clock,
                            size: 15,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _formatTimer(_secondsRemaining),
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.navy,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.90),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFDCD3F8)),
                      ),
                      child: Text(
                        '⭐ $_score',
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Compact, Elevated Translucent Proverb Reading Card
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 280),
              child: Column(
                key: ValueKey('proverb_$_currentIndex'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 26,
                      vertical: 22,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.90),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: const Color(0xFFDCD3F8),
                        width: 1.4,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.navy.withValues(alpha: 0.06),
                          blurRadius: 20,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.lavenderBg,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFFE9E1FF)),
                          ),
                          child: const Icon(
                            LucideIcons.quote,
                            size: 24,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          current['firstHalf'] as String,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 23,
                            fontWeight: FontWeight.w800,
                            color: AppColors.navy,
                            height: 1.38,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          current['englishPrompt'] as String,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 14,
                            color: AppColors.muted,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        if (_feedback != null) ...[
                          const SizedBox(height: 14),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.lavenderBg,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: const Color(0xFFDCD3F8),
                              ),
                            ),
                            child: Text(
                              _feedback!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.navy,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Clearly Separated Individual Answer Cards
                  ...List.generate(
                    (current['options'] as List<String>).length,
                    (optIdx) {
                      final opt = (current['options'] as List<String>)[optIdx];
                      final letter = String.fromCharCode(65 + optIdx);
                      final isSelected = _selectedOption == opt;
                      final isCorrect = _answered && opt == correctAnswer;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: _answered ? null : () => _chooseOption(opt),
                            borderRadius: BorderRadius.circular(16),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 15,
                              ),
                              decoration: BoxDecoration(
                                color: isCorrect || isSelected
                                    ? AppColors.lavenderBg.withValues(
                                        alpha: 0.96,
                                      )
                                    : Colors.white.withValues(alpha: 0.90),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: isCorrect || isSelected
                                      ? AppColors.primary
                                      : const Color(0xFFDCD3F8),
                                  width: isCorrect || isSelected ? 2.0 : 1.3,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: AppColors.navy.withValues(
                                      alpha: isCorrect || isSelected
                                          ? 0.08
                                          : 0.04,
                                    ),
                                    blurRadius: isCorrect || isSelected
                                        ? 14
                                        : 10,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 34,
                                    height: 34,
                                    decoration: BoxDecoration(
                                      color: isCorrect || isSelected
                                          ? AppColors.primary
                                          : AppColors.lavenderBg,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: isCorrect || isSelected
                                            ? AppColors.primary
                                            : const Color(0xFFE9E1FF),
                                      ),
                                    ),
                                    child: Center(
                                      child: Text(
                                        letter,
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w800,
                                          color: isCorrect || isSelected
                                              ? Colors.white
                                              : AppColors.primary,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Text(
                                      opt,
                                      style: TextStyle(
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w700,
                                        color: isCorrect || isSelected
                                            ? AppColors.primary
                                            : AppColors.navy,
                                        height: 1.35,
                                      ),
                                    ),
                                  ),
                                  if (isCorrect)
                                    const Icon(
                                      Icons.check_circle_rounded,
                                      size: 22,
                                      color: AppColors.primary,
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ====================================================================
// GAME 3: PLAYFUL PET FRIENDS & JOY GARDEN (සතුටු සුරතල් මිතුරු උයන)
// An active, engaging, and joyful interactive game specially designed
// for seniors to tap cheerful popping friends, fruits, & lucky surprises.
// ====================================================================
class _PetFriendsJoyGame extends StatefulWidget {
  final String elderName;
  final VoidCallback onBack;
  final ValueChanged<int> onComplete;

  const _PetFriendsJoyGame({
    super.key,
    required this.elderName,
    required this.onBack,
    required this.onComplete,
  });

  @override
  State<_PetFriendsJoyGame> createState() => _PetFriendsJoyGameState();
}

class _BurrowSpot {
  final int id;
  bool isUp = false;
  bool isTapped = false;
  Map<String, dynamic>? item;
  Timer? hideTimer;

  _BurrowSpot({required this.id});
}

class _FloatingSparkleEffect {
  final String text;
  final double x;
  final double y;
  double opacity = 1.0;
  double offsetY = 0.0;

  _FloatingSparkleEffect({
    required this.text,
    required this.x,
    required this.y,
  });
}

class _PetFriendsJoyGameState extends State<_PetFriendsJoyGame>
    with TickerProviderStateMixin {
  int _secondsRemaining = 900; // 15 Mins
  Timer? _sessionTimer;
  Timer? _spawnerTimer;
  Timer? _fxTicker;
  final FlutterTts _tts = FlutterTts();

  int _score = 0;
  int _cuddlesCollected = 0;
  int _streak = 0;
  int _level = 1;
  int _activeThemeIndex = 0; // 0: Pets, 1: Fruits, 2: Gems

  String _activeAffirmation =
      'Tap the happy pets and lucky surprise gifts as they pop up to collect joy!';
  String _activeAffirmationSinhala =
      'උයනේ මතුවන සතුටු සුරතල් මිතුරන් හා රන් තෑගි ස්පර්ශ කර සිනහව හා ආදරය එකතු කරන්න!';

  late List<_BurrowSpot> _burrows;
  final List<_FloatingSparkleEffect> _sparkles = [];

  final List<List<Map<String, dynamic>>> _themes = [
    // Theme 0: Fluffy Pets (සුරතල් සතුන්)
    [
      {
        'emoji': '🐶',
        'name': 'සතුටු පැටියා',
        'en': 'Puppy Love',
        'color': const Color(0xFFF59E0B),
        'speech': 'Good puppy! So sweet and lovely!',
      },
      {
        'emoji': '🐱',
        'name': 'පූස් පැටියා',
        'en': 'Sweet Kitten',
        'color': const Color(0xFFEC4899),
        'speech': 'Sweet kitty! Beautiful cat!',
      },
      {
        'emoji': '🐰',
        'name': 'සුදු හාවා',
        'en': 'Gentle Bunny',
        'color': const Color(0xFF38BDF8),
        'speech': 'Gentle bunny! Wonderful friend!',
      },
      {
        'emoji': '🐼',
        'name': 'පැන්ඩා මිතුරා',
        'en': 'Cuddly Panda',
        'color': const Color(0xFF10B981),
        'speech': 'Happy panda! So cute and playful!',
      },
      {
        'emoji': '🐤',
        'name': 'කහ කුරුල්ලා',
        'en': 'Chirpy Bird',
        'color': const Color(0xFFFACC15),
        'speech': 'Chirpy bird! Sweet morning melody!',
      },
      {
        'emoji': '🎁',
        'name': 'රන් තෑග්ග',
        'en': 'Lucky Gift',
        'color': const Color(0xFFE11D48),
        'speech': 'Lucky surprise gift! Bonus points!',
        'isBonus': true,
      },
    ],
    // Theme 1: Sweet Garden Fruits (මිහිරි පළතුරු)
    [
      {
        'emoji': '🍓',
        'name': 'ස්ට්‍රෝබෙරි',
        'en': 'Sweet Strawberry',
        'color': const Color(0xFFE11D48),
        'speech': 'Sweet strawberry! Delicious!',
      },
      {
        'emoji': '🥭',
        'name': 'ඉදුණු අඹ',
        'en': 'Golden Mango',
        'color': const Color(0xFFF59E0B),
        'speech': 'Juicy golden mango! Fresh and sweet!',
      },
      {
        'emoji': '🍉',
        'name': 'පැණි කොමඩු',
        'en': 'Crisp Melon',
        'color': const Color(0xFF10B981),
        'speech': 'Refreshing sweet watermelon!',
      },
      {
        'emoji': '🍍',
        'name': 'රන් අන්නාසි',
        'en': 'Ripe Pineapple',
        'color': const Color(0xFFFACC15),
        'speech': 'Sweet golden pineapple!',
      },
      {
        'emoji': '🍇',
        'name': 'මිදි පොකුර',
        'en': 'Juicy Grapes',
        'color': const Color(0xFF8B5CF6),
        'speech': 'Delicious juicy grapes!',
      },
      {
        'emoji': '🌟',
        'name': 'රන් තරුව',
        'en': 'Magic Star',
        'color': const Color(0xFFF59E0B),
        'speech': 'Magic Golden Star bonus!',
        'isBonus': true,
      },
    ],
    // Theme 2: Golden Treasures (වාසනාවන්ත මැණික්)
    [
      {
        'emoji': '💎',
        'name': 'දිදුලන මැණික',
        'en': 'Sparkle Diamond',
        'color': const Color(0xFF38BDF8),
        'speech': 'Sparkling diamond! Beautiful shine!',
      },
      {
        'emoji': '🪙',
        'name': 'රන් කාසිය',
        'en': 'Golden Coin',
        'color': const Color(0xFFF59E0B),
        'speech': 'Lucky gold coin! Great blessing!',
      },
      {
        'emoji': '👑',
        'name': 'රන් ඔටුන්න',
        'en': 'Royal Crown',
        'color': const Color(0xFFEAB308),
        'speech': 'Royal golden crown of happiness!',
      },
      {
        'emoji': '🌈',
        'name': 'සුන්දර දේදුන්න',
        'en': 'Magic Rainbow',
        'color': const Color(0xFF8B5CF6),
        'speech': 'Peaceful magic rainbow in the sky!',
      },
      {
        'emoji': '⭐',
        'name': 'වාසනා තරුව',
        'en': 'Lucky Star',
        'color': const Color(0xFFFACC15),
        'speech': 'Shining lucky star!',
      },
      {
        'emoji': '🏆',
        'name': 'රන් කුසලානය',
        'en': 'Golden Trophy',
        'color': const Color(0xFFD97706),
        'speech': 'Grand Champion Trophy bonus!',
        'isBonus': true,
      },
    ],
  ];

  final List<Map<String, String>> _cheers = [
    {
      'si': 'ඔබගේ ආදරණීය ස්පර්ශයට සුරතලුන් අතිශයින් සතුටු වේ!',
      'en':
          'Your loving care makes all your playful pet friends jump with joy!',
    },
    {
      'si': 'සතුටින් පිරි ක්‍රීඩාවෙන් සිතට මහත් ප්‍රබෝධයක් හා ශක්තියක් ලැබේ!',
      'en': 'Engaging in lighthearted play refreshes your vitality and warms your heart!',
    },
    {
      'si': 'ඔබ අද දවසේ ඉතාම දක්ෂ සුරතල් මිතුරාය! දිගටම සතුටින් ඉන්න!',
      'en': 'You are a wonderful champion friend today! Keep smiling brightly!',
    },
    {
      'si': 'සෑම සිනහවක්ම ශරීරයේ රුධිර ගමනාගමනය හා සුවය වැඩිදියුණු කරයි!',
      'en': 'Every burst of cheerful laughter enhances relaxation and positive wellbeing!',
    },
  ];

  @override
  void initState() {
    super.initState();
    _initTts();
    _burrows = List.generate(6, (i) => _BurrowSpot(id: i));
    _startTimer();
    _spawnRandomFriend(); // Instant first friendly character!
    _startSpawner();
    _startParticleTicker();
  }

  Future<void> _initTts() async {
    try {
      await _tts.setLanguage('en-US');
      await _tts.setSpeechRate(0.44);
      await _tts.setPitch(1.05);
    } catch (_) {}
  }

  void _startTimer() {
    _sessionTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      if (_secondsRemaining > 0) {
        setState(() => _secondsRemaining--);
      } else {
        t.cancel();
        _celebrateCompletion();
      }
    });
  }

  void _startSpawner() {
    _spawnerTimer = Timer.periodic(const Duration(milliseconds: 1400), (t) {
      if (!mounted) return;
      _spawnRandomFriend();
    });
  }

  void _startParticleTicker() {
    _fxTicker = Timer.periodic(const Duration(milliseconds: 32), (t) {
      if (!mounted) return;
      if (_sparkles.isEmpty) return;
      setState(() {
        for (int i = _sparkles.length - 1; i >= 0; i--) {
          final s = _sparkles[i];
          s.offsetY -= 2.2;
          s.opacity -= 0.04;
          if (s.opacity <= 0.05) {
            _sparkles.removeAt(i);
          }
        }
      });
    });
  }

  void _spawnRandomFriend() {
    final available = _burrows.where((b) => !b.isUp).toList();
    if (available.isEmpty) return;

    final random = Random();
    final countToSpawn = (available.length >= 3 && random.nextBool()) ? 2 : 1;

    for (int k = 0; k < countToSpawn; k++) {
      if (available.isEmpty) break;
      final spot = available.removeAt(random.nextInt(available.length));
      final currentList = _themes[_activeThemeIndex];
      final item = currentList[random.nextInt(currentList.length)];

      setState(() {
        spot.isUp = true;
        spot.isTapped = false;
        spot.item = item;
      });

      // Elder-friendly duration: stays visible for 2.6 to 3.2 seconds so elders never feel rushed!
      final stayDuration = 2600 + random.nextInt(600);
      spot.hideTimer?.cancel();
      spot.hideTimer = Timer(Duration(milliseconds: stayDuration), () {
        if (!mounted) return;
        if (spot.isUp && !spot.isTapped) {
          setState(() {
            spot.isUp = false;
            if (_streak > 0) _streak--;
          });
        }
      });
    }
  }

  void _tapBurrow(_BurrowSpot spot, double tapX, double tapY) {
    if (!spot.isUp || spot.isTapped) return;

    final item = spot.item;
    if (item == null) return;

    spot.hideTimer?.cancel();

    final isBonus = item['isBonus'] == true;
    final int points = (isBonus ? 30 : 15) * (_streak >= 3 ? 2 : 1);

    setState(() {
      spot.isTapped = true;
      _score += points;
      _cuddlesCollected++;
      _streak++;

      // Heartwarming affirmation update
      final c = _cheers[_cuddlesCollected % _cheers.length];
      _activeAffirmationSinhala = c['si']!;
      _activeAffirmation = c['en']!;

      // Add cheerful floating particle
      _sparkles.add(
        _FloatingSparkleEffect(
          text: '+$points ${item['emoji']}',
          x: tapX,
          y: tapY,
        ),
      );

      // Level Progression: Level up every 8 cuddles!
      if (_cuddlesCollected % 8 == 0) {
        _level++;
      }
    });

    // Speak encouraging prompt
    final speechText = item['speech'] as String? ?? 'Good job! Wonderful!';
    try {
      _tts.speak(speechText);
    } catch (_) {}

    // Burrow hides gently after celebratory reaction
    Future.delayed(const Duration(milliseconds: 320), () {
      if (!mounted) return;
      setState(() {
        spot.isUp = false;
        spot.isTapped = false;
      });
    });
  }

  void _celebrateCompletion() {
    _sessionTimer?.cancel();
    _spawnerTimer?.cancel();
    _fxTicker?.cancel();

    final now = DateTime.now();
    final hour = now.hour > 12
        ? now.hour - 12
        : (now.hour == 0 ? 12 : now.hour);
    final ampm = now.hour >= 12 ? 'PM' : 'AM';
    final dateStr =
        '${now.day} Oct ${now.year}, ${hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')} $ampm';

    final gameTitle = _activeThemeIndex == 1
        ? 'Sweet Garden Fruits & Joy Play (මිහිරි පළතුරු උයන)'
        : (_activeThemeIndex == 2
              ? 'Lucky Treasures & Joy Gems (රන් තෑගි සහ මැණික්)'
              : 'Playful Pet Friends & Joy Garden (සතුටු සුරතල් මිතුරු උයන)');

    CarePlansService.recordCompletedSession(
      songTitle: gameTitle,
      songArtist: '15-Min Emotional Wellness Game',
      dateText: dateStr,
      durationText: '15 Mins',
      residentName: widget.elderName,
      residentId: 1,
    );

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: const BoxDecoration(
                color: Color(0xFFE0F2FE),
                shape: BoxShape.circle,
              ),
              child: Text(
                _activeThemeIndex == 0
                    ? '🐶'
                    : (_activeThemeIndex == 1 ? '🍓' : '💎'),
                style: const TextStyle(fontSize: 48),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              _activeThemeIndex == 1
                  ? '🎉 Garden Fruit Harvest Champion!'
                  : (_activeThemeIndex == 2
                        ? '🎉 Royal Treasure Champion!'
                        : '🎉 Pet Paradise Champion!'),
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: AppColors.navy,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'ඔබ $_cuddlesCollected වරක් සහභාගී වී ලකුණු $_score ක් උපයා ගත්තා! මෙම තොරතුරු සත්කාරක වාර්තාවට (Caregiver Emotional Wellness), සත්කාර සැලැස්මට (Care Plans) සහ සමාජ විගණනයට (Social Isolation අඩු කරමින්) සාර්ථකව යොමු කරන ලදී.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.body,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFF0FDF4),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFBBF7D0)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    LucideIcons.sparkles,
                    size: 18,
                    color: Color(0xFF16A34A),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Level $_level Champion ⭐ (+150 Joy Points)',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF15803D),
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            ElevatedButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                widget.onComplete(150);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0284C7),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
              ),
              child: const Text(
                'Continue (ඉදිරියට යන්න)',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatTimer(int sec) {
    final m = sec ~/ 60;
    final s = sec % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    _sessionTimer?.cancel();
    _spawnerTimer?.cancel();
    _fxTicker?.cancel();
    for (final b in _burrows) {
      b.hideTimer?.cancel();
    }
    _tts.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final progressToNextLevel = (_cuddlesCollected % 8) / 8.0;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Unified CAREVORA Status & Timer Bar (single Back button is in top bar)
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.90),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFDCD3F8)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            LucideIcons.clock,
                            size: 15,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '15-Min Session: ${_formatTimer(_secondsRemaining)}',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: AppColors.navy,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.lavenderBg.withValues(alpha: 0.94),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFDCD3F8)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Lvl $_level',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primary,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            '⭐ $_cuddlesCollected ($_score pts)',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: AppColors.navy,
                            ),
                          ),
                          if (_streak >= 2) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: const Color(0xFFDCD3F8),
                                ),
                              ),
                              child: Text(
                                '${_streak}x',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                ElevatedButton.icon(
                  onPressed: _celebrateCompletion,
                  icon: const Icon(LucideIcons.checkCheck, size: 15),
                  label: const Text(
                    'Finish Early ✓',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Clean CAREVORA Instruction & Level Progress Banner
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.90),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFFDCD3F8), width: 1.3),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.navy.withValues(alpha: 0.04),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.lavenderBg,
                      shape: BoxShape.circle,
                      border: Border.all(color: const Color(0xFFE9E1FF)),
                    ),
                    child: Text(
                      _activeThemeIndex == 0
                          ? '🐶'
                          : (_activeThemeIndex == 1 ? '🍓' : '💎'),
                      style: const TextStyle(fontSize: 22),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _activeAffirmationSinhala,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: AppColors.navy,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _activeAffirmation,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.muted,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        'Level Progress: ${(_cuddlesCollected % 8)}/8',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(height: 5),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: SizedBox(
                          width: 96,
                          height: 8,
                          child: LinearProgressIndicator(
                            value: progressToNextLevel,
                            backgroundColor: AppColors.lavenderBg,
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              AppColors.primary,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Responsive Theme Switcher Pills (Pets, Fruits, Treasures)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text(
                  'Choose Theme (තේමාව තෝරන්න):',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                  ),
                ),
                _buildThemePill(0, '🐶 Fluffy Pets (සුරතල් සතුන්)'),
                _buildThemePill(1, '🍓 Sweet Fruits (පළතුරු උයන)'),
                _buildThemePill(2, '💎 Lucky Treasures (රන් තෑගි)'),
              ],
            ),
            const SizedBox(height: 14),

            // Calm CAREVORA Garden Canvas (6 Consistent Activity Cards)
            ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.86),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: const Color(0xFFDCD3F8),
                    width: 1.4,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.navy.withValues(alpha: 0.05),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Stack(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(22, 18, 22, 22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.lavenderBg,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: const Color(0xFFE9E1FF),
                                ),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    LucideIcons.sparkles,
                                    size: 14,
                                    color: AppColors.primary,
                                  ),
                                  SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      'Tap the friendly surprises as they appear! (මතුවන විට ස්පර්ශ කරන්න)',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.navy,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),

                          // 6 Cozy Garden Burrows Grid
                          LayoutBuilder(
                            builder: (ctx, constraints) {
                              final isWide = constraints.maxWidth > 700;
                              final crossAxisCount = isWide ? 3 : 2;
                              final childAspectRatio = isWide ? 1.3 : 1.15;

                              return GridView.builder(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                gridDelegate:
                                    SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: crossAxisCount,
                                      crossAxisSpacing: 20,
                                      mainAxisSpacing: 18,
                                      childAspectRatio: childAspectRatio,
                                    ),
                                itemCount: _burrows.length,
                                itemBuilder: (context, index) {
                                  final burrow = _burrows[index];
                                  return _buildBurrowPot(burrow);
                                },
                              );
                            },
                          ),
                        ],
                      ),
                    ),

                    // Floating Particle Sparkles (+Points, Emojis)
                    ..._sparkles.map((s) {
                      return Positioned(
                        left: s.x,
                        top: s.y + s.offsetY,
                        child: IgnorePointer(
                          child: Opacity(
                            opacity: s.opacity.clamp(0.0, 1.0),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: const Color(0xFFF59E0B),
                                  width: 1.5,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.12),
                                    blurRadius: 10,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: Text(
                                s.text,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFFD97706),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 14),

            // Quick Comforting Note for Elders
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.90),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFDCD3F8)),
              ),
              child: const Row(
                children: [
                  Icon(LucideIcons.smile, size: 18, color: AppColors.primary),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'There is no rush! Tap gently whenever your cute pet friends pop their heads up. Enjoy the playful smiles, cuddles, and joyful music.',
                      style: TextStyle(fontSize: 12.5, color: AppColors.body),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildThemePill(int index, String title) {
    final bool isSelected = _activeThemeIndex == index;
    return InkWell(
      onTap: () {
        setState(() {
          _activeThemeIndex = index;
          for (final b in _burrows) {
            b.isUp = false;
            b.isTapped = false;
            b.item = null;
            b.hideTimer?.cancel();
          }
        });
        _spawnRandomFriend();
      },
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.primary
              : Colors.white.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? AppColors.primary : const Color(0xFFDCD3F8),
          ),
        ),
        child: Text(
          title,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: isSelected ? Colors.white : AppColors.navy,
          ),
        ),
      ),
    );
  }

  Widget _buildWaitingSpot() {
    final String iconEmoji;
    final String spotTitle;
    final String spotSinhala;
    if (_activeThemeIndex == 1) {
      iconEmoji = '🌱';
      spotTitle = 'Garden Patch';
      spotSinhala = 'පළතුරු පාත්තිය';
    } else if (_activeThemeIndex == 2) {
      iconEmoji = '✨';
      spotTitle = 'Lucky Spot';
      spotSinhala = 'වාසනා තැන';
    } else {
      iconEmoji = '🐾';
      spotTitle = 'Cozy Nest';
      spotSinhala = 'මිතුරු කූඩුව';
    }

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 50,
          height: 50,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.9),
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 6,
              ),
            ],
          ),
          alignment: Alignment.center,
          child: Text(iconEmoji, style: const TextStyle(fontSize: 24)),
        ),
        const SizedBox(height: 6),
        Text(
          spotSinhala,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: AppColors.navy,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          spotTitle,
          style: const TextStyle(fontSize: 11, color: AppColors.muted),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(
            color: AppColors.lavenderBg,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFFE9E1FF)),
          ),
          child: const Text(
            'Waiting... (සූදානම්)',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: AppColors.primary,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildActiveSpot(Map<String, dynamic> item, bool isTapped) {
    final itemColor = item['color'] as Color? ?? const Color(0xFFF59E0B);
    final isBonus = item['isBonus'] == true;

    return AnimatedScale(
      scale: isTapped ? 1.15 : 1.0,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutBack,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 62,
            height: 62,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              border: Border.all(
                color: itemColor.withValues(alpha: 0.4),
                width: 2,
              ),
              boxShadow: [
                BoxShadow(
                  color: itemColor.withValues(alpha: 0.25),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            alignment: Alignment.center,
            child: Text(
              item['emoji'] as String? ?? '🐶',
              style: const TextStyle(fontSize: 34),
            ),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: itemColor, width: 1.2),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 4,
                ),
              ],
            ),
            child: Text(
              '${item['name']} • ${item['en']}',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: itemColor,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              gradient: isBonus
                  ? const LinearGradient(
                      colors: [Color(0xFFF59E0B), Color(0xFFE11D48)],
                    )
                  : LinearGradient(
                      colors: [itemColor, itemColor.withValues(alpha: 0.85)],
                    ),
              borderRadius: BorderRadius.circular(10),
              boxShadow: [
                BoxShadow(
                  color: itemColor.withValues(alpha: 0.3),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isBonus ? LucideIcons.sparkles : LucideIcons.heart,
                  size: 11,
                  color: Colors.white,
                ),
                const SizedBox(width: 4),
                Text(
                  isBonus ? 'BONUS +30 PTS!' : 'TAP ME! (+15)',
                  style: const TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    letterSpacing: 0.3,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBurrowPot(_BurrowSpot burrow) {
    final bool hasItem = burrow.isUp && burrow.item != null;
    final item = burrow.item;
    final itemColor = item != null
        ? (item['color'] as Color? ?? const Color(0xFFF59E0B))
        : const Color(0xFF86EFAC);

    return LayoutBuilder(
      builder: (context, constraints) {
        return GestureDetector(
          onTapDown: (details) {
            final box = context.findRenderObject() as RenderBox?;
            if (box != null) {
              final localPos = box.globalToLocal(details.globalPosition);
              _tapBurrow(burrow, localPos.dx, localPos.dy);
            } else {
              _tapBurrow(
                burrow,
                constraints.maxWidth / 2,
                constraints.maxHeight / 2,
              );
            }
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            decoration: BoxDecoration(
              color: hasItem
                  ? AppColors.lavenderBg.withValues(alpha: 0.92)
                  : Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: hasItem ? AppColors.primary : const Color(0xFFDCD3F8),
                width: hasItem ? 2.2 : 1.3,
              ),
              boxShadow: [
                BoxShadow(
                  color: AppColors.navy.withValues(
                    alpha: hasItem ? 0.09 : 0.04,
                  ),
                  blurRadius: hasItem ? 16 : 8,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(19),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Bottom Soil / Meadow Rim Bed
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    child: Container(
                      height: 12,
                      decoration: BoxDecoration(
                        color: hasItem
                            ? itemColor.withValues(alpha: 0.2)
                            : const Color(0xFF16A34A).withValues(alpha: 0.12),
                      ),
                    ),
                  ),

                  // Center Content (either active item or waiting spot)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    child: hasItem
                        ? _buildActiveSpot(item!, burrow.isTapped)
                        : _buildWaitingSpot(),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
