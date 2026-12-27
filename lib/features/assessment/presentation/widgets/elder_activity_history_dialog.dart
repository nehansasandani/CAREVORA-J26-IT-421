import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../application/social_audit_service.dart';

/// Displays an Elder's auto-tracked activities up to the current date
/// (grouped by date and Morning / Afternoon / Night) in a calm,
/// international-standard healthcare activity monitoring dialog.
class ElderActivityHistoryDialog extends StatefulWidget {
  final int residentId;
  final String residentName;
  final String roomNumber;
  final String caregiverName;
  final String? authToken;
  final bool isSinhala;

  const ElderActivityHistoryDialog({
    super.key,
    required this.residentId,
    required this.residentName,
    required this.roomNumber,
    required this.caregiverName,
    this.authToken,
    this.isSinhala = false,
  });

  @override
  State<ElderActivityHistoryDialog> createState() =>
      _ElderActivityHistoryDialogState();
}

enum _SyncState { syncing, synced, error }

class _ActivityDialogPalette {
  static const Color sage = Color(0xFF789B83);
  static const Color forest = Color(0xFF315C49);
  static const Color ivory = Color(0xFFF8F8F3);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color softGreen = Color(0xFFEAF2EC);
  static const Color headerTint = Color(0xFFF1F6F2);
  static const Color border = Color(0xFFE4EAE3);
  static const Color textPrimary = Color(0xFF25372F);
  static const Color textMuted = Color(0xFF77857C);

  static const Color completedBg = Color(0xFFEAF4EE);
  static const Color completedBorder = Color(0xFFC5DFCE);
  static const Color completedText = Color(0xFF1E5D40);

  static const Color pendingBg = Color(0xFFFDF6E7);
  static const Color pendingBorder = Color(0xFFF0D9AA);
  static const Color pendingText = Color(0xFF915712);

  static const Color errorBg = Color(0xFFFDF2F2);
  static const Color errorBorder = Color(0xFFF5C9C9);
  static const Color errorText = Color(0xFF9B2C2C);
}

class _ElderActivityHistoryDialogState extends State<ElderActivityHistoryDialog>
    with TickerProviderStateMixin {
  bool _isSyncing = true;
  bool _isInitialLoading = true;
  _SyncState _syncState = _SyncState.syncing;
  List<ElderDailyActivityReport> _history = const [];

  late final AnimationController _entranceController;
  late final AnimationController _refreshSpinController;
  late final Animation<double> _fadeAnimation;
  late final Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _entranceController,
      curve: Curves.easeOutCubic,
    );
    _scaleAnimation = Tween<double>(begin: 0.96, end: 1.0).animate(
      CurvedAnimation(parent: _entranceController, curve: Curves.easeOutCubic),
    );
    _refreshSpinController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _entranceController.forward();
    _loadInitialAndSync();
  }

  @override
  void dispose() {
    _entranceController.dispose();
    _refreshSpinController.dispose();
    super.dispose();
  }

  Future<void> _loadInitialAndSync() async {
    await ElderActivityTelemetryService.loadFromStorage(force: true);
    if (mounted) {
      setState(() {
        _history = ElderActivityTelemetryService.getHistoryForResidentSync(
          residentId: widget.residentId,
          residentName: widget.residentName,
        );
        _isInitialLoading = false;
      });
    }
    await _syncFromBackend();
  }

  Future<void> _syncFromBackend() async {
    if (mounted) {
      setState(() {
        _isSyncing = true;
        _syncState = _SyncState.syncing;
      });
      if (!_refreshSpinController.isAnimating) {
        _refreshSpinController.repeat();
      }
    }
    try {
      final synced =
          await ElderActivityTelemetryService.syncResidentActivityHistoryFromBackend(
            residentId: widget.residentId,
            residentName: widget.residentName,
            token: widget.authToken,
          );
      if (mounted) {
        _refreshSpinController.stop();
        _refreshSpinController.reset();
        setState(() {
          _history = synced;
          _isSyncing = false;
          _isInitialLoading = false;
          _syncState = _SyncState.synced;
        });
      }
    } catch (_) {
      if (mounted) {
        _refreshSpinController.stop();
        _refreshSpinController.reset();
        setState(() {
          _isSyncing = false;
          _isInitialLoading = false;
          _syncState = _SyncState.error;
        });
      }
    }
  }

  String _formatDateOnly(String dateKey) {
    final parsed = DateTime.tryParse(dateKey);
    if (parsed == null) return dateKey;
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${parsed.day} ${months[parsed.month - 1]} ${parsed.year}';
  }

  String? _relativeDayBadge(String dateKey, bool isSi) {
    final parsed = DateTime.tryParse(dateKey);
    if (parsed == null) return null;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final dayOnly = DateTime(parsed.year, parsed.month, parsed.day);
    if (dayOnly == today) return isSi ? 'අද' : 'Today';
    if (dayOnly == yesterday) return isSi ? 'ඊයේ' : 'Yesterday';
    return null;
  }

  String _initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'E';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final bool isSi = widget.isSinhala;
    final bool reduceMotion = MediaQuery.disableAnimationsOf(context);
    final size = MediaQuery.of(context).size;
    final bool isCompact = size.width < 680;
    final todayFormatted = _formatDateOnly(
      ElderActivityTelemetryService.dateKeyFor(DateTime.now()),
    );

    final int totalActivities = _history.fold<int>(
      0,
      (sum, d) => sum + d.totalPeriodActivitiesCount,
    );
    final double? latestScore = _history.isNotEmpty
        ? ElderActivityTelemetryService.computeAutoSocialScore(_history.first)
        : null;

    final dialogCard = Dialog(
      backgroundColor: _ActivityDialogPalette.ivory,
      surfaceTintColor: Colors.transparent,
      elevation: 14,
      shadowColor: _ActivityDialogPalette.forest.withValues(alpha: 0.14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(isCompact ? 18 : 22),
        side: const BorderSide(
          color: _ActivityDialogPalette.border,
          width: 1.2,
        ),
      ),
      insetPadding: EdgeInsets.symmetric(
        horizontal: isCompact ? 10 : 28,
        vertical: isCompact ? 12 : 24,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 920,
          maxHeight: size.height * (isCompact ? 0.94 : 0.90),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(isCompact ? 17 : 21),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Premium Sage Header
              _buildHeader(
                isSi: isSi,
                isCompact: isCompact,
                todayFormatted: todayFormatted,
              ),

              // Subtle non-blocking progress bar when syncing
              AnimatedSwitcher(
                duration: Duration(milliseconds: reduceMotion ? 0 : 200),
                child: _isSyncing
                    ? const LinearProgressIndicator(
                        key: ValueKey('sync_bar'),
                        minHeight: 2.5,
                        color: _ActivityDialogPalette.forest,
                        backgroundColor: _ActivityDialogPalette.softGreen,
                      )
                    : const Divider(
                        key: ValueKey('sync_divider'),
                        height: 1,
                        thickness: 1,
                        color: _ActivityDialogPalette.border,
                      ),
              ),

              // 2. Scrollable Body (Profile + KPI Cards + Timeline History)
              Flexible(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    isCompact ? 14 : 24,
                    isCompact ? 14 : 20,
                    isCompact ? 14 : 24,
                    isCompact ? 14 : 20,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Resident Profile Card
                      _buildResidentProfileCard(
                        isSi: isSi,
                        isCompact: isCompact,
                      ),
                      const SizedBox(height: 16),

                      // Three Activity Summary Statistic Cards
                      _buildSummaryCardsRow(
                        isSi: isSi,
                        isCompact: isCompact,
                        reduceMotion: reduceMotion,
                        activeDays: _history.length,
                        totalActivities: totalActivities,
                        latestScore: latestScore,
                      ),
                      const SizedBox(height: 20),

                      // Sync warning banner if backend sync failed
                      if (_syncState == _SyncState.error) ...[
                        _buildSyncErrorBanner(isSi),
                        const SizedBox(height: 16),
                      ],

                      // Section Heading for Daily Timeline
                      Row(
                        children: [
                          const Icon(
                            LucideIcons.clock3,
                            size: 16,
                            color: _ActivityDialogPalette.forest,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              isSi
                                  ? 'දෛනික ක්‍රියාකාරකම් කාලසටහන'
                                  : 'Daily Activity Timeline',
                              style: const TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w800,
                                color: _ActivityDialogPalette.textPrimary,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (_history.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            Text(
                              isSi
                                  ? 'දින ${_history.length} ක වාර්තා'
                                  : '${_history.length} ${_history.length == 1 ? 'day' : 'days'} recorded',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: _ActivityDialogPalette.textMuted,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Loading Skeleton / Empty State / Day-by-Day Cards
                      AnimatedSwitcher(
                        duration: Duration(
                          milliseconds: reduceMotion ? 0 : 240,
                        ),
                        child:
                            (_isInitialLoading ||
                                (_isSyncing && _history.isEmpty))
                            ? _buildLoadingSkeletons()
                            : _history.isEmpty
                            ? _buildEmptyState(isSi, isCompact)
                            : Column(
                                key: ValueKey('history_${_history.length}'),
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  for (int i = 0; i < _history.length; i++) ...[
                                    if (i > 0) const SizedBox(height: 14),
                                    _buildDayCard(
                                      _history[i],
                                      isSi: isSi,
                                      isCompact: isCompact,
                                      reduceMotion: reduceMotion,
                                    ),
                                  ],
                                ],
                              ),
                      ),
                    ],
                  ),
                ),
              ),

              // 3. Fixed Footer Actions
              _buildFooter(isSi: isSi, isCompact: isCompact),
            ],
          ),
        ),
      ),
    );

    if (reduceMotion) return dialogCard;

    return FadeTransition(
      opacity: _fadeAnimation,
      child: ScaleTransition(scale: _scaleAnimation, child: dialogCard),
    );
  }

  Widget _buildHeader({
    required bool isSi,
    required bool isCompact,
    required String todayFormatted,
  }) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        isCompact ? 16 : 24,
        isCompact ? 16 : 20,
        isCompact ? 12 : 20,
        isCompact ? 14 : 18,
      ),
      decoration: const BoxDecoration(color: _ActivityDialogPalette.headerTint),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: isCompact ? 42 : 48,
            height: isCompact ? 42 : 48,
            decoration: BoxDecoration(
              color: _ActivityDialogPalette.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _ActivityDialogPalette.border),
              boxShadow: [
                BoxShadow(
                  color: _ActivityDialogPalette.forest.withValues(alpha: 0.06),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: const Icon(
              LucideIcons.calendarCheck2,
              color: _ActivityDialogPalette.forest,
              size: 22,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isSi
                      ? 'වැඩිහිටි දෛනික ක්‍රියාකාරකම්'
                      : 'Elder Daily Activities',
                  style: TextStyle(
                    fontSize: isCompact ? 18 : 21,
                    fontWeight: FontWeight.w800,
                    color: _ActivityDialogPalette.textPrimary,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  isSi
                      ? 'දෛනික සුවතාව සහ ක්‍රියාකාරකම් පිළිබඳ වාර්තාව'
                      : 'Daily wellness & auto-tracked activity report',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: _ActivityDialogPalette.textMuted,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: _ActivityDialogPalette.surface,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: _ActivityDialogPalette.border,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            LucideIcons.calendar,
                            size: 12.5,
                            color: _ActivityDialogPalette.forest,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            todayFormatted,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: _ActivityDialogPalette.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _buildSyncStatusBadge(isSi),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Semantics(
            button: true,
            label: isSi ? 'වසන්න' : 'Close dialog',
            child: Material(
              color: _ActivityDialogPalette.surface,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => Navigator.pop(context),
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: _ActivityDialogPalette.border),
                  ),
                  child: const Icon(
                    LucideIcons.x,
                    size: 18,
                    color: _ActivityDialogPalette.textMuted,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSyncStatusBadge(bool isSi) {
    final Color bg;
    final Color border;
    final Color fg;
    final IconData icon;
    final String label;

    switch (_syncState) {
      case _SyncState.syncing:
        bg = _ActivityDialogPalette.pendingBg;
        border = _ActivityDialogPalette.pendingBorder;
        fg = _ActivityDialogPalette.pendingText;
        icon = LucideIcons.refreshCw;
        label = isSi ? 'සමමුහුර්ත වෙමින්...' : 'Synchronizing...';
        break;
      case _SyncState.synced:
        bg = _ActivityDialogPalette.completedBg;
        border = _ActivityDialogPalette.completedBorder;
        fg = _ActivityDialogPalette.completedText;
        icon = LucideIcons.cloudCheck;
        label = isSi ? 'සමමුහුර්ත විය' : 'Synchronized';
        break;
      case _SyncState.error:
        bg = _ActivityDialogPalette.errorBg;
        border = _ActivityDialogPalette.errorBorder;
        fg = _ActivityDialogPalette.errorText;
        icon = LucideIcons.cloudOff;
        label = isSi ? 'දේශීය වාර්තා පමණි' : 'Offline / Local Data';
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12.5, color: fg),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResidentProfileCard({
    required bool isSi,
    required bool isCompact,
  }) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isCompact ? 14 : 18,
        vertical: isCompact ? 14 : 16,
      ),
      decoration: BoxDecoration(
        color: _ActivityDialogPalette.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _ActivityDialogPalette.border),
        boxShadow: [
          BoxShadow(
            color: _ActivityDialogPalette.forest.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: _ActivityDialogPalette.softGreen,
              shape: BoxShape.circle,
              border: Border.all(
                color: _ActivityDialogPalette.sage.withValues(alpha: 0.45),
                width: 1.5,
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              _initials(widget.residentName),
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: _ActivityDialogPalette.forest,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.residentName,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: _ActivityDialogPalette.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _buildProfileChip(
                      icon: LucideIcons.doorOpen,
                      text: isSi
                          ? 'කාමරය ${widget.roomNumber}'
                          : 'Room ${widget.roomNumber}',
                      bg: _ActivityDialogPalette.ivory,
                      fg: _ActivityDialogPalette.textPrimary,
                    ),
                    _buildProfileChip(
                      icon: LucideIcons.userCheck,
                      text: isSi
                          ? 'සත්කාරක: ${widget.caregiverName}'
                          : 'Caregiver: ${widget.caregiverName}',
                      bg: _ActivityDialogPalette.softGreen,
                      fg: _ActivityDialogPalette.forest,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProfileChip({
    required IconData icon,
    required String text,
    required Color bg,
    required Color fg,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _ActivityDialogPalette.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13.5, color: fg),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryCardsRow({
    required bool isSi,
    required bool isCompact,
    required bool reduceMotion,
    required int activeDays,
    required int totalActivities,
    required double? latestScore,
  }) {
    final cards = [
      _StatMetricCard(
        delayMs: reduceMotion ? 0 : 40,
        icon: LucideIcons.calendarDays,
        title: isSi ? 'සක්‍රීය දින' : 'Active Days',
        value: '$activeDays',
        subtitle: isSi
            ? 'ක්‍රියාකාරකම් සටහන් වූ දින'
            : 'Days with recorded logs',
        tint: _ActivityDialogPalette.softGreen,
        accent: _ActivityDialogPalette.forest,
      ),
      _StatMetricCard(
        delayMs: reduceMotion ? 0 : 100,
        icon: LucideIcons.checkCircle2,
        title: isSi ? 'මුළු ක්‍රියාකාරකම්' : 'Total Activities',
        value: '$totalActivities',
        subtitle: isSi ? 'උදෑසන, දහවල් සහ රාත්‍රී' : 'Across all time periods',
        tint: _ActivityDialogPalette.completedBg,
        accent: _ActivityDialogPalette.completedText,
      ),
      _StatMetricCard(
        delayMs: reduceMotion ? 0 : 160,
        icon: LucideIcons.sparkles,
        title: isSi ? 'නවතම ස්වයංක්‍රීය ලකුණු' : 'Latest Auto Score',
        value: latestScore != null ? '${latestScore.toStringAsFixed(1)}%' : '—',
        subtitle: latestScore != null
            ? (isSi
                  ? 'සමාජ ක්‍රියාකාරීත්ව දර්ශකය'
                  : 'Auto engagement indicator')
            : (isSi ? 'තවම ගණනය කර නැත' : 'Not yet calculated'),
        tint: _ActivityDialogPalette.ivory,
        accent: _ActivityDialogPalette.forest,
      ),
    ];

    if (isCompact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          cards[0],
          const SizedBox(height: 10),
          cards[1],
          const SizedBox(height: 10),
          cards[2],
        ],
      );
    }

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: cards[0]),
          const SizedBox(width: 12),
          Expanded(child: cards[1]),
          const SizedBox(width: 12),
          Expanded(child: cards[2]),
        ],
      ),
    );
  }

  Widget _buildSyncErrorBanner(bool isSi) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: _ActivityDialogPalette.errorBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _ActivityDialogPalette.errorBorder),
      ),
      child: Row(
        children: [
          const Icon(
            LucideIcons.wifiOff,
            size: 16,
            color: _ActivityDialogPalette.errorText,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              isSi
                  ? 'සේවාදායකය සමඟ සමමුහුර්ත කිරීමට නොහැකි විය. දේශීයව සුරැකි වාර්තා පෙන්වයි.'
                  : 'Unable to sync with server. Displaying locally cached records.',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: _ActivityDialogPalette.errorText,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingSkeletons() {
    return Column(
      key: const ValueKey('loading_skeletons'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: List.generate(
        2,
        (index) => Container(
          margin: EdgeInsets.only(bottom: index == 0 ? 14 : 0),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: _ActivityDialogPalette.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _ActivityDialogPalette.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _skeletonBox(width: 150, height: 16),
                  const Spacer(),
                  _skeletonBox(width: 82, height: 22, radius: 12),
                ],
              ),
              const SizedBox(height: 16),
              _skeletonBox(width: double.infinity, height: 52, radius: 12),
              const SizedBox(height: 10),
              _skeletonBox(width: double.infinity, height: 52, radius: 12),
            ],
          ),
        ),
      ),
    );
  }

  Widget _skeletonBox({
    required double width,
    required double height,
    double radius = 8,
  }) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: _ActivityDialogPalette.softGreen.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }

  Widget _buildEmptyState(bool isSi, bool isCompact) {
    return Container(
      key: const ValueKey('empty_state'),
      padding: EdgeInsets.symmetric(
        horizontal: isCompact ? 18 : 32,
        vertical: isCompact ? 24 : 32,
      ),
      decoration: BoxDecoration(
        color: _ActivityDialogPalette.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _ActivityDialogPalette.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Image.asset(
                  'assets/images/activity_history_empty.jpg',
                  fit: BoxFit.cover,
                  alignment: const Alignment(0.0, -0.15),
                  errorBuilder: (_, _, _) => Image.asset(
                    'assets/images/caregiver_emotional_wellness_hero.jpg',
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Container(
                      color: _ActivityDialogPalette.softGreen,
                      alignment: Alignment.center,
                      child: const Icon(
                        LucideIcons.calendarClock,
                        size: 42,
                        color: _ActivityDialogPalette.forest,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            isSi ? 'තවම ක්‍රියාකාරකම් වාර්තා නොමැත' : 'No Activity Records Yet',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: _ActivityDialogPalette.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Text(
              isSi
                  ? 'වැඩිහිටියාගේ දෛනික ක්‍රියාකාරකම් සටහන් වූ විට ඒවා මෙහි දිස්වනු ඇත.'
                  : 'Once the elder’s daily activities are recorded across Morning, Afternoon, or Night, they will appear here automatically.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13.5,
                color: _ActivityDialogPalette.textMuted,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDayCard(
    ElderDailyActivityReport report, {
    required bool isSi,
    required bool isCompact,
    required bool reduceMotion,
  }) {
    final autoScore = ElderActivityTelemetryService.computeAutoSocialScore(
      report,
    );
    final autoPeer = ElderActivityTelemetryService.computeAutoPeerLabel(report);
    final relBadge = _relativeDayBadge(report.dateKey, isSi);
    final morning = report.activitiesForPeriod('morning');
    final afternoon = report.activitiesForPeriod('afternoon');
    final night = report.activitiesForPeriod('night');

    return Container(
      padding: EdgeInsets.all(isCompact ? 14 : 18),
      decoration: BoxDecoration(
        color: _ActivityDialogPalette.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _ActivityDialogPalette.border, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: _ActivityDialogPalette.forest.withValues(alpha: 0.045),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Date Header Row
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: _ActivityDialogPalette.softGreen,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      LucideIcons.calendar,
                      size: 15,
                      color: _ActivityDialogPalette.forest,
                    ),
                  ),
                  Text(
                    _formatDateOnly(report.dateKey),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: _ActivityDialogPalette.textPrimary,
                    ),
                  ),
                  if (relBadge != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: _ActivityDialogPalette.forest,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        relBadge,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                ],
              ),
              if (autoScore != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: _ActivityDialogPalette.completedBg,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: _ActivityDialogPalette.completedBorder,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        LucideIcons.sparkles,
                        size: 13,
                        color: _ActivityDialogPalette.completedText,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '${autoScore.toStringAsFixed(1)}%${autoPeer != null ? ' • $autoPeer' : ''}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: _ActivityDialogPalette.completedText,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),

          // Secondary info chips (Calls count & Meal companions)
          if (report.callsCount > 0 || report.mealCompany != null) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (report.callsCount > 0)
                  _buildSecondaryChip(
                    icon: LucideIcons.phoneCall,
                    label: isSi
                        ? 'ඇමතුම්: ${report.callsCount}'
                        : 'Calls: ${report.callsCount}',
                  ),
                if (report.mealCompany != null)
                  _buildSecondaryChip(
                    icon: LucideIcons.utensils,
                    label: isSi
                        ? 'ආහාර: ${report.mealCompany == 'friends' ? 'මිතුරන් සමඟ' : 'තනිව'}'
                        : 'Meals: ${report.mealCompany == 'friends' ? 'With Friends' : 'Alone'}',
                  ),
              ],
            ),
          ],

          const SizedBox(height: 14),
          const Divider(height: 1, color: _ActivityDialogPalette.border),
          const SizedBox(height: 14),

          // Vertical Timeline: Morning -> Afternoon -> Night
          _buildPeriodTimelineItem(
            emoji: '🌅',
            label: isSi ? 'උදෑසන' : 'Morning',
            items: morning,
            isSi: isSi,
            isLast: false,
          ),
          _buildPeriodTimelineItem(
            emoji: '☀️',
            label: isSi ? 'දහවල්' : 'Afternoon',
            items: afternoon,
            isSi: isSi,
            isLast: false,
          ),
          _buildPeriodTimelineItem(
            emoji: '🌙',
            label: isSi ? 'රාත්‍රී' : 'Night',
            items: night,
            isSi: isSi,
            isLast: true,
          ),
        ],
      ),
    );
  }

  Widget _buildSecondaryChip({required IconData icon, required String label}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: _ActivityDialogPalette.ivory,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _ActivityDialogPalette.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: _ActivityDialogPalette.forest),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _ActivityDialogPalette.textPrimary,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPeriodTimelineItem({
    required String emoji,
    required String label,
    required List<ElderPeriodActivityRecord> items,
    required bool isSi,
    required bool isLast,
  }) {
    final bool hasItems = items.isNotEmpty;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Left timeline dot & connector line
          SizedBox(
            width: 24,
            child: Column(
              children: [
                const SizedBox(height: 4),
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: hasItems
                        ? _ActivityDialogPalette.forest
                        : _ActivityDialogPalette.surface,
                    border: Border.all(
                      color: hasItems
                          ? _ActivityDialogPalette.forest
                          : _ActivityDialogPalette.sage,
                      width: 2,
                    ),
                  ),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      color: _ActivityDialogPalette.border,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),

          // Right period content
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(emoji, style: const TextStyle(fontSize: 15)),
                      const SizedBox(width: 6),
                      Text(
                        label,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: _ActivityDialogPalette.textPrimary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (hasItems)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: _ActivityDialogPalette.softGreen,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '${items.length}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: _ActivityDialogPalette.forest,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (!hasItems)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: _ActivityDialogPalette.ivory,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _ActivityDialogPalette.border,
                        ),
                      ),
                      child: Text(
                        isSi
                            ? 'තවම ක්‍රියාකාරකම් සටහන් වී නැත'
                            : 'No activities recorded yet',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: _ActivityDialogPalette.textMuted,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    )
                  else
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (int i = 0; i < items.length; i++) ...[
                          if (i > 0) const SizedBox(height: 8),
                          _ActivityRecordTile(entry: items[i], isSi: isSi),
                        ],
                      ],
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFooter({required bool isSi, required bool isCompact}) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isCompact ? 14 : 24,
        vertical: isCompact ? 12 : 14,
      ),
      decoration: const BoxDecoration(
        color: _ActivityDialogPalette.surface,
        border: Border(top: BorderSide(color: _ActivityDialogPalette.border)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Semantics(
            button: true,
            label: isSi ? 'නැවුම් කරන්න' : 'Refresh activity history',
            child: OutlinedButton.icon(
              onPressed: _isSyncing ? null : _syncFromBackend,
              icon: RotationTransition(
                turns: _refreshSpinController,
                child: const Icon(LucideIcons.refreshCw, size: 16),
              ),
              label: Text(
                isSi ? 'නැවුම් කරන්න' : 'Refresh',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: _ActivityDialogPalette.forest,
                side: const BorderSide(color: _ActivityDialogPalette.sage),
                minimumSize: const Size(0, 46),
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Semantics(
            button: true,
            label: isSi ? 'වසන්න' : 'Close dialog',
            child: ElevatedButton.icon(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(LucideIcons.check, size: 16),
              label: Text(
                isSi ? 'වසන්න' : 'Close',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: _ActivityDialogPalette.forest,
                foregroundColor: Colors.white,
                elevation: 0,
                minimumSize: const Size(0, 46),
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatMetricCard extends StatefulWidget {
  final int delayMs;
  final IconData icon;
  final String title;
  final String value;
  final String subtitle;
  final Color tint;
  final Color accent;

  const _StatMetricCard({
    required this.delayMs,
    required this.icon,
    required this.title,
    required this.value,
    required this.subtitle,
    required this.tint,
    required this.accent,
  });

  @override
  State<_StatMetricCard> createState() => _StatMetricCardState();
}

class _StatMetricCardState extends State<_StatMetricCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduceMotion ? 1.0 : 0.0, end: 1.0),
      duration: Duration(milliseconds: reduceMotion ? 0 : 280 + widget.delayMs),
      curve: Curves.easeOutCubic,
      builder: (context, progress, child) {
        return Opacity(
          opacity: progress,
          child: Transform.translate(
            offset: Offset(0, (1.0 - progress) * 10),
            child: child,
          ),
        );
      },
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: _ActivityDialogPalette.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: _hovered
                  ? _ActivityDialogPalette.sage
                  : _ActivityDialogPalette.border,
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: _ActivityDialogPalette.forest.withValues(
                  alpha: _hovered ? 0.09 : 0.04,
                ),
                blurRadius: _hovered ? 16 : 10,
                offset: Offset(0, _hovered ? 6 : 3),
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
                      color: widget.tint,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(widget.icon, size: 17, color: widget.accent),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.title,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: _ActivityDialogPalette.textMuted,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                widget.value,
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: widget.accent,
                  height: 1.1,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                widget.subtitle,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: _ActivityDialogPalette.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActivityRecordTile extends StatelessWidget {
  final ElderPeriodActivityRecord entry;
  final bool isSi;

  const _ActivityRecordTile({required this.entry, required this.isSi});

  @override
  Widget build(BuildContext context) {
    final bool isDone = entry.completed;
    final Color bg = isDone
        ? _ActivityDialogPalette.completedBg
        : _ActivityDialogPalette.pendingBg;
    final Color border = isDone
        ? _ActivityDialogPalette.completedBorder
        : _ActivityDialogPalette.pendingBorder;
    final Color fg = isDone
        ? _ActivityDialogPalette.completedText
        : _ActivityDialogPalette.pendingText;

    final String durationText = entry.durationSeconds > 0
        ? ElderActivityTelemetryService.formatDurationCompact(
            entry.durationSeconds,
          )
        : '';
    final String? detailText = entry.details?.trim();
    final bool hasDetails = detailText != null && detailText.isNotEmpty;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: _ActivityDialogPalette.surface.withValues(alpha: 0.9),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: border),
            ),
            alignment: Alignment.center,
            child: Text(entry.emoji, style: const TextStyle(fontSize: 18)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      entry.label(isSinhala: isSi),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: _ActivityDialogPalette.textPrimary,
                      ),
                    ),
                    if (durationText.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: _ActivityDialogPalette.surface,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(LucideIcons.timer, size: 12, color: fg),
                            const SizedBox(width: 4),
                            Text(
                              durationText,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: fg,
                              ),
                            ),
                          ],
                        ),
                      ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2.5,
                      ),
                      decoration: BoxDecoration(
                        color: _ActivityDialogPalette.surface.withValues(
                          alpha: 0.85,
                        ),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isDone
                                ? LucideIcons.checkCircle2
                                : LucideIcons.clock,
                            size: 12,
                            color: fg,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            isDone
                                ? (isSi ? 'සම්පූර්ණයි' : 'Completed')
                                : (isSi ? 'ප්‍රගතියේ' : 'In Progress'),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: fg,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (hasDetails) ...[
                  const SizedBox(height: 6),
                  Text(
                    detailText,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: _ActivityDialogPalette.textPrimary,
                      height: 1.4,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
