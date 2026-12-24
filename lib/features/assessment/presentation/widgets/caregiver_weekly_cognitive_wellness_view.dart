import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/localization/sinhala_name_transliterator.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../shared/widgets/carevora_avatar.dart';
import '../../application/cognitive_assessment_service.dart';

/// Data-driven Caregiver Weekly Cognitive Wellness view mirroring the
/// Caregiver Weekly Emotional Wellness dashboard:
/// 7-day trend chart, interactive daily overview strip, 5-domain cognitive
/// breakdown, caregiver attention insights, and detailed DB session records.
class CaregiverWeeklyCognitiveWellnessView extends StatefulWidget {
  final String? token;
  final String facilityName;
  final bool isSinhala;
  final VoidCallback onBackToResidents;

  const CaregiverWeeklyCognitiveWellnessView({
    super.key,
    required this.token,
    required this.facilityName,
    required this.isSinhala,
    required this.onBackToResidents,
  });

  @override
  State<CaregiverWeeklyCognitiveWellnessView> createState() =>
      _CaregiverWeeklyCognitiveWellnessViewState();
}

class _CaregiverWeeklyCognitiveWellnessViewState
    extends State<CaregiverWeeklyCognitiveWellnessView> {
  final TextEditingController _searchController = TextEditingController();
  ScrollController? _residentStripController;
  String _searchQuery = '';

  ScrollController get _stripController =>
      _residentStripController ??= ScrollController();

  void _scrollResidentStrip(double delta) {
    final ctrl = _stripController;
    if (!ctrl.hasClients) return;
    final target = (ctrl.offset + delta).clamp(
      0.0,
      ctrl.position.maxScrollExtent,
    );
    ctrl.animateTo(
      target,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  bool _isLoadingResidents = true;
  bool _isLoadingHistory = false;
  String? _loadError;

  List<CognitiveResidentProfile> _residents = [];
  int? _selectedResidentId;
  final Map<int, List<CognitiveSubmissionResult>> _historyCache = {};

  int _weekOffset = 0; // 0 = current week (Mon..Sun), -1 = last week, etc.
  int? _selectedDayIndex; // 0..6 within active week
  _SessionFilterMode _sessionFilter = _SessionFilterMode.selectedDay;

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _residentStripController?.dispose();
    super.dispose();
  }

  Future<void> _loadInitialData({bool forceRefresh = false}) async {
    if (mounted) {
      setState(() {
        _isLoadingResidents = true;
        _loadError = null;
        if (forceRefresh) {
          _historyCache.clear();
        }
      });
    }

    try {
      String? effectiveToken = widget.token;
      if (effectiveToken == null || effectiveToken.isEmpty) {
        effectiveToken = await CognitiveAssessmentService.getCaregiverToken();
      }

      final fetched = await CognitiveAssessmentService.fetchResidents(
        token: effectiveToken,
      );

      // Sort: prioritize residents who already have a cognitive score, then A–Z
      final sorted = List<CognitiveResidentProfile>.from(fetched);
      sorted.sort((a, b) {
        final aHas = a.cognitiveScore != null;
        final bHas = b.cognitiveScore != null;
        if (aHas != bHas) return aHas ? -1 : 1;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });

      int? targetId = _selectedResidentId;
      if (targetId == null || !sorted.any((r) => r.id == targetId)) {
        targetId = sorted.isNotEmpty ? sorted.first.id : null;
      }

      if (!mounted) return;
      setState(() {
        _residents = sorted;
        _selectedResidentId = targetId;
        _isLoadingResidents = false;
      });

      if (targetId != null) {
        await _loadHistoryForResident(
          targetId,
          tokenOverride: effectiveToken,
          forceRefresh: forceRefresh,
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoadingResidents = false;
        _loadError = e.toString();
      });
    }
  }

  Future<void> _loadHistoryForResident(
    int residentId, {
    String? tokenOverride,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _historyCache.containsKey(residentId)) {
      return;
    }

    if (mounted) {
      setState(() {
        _isLoadingHistory = true;
        _loadError = null;
      });
    }

    try {
      String? effectiveToken = tokenOverride ?? widget.token;
      if (effectiveToken == null || effectiveToken.isEmpty) {
        effectiveToken = await CognitiveAssessmentService.getCaregiverToken();
      }

      final history = await CognitiveAssessmentService.fetchHistory(
        residentId: residentId,
        token: effectiveToken,
      );

      // Ensure newest-first ordering by createdAt
      final sorted = List<CognitiveSubmissionResult>.from(history);
      sorted.sort((a, b) {
        final da = _parseTs(a.createdAt);
        final db = _parseTs(b.createdAt);
        if (da == null && db == null) return b.id.compareTo(a.id);
        if (da == null) return 1;
        if (db == null) return -1;
        return db.compareTo(da);
      });

      if (!mounted) return;
      setState(() {
        _historyCache[residentId] = sorted;
        _isLoadingHistory = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _historyCache[residentId] = _historyCache[residentId] ?? [];
        _isLoadingHistory = false;
        _loadError = e.toString();
      });
    }
  }

  void _selectResident(CognitiveResidentProfile resident) {
    setState(() {
      _selectedResidentId = resident.id;
      _weekOffset = 0;
      _selectedDayIndex = null;
      _sessionFilter = _SessionFilterMode.selectedDay;
    });
    _loadHistoryForResident(resident.id);
  }

  DateTime _startOfWeek(DateTime date) {
    final normalized = DateTime(date.year, date.month, date.day);
    return normalized.subtract(Duration(days: normalized.weekday - 1));
  }

  DateTime? _parseTs(String? iso) {
    if (iso == null || iso.trim().isEmpty) return null;
    return DateTime.tryParse(iso.trim())?.toLocal();
  }

  double? _normalizePct(double? val) {
    if (val == null) return null;
    if (val > 0.0 && val <= 1.0) return (val * 100.0).clamp(0.0, 100.0);
    return val.clamp(0.0, 100.0);
  }

  double? _sessionScore(CognitiveSubmissionResult s) {
    final acrf = _normalizePct(s.acrfScore);
    if (acrf != null) return acrf;
    final parts = <double>[
      if (_normalizePct(s.orientation) != null) _normalizePct(s.orientation)!,
      if (_normalizePct(s.memory) != null) _normalizePct(s.memory)!,
      if (_normalizePct(s.attention) != null) _normalizePct(s.attention)!,
      if (_normalizePct(s.recall) != null) _normalizePct(s.recall)!,
      if (_normalizePct(s.reasoning) != null) _normalizePct(s.reasoning)!,
    ];
    if (parts.isEmpty) return null;
    return parts.reduce((a, b) => a + b) / parts.length;
  }

  String _displayName(String rawName) {
    final clean = rawName.trim();
    if (clean.isEmpty) return widget.isSinhala ? 'නේවාසිකයා' : 'Resident';
    return widget.isSinhala
        ? SinhalaNameTransliterator.toSinhala(clean)
        : clean;
  }

  String _monthShort(int m) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return (m >= 1 && m <= 12) ? months[m - 1] : '';
  }

  String _dayShort(int weekday) {
    if (widget.isSinhala) {
      const siDays = ['සඳු', 'අඟ', 'බදා', 'බ්‍රහ', 'සිකු', 'සෙන', 'ඉරි'];
      return (weekday >= 1 && weekday <= 7) ? siDays[weekday - 1] : '';
    }
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return (weekday >= 1 && weekday <= 7) ? days[weekday - 1] : '';
  }

  String _formatWeekRange(DateTime mon, DateTime sun) {
    if (mon.month == sun.month && mon.year == sun.year) {
      return '${mon.day} – ${sun.day} ${_monthShort(sun.month)} ${sun.year}';
    }
    return '${mon.day} ${_monthShort(mon.month)} – ${sun.day} ${_monthShort(sun.month)} ${sun.year}';
  }

  String _formatTimestamp(String? iso) {
    final dt = _parseTs(iso);
    if (dt == null) return widget.isSinhala ? 'දිනය නැත' : 'Unknown date';
    final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final min = dt.minute.toString().padLeft(2, '0');
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    return '${dt.day} ${_monthShort(dt.month)} ${dt.year} • $hour12:$min $ampm';
  }

  _CognitiveStatusDescriptor _statusForScore(double score, bool isSinhala) {
    if (score >= 82.0) {
      return _CognitiveStatusDescriptor(
        label: isSinhala ? 'ඉතා හොඳයි' : 'Sharp',
        emoji: '🌟',
        color: AppColors.riskLow,
        bgColor: AppColors.riskLowBg,
      );
    } else if (score >= 70.0) {
      return _CognitiveStatusDescriptor(
        label: isSinhala ? 'හොඳ තත්ත්වයේ' : 'Good',
        emoji: '🧠',
        color: AppColors.riskLow,
        bgColor: AppColors.riskLowBg,
      );
    } else if (score >= 58.0) {
      return _CognitiveStatusDescriptor(
        label: isSinhala ? 'ස්ථාවරයි' : 'Stable',
        emoji: '✅',
        color: const Color(0xFF0D9488),
        bgColor: const Color(0xFFCCFBF1),
      );
    } else if (score >= 45.0) {
      return _CognitiveStatusDescriptor(
        label: isSinhala ? 'මධ්‍යම අවදානම්' : 'Moderate',
        emoji: '⚡',
        color: AppColors.riskModerate,
        bgColor: AppColors.riskModerateBg,
      );
    } else {
      return _CognitiveStatusDescriptor(
        label: isSinhala ? 'අවධානය අවශ්‍යයි' : 'Needs Care',
        emoji: '⚠️',
        color: AppColors.riskHigh,
        bgColor: AppColors.riskHighBg,
      );
    }
  }

  _RiskBadgeStyle _riskBadgeFor(String? rawRisk, double? score) {
    final isSi = widget.isSinhala;
    final r = (rawRisk ?? '').toLowerCase();
    if (r.contains('high') || (r.isEmpty && score != null && score < 50)) {
      return _RiskBadgeStyle(
        label: isSi ? 'ඉහළ අවදානම්' : 'High Risk',
        color: AppColors.riskHigh,
        bgColor: AppColors.riskHighBg,
        icon: LucideIcons.alertTriangle,
      );
    }
    if (r.contains('mod') || (r.isEmpty && score != null && score < 70)) {
      return _RiskBadgeStyle(
        label: isSi ? 'මධ්‍යම අවදානම්' : 'Moderate Risk',
        color: AppColors.riskModerate,
        bgColor: AppColors.riskModerateBg,
        icon: LucideIcons.alertCircle,
      );
    }
    if (r.contains('low') || (score != null && score >= 70)) {
      return _RiskBadgeStyle(
        label: isSi ? 'හොඳ තත්ත්වයේ' : 'Low Risk',
        color: AppColors.riskLow,
        bgColor: AppColors.riskLowBg,
        icon: LucideIcons.shieldCheck,
      );
    }
    return _RiskBadgeStyle(
      label: isSi ? 'තවම නැත' : 'Unassessed',
      color: AppColors.muted,
      bgColor: AppColors.surfaceSecondary,
      icon: LucideIcons.clock,
    );
  }

  List<CognitiveResidentProfile> _filteredResidents() {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return _residents;
    return _residents.where((r) {
      final nameSi = SinhalaNameTransliterator.toSinhala(r.name).toLowerCase();
      return r.name.toLowerCase().contains(q) ||
          nameSi.contains(q) ||
          r.id.toString().contains(q) ||
          r.roomNumber.toLowerCase().contains(q);
    }).toList();
  }

  CognitiveResidentProfile? _resolveActiveResident(
    List<CognitiveResidentProfile> filtered,
  ) {
    if (_residents.isEmpty) return null;
    if (_selectedResidentId != null) {
      final exact = _residents.where((r) => r.id == _selectedResidentId);
      if (exact.isNotEmpty) {
        if (_searchQuery.trim().isEmpty ||
            filtered.any((r) => r.id == _selectedResidentId)) {
          return exact.first;
        }
      }
    }
    if (filtered.isNotEmpty) return filtered.first;
    return _residents.first;
  }

  int? _weekOffsetForDate(DateTime dt) {
    final nowMon = _startOfWeek(DateTime.now());
    final targetMon = _startOfWeek(dt);
    final diffDays = targetMon.difference(nowMon).inDays;
    return (diffDays / 7).round();
  }

  @override
  Widget build(BuildContext context) {
    final isSinhala = widget.isSinhala;
    final filteredResidents = _filteredResidents();
    final activeResident = _resolveActiveResident(filteredResidents);

    // Ensure history is fetched if active resident changed via search filter
    if (activeResident != null &&
        !_historyCache.containsKey(activeResident.id) &&
        !_isLoadingHistory) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _loadHistoryForResident(activeResident.id);
        }
      });
    }

    final List<CognitiveSubmissionResult> residentHistory =
        activeResident != null
            ? (_historyCache[activeResident.id] ?? const [])
            : const [];

    // Active 7-day calendar window (Mon .. Sun)
    final now = DateTime.now();
    final activeMonday = _startOfWeek(now).add(Duration(days: _weekOffset * 7));
    final activeSunday = activeMonday.add(const Duration(days: 6));

    // Bucket sessions into 7 daily slots (0 = Mon .. 6 = Sun)
    final List<List<CognitiveSubmissionResult>> dayBuckets =
        List.generate(7, (_) => []);
    final List<CognitiveSubmissionResult> weekSessions = [];
    for (final s in residentHistory) {
      final ts = _parseTs(s.createdAt);
      if (ts == null) continue;
      final dayStart = DateTime(ts.year, ts.month, ts.day);
      final diff = dayStart.difference(activeMonday).inDays;
      if (diff >= 0 && diff < 7) {
        dayBuckets[diff].add(s);
        weekSessions.add(s);
      }
    }

    // Compute daily aggregate scores (average of sessions recorded on that day)
    final List<double?> dailyScores = List.generate(7, (idx) {
      final bucket = dayBuckets[idx];
      if (bucket.isEmpty) return null;
      final scores = bucket
          .map(_sessionScore)
          .whereType<double>()
          .toList();
      if (scores.isEmpty) return null;
      final sum = scores.reduce((a, b) => a + b);
      return double.parse((sum / scores.length).toStringAsFixed(1));
    });

    // KPI calculations strictly from real recorded days in the week
    final List<int> assessedDayIndices = [
      for (int i = 0; i < 7; i++)
        if (dailyScores[i] != null) i,
    ];
    final int daysCompleted = assessedDayIndices.length;

    double? avgCognitive;
    int? bestDayIdx;
    int? lowestDayIdx;
    double? deltaVsEarlier;

    if (assessedDayIndices.isNotEmpty) {
      final totalScore = assessedDayIndices.fold<double>(
        0.0,
        (acc, i) => acc + dailyScores[i]!,
      );
      avgCognitive = totalScore / assessedDayIndices.length;

      bestDayIdx = assessedDayIndices.first;
      lowestDayIdx = assessedDayIndices.first;
      for (final i in assessedDayIndices) {
        if (dailyScores[i]! > dailyScores[bestDayIdx!]!) bestDayIdx = i;
        if (dailyScores[i]! < dailyScores[lowestDayIdx!]!) lowestDayIdx = i;
      }

      if (assessedDayIndices.length >= 2) {
        final firstScore = dailyScores[assessedDayIndices.first]!;
        final lastScore = dailyScores[assessedDayIndices.last]!;
        deltaVsEarlier = lastScore - firstScore;
      } else if (weekSessions.length >= 2) {
        final newest = _sessionScore(weekSessions.first);
        final oldest = _sessionScore(weekSessions.last);
        if (newest != null && oldest != null) {
          deltaVsEarlier = newest - oldest;
        }
      }
    }

    // Check if there is a latest assessment in another week (for quick-jump button)
    int? latestAssessmentWeekOffset;
    if (weekSessions.isEmpty && residentHistory.isNotEmpty) {
      final latestTs = _parseTs(residentHistory.first.createdAt);
      if (latestTs != null) {
        final off = _weekOffsetForDate(latestTs);
        if (off != null && off != _weekOffset) {
          latestAssessmentWeekOffset = off;
        }
      }
    }

    // Default selected day: latest assessed day in week, else today's weekday
    final int fallbackDay = assessedDayIndices.isNotEmpty
        ? assessedDayIndices.last
        : (now.weekday - 1).clamp(0, 6);
    final int selectedDay = (_selectedDayIndex ?? fallbackDay).clamp(0, 6);

    return Scaffold(
      backgroundColor: AppColors.page,
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 18, 24, 36),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeroHeader(filteredResidents, activeResident)
                .animate()
                .fadeIn(duration: 320.ms)
                .slideY(begin: -0.04, end: 0),
            const SizedBox(height: 16),

            if (_isLoadingResidents)
              _buildLoadingCard(
                isSinhala
                    ? 'නේවාසිකයින් සහ මතක ඇගයීම් දත්ත පූරණය වෙමින් පවතී...'
                    : 'Loading residents and cognitive wellness records...',
              )
            else if (activeResident == null)
              _buildEmptyFacilityCard()
            else ...[
              _buildResidentSpotlightCard(
                activeResident: activeResident,
                latestSession:
                    residentHistory.isNotEmpty ? residentHistory.first : null,
                weekRangeLabel: _formatWeekRange(activeMonday, activeSunday),
                latestAssessmentWeekOffset: latestAssessmentWeekOffset,
              ).animate().fadeIn(delay: 60.ms, duration: 320.ms),
              const SizedBox(height: 16),

              if (_isLoadingHistory)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: const LinearProgressIndicator(
                      minHeight: 3.5,
                      color: AppColors.primary,
                      backgroundColor: AppColors.lavenderBg,
                    ),
                  ),
                ),

              if (_loadError != null)
                _buildErrorBanner(_loadError!),

              _buildKpiRow(
                avgCognitive: avgCognitive,
                deltaVsEarlier: deltaVsEarlier,
                bestDayIdx: bestDayIdx,
                lowestDayIdx: lowestDayIdx,
                dailyScores: dailyScores,
                activeMonday: activeMonday,
                daysCompleted: daysCompleted,
                totalSessions: weekSessions.length,
              ).animate().fadeIn(delay: 110.ms, duration: 340.ms),
              const SizedBox(height: 18),

              _buildTrendChartCard(
                dailyScores: dailyScores,
                activeMonday: activeMonday,
                selectedDay: selectedDay,
                deltaVsEarlier: deltaVsEarlier,
                bestDayIdx: bestDayIdx,
                onSelectDay: (idx) {
                  setState(() {
                    _selectedDayIndex = idx;
                    _sessionFilter = _SessionFilterMode.selectedDay;
                  });
                },
              ).animate().fadeIn(delay: 160.ms, duration: 350.ms),
              const SizedBox(height: 18),

              _buildWeeklyOverviewStrip(
                dailyScores: dailyScores,
                dayBuckets: dayBuckets,
                activeMonday: activeMonday,
                bestDayIdx: bestDayIdx,
                selectedDay: selectedDay,
                onSelectDay: (idx) {
                  setState(() {
                    _selectedDayIndex = idx;
                    _sessionFilter = _SessionFilterMode.selectedDay;
                  });
                },
              ).animate().fadeIn(delay: 200.ms, duration: 360.ms),
              const SizedBox(height: 18),

              _buildCognitiveDomainsRow(
                weekSessions: weekSessions,
                residentHistory: residentHistory,
              ).animate().fadeIn(delay: 240.ms, duration: 360.ms),
              const SizedBox(height: 18),

              _buildBottomInsightsRow(
                activeResident: activeResident,
                residentHistory: residentHistory,
                weekSessions: weekSessions,
                dailyScores: dailyScores,
                activeMonday: activeMonday,
                bestDayIdx: bestDayIdx,
                lowestDayIdx: lowestDayIdx,
              ).animate().fadeIn(delay: 280.ms, duration: 360.ms),
              const SizedBox(height: 20),

              _buildSelectedDaySessionsSection(
                activeResident: activeResident,
                dayBuckets: dayBuckets,
                weekSessions: weekSessions,
                allHistory: residentHistory,
                activeMonday: activeMonday,
                selectedDay: selectedDay,
              ).animate().fadeIn(delay: 320.ms, duration: 360.ms),
            ],
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // SECTION 1: Aurora Hero Header + Search Pill + Quick Resident Selector Strip
  // ---------------------------------------------------------------------------
  Widget _buildHeroHeader(
    List<CognitiveResidentProfile> filteredResidents,
    CognitiveResidentProfile? activeResident,
  ) {
    final isSinhala = widget.isSinhala;
    final badgeText = isSinhala
        ? 'සත්කාරක ප්‍රවේශය • ${widget.facilityName}'
        : 'CAREGIVER ACCESS • ${widget.facilityName}';
    final titleText =
        isSinhala ? 'සතිපතා මතක සුවතාවය' : 'Weekly Cognitive Wellness';
    final subtitleText = isSinhala
        ? 'සෑම නේවාසිකයෙකුගේම සතිපතා මතක සුවතාවයේ පැහැදිලි දැක්ම ඉක්මනින් බලන්න.'
        : "A clear picture of each resident's cognitive wellbeing across the week.";

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 235),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFDCD3F8), width: 1.2),
            boxShadow: [
              BoxShadow(
                color: AppColors.navy.withValues(alpha: 0.05),
                blurRadius: 20,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(19),
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                Positioned.fill(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: FractionallySizedBox(
                      widthFactor: 0.50,
                      heightFactor: 1.0,
                      child: Image.asset(
                        'assets/images/caregiver_cognitive_wellness_hero.jpg',
                        fit: BoxFit.cover,
                        alignment: const Alignment(0.45, 0.45),
                        filterQuality: FilterQuality.high,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                          stops: const [0.0, 0.50, 0.57, 0.64, 1.0],
                          colors: [
                            const Color(0xFFF6F2FF),
                            const Color(0xFFFAF8FF),
                            Colors.white.withValues(alpha: 0.68),
                            Colors.transparent,
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 26,
                    vertical: 24,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 540),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.lavenderBg,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: const Color(0xFFE4DCF9),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                LucideIcons.shieldCheck,
                                size: 13,
                                color: AppColors.primary,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  badgeText,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.primary,
                                    letterSpacing: 0.2,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: AppColors.lavenderBg,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: const Color(0xFFE4DCF9),
                                ),
                              ),
                              child: const Icon(
                                LucideIcons.brain,
                                color: AppColors.primary,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                titleText,
                                style: const TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.navy,
                                  letterSpacing: -0.3,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          subtitleText,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                            color: AppColors.body,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 18),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFECFDF5),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: const Color(0xFFA7F3D0),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.people_alt_rounded,
                                    size: 15,
                                    color: Color(0xFF059669),
                                  ),
                                  const SizedBox(width: 7),
                                  Text(
                                    isSinhala
                                        ? 'නේවාසිකයින් ${_residents.length}'
                                        : '${_residents.length} Residents',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF047857),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Material(
                              color: AppColors.lavenderBg,
                              borderRadius: BorderRadius.circular(12),
                              child: InkWell(
                                onTap: () =>
                                    _loadInitialData(forceRefresh: true),
                                borderRadius: BorderRadius.circular(12),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 9,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: const Color(0xFFE4DCF9),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        LucideIcons.refreshCw,
                                        size: 14,
                                        color: AppColors.primary,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        isSinhala ? 'යාවත්කාලීන' : 'Refresh',
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.primary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            Material(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              child: InkWell(
                                onTap: widget.onBackToResidents,
                                borderRadius: BorderRadius.circular(12),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 9,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: const Color(0xFFE5E0F3),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        LucideIcons.arrowLeft,
                                        size: 14,
                                        color: AppColors.navy,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        isSinhala
                                            ? 'නේවාසික ලැයිස්තුව'
                                            : 'Resident Directory',
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.navy,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Search Elder Pill Bar
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.96),
              borderRadius: BorderRadius.circular(99),
              border: Border.all(color: const Color(0xFFDDD2FB), width: 1.3),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.08),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Row(
              children: [
                const SizedBox(width: 14),
                const Icon(
                  LucideIcons.search,
                  size: 18,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    onChanged: (val) => setState(() => _searchQuery = val),
                    decoration: InputDecoration(
                      hintText: isSinhala
                          ? 'නේවාසිකයාගේ නමින්, කාමර අංකයෙන් හෝ ID එකෙන් සොයන්න...'
                          : 'Search elder by name, room, or ID...',
                      hintStyle: const TextStyle(
                        fontSize: 13.5,
                        color: AppColors.muted,
                      ),
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: AppColors.navy,
                    ),
                  ),
                ),
                if (_searchQuery.isNotEmpty)
                  IconButton(
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _searchQuery = '');
                    },
                    icon: const Icon(
                      LucideIcons.x,
                      size: 16,
                      color: AppColors.muted,
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                ElevatedButton.icon(
                  onPressed: () {
                    setState(() => _searchQuery = _searchController.text);
                  },
                  icon: const Icon(LucideIcons.search, size: 15),
                  label: Text(
                    isSinhala ? 'සොයන්න' : 'Search',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(99),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 11,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),

        // Quick Clickable Resident Selector Strip with Left/Right Scroll Arrows
        if (filteredResidents.isNotEmpty) ...[
          const SizedBox(height: 12),
          SizedBox(
            height: 46,
            child: Row(
              children: [
                _buildStripArrowButton(
                  icon: LucideIcons.chevronLeft,
                  tooltip: widget.isSinhala ? 'වමට යන්න' : 'Scroll left',
                  onTap: () => _scrollResidentStrip(-280),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ScrollConfiguration(
                    behavior: ScrollConfiguration.of(context).copyWith(
                      dragDevices: {
                        PointerDeviceKind.touch,
                        PointerDeviceKind.mouse,
                        PointerDeviceKind.trackpad,
                      },
                    ),
                    child: ListView.separated(
                      controller: _stripController,
                      scrollDirection: Axis.horizontal,
                      itemCount: filteredResidents.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, idx) {
                        final r = filteredResidents[idx];
                        final isSelected = activeResident?.id == r.id;
                        final dispName = _displayName(r.name);
                        final initials = r.name.trim().isNotEmpty
                            ? r.name
                                .trim()
                                .substring(
                                  0,
                                  math.min(2, r.name.trim().length),
                                )
                                .toUpperCase()
                            : 'EL';
                        final scorePct = _normalizePct(r.cognitiveScore);

                        return InkWell(
                          onTap: () => _selectResident(r),
                          borderRadius: BorderRadius.circular(99),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? AppColors.primary
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(99),
                              border: Border.all(
                                color: isSelected
                                    ? AppColors.primary
                                    : const Color(0xFFDDD2FB),
                                width: 1.2,
                              ),
                              boxShadow: isSelected
                                  ? [
                                      BoxShadow(
                                        color: AppColors.primary
                                            .withValues(alpha: 0.22),
                                        blurRadius: 8,
                                        offset: const Offset(0, 2),
                                      ),
                                    ]
                                  : null,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                CarevoraAvatar(
                                  avatarUrl: r.avatarUrl,
                                  initials: initials,
                                  radius: 14,
                                  backgroundColor: isSelected
                                      ? Colors.white.withValues(alpha: 0.22)
                                      : AppColors.primarySoft,
                                  foregroundColor: isSelected
                                      ? Colors.white
                                      : AppColors.primaryDeep,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  dispName,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: isSelected
                                        ? Colors.white
                                        : AppColors.navy,
                                  ),
                                ),
                                if (scorePct != null) ...[
                                  const SizedBox(width: 7),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? Colors.white.withValues(alpha: 0.2)
                                          : AppColors.lavenderBg,
                                      borderRadius: BorderRadius.circular(99),
                                    ),
                                    child: Text(
                                      '${scorePct.round()}%',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w800,
                                        color: isSelected
                                            ? Colors.white
                                            : AppColors.primary,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _buildStripArrowButton(
                  icon: LucideIcons.chevronRight,
                  tooltip: widget.isSinhala ? 'දකුණට යන්න' : 'Scroll right',
                  onTap: () => _scrollResidentStrip(280),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildStripArrowButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(99),
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            border: Border.all(
              color: const Color(0xFFDDD2FB),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.08),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Icon(
            icon,
            size: 18,
            color: AppColors.primary,
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // SECTION 2: Resident Spotlight & Week Switcher Card
  // ---------------------------------------------------------------------------
  Widget _buildResidentSpotlightCard({
    required CognitiveResidentProfile activeResident,
    required CognitiveSubmissionResult? latestSession,
    required String weekRangeLabel,
    required int? latestAssessmentWeekOffset,
  }) {
    final isSinhala = widget.isSinhala;
    final displayName = _displayName(activeResident.name);
    final initials = activeResident.name.trim().isNotEmpty
        ? activeResident.name
            .trim()
            .substring(0, math.min(2, activeResident.name.trim().length))
            .toUpperCase()
        : 'EL';

    final latestScore = latestSession != null
        ? _sessionScore(latestSession)
        : _normalizePct(activeResident.cognitiveScore);
    final riskBadge = _riskBadgeFor(
      latestSession?.riskLevel ?? activeResident.riskLevel,
      latestScore,
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFF9F6FF), Color(0xFFF2ECFF)],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE3D7FC), width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final isNarrow = constraints.maxWidth < 780;

              final residentInfo = Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(2.5),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppColors.primary.withValues(alpha: 0.35),
                        width: 2,
                      ),
                    ),
                    child: CarevoraAvatar(
                      avatarUrl: activeResident.avatarUrl,
                      initials: initials,
                      radius: 26,
                      backgroundColor: AppColors.primarySoft,
                      foregroundColor: AppColors.primaryDeep,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              displayName,
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: AppColors.navy,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE9E0FF),
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Text(
                                isSinhala
                                    ? 'ID: #${activeResident.id} • ${activeResident.roomNumber}'
                                    : 'Resident #${activeResident.id} • ${activeResident.roomNumber}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primaryDeep,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: riskBadge.bgColor,
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    riskBadge.icon,
                                    size: 11.5,
                                    color: riskBadge.color,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    riskBadge.label,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: riskBadge.color,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              LucideIcons.home,
                              size: 13,
                              color: AppColors.primary,
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                activeResident.elderHomeName?.isNotEmpty == true
                                    ? activeResident.elderHomeName!
                                    : widget.facilityName,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.body,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              );

              final weekSwitcher = Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: const Color(0xFFE0D5FC)),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.06),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      onPressed: () {
                        setState(() {
                          _weekOffset -= 1;
                          _selectedDayIndex = null;
                        });
                      },
                      icon: const Icon(
                        LucideIcons.chevronLeft,
                        size: 16,
                        color: AppColors.primary,
                      ),
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 28, minHeight: 28),
                      tooltip: isSinhala ? 'පෙර සතිය' : 'Previous week',
                    ),
                    InkWell(
                      onTap: _weekOffset == 0
                          ? null
                          : () {
                              setState(() {
                                _weekOffset = 0;
                                _selectedDayIndex = null;
                              });
                            },
                      borderRadius: BorderRadius.circular(99),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              LucideIcons.calendar,
                              size: 14,
                              color: AppColors.primary,
                            ),
                            const SizedBox(width: 7),
                            Text(
                              weekRangeLabel,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.navy,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: _weekOffset >= 0
                          ? null
                          : () {
                              setState(() {
                                _weekOffset += 1;
                                _selectedDayIndex = null;
                              });
                            },
                      icon: Icon(
                        LucideIcons.chevronRight,
                        size: 16,
                        color: _weekOffset >= 0
                            ? AppColors.muted.withValues(alpha: 0.4)
                            : AppColors.primary,
                      ),
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 28, minHeight: 28),
                      tooltip: isSinhala ? 'ඊළඟ සතිය' : 'Next week',
                    ),
                  ],
                ),
              );

              final quoteWidget = Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    isSinhala
                        ? 'පැහැදිලි මතකයක්,\nදීප්තිමත් හෙට දවසක්...'
                        : 'A sharp mind,\na brighter tomorrow...',
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontSize: 13,
                      fontStyle: FontStyle.italic,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primaryDeep,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(
                    LucideIcons.sparkles,
                    size: 21,
                    color: AppColors.primary,
                  ),
                ],
              );

              if (isNarrow) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    residentInfo,
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [weekSwitcher, quoteWidget],
                    ),
                  ],
                );
              }

              return Row(
                children: [
                  Expanded(flex: 4, child: residentInfo),
                  const SizedBox(width: 12),
                  weekSwitcher,
                  const SizedBox(width: 16),
                  Expanded(
                    flex: 3,
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: quoteWidget,
                    ),
                  ),
                ],
              );
            },
          ),

          if (latestAssessmentWeekOffset != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFDDD2FB)),
              ),
              child: Wrap(
                spacing: 10,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Icon(
                    LucideIcons.history,
                    size: 15,
                    color: AppColors.primary,
                  ),
                  Text(
                    isSinhala
                        ? 'මෙම සතියේ මතක ඇගයීම් නොමැත — නමුත් පෙර සතියක වාර්තා තිබේ.'
                        : 'No cognitive sessions in this week — earlier assessment records are available.',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.navy,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () {
                      setState(() {
                        _weekOffset = latestAssessmentWeekOffset;
                        _selectedDayIndex = null;
                      });
                    },
                    icon: const Icon(LucideIcons.arrowUpRight, size: 14),
                    label: Text(
                      isSinhala
                          ? 'අවසන් ඇගයීම් සතියට යන්න'
                          : 'Jump to latest assessment week',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.primary,
                      backgroundColor: AppColors.lavenderBg,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // SECTION 3: 4-Card Weekly KPI Row
  // ---------------------------------------------------------------------------
  Widget _buildKpiRow({
    required double? avgCognitive,
    required double? deltaVsEarlier,
    required int? bestDayIdx,
    required int? lowestDayIdx,
    required List<double?> dailyScores,
    required DateTime activeMonday,
    required int daysCompleted,
    required int totalSessions,
  }) {
    final isSinhala = widget.isSinhala;
    final avgText = avgCognitive != null ? '${avgCognitive.round()}%' : '—';

    String deltaLabel = isSinhala ? 'මූලික අගය' : 'Baseline';
    Color deltaColor = AppColors.primary;
    Color deltaBg = const Color(0xFFEDE9FE);
    if (deltaVsEarlier != null) {
      final rounded = deltaVsEarlier.round();
      if (rounded > 0) {
        deltaLabel = '↑ +$rounded%';
        deltaColor = const Color(0xFF15803D);
        deltaBg = const Color(0xFFDCFCE7);
      } else if (rounded < 0) {
        deltaLabel = '↓ $rounded%';
        deltaColor = AppColors.riskHigh;
        deltaBg = AppColors.riskHighBg;
      } else {
        deltaLabel = '→ 0%';
        deltaColor = const Color(0xFF0D9488);
        deltaBg = const Color(0xFFCCFBF1);
      }
    }

    final bestDayScore = bestDayIdx != null ? dailyScores[bestDayIdx] : null;
    final bestDayName = bestDayIdx != null
        ? _dayShort(activeMonday.add(Duration(days: bestDayIdx)).weekday)
        : '';
    final lowestDayScore =
        lowestDayIdx != null ? dailyScores[lowestDayIdx] : null;
    final lowestDayName = lowestDayIdx != null
        ? _dayShort(activeMonday.add(Duration(days: lowestDayIdx)).weekday)
        : '';

    final cards = [
      _CogKpiCardItem(
        title: isSinhala ? 'සාමාන්‍ය මතක අගය' : 'Average Cognitive Score',
        mainValue: avgText,
        subValue: '',
        badgeText: deltaLabel,
        badgeColor: deltaColor,
        badgeBg: deltaBg,
        icon: LucideIcons.brain,
        iconColor: AppColors.primary,
        iconBg: AppColors.lavenderBg,
        gradientColors: const [Colors.white, Colors.white],
        borderColor: const Color(0xFFDCD3F8),
      ),
      _CogKpiCardItem(
        title: isSinhala ? 'හොඳම දිනය' : 'Best Day',
        mainValue: bestDayScore != null ? '${bestDayScore.round()}%' : '—',
        subValue: bestDayName.isNotEmpty
            ? '($bestDayName)'
            : (isSinhala ? 'දත්ත නැත' : 'No data'),
        icon: LucideIcons.award,
        iconColor: AppColors.primary,
        iconBg: AppColors.lavenderBg,
        gradientColors: const [Colors.white, Colors.white],
        borderColor: const Color(0xFFDCD3F8),
      ),
      _CogKpiCardItem(
        title: isSinhala ? 'අවම දිනය' : 'Lowest Day',
        mainValue:
            lowestDayScore != null ? '${lowestDayScore.round()}%' : '—',
        subValue: lowestDayName.isNotEmpty
            ? '($lowestDayName)'
            : (isSinhala ? 'දත්ත නැත' : 'No data'),
        icon: LucideIcons.trendingDown,
        iconColor: AppColors.primary,
        iconBg: AppColors.lavenderBg,
        gradientColors: const [Colors.white, Colors.white],
        borderColor: const Color(0xFFDCD3F8),
      ),
      _CogKpiCardItem(
        title: isSinhala ? 'සම්පූර්ණ කළ ඇගයීම්' : 'Assessments Completed',
        mainValue: '$daysCompleted / 7',
        subValue:
            isSinhala ? '$totalSessions සැසි' : '$totalSessions sessions',
        icon: LucideIcons.clipboardCheck,
        iconColor: AppColors.primary,
        iconBg: AppColors.lavenderBg,
        gradientColors: const [Colors.white, Colors.white],
        borderColor: const Color(0xFFDCD3F8),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 760) {
          final halfWidth = math.max(0.0, (constraints.maxWidth - 14) / 2);
          return Wrap(
            spacing: 14,
            runSpacing: 14,
            children: cards
                .map((c) => SizedBox(
                      width: halfWidth,
                      child: _buildSingleKpiCard(c),
                    ))
                .toList(),
          );
        }
        return Row(
          children: [
            for (int i = 0; i < cards.length; i++) ...[
              Expanded(child: _buildSingleKpiCard(cards[i])),
              if (i < cards.length - 1) const SizedBox(width: 14),
            ],
          ],
        );
      },
    );
  }

  Widget _buildSingleKpiCard(_CogKpiCardItem item) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: item.gradientColors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: item.borderColor, width: 1.3),
        boxShadow: [
          BoxShadow(
            color: item.borderColor.withValues(alpha: 0.3),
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
              color: item.iconBg,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(item.icon, size: 22, color: item.iconColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.navy,
                  ),
                ),
                const SizedBox(height: 5),
                Wrap(
                  spacing: 7,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      item.mainValue,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: AppColors.navy,
                        height: 1.0,
                      ),
                    ),
                    if (item.subValue.isNotEmpty)
                      Text(
                        item.subValue,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.body,
                        ),
                      ),
                    if (item.badgeText != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: item.badgeBg,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          item.badgeText!,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: item.badgeColor,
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
    );
  }

  // ---------------------------------------------------------------------------
  // SECTION 4: 7-Day Interactive Daily Cognitive Trend Chart
  // ---------------------------------------------------------------------------
  Widget _buildTrendChartCard({
    required List<double?> dailyScores,
    required DateTime activeMonday,
    required int selectedDay,
    required double? deltaVsEarlier,
    required int? bestDayIdx,
    required ValueChanged<int> onSelectDay,
  }) {
    final isSinhala = widget.isSinhala;
    final assessedCount = dailyScores.where((s) => s != null).length;

    String statusText;
    Color statusColor;
    Color statusBg;
    IconData statusIcon;

    if (assessedCount == 0) {
      statusText = isSinhala ? 'තවම දත්ත නැත' : 'No sessions this week';
      statusColor = AppColors.muted;
      statusBg = AppColors.surfaceSecondary;
      statusIcon = LucideIcons.clock;
    } else if (deltaVsEarlier != null && deltaVsEarlier >= 3.0) {
      statusText = isSinhala ? 'සුළු දියුණුවක්' : 'Slight improvement';
      statusColor = const Color(0xFF15803D);
      statusBg = const Color(0xFFDCFCE7);
      statusIcon = LucideIcons.trendingUp;
    } else if (deltaVsEarlier != null && deltaVsEarlier <= -5.0) {
      statusText = isSinhala ? 'අවධානය අවශ්‍යයි' : 'Needs attention';
      statusColor = AppColors.riskHigh;
      statusBg = AppColors.riskHighBg;
      statusIcon = LucideIcons.alertTriangle;
    } else {
      statusText = isSinhala ? 'ස්ථාවර මට්ටම' : 'Steady cognition';
      statusColor = AppColors.primary;
      statusBg = AppColors.primarySoft;
      statusIcon = LucideIcons.activity;
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE8E1FA), width: 1.3),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.05),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: AppColors.lavenderBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  LucideIcons.barChart2,
                  size: 17,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  isSinhala
                      ? 'දෛනික මතක ප්‍රවණතාව'
                      : 'Daily Cognitive Trend',
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(statusIcon, size: 13.5, color: statusColor),
                    const SizedBox(width: 6),
                    Text(
                      statusText,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: statusColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          SizedBox(
            height: 195,
            child: Row(
              children: [
                SizedBox(
                  width: 42,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: const [
                      Text('100%',
                          style: TextStyle(
                              fontSize: 11,
                              color: AppColors.muted,
                              fontWeight: FontWeight.w600)),
                      Text('75%',
                          style: TextStyle(
                              fontSize: 11,
                              color: AppColors.muted,
                              fontWeight: FontWeight.w600)),
                      Text('50%',
                          style: TextStyle(
                              fontSize: 11,
                              color: AppColors.muted,
                              fontWeight: FontWeight.w600)),
                      Text('25%',
                          style: TextStyle(
                              fontSize: 11,
                              color: AppColors.muted,
                              fontWeight: FontWeight.w600)),
                      Text('0%',
                          style: TextStyle(
                              fontSize: 11,
                              color: AppColors.muted,
                              fontWeight: FontWeight.w600)),
                      SizedBox(height: 22),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    children: [
                      Expanded(
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: CustomPaint(
                                painter: _CognitiveWeeklyTrendPainter(
                                  scores: dailyScores,
                                  selectedIndex: selectedDay,
                                  bestIndex: bestDayIdx,
                                ),
                              ),
                            ),
                            Positioned.fill(
                              child: Row(
                                children: List.generate(7, (idx) {
                                  return Expanded(
                                    child: InkWell(
                                      onTap: () => onSelectDay(idx),
                                      borderRadius: BorderRadius.circular(10),
                                      hoverColor: AppColors.primary
                                          .withValues(alpha: 0.04),
                                      child: const SizedBox.expand(),
                                    ),
                                  );
                                }),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: List.generate(7, (idx) {
                          final dayDate =
                              activeMonday.add(Duration(days: idx));
                          final isSelected = idx == selectedDay;
                          return Expanded(
                            child: InkWell(
                              onTap: () => onSelectDay(idx),
                              borderRadius: BorderRadius.circular(6),
                              child: Center(
                                child: Text(
                                  _dayShort(dayDate.weekday),
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: isSelected
                                        ? FontWeight.w800
                                        : FontWeight.w600,
                                    color: isSelected
                                        ? AppColors.primary
                                        : AppColors.navy,
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // SECTION 5: 7-Day Interactive Weekly Overview Strip
  // ---------------------------------------------------------------------------
  Widget _buildWeeklyOverviewStrip({
    required List<double?> dailyScores,
    required List<List<CognitiveSubmissionResult>> dayBuckets,
    required DateTime activeMonday,
    required int? bestDayIdx,
    required int selectedDay,
    required ValueChanged<int> onSelectDay,
  }) {
    final isSinhala = widget.isSinhala;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE8E1FA), width: 1.3),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.05),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: AppColors.lavenderBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  LucideIcons.calendarDays,
                  size: 17,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                isSinhala ? 'සතිපතා දින සාරාංශය' : 'Weekly Overview',
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
              const Spacer(),
              Flexible(
                child: Text(
                  isSinhala
                      ? 'විස්තර බැලීමට දිනයක් තෝරන්න'
                      : 'Click any day to inspect full details',
                  textAlign: TextAlign.right,
                  style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          LayoutBuilder(
            builder: (context, constraints) {
              final bool scrollHorizontally = constraints.maxWidth < 860;
              final dayCards = List.generate(7, (idx) {
                final date = activeMonday.add(Duration(days: idx));
                final score = dailyScores[idx];
                final sessions = dayBuckets[idx];
                final isBest = bestDayIdx == idx && score != null;
                final isSelected = selectedDay == idx;

                final status =
                    score != null ? _statusForScore(score, isSinhala) : null;

                const List<Color> cardGradient = [
                  Color(0xFF6D28D9),
                  Color(0xFFF3EEFF),
                  Color(0xFFFAF7FF),
                ];
                final Color cardBorder = isSelected
                    ? AppColors.primaryDeep
                    : AppColors.primary;

                final card = InkWell(
                  onTap: () => onSelectDay(idx),
                  borderRadius: BorderRadius.circular(18),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: double.infinity,
                    height: 152,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: cardGradient,
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: [0.0, 0.30, 1.0],
                      ),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: cardBorder,
                        width: isSelected ? 2.4 : 1.3,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primary.withValues(
                            alpha: isSelected ? 0.24 : 0.10,
                          ),
                          blurRadius: isSelected ? 16 : 10,
                          offset: Offset(0, isSelected ? 6 : 3),
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 8,
                          ),
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              colors: [Color(0xFF5B21B6), Color(0xFF7C3AED)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.vertical(
                              top: Radius.circular(16),
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Flexible(
                                child: Text(
                                  '${_dayShort(date.weekday)} • ${date.day} ${_monthShort(date.month)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              if (isBest) ...[
                                const SizedBox(width: 4),
                                Container(
                                  padding: const EdgeInsets.all(2.5),
                                  decoration: const BoxDecoration(
                                    color: Color(0xFFFEF3C7),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    LucideIcons.award,
                                    size: 11,
                                    color: Color(0xFFD97706),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  score != null ? '${score.round()}%' : '—',
                                  style: TextStyle(
                                    fontSize: 24,
                                    fontWeight: FontWeight.w900,
                                    color: score != null
                                        ? AppColors.navy
                                        : AppColors.muted,
                                    height: 1.05,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                if (status != null)
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(status.emoji,
                                          style: const TextStyle(fontSize: 13)),
                                      const SizedBox(width: 4),
                                      Flexible(
                                        child: Text(
                                          status.label,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.navy,
                                          ),
                                        ),
                                      ),
                                    ],
                                  )
                                else
                                  Text(
                                    isSinhala ? 'වාර්තා නැත' : 'No data',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.muted,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(
                            bottom: 10,
                            left: 8,
                            right: 8,
                          ),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFE9E0FF),
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              sessions.isNotEmpty
                                  ? (sessions.length == 1
                                      ? (isSinhala ? 'සැසි 1' : '1 session')
                                      : (isSinhala
                                          ? 'සැසි ${sessions.length}'
                                          : '${sessions.length} sessions'))
                                  : (isSinhala ? 'හිස්' : 'Pending'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: AppColors.primaryDeep,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );

                return scrollHorizontally
                    ? Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: SizedBox(width: 136, child: card),
                      )
                    : Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(right: idx < 6 ? 10 : 0),
                          child: card,
                        ),
                      );
              });

              if (scrollHorizontally) {
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(children: dayCards),
                );
              }
              return Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: dayCards,
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // SECTION 6: 5 Cognitive Domains Summary Row
  // ---------------------------------------------------------------------------
  Widget _buildCognitiveDomainsRow({
    required List<CognitiveSubmissionResult> weekSessions,
    required List<CognitiveSubmissionResult> residentHistory,
  }) {
    final isSinhala = widget.isSinhala;
    final bool usingWeek = weekSessions.isNotEmpty;
    final sourceSessions = usingWeek
        ? weekSessions
        : (residentHistory.isNotEmpty ? [residentHistory.first] : <CognitiveSubmissionResult>[]);

    double? avgField(double? Function(CognitiveSubmissionResult s) getter) {
      final vals = sourceSessions
          .map((s) => _normalizePct(getter(s)))
          .whereType<double>()
          .toList();
      if (vals.isEmpty) return null;
      return vals.reduce((a, b) => a + b) / vals.length;
    }

    final domains = [
      _DomainSummaryData(
        title: isSinhala ? 'දිශානතිය' : 'Orientation',
        subtitle: isSinhala ? 'කාලය හා ස්ථානය' : 'Time & place',
        score: avgField((s) => s.orientation),
        icon: LucideIcons.compass,
        color: AppColors.primary,
        bgColor: AppColors.lavenderBg,
      ),
      _DomainSummaryData(
        title: isSinhala ? 'මතකය' : 'Memory',
        subtitle: isSinhala ? 'කෙටි කාලීන මතකය' : 'Short-term memory',
        score: avgField((s) => s.memory),
        icon: LucideIcons.brain,
        color: const Color(0xFF7C3AED),
        bgColor: const Color(0xFFF3E8FF),
      ),
      _DomainSummaryData(
        title: isSinhala ? 'අවධානය' : 'Attention',
        subtitle: isSinhala ? 'අවධානය යොමු කිරීම' : 'Focus & tracking',
        score: avgField((s) => s.attention),
        icon: LucideIcons.eye,
        color: const Color(0xFF0D9488),
        bgColor: const Color(0xFFCCFBF1),
      ),
      _DomainSummaryData(
        title: isSinhala ? 'සිහිපත් කිරීම' : 'Recall',
        subtitle: isSinhala ? 'ප්‍රමාද සිහිපත් කිරීම' : 'Delayed recall',
        score: avgField((s) => s.recall),
        icon: LucideIcons.sparkles,
        color: const Color(0xFFD97706),
        bgColor: const Color(0xFFFEF3C7),
      ),
      _DomainSummaryData(
        title: isSinhala ? 'තර්කනය' : 'Reasoning',
        subtitle: isSinhala ? 'ගැටළු විසඳීම' : 'Problem solving',
        score: avgField((s) => s.reasoning),
        icon: LucideIcons.lightbulb,
        color: const Color(0xFFDB2777),
        bgColor: const Color(0xFFFCE7F3),
      ),
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE8E1FA), width: 1.3),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.05),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: AppColors.lavenderBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  LucideIcons.layers,
                  size: 17,
                  color: AppColors.primary,
                ),
              ),
              Text(
                isSinhala
                    ? 'මතක අංශ 5හි සතිපතා ප්‍රතිඵල'
                    : '5 Cognitive Domains Breakdown',
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: usingWeek
                      ? const Color(0xFFDCFCE7)
                      : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  usingWeek
                      ? (isSinhala
                          ? 'මෙම සතියේ සාමාන්‍යය'
                          : 'This week average')
                      : (sourceSessions.isNotEmpty
                          ? (isSinhala
                              ? 'අවසන් වාර්තාවෙන්'
                              : 'Latest recorded session')
                          : (isSinhala ? 'තවම දත්ත නැත' : 'No data yet')),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: usingWeek
                        ? const Color(0xFF15803D)
                        : AppColors.muted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 880) {
                final cardWidth = math.max(
                  0.0,
                  constraints.maxWidth < 520
                      ? constraints.maxWidth
                      : (constraints.maxWidth - 12) / 2,
                );
                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: domains
                      .map((d) => SizedBox(
                            width: cardWidth,
                            child: _buildDomainCard(d),
                          ))
                      .toList(),
                );
              }
              return Row(
                children: [
                  for (int i = 0; i < domains.length; i++) ...[
                    Expanded(child: _buildDomainCard(domains[i])),
                    if (i < domains.length - 1) const SizedBox(width: 12),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildDomainCard(_DomainSummaryData d) {
    final isSinhala = widget.isSinhala;
    final pct = d.score;
    final statusLabel = pct == null
        ? (isSinhala ? 'දත්ත නැත' : 'Unassessed')
        : (pct >= 75
            ? (isSinhala ? 'ශක්තිමත්' : 'Strong')
            : pct >= 55
                ? (isSinhala ? 'සාමාන්‍ය' : 'Moderate')
                : (isSinhala ? 'සහාය අවශ්‍යයි' : 'Needs Support'));
    final statusColor = pct == null
        ? AppColors.muted
        : (pct >= 75
            ? const Color(0xFF15803D)
            : pct >= 55
                ? const Color(0xFFD97706)
                : AppColors.riskHigh);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFAF9FF),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE8E1FA)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: d.bgColor,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(d.icon, size: 16, color: d.color),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      d.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.navy,
                      ),
                    ),
                    Text(
                      d.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                pct != null ? '${pct.round()}%' : '—',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: pct != null ? AppColors.navy : AppColors.muted,
                ),
              ),
              Text(
                statusLabel,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: statusColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: pct != null ? (pct / 100.0).clamp(0.0, 1.0) : 0.0,
              minHeight: 6,
              color: d.color,
              backgroundColor: d.bgColor,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // SECTION 7: 3-Column Bottom Insights Row
  // ---------------------------------------------------------------------------
  Widget _buildBottomInsightsRow({
    required CognitiveResidentProfile activeResident,
    required List<CognitiveSubmissionResult> residentHistory,
    required List<CognitiveSubmissionResult> weekSessions,
    required List<double?> dailyScores,
    required DateTime activeMonday,
    required int? bestDayIdx,
    required int? lowestDayIdx,
  }) {
    final isSinhala = widget.isSinhala;
    final displayName = _displayName(activeResident.name);

    // Find weakest domain from week (or latest)
    final refSessions = weekSessions.isNotEmpty
        ? weekSessions
        : (residentHistory.isNotEmpty ? [residentHistory.first] : <CognitiveSubmissionResult>[]);
    String? weakestDomainName;
    double? weakestDomainVal;
    if (refSessions.isNotEmpty) {
      final domainMap = <String, List<double>>{
        isSinhala ? 'දිශානතිය' : 'Orientation': [],
        isSinhala ? 'මතකය' : 'Memory': [],
        isSinhala ? 'අවධානය' : 'Attention': [],
        isSinhala ? 'සිහිපත් කිරීම' : 'Recall': [],
        isSinhala ? 'තර්කනය' : 'Reasoning': [],
      };
      for (final s in refSessions) {
        final o = _normalizePct(s.orientation);
        final m = _normalizePct(s.memory);
        final a = _normalizePct(s.attention);
        final r = _normalizePct(s.recall);
        final re = _normalizePct(s.reasoning);
        if (o != null) domainMap[isSinhala ? 'දිශානතිය' : 'Orientation']!.add(o);
        if (m != null) domainMap[isSinhala ? 'මතකය' : 'Memory']!.add(m);
        if (a != null) domainMap[isSinhala ? 'අවධානය' : 'Attention']!.add(a);
        if (r != null) domainMap[isSinhala ? 'සිහිපත් කිරීම' : 'Recall']!.add(r);
        if (re != null) domainMap[isSinhala ? 'තර්කනය' : 'Reasoning']!.add(re);
      }
      domainMap.forEach((k, vals) {
        if (vals.isNotEmpty) {
          final avg = vals.reduce((x, y) => x + y) / vals.length;
          if (weakestDomainVal == null || avg < weakestDomainVal!) {
            weakestDomainVal = avg;
            weakestDomainName = k;
          }
        }
      });
    }

    String observationBody;
    if (weekSessions.isEmpty) {
      observationBody = isSinhala
          ? '$displayName සඳහා මෙම සතියේ මතක ඇගයීම් සටහන් තවම ලැබී නොමැත.'
          : 'No weekly cognitive observations recorded for $displayName in this week window yet.';
    } else {
      final bestStr = bestDayIdx != null && dailyScores[bestDayIdx] != null
          ? '${_dayShort(activeMonday.add(Duration(days: bestDayIdx)).weekday)} (${dailyScores[bestDayIdx]!.round()}%)'
          : '';
      final lowStr = lowestDayIdx != null && dailyScores[lowestDayIdx] != null
          ? '${_dayShort(activeMonday.add(Duration(days: lowestDayIdx)).weekday)} (${dailyScores[lowestDayIdx]!.round()}%)'
          : '';
      if (isSinhala) {
        observationBody =
            '$displayName මෙම සතියේ මතක ඇගයීම් ${weekSessions.length}කට සහභාගී වී ඇත. '
            '${bestStr.isNotEmpty ? "හොඳම දිනය $bestStr වන අතර " : ""}'
            '${lowStr.isNotEmpty ? "අවම අගය $lowStr ලෙස වාර්තා විය." : ""}'
            '${weakestDomainName != null ? "\nවැඩි අවධානයක් අවශ්‍ය අංශය: $weakestDomainName (${weakestDomainVal!.round()}%)." : ""}';
      } else {
        observationBody =
            '$displayName completed ${weekSessions.length} cognitive session(s) this week. '
            '${bestStr.isNotEmpty ? "Peak score appeared on $bestStr" : ""}'
            '${lowStr.isNotEmpty && lowStr != bestStr ? ", while $lowStr was lower." : "."}'
            '${weakestDomainName != null ? "\nFocus area: $weakestDomainName (${weakestDomainVal!.round()}%)." : ""}';
      }
    }

    // Caregiver Attention card
    final alertSessions = weekSessions.where((s) {
      final sc = _sessionScore(s) ?? 100.0;
      final r = (s.riskLevel ?? '').toLowerCase();
      return sc < 60.0 || r.contains('high') || s.alertTriggered == true;
    }).toList();

    String attentionBody;
    if (alertSessions.isNotEmpty) {
      final latestAlert = alertSessions.first;
      final sc = _sessionScore(latestAlert);
      final when = _formatTimestamp(latestAlert.createdAt);
      attentionBody = isSinhala
          ? '$when දින අඩු මතක අගයක් (${sc != null ? "${sc.round()}%" : "අවදානම්"}) වාර්තා විය.\n→ මතක ක්‍රීඩා, දින/වේලා සිහිකැඳවීම් සහ සුහද කතාබහ සඳහා වැඩි අවධානයක් යොමු කරන්න.'
          : 'Lower cognitive score detected on $when (${sc != null ? "${sc.round()}%" : "flagged"}).\n→ Encourage daily memory games, gentle time/date orientation cues, and check the care plan.';
    } else if (weekSessions.isNotEmpty) {
      attentionBody = isSinhala
          ? 'මෙම සතියේ දැඩි අවදානම් පහත වැටීමක් වාර්තා වී නොමැත.\n→ දැනට පවතින මතක අභ්‍යාස සහ දෛනික ක්‍රියාකාරකම් දිගටම පවත්වා ගන්න.'
          : 'No high-risk cognitive drop detected this week.\n→ Keep up regular memory exercises, engaging conversations, and daily routines.';
    } else {
      attentionBody = isSinhala
          ? 'නේවාසිකයාගේ මීළඟ මතක ඇගයීම සම්පූර්ණ වූ පසු සත්කාර උපදෙස් මෙහි ස්වයංක්‍රීයව දිස්වේ.'
          : 'Personalized cognitive care notes will appear here automatically once an assessment is recorded.';
    }

    // 14-day Outlook card
    final Set<String> distinctDays14 = {};
    final cutoff14 = DateTime.now().subtract(const Duration(days: 14));
    for (final s in residentHistory) {
      final dt = _parseTs(s.createdAt);
      if (dt != null && !dt.isBefore(cutoff14)) {
        distinctDays14.add('${dt.year}-${dt.month}-${dt.day}');
      }
    }
    final bool hasSufficientOutlook = distinctDays14.length >= 7;
    final String outlookBody = hasSufficientOutlook
        ? (isSinhala
            ? 'පසුගිය දින 14 තුළ දින ${distinctDays14.length}ක දත්ත ඇත (සම්පූර්ණ වාර්තා ${residentHistory.length}). දිගුකාලීන මතක ප්‍රගතිය පැහැදිලිව නිරීක්ෂණය කළ හැක.'
            : '${distinctDays14.length} active assessment days captured in the past 14 days (${residentHistory.length} total DB records) — longitudinal pattern available.')
        : (isSinhala
            ? 'ප්‍රමාණවත් දිගුකාලීන ඉතිහාසයක් ඇති විට පමණක් ලබා ගත හැක (${distinctDays14.length}/7 දින වාර්තා වී ඇත • මුළු වාර්තා ${residentHistory.length}).'
            : 'Available when sufficient history exists (${distinctDays14.length}/7 days in past 14 days • ${residentHistory.length} total DB records).');

    final cards = [
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFFF9F6FF), Color(0xFFF2ECFF)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFDDD2FB)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  LucideIcons.calendarCheck,
                  size: 17,
                  color: AppColors.primaryDeep,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isSinhala
                        ? 'සතිපතා නිරීක්ෂණ සහ සටහන්'
                        : 'Weekly Observations & Care Notes',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.navy,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              observationBody,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.navy,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: alertSessions.isNotEmpty
                ? const [Color(0xFFFEF3C7), Color(0xFFFDE68A)]
                : const [Color(0xFFECFDF5), Color(0xFFD1FAE5)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: alertSessions.isNotEmpty
                ? const Color(0xFFFCD34D)
                : const Color(0xFFA7F3D0),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  alertSessions.isNotEmpty
                      ? LucideIcons.alertTriangle
                      : LucideIcons.heartHandshake,
                  size: 17,
                  color: alertSessions.isNotEmpty
                      ? const Color(0xFFB45309)
                      : const Color(0xFF047857),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isSinhala ? 'භාරකරුගේ අවධානය' : 'Caregiver Attention',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.navy,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              attentionBody,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.navy,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 10),
            InkWell(
              onTap: () => context.go(
                '/dashboard/care-plans?residentId=${activeResident.id}',
              ),
              borderRadius: BorderRadius.circular(99),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.85),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(
                    color: alertSessions.isNotEmpty
                        ? const Color(0xFFF59E0B)
                        : const Color(0xFF10B981),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      LucideIcons.clipboardList,
                      size: 13,
                      color: AppColors.primaryDeep,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      isSinhala ? 'සත්කාර සැලැස්ම බලන්න' : 'Open Care Plan',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryDeep,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFFF9F6FF), Color(0xFFF2ECFF)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFDDD2FB)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  LucideIcons.calendarClock,
                  size: 17,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isSinhala ? 'දින 14 ඉදිරි දැක්ම' : '14-day Outlook',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.navy,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              outlookBody,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.body,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 860) {
          return Column(
            children: cards
                .map((c) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: c,
                    ))
                .toList(),
          );
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: 5, child: cards[0]),
              const SizedBox(width: 14),
              Expanded(flex: 4, child: cards[1]),
              const SizedBox(width: 14),
              Expanded(flex: 3, child: cards[2]),
            ],
          ),
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // SECTION 8: Selected Day / Week / All History Session Summaries
  // ---------------------------------------------------------------------------
  Widget _buildSelectedDaySessionsSection({
    required CognitiveResidentProfile activeResident,
    required List<List<CognitiveSubmissionResult>> dayBuckets,
    required List<CognitiveSubmissionResult> weekSessions,
    required List<CognitiveSubmissionResult> allHistory,
    required DateTime activeMonday,
    required int selectedDay,
  }) {
    final isSinhala = widget.isSinhala;
    final displayName = _displayName(activeResident.name);
    final selectedDate = activeMonday.add(Duration(days: selectedDay));
    final selectedDayLabel =
        '${_dayShort(selectedDate.weekday)}, ${selectedDate.day} ${_monthShort(selectedDate.month)} ${selectedDate.year}';

    final List<CognitiveSubmissionResult> sessionsToDisplay;
    switch (_sessionFilter) {
      case _SessionFilterMode.selectedDay:
        sessionsToDisplay = dayBuckets[selectedDay];
        break;
      case _SessionFilterMode.allWeek:
        sessionsToDisplay = weekSessions;
        break;
      case _SessionFilterMode.allHistory:
        sessionsToDisplay = allHistory;
        break;
    }

    final String headerTitle;
    if (_sessionFilter == _SessionFilterMode.allHistory) {
      headerTitle = isSinhala
          ? '$displayName — සම්පූර්ණ මතක ඇගයීම් ඉතිහාසය'
          : '$displayName — Complete Cognitive Assessment History';
    } else if (_sessionFilter == _SessionFilterMode.allWeek) {
      headerTitle = isSinhala
          ? '$displayName — සතියේ සියලුම ඇගයීම් වාර්තා'
          : '$displayName — All Weekly Assessment Summaries';
    } else {
      headerTitle = isSinhala
          ? '$displayName — $selectedDayLabel ඇගයීම් සාරාංශ'
          : '$displayName — $selectedDayLabel Summaries';
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE8E1FA), width: 1.3),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.05),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: AppColors.lavenderBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      LucideIcons.clipboardCheck,
                      size: 17,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          headerTitle,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.navy,
                          ),
                        ),
                        Text(
                          isSinhala
                              ? 'ACRF මතක ලකුණු, AI අවදානම් මට්ටම සහ අංශ 5හි සවිස්තර ප්‍රතිඵල'
                              : 'ACRF accuracy scores, AI risk assessment, and 5-domain breakdown',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    label: Text(
                      selectedDayLabel,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: _sessionFilter == _SessionFilterMode.selectedDay
                            ? Colors.white
                            : AppColors.navy,
                      ),
                    ),
                    selected: _sessionFilter == _SessionFilterMode.selectedDay,
                    selectedColor: AppColors.primary,
                    backgroundColor: AppColors.surfaceSecondary,
                    onSelected: (_) => setState(
                      () => _sessionFilter = _SessionFilterMode.selectedDay,
                    ),
                  ),
                  ChoiceChip(
                    label: Text(
                      isSinhala
                          ? 'සතියේ සියල්ල (${weekSessions.length})'
                          : 'All This Week (${weekSessions.length})',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: _sessionFilter == _SessionFilterMode.allWeek
                            ? Colors.white
                            : AppColors.navy,
                      ),
                    ),
                    selected: _sessionFilter == _SessionFilterMode.allWeek,
                    selectedColor: AppColors.primary,
                    backgroundColor: AppColors.surfaceSecondary,
                    onSelected: (_) => setState(
                      () => _sessionFilter = _SessionFilterMode.allWeek,
                    ),
                  ),
                  ChoiceChip(
                    label: Text(
                      isSinhala
                          ? 'සම්පූර්ණ ඉතිහාසය (${allHistory.length})'
                          : 'All History (${allHistory.length})',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: _sessionFilter == _SessionFilterMode.allHistory
                            ? Colors.white
                            : AppColors.navy,
                      ),
                    ),
                    selected: _sessionFilter == _SessionFilterMode.allHistory,
                    selectedColor: AppColors.primary,
                    backgroundColor: AppColors.surfaceSecondary,
                    onSelected: (_) => setState(
                      () => _sessionFilter = _SessionFilterMode.allHistory,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (sessionsToDisplay.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: AppColors.surfaceSecondary,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: Text(
                allHistory.isNotEmpty
                    ? (isSinhala
                        ? '$selectedDayLabel දින සඳහා වාර්තාගත මතක ඇගයීමක් නොමැත. ඉහත "සම්පූර්ණ ඉතිහාසය (${allHistory.length})" හෝ වෙනත් දිනයක් තෝරන්න.'
                        : 'No cognitive assessment recorded on $selectedDayLabel. Select another day above or switch to "All History (${allHistory.length})".')
                    : (isSinhala
                        ? '$displayName සඳහා මෙතෙක් මතක ඇගයීම් වාර්තා කිසිවක් සටහන් වී නොමැත.'
                        : 'No cognitive assessments have been recorded for $displayName yet.'),
                style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
              ),
            )
          else
            for (int i = 0; i < sessionsToDisplay.length; i++) ...[
              _buildDetailedSessionCard(
                sessionsToDisplay[i],
                seqNumber: () {
                  final pos = allHistory.indexOf(sessionsToDisplay[i]);
                  return pos >= 0
                      ? allHistory.length - pos
                      : sessionsToDisplay.length - i;
                }(),
              ),
              if (i < sessionsToDisplay.length - 1)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Container(
                          height: 1.3,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                AppColors.primary.withValues(alpha: 0.0),
                                AppColors.primary.withValues(alpha: 0.25),
                                AppColors.primary.withValues(alpha: 0.0),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
        ],
      ),
    );
  }

  Widget _buildDetailedSessionCard(
    CognitiveSubmissionResult s, {
    required int seqNumber,
  }) {
    final isSinhala = widget.isSinhala;
    final score = _sessionScore(s);
    final risk = _riskBadgeFor(s.riskLevel, score);
    final when = _formatTimestamp(s.createdAt);

    final domainItems = [
      (
        isSinhala ? 'දිශානතිය' : 'Orientation',
        _normalizePct(s.orientation),
        AppColors.primary,
      ),
      (
        isSinhala ? 'මතකය' : 'Memory',
        _normalizePct(s.memory),
        const Color(0xFF7C3AED),
      ),
      (
        isSinhala ? 'අවධානය' : 'Attention',
        _normalizePct(s.attention),
        const Color(0xFF0D9488),
      ),
      (
        isSinhala ? 'සිහිපත් කිරීම' : 'Recall',
        _normalizePct(s.recall),
        const Color(0xFFD97706),
      ),
      (
        isSinhala ? 'තර්කනය' : 'Reasoning',
        _normalizePct(s.reasoning),
        const Color(0xFFDB2777),
      ),
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFAF9FF),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE5DEFB), width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 56,
                    height: 56,
                    child: CustomPaint(
                      painter: _CogScoreArcPainter(
                        progress:
                            score != null ? (score / 100.0).clamp(0.0, 1.0) : 0,
                        startColor: AppColors.primary,
                        endColor: const Color(0xFF9B7BFF),
                      ),
                      child: Center(
                        child: Text(
                          score != null ? '${score.round()}%' : '—',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.navy,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            isSinhala
                                ? 'මතක ඇගයීම් සැසිය #$seqNumber'
                                : 'Cognitive Session #$seqNumber',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: AppColors.navy,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: risk.bgColor,
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(risk.icon, size: 11.5, color: risk.color),
                                const SizedBox(width: 4),
                                Text(
                                  risk.label,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: risk.color,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 12,
                        runSpacing: 4,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                LucideIcons.clock,
                                size: 12.5,
                                color: AppColors.muted,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                when,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.body,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                          if (s.assessedBy != null &&
                              s.assessedBy!.trim().isNotEmpty)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  LucideIcons.userCheck,
                                  size: 12.5,
                                  color: AppColors.muted,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  isSinhala
                                      ? 'ඇගයූ අය: ${s.assessedBy}'
                                      : 'Assessed by: ${s.assessedBy}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: AppColors.muted,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
              if (s.mlAvailable)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.lavenderBg,
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(color: const Color(0xFFDDD2FB)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        LucideIcons.cpu,
                        size: 12.5,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        isSinhala ? 'AI විශ්ලේෂණය සක්‍රීයයි' : 'AI Risk Model',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryDeep,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),

          // 5 Domain Breakdown Pills
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: domainItems.map((item) {
              final label = item.$1;
              final val = item.$2;
              final color = item.$3;
              return Container(
                width: 156,
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE8E1FA)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.navy,
                            ),
                          ),
                        ),
                        Text(
                          val != null ? '${val.round()}%' : '—',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: val != null ? color : AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: val != null ? (val / 100.0).clamp(0.0, 1.0) : 0,
                        minHeight: 5,
                        color: color,
                        backgroundColor: color.withValues(alpha: 0.14),
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingCard(String message) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 44),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE8E1FA)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 34,
            height: 34,
            child: CircularProgressIndicator(
              strokeWidth: 3,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: AppColors.body,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyFacilityCard() {
    final isSinhala = widget.isSinhala;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE8E1FA)),
      ),
      child: Column(
        children: [
          const Icon(LucideIcons.users, size: 36, color: AppColors.primary),
          const SizedBox(height: 10),
          Text(
            isSinhala
                ? 'නේවාසිකයින් කිසිවෙකු හමු නොවීය'
                : 'No residents found',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            isSinhala
                ? 'නේවාසික ලැයිස්තුවෙන් නේවාසිකයින් එක් කළ පසු ඔවුන්ගේ මතක සුවතා වාර්තා මෙහි දිස්වේ.'
                : 'Once residents are registered in your facility, their weekly cognitive wellness reports will appear here.',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: AppColors.muted),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorBanner(String err) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.riskHighBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.riskHigh.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          const Icon(
            LucideIcons.alertCircle,
            size: 16,
            color: AppColors.riskHigh,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              err,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.riskHigh,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// CUSTOM PAINTERS & MODELS
// =============================================================================

enum _SessionFilterMode { selectedDay, allWeek, allHistory }

class _CognitiveWeeklyTrendPainter extends CustomPainter {
  final List<double?> scores;
  final int selectedIndex;
  final int? bestIndex;

  _CognitiveWeeklyTrendPainter({
    required this.scores,
    required this.selectedIndex,
    required this.bestIndex,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const double topPad = 24;
    const double bottomPad = 10;
    final double chartHeight =
        (size.height - topPad - bottomPad).clamp(20.0, size.height);
    final double colWidth = size.width / 7;

    // 1. Horizontal grid lines at 0%, 25%, 50%, 75%, 100%
    final gridPaint = Paint()
      ..color = const Color(0xFFEAE4F9)
      ..strokeWidth = 1;
    for (int step = 0; step <= 4; step++) {
      final y = topPad + (chartHeight * (step / 4));
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    // Highlight selected column gently
    final selectedCenterX = colWidth * selectedIndex + colWidth / 2;
    final colHighlight = Paint()
      ..color = AppColors.primary.withValues(alpha: 0.04);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          colWidth * selectedIndex + 6,
          topPad - 6,
          colWidth - 12,
          chartHeight + 12,
        ),
        const Radius.circular(10),
      ),
      colHighlight,
    );

    // 2. Collect assessed points
    final List<MapEntry<int, Offset>> points = [];
    for (int i = 0; i < 7; i++) {
      final val = scores[i];
      if (val == null) continue;
      final clamped = val.clamp(0.0, 100.0);
      final x = colWidth * i + colWidth / 2;
      final y = topPad + chartHeight * (1.0 - clamped / 100.0);
      points.add(MapEntry(i, Offset(x, y)));
    }

    if (points.isEmpty) {
      final dashedPaint = Paint()
        ..color = AppColors.primary.withValues(alpha: 0.22)
        ..strokeWidth = 1.5;
      final yMid = topPad + chartHeight * 0.5;
      canvas.drawLine(
        Offset(16, yMid),
        Offset(size.width - 16, yMid),
        dashedPaint,
      );
      return;
    }

    // 3. Draw area fill & line when >= 2 assessed days
    if (points.length >= 2) {
      final linePath = Path()
        ..moveTo(points.first.value.dx, points.first.value.dy);
      for (int i = 1; i < points.length; i++) {
        linePath.lineTo(points[i].value.dx, points[i].value.dy);
      }

      final fillPath = Path.from(linePath)
        ..lineTo(points.last.value.dx, topPad + chartHeight)
        ..lineTo(points.first.value.dx, topPad + chartHeight)
        ..close();

      final fillPaint = Paint()
        ..shader = LinearGradient(
          colors: [
            AppColors.primary.withValues(alpha: 0.22),
            AppColors.primary.withValues(alpha: 0.01),
          ],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ).createShader(Rect.fromLTWH(0, topPad, size.width, chartHeight));
      canvas.drawPath(fillPath, fillPaint);

      final strokePaint = Paint()
        ..color = AppColors.primary
        ..strokeWidth = 2.8
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(linePath, strokePaint);
    } else {
      final guidePaint = Paint()
        ..color = AppColors.primary.withValues(alpha: 0.2)
        ..strokeWidth = 1.5;
      canvas.drawLine(
        points.first.value,
        Offset(points.first.value.dx, topPad + chartHeight),
        guidePaint,
      );
    }

    // 4. Draw dots and crisp percentage labels above every assessed point
    for (final entry in points) {
      final idx = entry.key;
      final pos = entry.value;
      final val = scores[idx]!.round();
      final bool isSel = idx == selectedIndex;
      final bool isBest = idx == bestIndex;

      if (isSel) {
        canvas.drawCircle(
          pos,
          10,
          Paint()..color = AppColors.primary.withValues(alpha: 0.16),
        );
      }

      canvas.drawCircle(pos, isSel ? 6 : 5, Paint()..color = Colors.white);
      canvas.drawCircle(
        pos,
        isSel ? 6 : 5,
        Paint()
          ..color = isBest ? AppColors.primaryDeep : AppColors.primary
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.8,
      );

      final textPainter = TextPainter(
        text: TextSpan(
          text: '$val%',
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
            color: isSel ? AppColors.primaryDeep : AppColors.navy,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      final labelOffset = Offset(
        pos.dx - textPainter.width / 2,
        math.max(0.0, pos.dy - textPainter.height - 9),
      );
      textPainter.paint(canvas, labelOffset);
    }

    if (scores[selectedIndex] == null) {
      canvas.drawCircle(
        Offset(selectedCenterX, topPad + chartHeight),
        3.5,
        Paint()..color = AppColors.primary.withValues(alpha: 0.45),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CognitiveWeeklyTrendPainter oldDelegate) {
    return oldDelegate.scores != scores ||
        oldDelegate.selectedIndex != selectedIndex ||
        oldDelegate.bestIndex != bestIndex;
  }
}

class _CogScoreArcPainter extends CustomPainter {
  final double progress;
  final Color startColor;
  final Color endColor;

  _CogScoreArcPainter({
    required this.progress,
    required this.startColor,
    required this.endColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) / 2) - 4;
    const strokeWidth = 5.0;

    final trackPaint = Paint()
      ..color = const Color(0xFFE5DEFB)
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, trackPaint);

    if (progress > 0) {
      final rect = Rect.fromCircle(center: center, radius: radius);
      final activePaint = Paint()
        ..shader = SweepGradient(
          colors: [startColor, endColor, startColor],
        ).createShader(rect)
        ..strokeWidth = strokeWidth
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;

      canvas.drawArc(
        rect,
        -math.pi / 2,
        2 * math.pi * progress.clamp(0.02, 1.0),
        false,
        activePaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CogScoreArcPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.startColor != startColor ||
        oldDelegate.endColor != endColor;
  }
}

class _CognitiveStatusDescriptor {
  final String label;
  final String emoji;
  final Color color;
  final Color bgColor;

  const _CognitiveStatusDescriptor({
    required this.label,
    required this.emoji,
    required this.color,
    required this.bgColor,
  });
}

class _RiskBadgeStyle {
  final String label;
  final Color color;
  final Color bgColor;
  final IconData icon;

  const _RiskBadgeStyle({
    required this.label,
    required this.color,
    required this.bgColor,
    required this.icon,
  });
}

class _CogKpiCardItem {
  final String title;
  final String mainValue;
  final String subValue;
  final String? badgeText;
  final Color? badgeColor;
  final Color? badgeBg;
  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final List<Color> gradientColors;
  final Color borderColor;

  const _CogKpiCardItem({
    required this.title,
    required this.mainValue,
    required this.subValue,
    this.badgeText,
    this.badgeColor,
    this.badgeBg,
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.gradientColors,
    required this.borderColor,
  });
}

class _DomainSummaryData {
  final String title;
  final String subtitle;
  final double? score;
  final IconData icon;
  final Color color;
  final Color bgColor;

  const _DomainSummaryData({
    required this.title,
    required this.subtitle,
    required this.score,
    required this.icon,
    required this.color,
    required this.bgColor,
  });
}
