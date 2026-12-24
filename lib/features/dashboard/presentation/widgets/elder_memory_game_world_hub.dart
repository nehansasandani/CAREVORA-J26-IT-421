import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../../core/localization/sinhala_name_transliterator.dart';
import '../../../../core/services/tts_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../shared/widgets/carevora_avatar.dart';

enum _GameCategoryTab { all, individual, collaborative }

class ElderMemoryGameWorldHub extends StatefulWidget {
  final bool isSinhala;
  final String userName;
  final String? userAvatarUrl;
  final List<Map<String, dynamic>> incomingInvites;
  final VoidCallback onPlaySequence;
  final VoidCallback onPlayPairs;
  final VoidCallback onPlayItems;
  final VoidCallback onPlayCollaborative;

  const ElderMemoryGameWorldHub({
    super.key,
    required this.isSinhala,
    required this.userName,
    this.userAvatarUrl,
    required this.incomingInvites,
    required this.onPlaySequence,
    required this.onPlayPairs,
    required this.onPlayItems,
    required this.onPlayCollaborative,
  });

  @override
  State<ElderMemoryGameWorldHub> createState() =>
      _ElderMemoryGameWorldHubState();
}

class _ElderMemoryGameWorldHubState extends State<ElderMemoryGameWorldHub>
    with SingleTickerProviderStateMixin {
  _GameCategoryTab _selectedTab = _GameCategoryTab.all;
  late final AnimationController _ambientController;
  bool? _isTestEnv;
  Timer? _welcomeSpeakTimer;

  static const String _sinhalaWelcomeSpeech =
      'අපි මතක ක්‍රීඩා කරමු! ඔබට තනිවම සෙල්ලම් කිරීමට තනි ක්‍රීඩාවක් හෝ මිතුරෙකු සමඟ එක්ව සෙල්ලම් කිරීමට සාමූහික ක්‍රීඩාව තෝරාගන්න.';
  static const String _englishWelcomeSpeech =
      "Let's play memory games! Choose an individual game to play on your own, or pick the collaborative game to play together with a friend.";

  void _speakHubWelcome({required bool isSinhala, Duration delay = Duration.zero}) {
    if (_isTestEnv == true || !mounted) return;
    _welcomeSpeakTimer?.cancel();
    if (delay == Duration.zero) {
      TtsService.instance.speak(
        isSinhala ? _sinhalaWelcomeSpeech : _englishWelcomeSpeech,
        isSinhala: isSinhala,
      );
      return;
    }
    _welcomeSpeakTimer = Timer(delay, () {
      if (!mounted || _isTestEnv == true) return;
      TtsService.instance.speak(
        isSinhala ? _sinhalaWelcomeSpeech : _englishWelcomeSpeech,
        isSinhala: isSinhala,
      );
    });
  }

  @override
  void initState() {
    super.initState();
    _ambientController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4200),
    );
    final isTestEnv =
        WidgetsBinding.instance.runtimeType.toString().contains('Test');
    _isTestEnv = isTestEnv;
    if (!isTestEnv) {
      _ambientController.repeat(reverse: true);
      // Delay slightly so any previous page's dispose() -> TtsService.stop()
      // finishes before the Memory Games welcome voice starts.
      _speakHubWelcome(
        isSinhala: widget.isSinhala,
        delay: const Duration(milliseconds: 350),
      );
    }
  }

  @override
  void didUpdateWidget(covariant ElderMemoryGameWorldHub oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isSinhala != widget.isSinhala) {
      _speakHubWelcome(isSinhala: widget.isSinhala);
    }
  }

  @override
  void dispose() {
    _welcomeSpeakTimer?.cancel();
    if (_isTestEnv != true) {
      TtsService.instance.stop();
    }
    _ambientController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isSi = widget.isSinhala;
    final rawName =
        widget.userName.trim().isNotEmpty ? widget.userName.trim() : 'Friend';
    final displayName =
        isSi ? SinhalaNameTransliterator.toSinhala(rawName) : rawName;

    return Column(
      key: const ValueKey('elder_game_world_hub'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Smart Virtual Game World Hero Portal (Minimal Words, High Visual Delight)
        _buildVirtualPortalHero(isSi, displayName),

        // 2. Incoming Collaborative Invite Banner (compact, if waiting)
        if (widget.incomingInvites.isNotEmpty) ...[
          const SizedBox(height: 16),
          ...widget.incomingInvites.map((inv) => _buildInviteBanner(inv, isSi)),
        ],

        const SizedBox(height: 20),

        // 3. Clean Individual vs Collaborative Virtual Mode Bar
        _buildVirtualModeBar(isSi),

        const SizedBox(height: 20),

        // 4. Individual & Collaborative Virtual Game Zones
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 280),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          child: KeyedSubtree(
            key: ValueKey('${_selectedTab.name}_$isSi'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_selectedTab == _GameCategoryTab.all ||
                    _selectedTab == _GameCategoryTab.individual)
                  _buildIndividualZone(isSi),
                if (_selectedTab == _GameCategoryTab.all)
                  const SizedBox(height: 24),
                if (_selectedTab == _GameCategoryTab.all ||
                    _selectedTab == _GameCategoryTab.collaborative)
                  _buildCollaborativeZone(isSi),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _buildVirtualPortalHero(bool isSi, String displayName) {
    final rawName =
        widget.userName.trim().isNotEmpty ? widget.userName.trim() : 'Friend';
    final nameParts = rawName
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    final initials = nameParts.length >= 2
        ? '${nameParts.first[0]}${nameParts.last[0]}'.toUpperCase()
        : rawName.substring(0, math.min(2, rawName.length)).toUpperCase();

    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 225),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.05),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: const Color(0xFFE5E0F3),
          width: 1.0,
        ),
      ),
      child: Stack(
        alignment: Alignment.centerLeft,
        children: [
          // Full-bleed edge-to-edge sunlit garden backdrop (fills left under veil & right behind badge)
          Positioned.fill(
            child: IgnorePointer(
              child: Image.asset(
                'assets/images/elder_games_hub_hero.jpg',
                fit: BoxFit.cover,
                alignment: const Alignment(0.0, -1.0),
                filterQuality: FilterQuality.high,
                errorBuilder: (_, _, _) => Image.asset(
                  'assets/images/leisure_games.jpg',
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Image.asset(
                    'assets/images/elder_hero_banner_bg.jpg',
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const ColoredBox(
                      color: AppColors.lavenderBg,
                    ),
                  ),
                ),
              ),
            ),
          ),
          // Sharp perfectly-framed subject showcase (both elders + wooden puzzle board + teacups) feathered seamlessly
          Positioned.fill(
            child: IgnorePointer(
              child: Align(
                alignment: const Alignment(0.60, 0.0),
                child: FractionallySizedBox(
                  widthFactor: 0.48,
                  heightFactor: 1.0,
                  child: ShaderMask(
                    blendMode: BlendMode.dstIn,
                    shaderCallback: (rect) => const LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      stops: [0.0, 0.12, 0.90, 1.0],
                      colors: [
                        Colors.transparent,
                        Colors.white,
                        Colors.white,
                        Colors.transparent,
                      ],
                    ).createShader(rect),
                    child: Image.asset(
                      'assets/images/elder_games_hub_hero.jpg',
                      fit: BoxFit.cover,
                      alignment: const Alignment(0.0, 0.08),
                      filterQuality: FilterQuality.high,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                ),
              ),
            ),
          ),
          // Overview-style soft translucent left readability veil (full-bleed garden stays crisp right to the edge)
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    stops: const [0.0, 0.34, 0.50, 1.0],
                    colors: [
                      Colors.white.withValues(alpha: 0.90),
                      Colors.white.withValues(alpha: 0.72),
                      Colors.white.withValues(alpha: 0.14),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              final showSummaryTile = constraints.maxWidth >= 720;
              return Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 28,
                  vertical: 28,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(2.5),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white,
                        border: Border.all(
                          color: const Color(0xFFE9E1FF),
                          width: 1.8,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.navy.withValues(alpha: 0.08),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: CarevoraAvatar(
                        avatarUrl: widget.userAvatarUrl,
                        radius: 34,
                        initials: initials,
                        backgroundColor: AppColors.lavenderBg,
                        foregroundColor: AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: 20),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          // Carevora Lavender Eyebrow Tag
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 4.5,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.lavenderBg,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: const Color(0xFFE9E1FF),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  LucideIcons.sparkles,
                                  size: 12.5,
                                  color: AppColors.primary,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  isSi
                                      ? 'CAREVORA • ස්මාර්ට් ක්‍රීඩා ලෝකය'
                                      : 'CAREVORA • SMART GAME WORLD',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.primary,
                                    letterSpacing: 0.35,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 9),

                          // Warm Headline
                          Text(
                            isSi
                                ? 'ක්‍රීඩා කරමු, $displayName!'
                                : "Let's Play, $displayName!",
                            style: const TextStyle(
                              fontSize: 25,
                              fontWeight: FontWeight.w800,
                              color: AppColors.navy,
                              letterSpacing: -0.35,
                              height: 1.2,
                            ),
                          ),
                          const SizedBox(height: 4),

                          // Calm 1-line prompt
                          Text(
                            isSi
                                ? 'කැමති ක්‍රීඩාව තෝරා සතුටින් ආරම්භ කරන්න'
                                : 'Pick a game below and enjoy at your own pace',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: AppColors.body,
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 13),

                          // Soft clean theme chips
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              _buildThemeHeroChip(
                                icon: LucideIcons.smile,
                                label: isSi ? 'නිදහසේ' : 'Relaxed',
                                accentColor: const Color(0xFF059669),
                              ),
                              _buildThemeHeroChip(
                                icon: LucideIcons.user,
                                label: isSi ? 'තනි • 3' : 'Solo • 3',
                                accentColor: AppColors.primary,
                              ),
                              _buildThemeHeroChip(
                                icon: LucideIcons.users,
                                label: isSi ? 'එක්ව • 1' : 'Together • 1',
                                accentColor: const Color(0xFF0284C7),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (showSummaryTile) ...[
                      const SizedBox(width: 20),
                      _buildHeroPulseTile(isSi),
                    ],
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildThemeHeroChip({
    required IconData icon,
    required String label,
    required Color accentColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5.5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: const Color(0xFFE5E0F3)),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13.5, color: accentColor),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.navy,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroPulseTile(bool isSi) {
    return Container(
      width: 136,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE5E0F3)),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.08),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: AppColors.lavenderBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFE9E1FF)),
            ),
            child: const Icon(
              LucideIcons.gamepad2,
              size: 17,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            '4',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
              height: 1.05,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            isSi ? 'මතක ක්‍රීඩා' : 'MIND GAMES',
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: AppColors.muted,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            height: 1,
            width: 64,
            color: const Color(0xFFECE8F7),
          ),
          const SizedBox(height: 7),
          Text(
            isSi ? 'තනි හා හවුල්' : 'Solo & Social',
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: AppColors.primary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInviteBanner(Map<String, dynamic> inv, bool isSi) {
    final senderName =
        (inv['senderName']?.toString() ?? 'Fellow Elder').trim();
    final displaySender =
        isSi ? SinhalaNameTransliterator.toSinhala(senderName) : senderName;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFA7F3D0), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.04),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 10,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: const Color(0xFFECFDF5),
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: const Color(0xFFA7F3D0)),
                ),
                child: const Icon(
                  LucideIcons.bell,
                  size: 18,
                  color: Color(0xFF059669),
                ),
              ),
              const SizedBox(width: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 500),
                child: Text(
                  isSi
                      ? '$displaySender ඔබට ක්‍රීඩාවට ආරාධනා කරයි!'
                      : '$senderName invited you to play!',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.navy,
                  ),
                ),
              ),
            ],
          ),
          ElevatedButton.icon(
            onPressed: widget.onPlayCollaborative,
            icon: const Icon(LucideIcons.play, size: 15),
            label: Text(
              isSi ? 'එක්වන්න' : 'Join Now',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVirtualModeBar(bool isSi) {
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE5E0F3), width: 1.0),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 600;
          final tabs = [
            _buildModePill(
              tab: _GameCategoryTab.all,
              icon: LucideIcons.sparkles,
              label: isSi ? 'සියල්ල' : 'All Games',
              count: '4',
              compact: compact,
            ),
            _buildModePill(
              tab: _GameCategoryTab.individual,
              icon: LucideIcons.user,
              label: isSi ? 'තනි ක්‍රීඩා' : 'Individual',
              count: '3',
              compact: compact,
            ),
            _buildModePill(
              tab: _GameCategoryTab.collaborative,
              icon: LucideIcons.users,
              label: isSi ? 'සාමූහික' : 'Collaborative',
              count: '1',
              hasDot: widget.incomingInvites.isNotEmpty,
              compact: compact,
            ),
          ];

          if (compact) {
            return Wrap(
              spacing: 6,
              runSpacing: 6,
              alignment: WrapAlignment.center,
              children: tabs,
            );
          }

          return Row(
            children: [
              Expanded(child: tabs[0]),
              const SizedBox(width: 6),
              Expanded(child: tabs[1]),
              const SizedBox(width: 6),
              Expanded(child: tabs[2]),
            ],
          );
        },
      ),
    );
  }

  Widget _buildModePill({
    required _GameCategoryTab tab,
    required IconData icon,
    required String label,
    required String count,
    bool hasDot = false,
    bool compact = false,
  }) {
    final isActive = _selectedTab == tab;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => setState(() => _selectedTab = tab),
        borderRadius: BorderRadius.circular(13),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 14 : 18,
            vertical: 11,
          ),
          decoration: BoxDecoration(
            color: isActive ? AppColors.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(13),
            boxShadow: isActive
                ? [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.22),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
            children: [
              Icon(
                icon,
                size: 16.5,
                color: isActive ? Colors.white : AppColors.body,
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: isActive ? Colors.white : AppColors.navy,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: isActive
                      ? Colors.white.withValues(alpha: 0.22)
                      : AppColors.lavenderBg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  count,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: isActive ? Colors.white : AppColors.primary,
                  ),
                ),
              ),
              if (hasDot) ...[
                const SizedBox(width: 6),
                Container(
                  width: 8.5,
                  height: 8.5,
                  decoration: BoxDecoration(
                    color: const Color(0xFFEF4444),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 1.5),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildZoneLabel({
    required IconData icon,
    required String title,
    required String pillText,
    required Color accentColor,
    required Color softBg,
    required Color softBorder,
  }) {
    return Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: softBg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: softBorder),
          ),
          child: Icon(icon, size: 17, color: accentColor),
        ),
        const SizedBox(width: 11),
        Text(
          title,
          style: const TextStyle(
            fontSize: 18.5,
            fontWeight: FontWeight.w800,
            color: AppColors.navy,
            letterSpacing: -0.25,
          ),
        ),
        const Spacer(),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: const Color(0xFFE5E0F3)),
          ),
          child: Text(
            pillText,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: accentColor,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildIndividualZone(bool isSi) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildZoneLabel(
          icon: LucideIcons.user,
          title: isSi ? 'තනි ක්‍රීඩා' : 'Individual Games',
          pillText: isSi ? 'තනිවම • 3' : 'SOLO • 3',
          accentColor: AppColors.primary,
          softBg: AppColors.lavenderBg,
          softBorder: const Color(0xFFE9E1FF),
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 820;
            final cards = [
              _SmartVirtualGameCard(
                title: isSi ? 'අනුපිළිවෙල' : 'Sequence Tiles',
                shortCue: isSi ? 'පිළිවෙලින් ඔබන්න' : 'Tap in order',
                tag: isSi ? 'තනි ක්‍රීඩාව' : 'SOLO',
                buttonLabel: isSi ? 'ක්‍රීඩා කරන්න' : 'Play',
                stageColors: const [
                  Color(0xFFF4F0FF),
                  Color(0xFFEDE9FE),
                  Color(0xFFE4DCFF),
                ],
                accentColor: AppColors.primary,
                ringColor: const Color(0xFFC4B5FD),
                animation: _ambientController,
                stageBuilder: (t) => _buildSequenceVirtualStage(t),
                onPlay: widget.onPlaySequence,
              ),
              _SmartVirtualGameCard(
                title: isSi ? 'ගැලපෙන යුගල' : 'Matching Pairs',
                shortCue: isSi ? 'කාඩ්පත් ගලපන්න' : 'Flip & match',
                tag: isSi ? 'තනි ක්‍රීඩාව' : 'SOLO',
                buttonLabel: isSi ? 'ක්‍රීඩා කරන්න' : 'Play',
                stageColors: const [
                  Color(0xFFECFDF5),
                  Color(0xFFE3F9F1),
                  Color(0xFFD2F4EA),
                ],
                accentColor: const Color(0xFF047857),
                ringColor: const Color(0xFF6EE7B7),
                animation: _ambientController,
                stageBuilder: (t) => _buildPairsVirtualStage(t),
                onPlay: widget.onPlayPairs,
              ),
              _SmartVirtualGameCard(
                title: isSi ? 'භාණ්ඩ මතකය' : 'Memory Items',
                shortCue: isSi ? 'භාණ්ඩ හඳුනාගන්න' : 'Spot the items',
                tag: isSi ? 'තනි ක්‍රීඩාව' : 'SOLO',
                buttonLabel: isSi ? 'ක්‍රීඩා කරන්න' : 'Play',
                stageColors: const [
                  Color(0xFFFFF7ED),
                  Color(0xFFFEF2F2),
                  Color(0xFFFCE7F3),
                ],
                accentColor: const Color(0xFF9D174D),
                ringColor: const Color(0xFFF9A8D4),
                animation: _ambientController,
                stageBuilder: (t) => _buildItemsVirtualStage(t),
                onPlay: widget.onPlayItems,
              ),
            ];

            if (isWide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: cards[0]),
                  const SizedBox(width: 18),
                  Expanded(child: cards[1]),
                  const SizedBox(width: 18),
                  Expanded(child: cards[2]),
                ],
              );
            }

            return Column(
              children: [
                cards[0],
                const SizedBox(height: 16),
                cards[1],
                const SizedBox(height: 16),
                cards[2],
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildCollaborativeZone(bool isSi) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildZoneLabel(
          icon: LucideIcons.users,
          title: isSi ? 'සාමූහික ක්‍රීඩා' : 'Collaborative Games',
          pillText: isSi ? 'මිතුරන් 2+' : '2+ PLAYERS',
          accentColor: const Color(0xFF059669),
          softBg: const Color(0xFFECFDF5),
          softBorder: const Color(0xFFA7F3D0),
        ),
        const SizedBox(height: 14),
        _VirtualMultiplayerArenaCard(
          isSinhala: isSi,
          hasInviteWaiting: widget.incomingInvites.isNotEmpty,
          animation: _ambientController,
          onPlay: widget.onPlayCollaborative,
        ),
      ],
    );
  }

  Widget _buildSequenceVirtualStage(double t) {
    final wave1 = math.sin(t * math.pi) * 5.0;
    final wave2 = math.sin((t + 0.35) * math.pi) * 6.0;
    final wave3 = math.sin((t + 0.7) * math.pi) * 5.0;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Transform.translate(
          offset: Offset(0, -wave1),
          child: Transform.rotate(
            angle: -0.08,
            child: _buildHoloTile('1', const Color(0xFFFDE68A), const Color(0xFF78350F)),
          ),
        ),
        const SizedBox(width: 12),
        Transform.translate(
          offset: Offset(0, -6 - wave2),
          child: _buildHoloTile('2', const Color(0xFF99F6E4), const Color(0xFF134E4A)),
        ),
        const SizedBox(width: 12),
        Transform.translate(
          offset: Offset(0, -wave3),
          child: Transform.rotate(
            angle: 0.08,
            child: _buildHoloTile('3', const Color(0xFFFBCFE8), const Color(0xFF831843)),
          ),
        ),
      ],
    );
  }

  Widget _buildHoloTile(String label, Color bg, Color fg) {
    return Container(
      width: 54,
      height: 54,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: Colors.white, width: 2.2),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Center(
        child: Text(
          label,
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            color: fg,
          ),
        ),
      ),
    );
  }

  Widget _buildPairsVirtualStage(double t) {
    final lift = math.sin(t * math.pi) * 5.5;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Transform.translate(
          offset: Offset(0, -lift),
          child: Transform.rotate(
            angle: -0.10,
            child: _buildVirtualCard('🌸', false),
          ),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 6),
          child: Icon(
            LucideIcons.sparkles,
            size: 19,
            color: Color(0xFF059669),
          ),
        ),
        Transform.translate(
          offset: Offset(0, lift - 4),
          child: Transform.rotate(
            angle: 0.10,
            child: _buildVirtualCard('🌸', true),
          ),
        ),
      ],
    );
  }

  Widget _buildVirtualCard(String emoji, bool glow) {
    return Container(
      width: 58,
      height: 72,
      decoration: BoxDecoration(
        color: glow ? const Color(0xFFFEF9C3) : Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: glow ? const Color(0xFFF59E0B) : const Color(0xFFD1FAE5),
          width: 2.2,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Center(child: Text(emoji, style: const TextStyle(fontSize: 28))),
    );
  }

  Widget _buildItemsVirtualStage(double t) {
    final floatA = math.sin(t * math.pi) * 5.0;
    final floatB = math.sin((t + 0.5) * math.pi) * 6.0;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Transform.translate(
          offset: Offset(0, floatA),
          child: _buildVirtualSphere('🍎'),
        ),
        const SizedBox(width: 12),
        Transform.translate(
          offset: Offset(0, -8 - floatB),
          child: _buildVirtualSphere('🫖', large: true),
        ),
        const SizedBox(width: 12),
        Transform.translate(
          offset: Offset(0, floatA),
          child: _buildVirtualSphere('📖'),
        ),
      ],
    );
  }

  Widget _buildVirtualSphere(String emoji, {bool large = false}) {
    final size = large ? 60.0 : 52.0;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0xFFFBCFE8), width: 2.2),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Center(
        child: Text(emoji, style: TextStyle(fontSize: large ? 27 : 22)),
      ),
    );
  }
}

class _SmartVirtualGameCard extends StatefulWidget {
  final String title;
  final String shortCue;
  final String tag;
  final String buttonLabel;
  final List<Color> stageColors;
  final Color accentColor;
  final Color ringColor;
  final Animation<double> animation;
  final Widget Function(double t) stageBuilder;
  final VoidCallback onPlay;

  const _SmartVirtualGameCard({
    required this.title,
    required this.shortCue,
    required this.tag,
    required this.buttonLabel,
    required this.stageColors,
    required this.accentColor,
    required this.ringColor,
    required this.animation,
    required this.stageBuilder,
    required this.onPlay,
  });

  @override
  State<_SmartVirtualGameCard> createState() => _SmartVirtualGameCardState();
}

class _SmartVirtualGameCardState extends State<_SmartVirtualGameCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onPlay,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          transform: Matrix4.translationValues(0, _hovered ? -5 : 0, 0),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            boxShadow: [
              BoxShadow(
                color: (_hovered ? AppColors.primary : AppColors.navy)
                    .withValues(alpha: _hovered ? 0.12 : 0.05),
                blurRadius: _hovered ? 24 : 18,
                offset: Offset(0, _hovered ? 10 : 6),
              ),
            ],
          ),
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: _hovered
                  ? AppColors.primary.withValues(alpha: 0.45)
                  : const Color(0xFFE5E0F3),
              width: _hovered ? 1.5 : 1.0,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Serene Pastel Interactive Stage
              Container(
                height: 168,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: widget.stageColors,
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  border: const Border(
                    bottom: BorderSide(color: Color(0xFFECE8F7), width: 1),
                  ),
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // Subtle concentric decorative rings
                    Container(
                      width: 148,
                      height: 148,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: widget.ringColor.withValues(alpha: 0.35),
                          width: 1.2,
                        ),
                      ),
                    ),
                    Container(
                      width: 98,
                      height: 98,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.55),
                      ),
                    ),
                    // Crisp frosted tag pill
                    Positioned(
                      top: 12,
                      left: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4.5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.92),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: widget.ringColor.withValues(alpha: 0.55),
                          ),
                        ),
                        child: Text(
                          widget.tag,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: widget.accentColor,
                            letterSpacing: 0.45,
                          ),
                        ),
                      ),
                    ),
                    // Floating animated game objects
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: AnimatedBuilder(
                        animation: widget.animation,
                        builder: (context, _) =>
                            widget.stageBuilder(widget.animation.value),
                      ),
                    ),
                  ],
                ),
              ),

              // Clean Carevora card body
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      widget.title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: AppColors.navy,
                        letterSpacing: -0.25,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      widget.shortCue,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                        color: AppColors.body,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.primary.withValues(alpha: 0.22),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: widget.onPlay,
                          borderRadius: BorderRadius.circular(999),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12.5),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(
                                  LucideIcons.play,
                                  size: 15.5,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  widget.buttonLabel,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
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
}

class _VirtualMultiplayerArenaCard extends StatefulWidget {
  final bool isSinhala;
  final bool hasInviteWaiting;
  final Animation<double> animation;
  final VoidCallback onPlay;

  const _VirtualMultiplayerArenaCard({
    required this.isSinhala,
    required this.hasInviteWaiting,
    required this.animation,
    required this.onPlay,
  });

  @override
  State<_VirtualMultiplayerArenaCard> createState() =>
      _VirtualMultiplayerArenaCardState();
}

class _VirtualMultiplayerArenaCardState
    extends State<_VirtualMultiplayerArenaCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final isSi = widget.isSinhala;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onPlay,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          transform: Matrix4.translationValues(0, _hovered ? -4 : 0, 0),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            boxShadow: [
              BoxShadow(
                color: (_hovered ? AppColors.primary : AppColors.navy)
                    .withValues(alpha: _hovered ? 0.12 : 0.05),
                blurRadius: _hovered ? 24 : 18,
                offset: Offset(0, _hovered ? 10 : 6),
              ),
            ],
          ),
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: _hovered
                  ? AppColors.primary.withValues(alpha: 0.45)
                  : const Color(0xFFE5E0F3),
              width: _hovered ? 1.5 : 1.0,
            ),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 680;
              final stage = _buildVirtualPicnicStage(isSi);
              final info = _buildMinimalMultiplayerInfo(isSi, isWide);

              if (isWide) {
                return IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(width: 340, child: stage),
                      Expanded(child: info),
                    ],
                  ),
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(height: 170, child: stage),
                  info,
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildVirtualPicnicStage(bool isSi) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Color(0xFFF4F0FF),
            Color(0xFFEEF2FF),
            Color(0xFFECFDF5),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border(
          right: BorderSide(color: Color(0xFFECE8F7), width: 1),
        ),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 164,
            height: 164,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: const Color(0xFFC4B5FD).withValues(alpha: 0.40),
                width: 1.2,
              ),
            ),
          ),
          Container(
            width: 108,
            height: 108,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: 0.58),
            ),
          ),
          Positioned(
            top: 14,
            left: 14,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: const Color(0xFFA7F3D0)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: const BoxDecoration(
                      color: Color(0xFF10B981),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    isSi ? 'මිතුරන් 2+' : '2+ LIVE',
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF047857),
                      letterSpacing: 0.45,
                    ),
                  ),
                ],
              ),
            ),
          ),
          AnimatedBuilder(
            animation: widget.animation,
            builder: (context, _) {
              final dy = math.sin(widget.animation.value * math.pi) * 5.0;
              return Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Transform.translate(
                      offset: Offset(0, dy),
                      child: _buildAvatarOrb('👵', const Color(0xFFFCE7F3)),
                    ),
                    const SizedBox(width: 10),
                    Transform.translate(
                      offset: Offset(0, -6 - dy),
                      child: Container(
                        width: 68,
                        height: 68,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFFFEF3C7), Color(0xFFFDE68A)],
                          ),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 3),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.navy.withValues(alpha: 0.10),
                              blurRadius: 14,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: const Center(
                          child: Text('🧺', style: TextStyle(fontSize: 32)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Transform.translate(
                      offset: Offset(0, dy),
                      child: _buildAvatarOrb('👴', const Color(0xFFCCFBF1)),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildAvatarOrb(String emoji, Color bg) {
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: bg,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2.5),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Center(child: Text(emoji, style: const TextStyle(fontSize: 22))),
    );
  }

  Widget _buildMinimalMultiplayerInfo(bool isSi, bool isWide) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      child: Column(
        crossAxisAlignment:
            isWide ? CrossAxisAlignment.start : CrossAxisAlignment.center,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: isWide ? WrapAlignment.start : WrapAlignment.center,
            children: [
              _buildMiniBadge(
                isSi ? '🤝 මිතුරන් සමඟ' : '🤝 Play With Friends',
                AppColors.lavenderBg,
                AppColors.primary,
                const Color(0xFFE9E1FF),
              ),
              if (widget.hasInviteWaiting)
                _buildMiniBadge(
                  isSi ? '🔔 නව ආරාධනාවක්!' : '🔔 Invite Waiting!',
                  const Color(0xFFFEF2F2),
                  const Color(0xFFDC2626),
                  const Color(0xFFFECACA),
                ),
            ],
          ),
          const SizedBox(height: 11),
          Text(
            isSi ? 'හවුල් විනෝද චාරිකාව' : 'Shared Picnic Chain',
            textAlign: isWide ? TextAlign.left : TextAlign.center,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            isSi
                ? 'මිතුරන් සමඟ එක්ව මතකය බෙදාගෙන සෙල්ලම් කරන්න'
                : 'Invite friends & build a picnic basket together',
            textAlign: isWide ? TextAlign.left : TextAlign.center,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: AppColors.body,
            ),
          ),
          const SizedBox(height: 18),
          Container(
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(999),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.22),
                  blurRadius: 14,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: widget.onPlay,
                borderRadius: BorderRadius.circular(999),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 26,
                    vertical: 13,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        LucideIcons.users,
                        size: 16.5,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 9),
                      Text(
                        isSi ? 'එක්ව ක්‍රීඩා කරන්න' : 'Play Together',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Icon(
                        LucideIcons.arrowRight,
                        size: 16.5,
                        color: Colors.white,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMiniBadge(String text, Color bg, Color fg, Color border) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}
