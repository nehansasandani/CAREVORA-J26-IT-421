import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/theme/app_colors.dart';

/// Persistent marks, stars, best scores, daily streaks & achievements
/// for each elder playing Emotional Wellness Games.
class EmotionalGamesProgress {
  final int totalMarks;
  final int totalSessions;
  final int playedToday;
  final int dailyStreak;
  final String? lastPlayedDate;
  final Map<String, int> bestScores;
  final Map<String, int> bestStars;
  final List<Map<String, dynamic>> recentScores;

  const EmotionalGamesProgress({
    this.totalMarks = 0,
    this.totalSessions = 0,
    this.playedToday = 0,
    this.dailyStreak = 0,
    this.lastPlayedDate,
    this.bestScores = const {},
    this.bestStars = const {},
    this.recentScores = const [],
  });

  int get totalStars =>
      bestStars.values.fold<int>(0, (sum, stars) => sum + stars);

  int bestScoreFor(String gameId) => bestScores[gameId] ?? 0;

  int bestStarsFor(String gameId) => bestStars[gameId] ?? 0;

  Map<String, dynamic> toJson() => {
    'totalMarks': totalMarks,
    'totalSessions': totalSessions,
    'playedToday': playedToday,
    'dailyStreak': dailyStreak,
    'lastPlayedDate': lastPlayedDate,
    'bestScores': bestScores,
    'bestStars': bestStars,
    'recentScores': recentScores,
  };

  factory EmotionalGamesProgress.fromJson(Map<String, dynamic> json) {
    final rawScores = json['bestScores'];
    final scores = <String, int>{};
    if (rawScores is Map) {
      rawScores.forEach((k, v) {
        if (v is num) scores[k.toString()] = v.toInt();
      });
    }

    final rawStars = json['bestStars'];
    final stars = <String, int>{};
    if (rawStars is Map) {
      rawStars.forEach((k, v) {
        if (v is num) stars[k.toString()] = v.toInt();
      });
    }

    final rawRecent = json['recentScores'];
    final recent = <Map<String, dynamic>>[];
    if (rawRecent is List) {
      for (final item in rawRecent) {
        if (item is Map) {
          recent.add(Map<String, dynamic>.from(item));
        }
      }
    }

    return EmotionalGamesProgress(
      totalMarks: (json['totalMarks'] as num?)?.toInt() ?? 0,
      totalSessions: (json['totalSessions'] as num?)?.toInt() ?? 0,
      playedToday: (json['playedToday'] as num?)?.toInt() ?? 0,
      dailyStreak: (json['dailyStreak'] as num?)?.toInt() ?? 0,
      lastPlayedDate: json['lastPlayedDate'] as String?,
      bestScores: scores,
      bestStars: stars,
      recentScores: recent,
    );
  }
}

class EmotionalGamesProgressStore {
  static String _key(String elderKey) =>
      'carevora_emotional_games_progress_v1_$elderKey';

  static String _todayKey() {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  static String _yesterdayKey() {
    final y = DateTime.now().subtract(const Duration(days: 1));
    return '${y.year}-${y.month.toString().padLeft(2, '0')}-${y.day.toString().padLeft(2, '0')}';
  }

  static Future<EmotionalGamesProgress> load(String elderKey) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key(elderKey));
      if (raw == null || raw.isEmpty) {
        return const EmotionalGamesProgress();
      }
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        final loaded = EmotionalGamesProgress.fromJson(decoded);
        final today = _todayKey();
        if (loaded.lastPlayedDate != today) {
          return EmotionalGamesProgress(
            totalMarks: loaded.totalMarks,
            totalSessions: loaded.totalSessions,
            playedToday: 0,
            dailyStreak: loaded.lastPlayedDate == _yesterdayKey()
                ? loaded.dailyStreak
                : 0,
            lastPlayedDate: loaded.lastPlayedDate,
            bestScores: loaded.bestScores,
            bestStars: loaded.bestStars,
            recentScores: loaded.recentScores,
          );
        }
        return loaded;
      }
    } catch (_) {}
    return const EmotionalGamesProgress();
  }

  static Future<EmotionalGamesProgress> recordGameResult({
    required String elderKey,
    required String gameId,
    required String gameTitleEn,
    required String gameTitleSi,
    required int marksEarned,
    int? starsEarned,
  }) async {
    final current = await load(elderKey);
    final safeMarks = marksEarned < 0 ? 0 : marksEarned;
    final computedStars =
        starsEarned ??
        (safeMarks >= 120
            ? 3
            : (safeMarks >= 60 ? 2 : (safeMarks > 0 ? 1 : 0)));

    final today = _todayKey();
    final yesterday = _yesterdayKey();
    int nextStreak = current.dailyStreak;
    int nextPlayedToday = current.playedToday;

    if (current.lastPlayedDate == today) {
      nextPlayedToday += 1;
      if (nextStreak == 0) nextStreak = 1;
    } else if (current.lastPlayedDate == yesterday) {
      nextPlayedToday = 1;
      nextStreak += 1;
    } else {
      nextPlayedToday = 1;
      nextStreak = 1;
    }

    final updatedScores = Map<String, int>.from(current.bestScores);
    if (safeMarks > (updatedScores[gameId] ?? 0)) {
      updatedScores[gameId] = safeMarks;
    }

    final updatedStars = Map<String, int>.from(current.bestStars);
    if (computedStars > (updatedStars[gameId] ?? 0)) {
      updatedStars[gameId] = computedStars;
    }

    final updatedRecent = <Map<String, dynamic>>[
      {
        'gameId': gameId,
        'titleEn': gameTitleEn,
        'titleSi': gameTitleSi,
        'marks': safeMarks,
        'stars': computedStars,
        'date': today,
      },
      ...current.recentScores,
    ].take(8).toList();

    final updated = EmotionalGamesProgress(
      totalMarks: current.totalMarks + safeMarks,
      totalSessions: current.totalSessions + 1,
      playedToday: nextPlayedToday,
      dailyStreak: nextStreak,
      lastPlayedDate: today,
      bestScores: updatedScores,
      bestStars: updatedStars,
      recentScores: updatedRecent,
    );

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key(elderKey), jsonEncode(updated.toJson()));
    } catch (_) {}

    return updated;
  }
}

/// Shared premium animated liquid-glass completion & reward card used across CAREVORA Emotional Games.
class EmotionalGameCompletionCard extends StatefulWidget {
  final bool isSinhala;
  final String gameTitle;
  final int marks;
  final int stars;
  final String praiseMessage;
  final Color primaryColor;
  final String? imageAsset;
  final VoidCallback onPlayAgain;
  final VoidCallback onCollectAndReturn;

  const EmotionalGameCompletionCard({
    super.key,
    required this.isSinhala,
    required this.gameTitle,
    required this.marks,
    required this.stars,
    required this.praiseMessage,
    required this.primaryColor,
    this.imageAsset,
    required this.onPlayAgain,
    required this.onCollectAndReturn,
  });

  @override
  State<EmotionalGameCompletionCard> createState() =>
      _EmotionalGameCompletionCardState();
}

class _EmotionalGameCompletionCardState
    extends State<EmotionalGameCompletionCard>
    with TickerProviderStateMixin {
  AnimationController? _liquidCtrl;
  AnimationController? _enterCtrl;

  @override
  void initState() {
    super.initState();
    final isTest = WidgetsBinding.instance.runtimeType.toString().contains(
      'Test',
    );
    if (!isTest) {
      _liquidCtrl = AnimationController(
        vsync: this,
        duration: const Duration(seconds: 6),
      )..repeat();
      _enterCtrl = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 520),
      )..forward();
    }
  }

  @override
  void dispose() {
    _liquidCtrl?.dispose();
    _enterCtrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isSinhala = widget.isSinhala;
    final gameTitle = widget.gameTitle;
    final marks = widget.marks;
    final stars = widget.stars;
    final praiseMessage = widget.praiseMessage;
    final primaryColor = widget.primaryColor;
    final onPlayAgain = widget.onPlayAgain;
    final onCollectAndReturn = widget.onCollectAndReturn;
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    final card = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 740),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(34),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.85),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.09),
                blurRadius: 36,
                offset: const Offset(0, 16),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(32),
            child: Stack(
              children: [
                // Outer flowing liquid-glass backdrop underneath & around the card
                Positioned.fill(
                  child: (_liquidCtrl != null && !reduceMotion)
                      ? AnimatedBuilder(
                          animation: _liquidCtrl!,
                          builder: (context, _) => CustomPaint(
                            painter: _LiquidGlassBackdropPainter(
                              phase: _liquidCtrl!.value * 2 * math.pi,
                            ),
                          ),
                        )
                      : CustomPaint(
                          painter: _LiquidGlassBackdropPainter(phase: 0.6),
                        ),
                ),
                Positioned.fill(
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            AppColors.lavenderBg.withValues(alpha: 0.52),
                            Colors.white.withValues(alpha: 0.36),
                            AppColors.lavenderBg.withValues(alpha: 0.48),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                      ),
                    ),
                  ),
                ),
                // Inner crisp translucent CAREVORA completion card
                Padding(
                  padding: const EdgeInsets.all(6),
                  child: Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.88),
                      borderRadius: BorderRadius.circular(26),
                      border: Border.all(
                        color: const Color(0xFFDCD3F8).withValues(alpha: 0.9),
                        width: 1.3,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.navy.withValues(alpha: 0.06),
                          blurRadius: 20,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 28,
                        vertical: 34,
                      ),
                      child: Column(
                        children: [
                          Container(
                            width: 78,
                            height: 78,
                            decoration: BoxDecoration(
                              color: AppColors.lavenderBg,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: const Color(0xFFDCD3F8),
                                width: 2,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.primary.withValues(
                                    alpha: 0.14,
                                  ),
                                  blurRadius: 16,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: const Center(
                              child: Text('🏆', style: TextStyle(fontSize: 38)),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            isSinhala
                                ? 'නියමයි! ඔබ සාර්ථකව ක්‍රීඩාව අවසන් කළා!'
                                : 'Wonderful! You Did It!',
                            style: const TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w900,
                              color: AppColors.navy,
                              letterSpacing: -0.3,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            isSinhala
                                ? 'ඔබ ලබාගත් මේ ජයග්‍රහණය ගැන අපට සතුටුයි!'
                                : 'You made this moment special. Well done!',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: AppColors.body,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            gameTitle,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primary,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 18),
                          // Staggered Star Rating Row
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: List.generate(3, (i) {
                              final earned = i < stars;
                              return Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                ),
                                child: TweenAnimationBuilder<double>(
                                  tween: Tween<double>(begin: 0.0, end: 1.0),
                                  duration: Duration(
                                    milliseconds: 350 + (i * 180),
                                  ),
                                  curve: Curves.easeOutBack,
                                  builder: (context, t, child) => Opacity(
                                    opacity: t.clamp(0.0, 1.0),
                                    child: Transform.scale(
                                      scale: 0.5 + (0.5 * t),
                                      child: child,
                                    ),
                                  ),
                                  child: Icon(
                                    earned
                                        ? Icons.star_rounded
                                        : Icons.star_outline_rounded,
                                    size: 46,
                                    color: earned
                                        ? const Color(0xFFD99B26)
                                        : const Color(0xFFCBD5E1),
                                  ),
                                ),
                              );
                            }),
                          ),
                          const SizedBox(height: 18),
                          // Smooth Count-Up Marks Pill
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 28,
                              vertical: 14,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.96),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: const Color(0xFFDCD3F8),
                                width: 1.4,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.navy.withValues(alpha: 0.06),
                                  blurRadius: 12,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Column(
                              children: [
                                Text(
                                  isSinhala
                                      ? 'ඔබ ලබාගත් ලකුණු'
                                      : 'MARKS EARNED',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.muted,
                                    letterSpacing: 0.6,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                TweenAnimationBuilder<int>(
                                  tween: IntTween(begin: 0, end: marks),
                                  duration: const Duration(milliseconds: 650),
                                  curve: Curves.easeOutCubic,
                                  builder: (context, val, _) => Text(
                                    isSinhala ? '+$val ලකුණු' : '+$val Marks',
                                    style: const TextStyle(
                                      fontSize: 32,
                                      fontWeight: FontWeight.w900,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 520),
                            child: Text(
                              praiseMessage,
                              style: const TextStyle(
                                fontSize: 14.5,
                                color: AppColors.body,
                                height: 1.5,
                                fontWeight: FontWeight.w600,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                          const SizedBox(height: 22),
                          Wrap(
                            spacing: 12,
                            runSpacing: 12,
                            alignment: WrapAlignment.center,
                            children: [
                              OutlinedButton.icon(
                                onPressed: onPlayAgain,
                                icon: const Icon(
                                  Icons.replay_rounded,
                                  size: 18,
                                ),
                                label: Text(
                                  isSinhala
                                      ? 'නැවත ක්‍රීඩා කරන්න'
                                      : 'Play Again',
                                  style: const TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppColors.primary,
                                  backgroundColor: Colors.white,
                                  side: const BorderSide(
                                    color: Color(0xFFDCD3F8),
                                    width: 1.5,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 22,
                                    vertical: 14,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                              ),
                              ElevatedButton.icon(
                                onPressed: onCollectAndReturn,
                                icon: const Icon(
                                  Icons.check_circle_outline_rounded,
                                  size: 19,
                                ),
                                label: Text(
                                  isSinhala
                                      ? 'ලකුණු එකතු කර ආපසු යන්න'
                                      : 'Collect Marks & Return',
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: primaryColor,
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 22,
                                    vertical: 14,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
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
              ],
            ),
          ),
        ),
      ),
    );

    if (_enterCtrl == null || reduceMotion) return card;
    return AnimatedBuilder(
      animation: _enterCtrl!,
      builder: (context, child) {
        final t = Curves.easeOutCubic.transform(_enterCtrl!.value);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, 18 * (1 - t)),
            child: Transform.scale(scale: 0.96 + (0.04 * t), child: child),
          ),
        );
      },
      child: card,
    );
  }
}

/// Full-page animated translucent liquid-glass background shown behind the
/// completion card across all 6 CAREVORA Emotional Games.
class EmotionalCompletionPageBackdrop extends StatefulWidget {
  const EmotionalCompletionPageBackdrop({super.key});

  @override
  State<EmotionalCompletionPageBackdrop> createState() =>
      _EmotionalCompletionPageBackdropState();
}

class _EmotionalCompletionPageBackdropState
    extends State<EmotionalCompletionPageBackdrop>
    with SingleTickerProviderStateMixin {
  AnimationController? _ctrl;

  @override
  void initState() {
    super.initState();
    final isTest = WidgetsBinding.instance.runtimeType.toString().contains(
      'Test',
    );
    if (!isTest) {
      _ctrl = AnimationController(
        vsync: this,
        duration: const Duration(seconds: 9),
      )..repeat();
    }
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return Stack(
      children: [
        Positioned.fill(
          child: (_ctrl != null && !reduceMotion)
              ? AnimatedBuilder(
                  animation: _ctrl!,
                  builder: (context, _) => CustomPaint(
                    painter: _FullPageLiquidGlassPainter(
                      phase: _ctrl!.value * 2 * math.pi,
                    ),
                  ),
                )
              : const CustomPaint(
                  painter: _FullPageLiquidGlassPainter(phase: 0.7),
                ),
        ),
        Positioned.fill(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.white.withValues(alpha: 0.10),
                    AppColors.lavenderBg.withValues(alpha: 0.08),
                    Colors.white.withValues(alpha: 0.14),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _FullPageLiquidGlassPainter extends CustomPainter {
  final double phase;

  const _FullPageLiquidGlassPainter({required this.phase});

  @override
  void paint(Canvas canvas, Size size) {
    // Luminous CAREVORA soft lavender-ivory canvas
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFF3EEFF), Color(0xFFFAF8FF), Color(0xFFECE4FF)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(Offset.zero & size),
    );

    // Sculptural liquid-glass orb 1 (top-left)
    final p1 = Offset(
      size.width * (0.12 + 0.04 * math.sin(phase)),
      size.height * (0.20 + 0.05 * math.cos(phase)),
    );
    final r1 = size.width * 0.24;
    canvas.drawCircle(
      p1,
      r1,
      Paint()
        ..shader = RadialGradient(
          colors: [
            AppColors.primary.withValues(alpha: 0.34),
            const Color(0xFF8B5CF6).withValues(alpha: 0.16),
            AppColors.primary.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(Rect.fromCircle(center: p1, radius: r1)),
    );

    // Sculptural liquid-glass orb 2 (bottom-right)
    final p2 = Offset(
      size.width * (0.88 + 0.04 * math.cos(phase)),
      size.height * (0.76 + 0.05 * math.sin(phase)),
    );
    final r2 = size.width * 0.28;
    canvas.drawCircle(
      p2,
      r2,
      Paint()
        ..shader = RadialGradient(
          colors: [
            AppColors.primaryDeep.withValues(alpha: 0.30),
            const Color(0xFFA78BFA).withValues(alpha: 0.16),
            AppColors.primaryDeep.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(Rect.fromCircle(center: p2, radius: r2)),
    );

    // Sculptural liquid-glass orb 3 (top-right)
    final p3 = Offset(
      size.width * (0.82 + 0.03 * math.sin(phase * 0.8)),
      size.height * (0.16 + 0.04 * math.cos(phase * 0.8)),
    );
    final r3 = size.width * 0.18;
    canvas.drawCircle(
      p3,
      r3,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFC4B5FD).withValues(alpha: 0.55),
            const Color(0xFFE9E1FF).withValues(alpha: 0.22),
            const Color(0xFFC4B5FD).withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromCircle(center: p3, radius: r3)),
    );

    // Graceful upper translucent liquid-glass canopy wave
    final topWave = Path()..moveTo(0, 0);
    final topCrest = Path();
    for (double x = 0; x <= size.width; x += 12) {
      final y =
          size.height * 0.16 +
          math.cos((x / size.width) * 1.9 * math.pi + phase * 0.8) * 20 +
          math.sin((x / size.width) * 1.2 * math.pi - phase * 0.5) * 10;
      topWave.lineTo(x, y);
      if (x == 0) {
        topCrest.moveTo(x, y);
      } else {
        topCrest.lineTo(x, y);
      }
    }
    topWave
      ..lineTo(size.width, 0)
      ..close();
    canvas.drawPath(
      topWave,
      Paint()
        ..shader = LinearGradient(
          colors: [
            const Color(0xFFE9E1FF).withValues(alpha: 0.52),
            Colors.white.withValues(alpha: 0.40),
          ],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      topCrest,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );

    // Flowing liquid-glass ribbon 1 (upper-mid sweep)
    final wave1 = Path()..moveTo(0, size.height);
    final wave1Crest = Path();
    for (double x = 0; x <= size.width; x += 12) {
      final y =
          size.height * 0.56 +
          math.sin((x / size.width) * 2.1 * math.pi + phase) * 32 +
          math.cos((x / size.width) * 1.3 * math.pi - phase * 0.7) * 18;
      wave1.lineTo(x, y);
      if (x == 0) {
        wave1Crest.moveTo(x, y);
      } else {
        wave1Crest.lineTo(x, y);
      }
    }
    wave1
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(
      wave1,
      Paint()
        ..shader = LinearGradient(
          colors: [
            AppColors.primary.withValues(alpha: 0.16),
            const Color(0xFFDDD6FE).withValues(alpha: 0.42),
            AppColors.primary.withValues(alpha: 0.14),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(Offset.zero & size),
    );
    // Specular glass highlight edge along wave 1
    canvas.drawPath(
      wave1Crest,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.78)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );

    // Flowing liquid-glass ribbon 2 (lower foreground sweep)
    final wave2 = Path()..moveTo(0, size.height);
    final wave2Crest = Path();
    for (double x = 0; x <= size.width; x += 12) {
      final y =
          size.height * 0.74 +
          math.cos((x / size.width) * 2.0 * math.pi - phase * 0.9) * 26 +
          math.sin((x / size.width) * 1.5 * math.pi + phase * 0.5) * 12;
      wave2.lineTo(x, y);
      if (x == 0) {
        wave2Crest.moveTo(x, y);
      } else {
        wave2Crest.lineTo(x, y);
      }
    }
    wave2
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(
      wave2,
      Paint()
        ..shader = LinearGradient(
          colors: [
            Colors.white.withValues(alpha: 0.55),
            const Color(0xFFE9E1FF).withValues(alpha: 0.58),
          ],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      wave2Crest,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.90)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );

    // Delicate floating translucent glass droplets around left & right edges
    final droplets = <List<double>>[
      [0.08, 0.34, 34, 1.0],
      [0.14, 0.68, 22, -1.2],
      [0.90, 0.32, 38, -0.9],
      [0.85, 0.62, 24, 1.1],
      [0.20, 0.16, 18, 0.8],
      [0.78, 0.84, 20, -1.0],
    ];
    for (final d in droplets) {
      final cx = size.width * d[0] + math.sin(phase * d[3]) * 10;
      final cy = size.height * d[1] + math.cos(phase * d[3]) * 10;
      final r = d[2];
      final center = Offset(cx, cy);
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.35, -0.35),
            colors: [
              Colors.white.withValues(alpha: 0.72),
              AppColors.lavenderBg.withValues(alpha: 0.35),
              AppColors.primary.withValues(alpha: 0.12),
            ],
          ).createShader(Rect.fromCircle(center: center, radius: r)),
      );
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.85)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
      // Inner optical specular highlight dot
      canvas.drawCircle(
        Offset(cx - r * 0.30, cy - r * 0.30),
        r * 0.18,
        Paint()..color = Colors.white.withValues(alpha: 0.85),
      );
    }

    // Refined crystalline 4-point starlight glints around outer perimeter
    final glints = <List<double>>[
      [0.12, 0.24, 9.0, 0.0],
      [0.88, 0.22, 10.0, 1.4],
      [0.09, 0.54, 7.5, 2.3],
      [0.91, 0.56, 8.5, 3.1],
      [0.18, 0.80, 8.0, 4.2],
      [0.82, 0.82, 9.0, 5.0],
    ];
    for (final g in glints) {
      final gx = size.width * g[0];
      final gy = size.height * g[1];
      final pulse = 0.55 + 0.45 * math.sin(phase * 1.5 + g[3]);
      final s = g[2] * (0.85 + 0.2 * pulse);
      final starPath = Path()
        ..moveTo(gx, gy - s)
        ..quadraticBezierTo(gx, gy, gx + s, gy)
        ..quadraticBezierTo(gx, gy, gx, gy + s)
        ..quadraticBezierTo(gx, gy, gx - s, gy)
        ..quadraticBezierTo(gx, gy, gx, gy - s)
        ..close();
      canvas.drawPath(
        starPath,
        Paint()..color = Colors.white.withValues(alpha: 0.55 + 0.40 * pulse),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _FullPageLiquidGlassPainter oldDelegate) =>
      oldDelegate.phase != phase;
}

class _LiquidGlassBackdropPainter extends CustomPainter {
  final double phase;

  const _LiquidGlassBackdropPainter({required this.phase});

  @override
  void paint(Canvas canvas, Size size) {
    final basePaint = Paint()..color = const Color(0xFFFAF9FF);
    canvas.drawRect(Offset.zero & size, basePaint);

    // Flowing translucent liquid orb 1 (top-right soft lavender)
    final c1 = Offset(
      size.width * (0.78 + 0.06 * math.sin(phase)),
      size.height * (0.22 + 0.06 * math.cos(phase)),
    );
    canvas.drawCircle(
      c1,
      size.width * 0.34,
      Paint()
        ..shader = RadialGradient(
          colors: [
            AppColors.primary.withValues(alpha: 0.22),
            AppColors.primary.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromCircle(center: c1, radius: size.width * 0.34)),
    );

    // Flowing translucent liquid orb 2 (bottom-left soft lilac)
    final c2 = Offset(
      size.width * (0.20 + 0.07 * math.cos(phase)),
      size.height * (0.78 + 0.05 * math.sin(phase)),
    );
    canvas.drawCircle(
      c2,
      size.width * 0.38,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFC4B5FD).withValues(alpha: 0.32),
            const Color(0xFFC4B5FD).withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromCircle(center: c2, radius: size.width * 0.38)),
    );

    // Gentle flowing liquid wave ribbon across the bottom
    final wavePath = Path()..moveTo(0, size.height);
    for (double x = 0; x <= size.width; x += 12) {
      final y =
          size.height * 0.72 +
          math.sin((x / size.width) * 2 * math.pi + phase) * 16 +
          math.cos((x / size.width) * 1.5 * math.pi - phase * 0.8) * 10;
      wavePath.lineTo(x, y);
    }
    wavePath
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(
      wavePath,
      Paint()..color = AppColors.lavenderBg.withValues(alpha: 0.65),
    );
  }

  @override
  bool shouldRepaint(covariant _LiquidGlassBackdropPainter oldDelegate) =>
      oldDelegate.phase != phase;
}

// ============================================================================
// NEW GAME 1: CALM BREATHING & JOY BUBBLE POND (සැනසුම් බුබුළු පොකුණ)
// ============================================================================
class _JoyBubbleItem {
  final int id;
  final String emoji;
  final String wordSi;
  final String wordEn;
  final int points;
  final Color color;
  final double xFraction; // 0.08 .. 0.82
  double yFraction; // 1.05 -> -0.15
  final double speed;
  final double size;
  bool popped = false;

  _JoyBubbleItem({
    required this.id,
    required this.emoji,
    required this.wordSi,
    required this.wordEn,
    required this.points,
    required this.color,
    required this.xFraction,
    required this.yFraction,
    required this.speed,
    required this.size,
  });
}

class CalmBubblesHarmonyGame extends StatefulWidget {
  final String elderName;
  final bool isSinhala;
  final VoidCallback onBack;
  final void Function(int marks, int stars) onComplete;
  final ValueChanged<bool>? onFinishedChanged;

  const CalmBubblesHarmonyGame({
    super.key,
    required this.elderName,
    required this.isSinhala,
    required this.onBack,
    required this.onComplete,
    this.onFinishedChanged,
  });

  @override
  State<CalmBubblesHarmonyGame> createState() => _CalmBubblesHarmonyGameState();
}

class _CalmBubblesHarmonyGameState extends State<CalmBubblesHarmonyGame> {
  static const int _roundSeconds = 60;
  final math.Random _rng = math.Random();

  final List<_JoyBubbleItem> _bubbles = [];
  int _nextId = 1;
  int _marks = 0;
  int _poppedCount = 0;
  int _combo = 0;
  int _secondsLeft = _roundSeconds;
  int _breathTick = 0;
  bool _isFinished = false;
  String? _lastPraise;
  Timer? _tickTimer;
  Timer? _clockTimer;

  static const List<Map<String, dynamic>> _bubbleCatalog = [
    {
      'emoji': '🌸',
      'si': 'සතුට',
      'en': 'Joy',
      'points': 10,
      'color': Color(0xFFEDE9FE), // Soft Lavender
    },
    {
      'emoji': '☀️',
      'si': 'ආලෝකය',
      'en': 'Warmth',
      'points': 15,
      'color': Color(0xFFFAF6EE), // Warm Cream
    },
    {
      'emoji': '🕊️',
      'si': 'සාමය',
      'en': 'Peace',
      'points': 15,
      'color': Color(0xFFEEF2FF), // Soft Periwinkle
    },
    {
      'emoji': '💛',
      'si': 'ආදරය',
      'en': 'Love',
      'points': 20,
      'color': Color(0xFFECFDF5), // Pale Sage
    },
    {
      'emoji': '🦋',
      'si': 'සැනසුම',
      'en': 'Calm',
      'points': 15,
      'color': Color(0xFFF3E8FF), // Soft Lilac
    },
    {
      'emoji': '⭐',
      'si': 'තරුව',
      'en': 'Star!',
      'points': 25,
      'color': Color(0xFFFFFFFF), // Crisp Pearl White
    },
  ];

  @override
  void initState() {
    super.initState();
    _startRound();
  }

  void _startRound() {
    _tickTimer?.cancel();
    _clockTimer?.cancel();
    setState(() {
      _bubbles.clear();
      _marks = 0;
      _poppedCount = 0;
      _combo = 0;
      _secondsLeft = _roundSeconds;
      _breathTick = 0;
      _isFinished = false;
      _lastPraise = null;
    });
    widget.onFinishedChanged?.call(false);

    for (int i = 0; i < 4; i++) {
      _spawnBubble(initialY: 0.25 + i * 0.2);
    }

    _tickTimer = Timer.periodic(const Duration(milliseconds: 50), (_) {
      if (!mounted || _isFinished) return;
      setState(() {
        for (final b in _bubbles) {
          b.yFraction -= b.speed;
        }
        _bubbles.removeWhere((b) => b.popped || b.yFraction < 0.03);
        if (_bubbles.length < 5 && _rng.nextDouble() < 0.14) {
          _spawnBubble();
        }
      });
    });

    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _isFinished) return;
      setState(() {
        _breathTick = (_breathTick + 1) % 10;
        if (_secondsLeft > 1) {
          _secondsLeft -= 1;
        } else {
          _secondsLeft = 0;
          _isFinished = true;
          _tickTimer?.cancel();
          _clockTimer?.cancel();
          widget.onFinishedChanged?.call(true);
        }
      });
    });
  }

  void _spawnBubble({double? initialY}) {
    final tpl = _bubbleCatalog[_rng.nextInt(_bubbleCatalog.length)];
    final isStar = tpl['emoji'] == '⭐';
    // Choose a horizontal lane that avoids overlapping existing bubbles
    const lanes = <double>[0.06, 0.24, 0.42, 0.60, 0.76];
    final usedLanes = _bubbles
        .where((b) => (b.yFraction - (initialY ?? 0.90)).abs() < 0.28)
        .map((b) => b.xFraction)
        .toList();
    final available = lanes
        .where((lane) => usedLanes.every((u) => (u - lane).abs() > 0.14))
        .toList();
    final chosenX = available.isNotEmpty
        ? available[_rng.nextInt(available.length)]
        : lanes[_rng.nextInt(lanes.length)];

    _bubbles.add(
      _JoyBubbleItem(
        id: _nextId++,
        emoji: tpl['emoji'] as String,
        wordSi: tpl['si'] as String,
        wordEn: tpl['en'] as String,
        points: tpl['points'] as int,
        color: tpl['color'] as Color,
        xFraction: chosenX,
        yFraction: initialY ?? 0.88,
        speed: isStar ? 0.0046 : (0.0032 + _rng.nextDouble() * 0.0018),
        size: isStar ? 92.0 : 84.0,
      ),
    );
  }

  void _popBubble(_JoyBubbleItem b) {
    if (b.popped || _isFinished) return;
    final bonus = _combo >= 4 ? 10 : (_combo >= 2 ? 5 : 0);
    final gained = b.points + bonus;
    setState(() {
      b.popped = true;
      _combo += 1;
      _poppedCount += 1;
      _marks += gained;
      _lastPraise = widget.isSinhala
          ? '${b.emoji} ${b.wordSi}! +$gained ලකුණු!'
          : '${b.emoji} ${b.wordEn}! +$gained marks!';
    });
  }

  void _finishNow() {
    _tickTimer?.cancel();
    _clockTimer?.cancel();
    setState(() => _isFinished = true);
    widget.onFinishedChanged?.call(true);
  }

  @override
  void dispose() {
    _tickTimer?.cancel();
    _clockTimer?.cancel();
    super.dispose();
  }

  String _breathPhaseLabel() {
    if (_breathTick < 4) {
      return widget.isSinhala
          ? '🌬️ සෙමින් හුස්ම ගන්න (Inhale)'
          : '🌬️ Breathe In Slowly';
    } else if (_breathTick < 6) {
      return widget.isSinhala ? '✨ මොහොතක් රඳවා ගන්න (Hold)' : '✨ Gently Hold';
    }
    return widget.isSinhala
        ? '🍃 සන්සුන්ව හුස්ම පිටකරන්න (Exhale)'
        : '🍃 Breathe Out Softly';
  }

  @override
  Widget build(BuildContext context) {
    final isSi = widget.isSinhala;
    final stars = _marks >= 180 ? 3 : (_marks >= 90 ? 2 : (_marks > 0 ? 1 : 0));

    if (_isFinished) {
      return EmotionalGameCompletionCard(
        isSinhala: isSi,
        gameTitle: isSi
            ? 'සැනසුම් බුබුළු පොකුණ (Calm Joy Bubbles)'
            : 'Calm Joy Bubbles Pond',
        marks: _marks,
        stars: stars == 0 ? 1 : stars,
        praiseMessage: isSi
            ? 'ඔබ සතුටු බුබුළු $_poppedCount ක් අල්ලාගෙන සිතට ලොකු සැනසීමක් එක් කරගත්තා!'
            : 'You popped $_poppedCount joyful bubbles and brought peaceful calm to your mind!',
        primaryColor: AppColors.primary,
        imageAsset: 'assets/images/emotional_wellness/calm_bubbles_pond_bg.jpg',
        onPlayAgain: _startRound,
        onCollectAndReturn: () =>
            widget.onComplete(_marks, stars == 0 ? 1 : stars),
      );
    }

    final isInhaling = _breathTick < 4;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Clean Score & Timer HUD (Single Back button lives in WellnessGameHeaderBanner)
            Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _hudBadge(
                  icon: Icons.star_rounded,
                  label: isSi ? 'ලකුණු: $_marks' : 'Marks: $_marks',
                  bg: AppColors.lavenderBg,
                  fg: AppColors.primary,
                ),
                _hudBadge(
                  icon: Icons.timer_outlined,
                  label: '${_secondsLeft}s',
                  bg: Colors.white,
                  fg: AppColors.navy,
                ),
                if (_combo >= 2)
                  _hudBadge(
                    icon: Icons.local_fire_department_rounded,
                    label: '${_combo}x',
                    bg: AppColors.lavenderBg,
                    fg: AppColors.primaryDeep,
                  ),
              ],
            ),
            const SizedBox(height: 16),

            // Breathing Lotus Companion Strip (Soft CAREVORA Editorial Surface)
            AnimatedContainer(
              duration: const Duration(milliseconds: 800),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              decoration: BoxDecoration(
                color: isInhaling ? AppColors.lavenderBg : Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: isInhaling
                      ? const Color(0xFFDCD3F8)
                      : const Color(0xFFE2E8F0),
                ),
              ),
              child: Row(
                children: [
                  AnimatedScale(
                    scale: isInhaling ? 1.15 : 0.92,
                    duration: const Duration(milliseconds: 900),
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                      child: const Center(
                        child: Text('🪷', style: TextStyle(fontSize: 22)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _breathPhaseLabel(),
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppColors.navy,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _lastPraise ??
                              (isSi
                                  ? 'ඉහළට පාවෙන සතුටු බුබුළු මත ඔබා ලකුණු එකතු කරන්න!'
                                  : 'Tap the floating joyful bubbles below to collect marks & calm!'),
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.body,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Serene Lotus Pond Gameplay Area with Safe Non-Overlapping Bubbles
            Container(
              width: double.infinity,
              height: 430,
              decoration: BoxDecoration(
                color: const Color(0xFFF8F6FF),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: const Color(0xFFDCD3F8), width: 1.3),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.navy.withValues(alpha: 0.05),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(21),
                child: LayoutBuilder(
                  builder: (context, box) {
                    return Stack(
                      children: [
                        Positioned.fill(
                          child: Image.asset(
                            'assets/images/emotional_wellness/calm_bubbles_pond_bg.jpg',
                            fit: BoxFit.cover,
                            alignment: Alignment.center,
                            errorBuilder: (_, _, _) => const DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    Color(0xFFF8F6FF),
                                    Color(0xFFFAF9F6),
                                  ],
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                ),
                              ),
                            ),
                          ),
                        ),
                        Positioned.fill(
                          child: IgnorePointer(
                            child: ColoredBox(
                              color: Colors.white.withValues(alpha: 0.36),
                            ),
                          ),
                        ),
                        // Floating interactive bubbles safely bounded inside pond
                        ..._bubbles.map((b) {
                          final left = (b.xFraction * (box.maxWidth - b.size))
                              .clamp(
                                14.0,
                                (box.maxWidth - b.size - 14.0).clamp(
                                  14.0,
                                  2000.0,
                                ),
                              );
                          final usableH = (box.maxHeight - b.size - 28.0).clamp(
                            40.0,
                            1000.0,
                          );
                          final top =
                              14.0 + (b.yFraction.clamp(0.0, 1.0) * usableH);
                          final edgeOpacity = b.yFraction < 0.12
                              ? (b.yFraction / 0.12).clamp(0.0, 1.0)
                              : 1.0;
                          return Positioned(
                            key: ValueKey('bubble_${b.id}'),
                            left: left,
                            top: top,
                            child: AnimatedOpacity(
                              opacity: edgeOpacity,
                              duration: const Duration(milliseconds: 120),
                              child: GestureDetector(
                                onTap: () => _popBubble(b),
                                child: MouseRegion(
                                  cursor: SystemMouseCursors.click,
                                  child: Container(
                                    width: b.size,
                                    height: b.size,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: b.color.withValues(alpha: 0.94),
                                      border: Border.all(
                                        color: AppColors.primary.withValues(
                                          alpha: 0.32,
                                        ),
                                        width: 1.6,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: AppColors.navy.withValues(
                                            alpha: 0.10,
                                          ),
                                          blurRadius: 12,
                                          offset: const Offset(0, 4),
                                        ),
                                      ],
                                    ),
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Text(
                                          b.emoji,
                                          style: const TextStyle(fontSize: 25),
                                        ),
                                        Text(
                                          isSi ? b.wordSi : b.wordEn,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.navy,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        Text(
                                          '+${b.points}',
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.primary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                      ],
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 14),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _finishNow,
                icon: const Icon(Icons.flag_outlined, size: 17),
                label: Text(
                  isSi
                      ? 'දැන් අවසන් කර ලකුණු ගන්න'
                      : 'Finish Round & Collect Marks',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _hudBadge({
    required IconData icon,
    required String label,
    required Color bg,
    required Color fg,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: fg.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: fg),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// NEW GAME 2: SMILE & HAPPY MOOD MATCH (සිනහව හා හැඟීම් ගැලපීම)
// ============================================================================
class _MoodScenario {
  final String emoji;
  final String sceneSi;
  final String sceneEn;
  final String correctMoodId;
  final String warmNoteSi;
  final String warmNoteEn;

  const _MoodScenario({
    required this.emoji,
    required this.sceneSi,
    required this.sceneEn,
    required this.correctMoodId,
    required this.warmNoteSi,
    required this.warmNoteEn,
  });
}

class HappyMoodMatchGame extends StatefulWidget {
  final String elderName;
  final bool isSinhala;
  final VoidCallback onBack;
  final void Function(int marks, int stars) onComplete;
  final ValueChanged<bool>? onFinishedChanged;

  const HappyMoodMatchGame({
    super.key,
    required this.elderName,
    required this.isSinhala,
    required this.onBack,
    required this.onComplete,
    this.onFinishedChanged,
  });

  @override
  State<HappyMoodMatchGame> createState() => _HappyMoodMatchGameState();
}

class _HappyMoodMatchGameState extends State<HappyMoodMatchGame> {
  int _roundIndex = 0;
  int _marks = 0;
  int _streak = 0;
  int _firstTryCorrect = 0;
  bool _hadWrongTryThisRound = false;
  bool _roundSolved = false;
  bool _isFinished = false;
  String? _feedbackText;
  bool _feedbackPositive = true;

  static const List<Map<String, dynamic>> _moodChoices = [
    {
      'id': 'joy',
      'emoji': '😊',
      'si': 'සතුට (Joy)',
      'en': 'Happy Joy',
      'color': Color(0xFFF59E0B),
    },
    {
      'id': 'peace',
      'emoji': '😌',
      'si': 'සැනසුම (Peace)',
      'en': 'Peaceful Calm',
      'color': Color(0xFF0D9488),
    },
    {
      'id': 'love',
      'emoji': '🥰',
      'si': 'ආදරය (Warm Love)',
      'en': 'Warm Love',
      'color': Color(0xFFDB2777),
    },
    {
      'id': 'gratitude',
      'emoji': '🙏',
      'si': 'කෘතඥතාව (Gratitude)',
      'en': 'Gratitude',
      'color': Color(0xFF7C3AED),
    },
  ];

  static const List<_MoodScenario> _allScenarios = [
    _MoodScenario(
      emoji: '👧💐',
      sceneSi: 'මුණුපුරෙකු සිනාසෙමින් දුවගෙන ඇවිත් ඔබට ලස්සන මල් පොකුරක් දී වැළඳගනී.',
      sceneEn: 'A grandchild runs over with a bright smile, hands you fresh flowers, and gives you a warm hug.',
      correctMoodId: 'love',
      warmNoteSi: 'ආදරණීය පවුලේ සෙනෙහස හදවත උණුසුම් කරයි! 💖',
      warmNoteEn: 'Family affection fills the heart with warmth! 💖',
    ),
    _MoodScenario(
      emoji: '🌅🐦',
      sceneSi: 'උදෑසන සිසිල් සුළඟ මැද කුරුල්ලන් ගී ගයන මල් උයනක නිස්කලංකව වාඩි වී සිටීම.',
      sceneEn: 'Sitting quietly in a blooming morning garden listening to gentle birdsong and a cool breeze.',
      correctMoodId: 'peace',
      warmNoteSi: 'ස්වභාවධර්මයේ නිහඬතාවය සිතට සැබෑ සැනසුම ගෙනදෙයි! 🌿',
      warmNoteEn: 'Nature’s quiet beauty brings deep inner peace! 🌿',
    ),
    _MoodScenario(
      emoji: '☕🍰',
      sceneSi: 'කෙනෙකු ඔබ වෙනුවෙන් ආදරයෙන් උණු තේ කෝප්පයක් සාදා ගෙනැවිත් පිළිගැන්වීම.',
      sceneEn: 'Someone thoughtfully prepares a warm cup of tea and serves it to you with kindness.',
      correctMoodId: 'gratitude',
      warmNoteSi: 'කුඩා උදව්වකටත් ස්තූතිවන්ත වීම සිත ප්‍රබෝධමත් කරයි! 🙏',
      warmNoteEn: 'Appreciating small kindnesses multiplies happiness! 🙏',
    ),
    _MoodScenario(
      emoji: '🎶💃',
      sceneSi: 'ඔබේ තරුණ කාලයේ ප්‍රියතම ගීතයක් ඇසී සියලු මිතුරන් සමඟ සිනාසෙමින් අත්පුඩි ගැසීම.',
      sceneEn: 'Hearing your favorite classic song and clapping along with smiling friends.',
      correctMoodId: 'joy',
      warmNoteSi: 'සංගීතය හා සිනහව හදවතට නව ජවයක් ලබා දෙයි! 🎵',
      warmNoteEn: 'Music and shared laughter spark pure joy! 🎵',
    ),
    _MoodScenario(
      emoji: '📞💛',
      sceneSi: 'බොහෝ කලකට පසු පැරණි හොඳම මිතුරෙකු කතා කර ඔබේ සුවදුක් විමසීම.',
      sceneEn: 'An old cherished friend calls out of the blue to ask how you are doing and share warm stories.',
      correctMoodId: 'love',
      warmNoteSi: 'සැබෑ මිතුදම් කාලයත් සමඟ තවත් මිහිරි වේ! 💛',
      warmNoteEn: 'True friendships grow sweeter through the years! 💛',
    ),
    _MoodScenario(
      emoji: '🪷🕯️',
      sceneSi:
          'සවස මල් පහන් පූජා කර සියලු සත්ත්වයින්ට මෙත් වඩා සිත නිදහස් කරගැනීම.',
      sceneEn: 'Lighting an evening lamp with flowers and wishing peace and kindness to everyone.',
      correctMoodId: 'peace',
      warmNoteSi: 'මෛත්‍රී සිතුවිලි මනස සන්සුන් හා සුන්දර කරයි! 🪷',
      warmNoteEn: 'Loving-kindness fills the heart with serene calm! 🪷',
    ),
    _MoodScenario(
      emoji: '🌧️🫖',
      sceneSi: 'සවස් යාමයේ මෘදු වැස්සක් වැටෙන විට උණුසුම් තේ කෝප්පයක් බොමින් ජනේලයෙන් බලා සිටීම.',
      sceneEn: 'Watching a gentle evening rain fall outside the window while sipping a warm cup of Ceylon tea.',
      correctMoodId: 'peace',
      warmNoteSi: 'වැසි සිසිලස සිතට ගැඹුරු නිවීමක් ගෙනදෙයි! 🌧️',
      warmNoteEn: 'A gentle rain brings calm reflection and comfort! 🌧️',
    ),
    _MoodScenario(
      emoji: '🎂🎉',
      sceneSi: 'මිතුරන් සියලු දෙනා එක්වී ඔබ වෙනුවෙන් පුංචි උපන්දින කේක් එකක් කපා සුබ පැතීම.',
      sceneEn: 'Friends gather around with a birthday cake, singing warmly and celebrating your special day.',
      correctMoodId: 'joy',
      warmNoteSi: 'මිතුරන් සමඟ සමරන සෑම මොහොතක්ම සතුටින් පිරෙයි! 🎂',
      warmNoteEn: 'Shared celebrations make life sparkle with joy! 🎂',
    ),
    _MoodScenario(
      emoji: '💌📸',
      sceneSi: 'පවුලේ සාමාජිකයෙකු පැරණි සුන්දර ඡායාරූප ඇල්බමයක් ගෙනැවිත් ඔබ සමඟ බැලීම.',
      sceneEn: 'A loved one sits beside you to look through a cherished family photo album together.',
      correctMoodId: 'love',
      warmNoteSi: 'ආදරණීය මතකයන් හදවත සැමදා උණුසුම් කරයි! 📸',
      warmNoteEn: 'Cherished memories keep love alive forever! 📸',
    ),
    _MoodScenario(
      emoji: '🩺🤝',
      sceneSi: 'සත්කාරක මිතුරියක් කරුණාවෙන් ඔබේ අතින් අල්ලාගෙන ඔබට අවශ්‍ය දේ විමසීම.',
      sceneEn: 'A kind caregiver gently holds your hand and makes sure you have everything you need.',
      correctMoodId: 'gratitude',
      warmNoteSi: 'කරුණාවන්ත සත්කාරය සිතට ලොකු ශක්තියක් හා කෘතඥතාවක් ගෙනදෙයි! 🤝',
      warmNoteEn: 'Thoughtful care inspires heartfelt gratitude! 🤝',
    ),
    _MoodScenario(
      emoji: '🐶🐾',
      sceneSi: 'හුරතල් පුංචි බලු පැටවෙකු වලිගය වනමින් ඔබ ළඟට ඇවිත් සෙල්ලම් කිරීම.',
      sceneEn: 'A playful little puppy wags its tail happily and trots right up to greet you.',
      correctMoodId: 'joy',
      warmNoteSi: 'සුරතල් සතුන්ගේ ආදරය මුවඟට සිනහවක් ගෙනදෙයි! 🐾',
      warmNoteEn: 'Playful little friends bring instant laughter! 🐾',
    ),
    _MoodScenario(
      emoji: '🌺🪴',
      sceneSi: 'ඔබ ආදරයෙන් වතුර දැමූ මල් පැළයේ අද උදෑසන අලුත් ලස්සන මලක් පිපී තිබීම.',
      sceneEn: 'Noticing a fresh colorful flower bloom this morning on the plant you watered with care.',
      correctMoodId: 'gratitude',
      warmNoteSi: 'සොබාදහමේ සෑම තෑග්ගක්ම ස්තූතිවන්ත විය යුතු සුන්දරත්වයකි! 🌺',
      warmNoteEn: 'Every blooming flower is a lovely gift to appreciate! 🌺',
    ),
    _MoodScenario(
      emoji: '📖🌙',
      sceneSi: 'රාත්‍රී නින්දට පෙර ප්‍රියතම කෙටි කතාවක් කියවා සන්සුන්ව ඇඳේ හාන්සි වීම.',
      sceneEn: 'Reading a comforting short story before bedtime and settling in for a restful night.',
      correctMoodId: 'peace',
      warmNoteSi: 'සන්සුන් මනසක් සුවබර නින්දකට මඟ පාදයි! 🌙',
      warmNoteEn: 'A peaceful evening leads to restful sleep! 🌙',
    ),
    _MoodScenario(
      emoji: '🥘🍛',
      sceneSi: 'දිවා ආහාරයට ඔබ වඩාත්ම කැමති සාම්ප්‍රදායික කෑම වර්ගයක් රසවත්ව පිළියෙළ කර තිබීම.',
      sceneEn: 'Enjoying your favorite traditional home-style meal prepared with care for lunch.',
      correctMoodId: 'gratitude',
      warmNoteSi: 'රසවත් ආහාර වේලක් ලැබීම ගැන සිතෙන් ස්තූතිවන්ත වෙමු! 🍛',
      warmNoteEn: 'A lovingly prepared meal is a wonderful blessing! 🍛',
    ),
    _MoodScenario(
      emoji: '🎨🖌️',
      sceneSi: 'මිතුරන් සමඟ වාඩි වී ලස්සන වර්ණවත් චිත්‍රයක් ඇඳ සතුටින් එය පෙන්වීම.',
      sceneEn: 'Painting a colorful picture alongside friends and proudly sharing your artwork.',
      correctMoodId: 'joy',
      warmNoteSi: 'නිර්මාණශීලී ක්‍රියාකාරකම් සිතට නැවුම් ප්‍රබෝධයක් දෙයි! 🎨',
      warmNoteEn: 'Creative moments fill the day with bright joy! 🎨',
    ),
    _MoodScenario(
      emoji: '🤗🏡',
      sceneSi: 'ඔබේ දරුවන් සති අන්තයේ ඔබ බැලීමට ඇවිත් උයනේ ඇවිදිමින් සුහදව කතා කිරීම.',
      sceneEn: 'Your children visit on the weekend and take a relaxed stroll with you through the garden.',
      correctMoodId: 'love',
      warmNoteSi: 'පවුලේ අය සමඟ ගත කරන කාලය ජීවිතයේ වටිනාම සම්පතයි! 🏡',
      warmNoteEn: 'Time with family is life’s greatest treasure! 🏡',
    ),
  ];

  late List<_MoodScenario> _scenarios;
  final math.Random _rng = math.Random();

  @override
  void initState() {
    super.initState();
    _scenarios = _pickFreshScenarios();
  }

  List<_MoodScenario> _pickFreshScenarios() {
    final pool = List<_MoodScenario>.from(_allScenarios)..shuffle(_rng);
    return pool.take(6).toList();
  }

  void _restart() {
    setState(() {
      _scenarios = _pickFreshScenarios();
      _roundIndex = 0;
      _marks = 0;
      _streak = 0;
      _firstTryCorrect = 0;
      _hadWrongTryThisRound = false;
      _roundSolved = false;
      _isFinished = false;
      _feedbackText = null;
      _feedbackPositive = true;
    });
    widget.onFinishedChanged?.call(false);
  }

  void _selectMood(String moodId) {
    if (_roundSolved || _isFinished) return;
    final current = _scenarios[_roundIndex];
    final isSi = widget.isSinhala;

    if (moodId == current.correctMoodId) {
      final base = _hadWrongTryThisRound ? 15 : 25;
      final streakBonus = _streak >= 2 ? 10 : 0;
      final gained = base + streakBonus;
      setState(() {
        _roundSolved = true;
        _marks += gained;
        if (!_hadWrongTryThisRound) {
          _firstTryCorrect += 1;
          _streak += 1;
        } else {
          _streak = 1;
        }
        _feedbackPositive = true;
        _feedbackText = isSi
            ? 'හරිම නිවැරදියි! +$gained ලකුණු — ${current.warmNoteSi}'
            : 'Spot on! +$gained marks — ${current.warmNoteEn}';
      });
    } else {
      setState(() {
        _hadWrongTryThisRound = true;
        _streak = 0;
        _feedbackPositive = false;
        _feedbackText = isSi
            ? 'හොඳ උත්සාහයක්! මේ අවස්ථාවට වඩාත්ම ගැළපෙන හැඟීම තව වරක් තෝරා බලන්න 😊'
            : 'Nice try! Think about the warm feeling in this moment and try another card 😊';
      });
    }
  }

  void _nextRound() {
    if (_roundIndex + 1 >= _scenarios.length) {
      setState(() => _isFinished = true);
      widget.onFinishedChanged?.call(true);
    } else {
      setState(() {
        _roundIndex += 1;
        _hadWrongTryThisRound = false;
        _roundSolved = false;
        _feedbackText = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isSi = widget.isSinhala;
    final stars = _firstTryCorrect >= 5 ? 3 : (_firstTryCorrect >= 3 ? 2 : 1);

    if (_isFinished) {
      return EmotionalGameCompletionCard(
        isSinhala: isSi,
        gameTitle: isSi
            ? 'සිනහව හා හැඟීම් ගැලපීම (Smile & Mood Match)'
            : 'Smile & Happy Mood Match',
        marks: _marks,
        stars: stars,
        praiseMessage: isSi
            ? 'ඔබ සියලුම සුබවාදී හැඟීම් අවස්ථා ${_scenarios.length} ම ඉතා ලස්සනට හඳුනාගත්තා!'
            : 'You recognized all ${_scenarios.length} heartwarming moments beautifully!',
        primaryColor: AppColors.primary,
        imageAsset: 'assets/images/emotional_wellness/game_mood_match.jpg',
        onPlayAgain: _restart,
        onCollectAndReturn: () => widget.onComplete(_marks, stars),
      );
    }

    final current = _scenarios[_roundIndex];

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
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
                  child: Text(
                    isSi ? '⭐ ලකුණු: $_marks' : '⭐ Marks: $_marks',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primary,
                    ),
                  ),
                ),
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
                    isSi
                        ? 'අවස්ථාව ${_roundIndex + 1} / ${_scenarios.length}'
                        : 'Card ${_roundIndex + 1} / ${_scenarios.length}',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.navy,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Progress Bar (CAREVORA Theme)
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: LinearProgressIndicator(
                value:
                    (_roundIndex + (_roundSolved ? 1 : 0)) / _scenarios.length,
                minHeight: 8,
                backgroundColor: AppColors.lavenderBg,
                valueColor: const AlwaysStoppedAnimation<Color>(
                  AppColors.primary,
                ),
              ),
            ),
            const SizedBox(height: 18),

            // Translucent Liquid-Glass Scenario Card (CAREVORA Elder Home Theme)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 28),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.88),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: const Color(0xFFDCD3F8), width: 1.4),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.navy.withValues(alpha: 0.05),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 22,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.lavenderBg,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFE9E1FF)),
                    ),
                    child: Text(
                      current.emoji,
                      style: const TextStyle(fontSize: 42),
                    ),
                  ),
                  const SizedBox(height: 18),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: Text(
                      isSi ? current.sceneSi : current.sceneEn,
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: AppColors.navy,
                        height: 1.5,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    isSi ? 'මෙම සුන්දර අවස්ථාවට වඩාත්ම ගැළපෙන හැඟීම තෝරන්න:' : 'Choose the warm emotion that best matches this moment:',
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: AppColors.muted,
                      fontWeight: FontWeight.w600,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // 4 Unified CAREVORA Translucent Answer Cards
            LayoutBuilder(
              builder: (context, box) {
                final isTwoCol = box.maxWidth >= 520;
                final cardWidth = isTwoCol
                    ? (box.maxWidth - 16) / 2
                    : box.maxWidth;
                return Wrap(
                  spacing: 16,
                  runSpacing: 16,
                  children: _moodChoices.map((choice) {
                    final id = choice['id'] as String;
                    final isCorrectChoice =
                        _roundSolved && id == current.correctMoodId;
                    return SizedBox(
                      width: cardWidth,
                      child: Material(
                        color: isCorrectChoice
                            ? AppColors.lavenderBg
                            : Colors.white.withValues(alpha: 0.90),
                        borderRadius: BorderRadius.circular(18),
                        child: InkWell(
                          onTap: () => _selectMood(id),
                          borderRadius: BorderRadius.circular(18),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 18,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: isCorrectChoice
                                    ? AppColors.primary
                                    : const Color(0xFFDCD3F8),
                                width: isCorrectChoice ? 2.2 : 1.3,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.navy.withValues(
                                    alpha: isCorrectChoice ? 0.08 : 0.04,
                                  ),
                                  blurRadius: isCorrectChoice ? 16 : 10,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 48,
                                  height: 48,
                                  decoration: BoxDecoration(
                                    color: isCorrectChoice
                                        ? Colors.white
                                        : AppColors.lavenderBg,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: const Color(0xFFE9E1FF),
                                    ),
                                  ),
                                  child: Center(
                                    child: Text(
                                      choice['emoji'] as String,
                                      style: const TextStyle(fontSize: 26),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Text(
                                    isSi
                                        ? choice['si'] as String
                                        : choice['en'] as String,
                                    style: TextStyle(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w800,
                                      color: isCorrectChoice
                                          ? AppColors.primary
                                          : AppColors.navy,
                                    ),
                                  ),
                                ),
                                if (isCorrectChoice)
                                  const Icon(
                                    Icons.check_circle_rounded,
                                    color: Color(0xFF059669),
                                    size: 24,
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                );
              },
            ),

            if (_feedbackText != null) ...[
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: _feedbackPositive
                      ? const Color(0xFFECFDF5)
                      : const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: _feedbackPositive
                        ? const Color(0xFF6EE7B7)
                        : const Color(0xFFFDE68A),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      _feedbackPositive
                          ? Icons.celebration_rounded
                          : Icons.lightbulb_outline_rounded,
                      color: _feedbackPositive
                          ? const Color(0xFF059669)
                          : const Color(0xFFD97706),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _feedbackText!,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: _feedbackPositive
                              ? const Color(0xFF065F46)
                              : const Color(0xFF92400E),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            if (_roundSolved) ...[
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerRight,
                child: ElevatedButton.icon(
                  onPressed: _nextRound,
                  icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                  label: Text(
                    _roundIndex + 1 >= _scenarios.length
                        ? (isSi ? 'අවසන් ලකුණු බලන්න 🏆' : 'See Final Marks 🏆')
                        : (isSi ? 'ඊළඟ අවස්ථාව →' : 'Next Moment →'),
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFDB2777),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 22,
                      vertical: 14,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// NEW GAME 3: GOLDEN LANTERN FESTIVAL HARMONY (පහන් ආලෝක රිද්මය)
// ============================================================================
class GoldenLanternHarmonyGame extends StatefulWidget {
  final String elderName;
  final bool isSinhala;
  final VoidCallback onBack;
  final void Function(int marks, int stars) onComplete;
  final ValueChanged<bool>? onFinishedChanged;

  const GoldenLanternHarmonyGame({
    super.key,
    required this.elderName,
    required this.isSinhala,
    required this.onBack,
    required this.onComplete,
    this.onFinishedChanged,
  });

  @override
  State<GoldenLanternHarmonyGame> createState() =>
      _GoldenLanternHarmonyGameState();
}

class _GoldenLanternHarmonyGameState extends State<GoldenLanternHarmonyGame> {
  static const int _maxLevel = 5;
  final math.Random _rng = math.Random();

  int _level = 1;
  int _marks = 0;
  List<int> _sequence = [];
  int _inputStep = 0;
  int? _litLanternIndex;
  bool _isShowingSequence = false;
  bool _isFinished = false;
  String? _statusMessage;

  static const List<Map<String, dynamic>> _lanterns = [
    {'emoji': '🪷', 'si': 'නෙළුම්', 'en': 'Lotus', 'color': Color(0xFFEC4899)},
    {'emoji': '🏮', 'si': 'පහන', 'en': 'Lantern', 'color': Color(0xFFF59E0B)},
    {'emoji': '🦚', 'si': 'මොනර', 'en': 'Peacock', 'color': Color(0xFF0D9488)},
    {'emoji': '🌟', 'si': 'තරුව', 'en': 'Star', 'color': Color(0xFF3B82F6)},
    {
      'emoji': '🪻',
      'si': 'මල් පොකුර',
      'en': 'Lavender',
      'color': Color(0xFF8B5CF6),
    },
    {'emoji': '🍃', 'si': 'බෝපත්', 'en': 'Leaf', 'color': Color(0xFF10B981)},
  ];

  @override
  void initState() {
    super.initState();
    _prepareLevel(1);
  }

  void _restart() {
    setState(() {
      _level = 1;
      _marks = 0;
      _isFinished = false;
    });
    _prepareLevel(1);
  }

  Future<void> _prepareLevel(int level) async {
    final len = level + 1; // Level 1 => 2 lanterns, Level 5 => 6 lanterns
    final seq = List<int>.generate(len, (_) => _rng.nextInt(_lanterns.length));
    setState(() {
      _level = level;
      _sequence = seq;
      _inputStep = 0;
      _statusMessage = widget.isSinhala
          ? 'පහන් දැල්වෙන පිළිවෙළ සන්සුන්ව බලා සිටින්න...'
          : 'Watch the glowing lanterns light up gently...';
    });
    await _playSequence();
  }

  Future<void> _playSequence() async {
    if (_isShowingSequence || !mounted) return;
    setState(() {
      _isShowingSequence = true;
      _litLanternIndex = null;
    });
    await Future.delayed(const Duration(milliseconds: 450));
    for (final idx in _sequence) {
      if (!mounted) return;
      setState(() => _litLanternIndex = idx);
      await Future.delayed(const Duration(milliseconds: 680));
      if (!mounted) return;
      setState(() => _litLanternIndex = null);
      await Future.delayed(const Duration(milliseconds: 260));
    }
    if (!mounted) return;
    setState(() {
      _isShowingSequence = false;
      _statusMessage = widget.isSinhala
          ? 'දැන් ඒ පිළිවෙළටම පහන් මත ඔබන්න! (${_sequence.length}ක්)'
          : 'Now tap the lanterns in the same peaceful order! (${_sequence.length})';
    });
  }

  Future<void> _tapLantern(int idx) async {
    if (_isShowingSequence || _isFinished) return;
    setState(() => _litLanternIndex = idx);
    Future.delayed(const Duration(milliseconds: 280), () {
      if (mounted && !_isShowingSequence && _litLanternIndex == idx) {
        setState(() => _litLanternIndex = null);
      }
    });

    if (idx == _sequence[_inputStep]) {
      final nextStep = _inputStep + 1;
      if (nextStep >= _sequence.length) {
        final levelBonus = 25 + (_level * 15);
        setState(() {
          _marks += levelBonus;
          _inputStep = nextStep;
          _statusMessage = widget.isSinhala
              ? 'විශිෂ්ටයි! මට්ටම $_level සම්පූර්ණයි • +$levelBonus ලකුණු ✨'
              : 'Lovely! Level $_level complete • +$levelBonus marks ✨';
        });
        await Future.delayed(const Duration(milliseconds: 900));
        if (!mounted) return;
        if (_level >= _maxLevel) {
          setState(() => _isFinished = true);
          widget.onFinishedChanged?.call(true);
        } else {
          _prepareLevel(_level + 1);
        }
      } else {
        setState(() {
          _inputStep = nextStep;
          _marks += 5;
        });
      }
    } else {
      setState(() {
        _inputStep = 0;
        _statusMessage = widget.isSinhala
            ? 'කමක් නැහැ! අපි නැවත පිළිවෙළ බලමු 😊'
            : 'No worries at all! Let us watch the glowing order again 😊';
      });
      await Future.delayed(const Duration(milliseconds: 700));
      if (mounted) _playSequence();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isSi = widget.isSinhala;
    final stars = _marks >= 200 ? 3 : (_marks >= 100 ? 2 : 1);

    if (_isFinished) {
      return EmotionalGameCompletionCard(
        isSinhala: isSi,
        gameTitle: isSi
            ? 'පහන් ආලෝක රිද්මය (Golden Lantern Harmony)'
            : 'Golden Lantern Festival Harmony',
        marks: _marks,
        stars: stars,
        praiseMessage: isSi
            ? 'ඔබ සියලුම පහන් ආලෝක මට්ටම් $_maxLevel ම ඉතා සන්සුන්ව සහ නිවැරදිව දැල්වුවා! 🏮✨'
            : 'You lit up all $_maxLevel glowing lantern levels with calm focus! 🏮✨',
        primaryColor: AppColors.primary,
        imageAsset: 'assets/images/emotional_wellness/game_lantern_harmony.jpg',
        onPlayAgain: _restart,
        onCollectAndReturn: () => widget.onComplete(_marks, stars),
      );
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.lavenderBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFDCD3F8)),
                  ),
                  child: Text(
                    isSi ? '⭐ ලකුණු: $_marks' : '⭐ Marks: $_marks',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primary,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Text(
                    isSi
                        ? 'මට්ටම $_level / $_maxLevel'
                        : 'Level $_level / $_maxLevel',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: AppColors.navy,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Light CAREVORA Editorial Lantern Courtyard Board
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: const Color(0xFFF8F6FF),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: const Color(0xFFDCD3F8), width: 1.3),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.navy.withValues(alpha: 0.04),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFE9E1FF)),
                    ),
                    child: Text(
                      _statusMessage ?? '',
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.navy,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  const SizedBox(height: 20),

                  // 6 Glowing Lanterns Grid
                  LayoutBuilder(
                    builder: (context, box) {
                      final cols = box.maxWidth >= 540 ? 3 : 2;
                      final tileW = (box.maxWidth - (cols - 1) * 14) / cols;
                      return Wrap(
                        spacing: 14,
                        runSpacing: 14,
                        children: List.generate(_lanterns.length, (i) {
                          final item = _lanterns[i];
                          final isLit = _litLanternIndex == i;
                          return SizedBox(
                            width: tileW,
                            child: GestureDetector(
                              onTap: () => _tapLantern(i),
                              child: MouseRegion(
                                cursor: _isShowingSequence
                                    ? SystemMouseCursors.basic
                                    : SystemMouseCursors.click,
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 220),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 18,
                                    horizontal: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isLit
                                        ? AppColors.primary
                                        : Colors.white,
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: isLit
                                          ? AppColors.primaryDeep
                                          : const Color(0xFFDCD3F8),
                                      width: isLit ? 2.2 : 1.3,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: isLit
                                            ? AppColors.primary.withValues(
                                                alpha: 0.28,
                                              )
                                            : AppColors.navy.withValues(
                                                alpha: 0.04,
                                              ),
                                        blurRadius: isLit ? 18 : 10,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  child: Column(
                                    children: [
                                      AnimatedScale(
                                        scale: isLit ? 1.18 : 1.0,
                                        duration: const Duration(
                                          milliseconds: 200,
                                        ),
                                        child: Text(
                                          item['emoji'] as String,
                                          style: const TextStyle(fontSize: 36),
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        isSi
                                            ? item['si'] as String
                                            : item['en'] as String,
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w800,
                                          color: isLit
                                              ? Colors.white
                                              : AppColors.navy,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                      );
                    },
                  ),
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    alignment: WrapAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _isShowingSequence ? null : _playSequence,
                        icon: const Icon(Icons.replay_rounded, size: 17),
                        label: Text(
                          isSi
                              ? 'පිළිවෙළ නැවත පෙන්වන්න'
                              : 'Replay Glowing Order',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.primary,
                          backgroundColor: Colors.white,
                          side: const BorderSide(color: Color(0xFFDCD3F8)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                      if (_marks > 0)
                        ElevatedButton.icon(
                          onPressed: () => setState(() => _isFinished = true),
                          icon: const Icon(
                            Icons.emoji_events_rounded,
                            size: 17,
                          ),
                          label: Text(
                            isSi ? 'ලකුණු ගෙන අවසන් කරන්න' : 'Collect Marks',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFF59E0B),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                    ],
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
