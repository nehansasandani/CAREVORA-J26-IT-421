import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/config/app_config.dart';
import '../../../core/localization/app_language.dart';
import '../../../shared/widgets/carevora_avatar.dart';
import '../../auth/application/auth_controller.dart';
import '../application/emotional_assessment_service.dart';
import '../application/loneliness_assessment_service.dart';
import '../application/social_audit_service.dart';
import 'loneliness_assessment_page.dart';
import 'widgets/caregiver_loneliness/caregiver_action_guidance_card.dart';
import 'widgets/caregiver_loneliness/caregiver_loneliness_theme.dart';
import 'widgets/caregiver_loneliness/daily_checkin_session_card.dart';
import 'widgets/caregiver_loneliness/loneliness_welcome_banner.dart';
import 'widgets/caregiver_loneliness/ucla_assessment_card.dart';
import 'widgets/caregiver_loneliness/weekly_loneliness_trend_card.dart';

/// Role-aware entry point for `/dashboard/loneliness-assessment`.
///
/// - Elders continue to see the untouched [LonelinessAssessmentPage].
/// - Caregivers / staff see [CaregiverLonelinessDashboardPage] styled to match
///   CAREVORA's Weekly Emotional Wellness view (soft lavender header, 4 weekly
///   KPI cards, Daily Loneliness Trend chart, 7-day Weekly Overview, and
///   selected-day 3-slot Morning / Afternoon / Night breakdown + UCLA-3).
class LonelinessRoleRouterPage extends ConsumerWidget {
  const LonelinessRoleRouterPage({
    super.key,
    this.residentId,
    this.initialTab = 0,
  });

  final int? residentId;
  final int initialTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider).state;
    if (auth.isElder) {
      return LonelinessAssessmentPage(
        residentId: residentId,
        initialTab: initialTab,
      );
    }
    return CaregiverLonelinessDashboardPage(initialResidentId: residentId);
  }
}

/// Risk level computed strictly from real completed loneliness data.
enum CaregiverLonelinessRisk { high, moderate, low, pending }

/// Combined resident identity + real loneliness summary from
/// [LonelinessAssessmentService].
class CaregiverResidentLonelinessEntry {
  const CaregiverResidentLonelinessEntry({
    required this.residentId,
    required this.name,
    this.roomNumber,
    this.age,
    this.avatarUrl,
    this.elderHomeName,
    this.latestSocialScore,
    required this.summary,
  });

  final int residentId;
  final String name;
  final String? roomNumber;
  final int? age;
  final String? avatarUrl;
  final String? elderHomeName;
  final double? latestSocialScore;
  final ResidentLonelinessSummary summary;

  DailyLonelinessCheckInRecord? recordForDateAndSlot(
    String dateKey,
    LonelinessTimeSlot slot,
  ) {
    final todayRec = summary.todayCheckIns[slot];
    if (todayRec != null && todayRec.checkInDate == dateKey) {
      return todayRec;
    }
    for (final rec in summary.dailyCheckInHistory) {
      if (rec.checkInDate == dateKey && rec.timeSlot == slot) {
        return rec;
      }
    }
    return null;
  }

  List<DailyLonelinessCheckInRecord> completedRecordsForDate(String dateKey) {
    final list = <DailyLonelinessCheckInRecord>[];
    for (final slot in LonelinessTimeSlot.values) {
      final rec = recordForDateAndSlot(dateKey, slot);
      if (rec != null && rec.isCompleted && rec.totalScore != null) {
        list.add(rec);
      }
    }
    return list;
  }

  /// Daily risk classification strictly from a day's completed Daily Check-in
  /// average percentage (`0..100`):
  /// - `null` (no completed sessions that day) -> [CaregiverLonelinessRisk.pending]
  /// - `0% – 35%` -> [CaregiverLonelinessRisk.low]
  /// - `36% – 65%` -> [CaregiverLonelinessRisk.moderate]
  /// - `66% – 100%` -> [CaregiverLonelinessRisk.high]
  static CaregiverLonelinessRisk riskForDailyAverage(double? avgPercent) {
    if (avgPercent == null) return CaregiverLonelinessRisk.pending;
    if (avgPercent <= 35.0) return CaregiverLonelinessRisk.low;
    if (avgPercent <= 65.0) return CaregiverLonelinessRisk.moderate;
    return CaregiverLonelinessRisk.high;
  }

  /// Daily risk level for [dateKey] computed strictly from that day's
  /// completed Daily Check-in `Daily Avg %` (keeping periodic Formal UCLA-3
  /// separate in its own assessment card). Never fabricates risk when no data
  /// exists on [dateKey] (returns [CaregiverLonelinessRisk.pending]).
  CaregiverLonelinessRisk riskLevelForDate(String dateKey) {
    final completedDaily = completedRecordsForDate(dateKey);
    if (completedDaily.isEmpty) {
      return CaregiverLonelinessRisk.pending;
    }

    double sumPct = 0;
    for (final rec in completedDaily) {
      final raw = (rec.totalScore ?? 0).toDouble();
      sumPct += rec.normalizedScore ?? ((raw / 6.0) * 100.0);
    }
    final avgPct = sumPct / completedDaily.length;
    return riskForDailyAverage(avgPct);
  }

  /// Per-slot risk classification from a single Daily Loneliness Check-in
  /// score (`0..6`). Returns [CaregiverLonelinessRisk.pending] if incomplete.
  static CaregiverLonelinessRisk riskForDailySlot(
    DailyLonelinessCheckInRecord? rec,
  ) {
    if (rec == null || !rec.isCompleted || rec.totalScore == null) {
      return CaregiverLonelinessRisk.pending;
    }
    final score = rec.totalScore!;
    if (score >= 5) return CaregiverLonelinessRisk.high;
    if (score >= 3) return CaregiverLonelinessRisk.moderate;
    return CaregiverLonelinessRisk.low;
  }
}

/// Caregiver Dashboard Loneliness Monitoring Page styled to match CAREVORA's
/// Weekly Emotional Wellness dashboard (Royal Violet & Soft Lavender theme).
class CaregiverLonelinessDashboardPage extends ConsumerStatefulWidget {
  const CaregiverLonelinessDashboardPage({
    super.key,
    this.initialResidentId,
    this.initialEntries,
  });

  final int? initialResidentId;

  /// Optional preloaded entries for deterministic widget testing.
  final List<CaregiverResidentLonelinessEntry>? initialEntries;

  @override
  ConsumerState<CaregiverLonelinessDashboardPage> createState() =>
      _CaregiverLonelinessDashboardPageState();
}

class _CaregiverLonelinessDashboardPageState
    extends ConsumerState<CaregiverLonelinessDashboardPage> {
  final TextEditingController _searchController = TextEditingController();
  DateTime _selectedDate = DateTime.now();
  bool _isLoading = true;
  String? _errorMessage;
  String? _lastLoadedToken;

  int? _selectedResidentId;
  bool _showAllWeekSessions = false;
  bool _isDetailsExpanded = false;
  List<CaregiverResidentLonelinessEntry> _entries =
      <CaregiverResidentLonelinessEntry>[];

  String get _selectedDateKey =>
      LonelinessAssessmentService.dateKeyFor(_selectedDate);

  DateTime get _weekStart {
    final d = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
    );
    return d.subtract(Duration(days: d.weekday - 1)); // Monday
  }

  int get _selectedDayIndex => (_selectedDate.weekday - 1).clamp(0, 6);

  @override
  void initState() {
    super.initState();
    _selectedResidentId = widget.initialResidentId;
    if (widget.initialEntries != null) {
      _entries = List<CaregiverResidentLonelinessEntry>.from(
        widget.initialEntries!,
      );
      if (_selectedResidentId == null && _entries.isNotEmpty) {
        _selectedResidentId = _entries.first.residentId;
      }
      _isLoading = false;
    } else {
      _loadDashboardData();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadDashboardData() async {
    if (mounted) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }

    final auth = ref.read(authProvider).state;
    var token = auth.token;
    if (token == null || token.isEmpty) {
      try {
        final prefs = await SharedPreferences.getInstance();
        token = prefs.getString('carevora_token');
      } catch (_) {}
    }
    _lastLoadedToken = token;

    final Map<int, _ResidentStub> stubsById = <int, _ResidentStub>{};

    // 1. Primary: Caregiver's assigned residents via SocialAuditService directory
    if (token != null && token.isNotEmpty) {
      try {
        final auditResidents =
            await SocialAuditService.fetchResidentAuditDirectory(token: token);
        for (final r in auditResidents) {
          if (r.residentId <= 0) continue;
          stubsById[r.residentId] = _ResidentStub(
            residentId: r.residentId,
            name: r.name,
            roomNumber: r.roomNumber,
            age: r.age,
            avatarUrl: r.avatarUrl,
            elderHomeName: r.elderHomeName,
            latestSocialScore: r.latestSocialScore,
          );
        }
      } catch (_) {}

      // 2. Secondary API fallback: /api/residents
      if (stubsById.isEmpty) {
        try {
          final uri = Uri.parse('${AppConfig.backendBaseUrl}/api/residents');
          final res = await http
              .get(
                uri,
                headers: {
                  'Accept': 'application/json',
                  'Authorization': 'Bearer $token',
                },
              )
              .timeout(const Duration(seconds: 8));
          if (res.statusCode == 200) {
            final decoded = jsonDecode(res.body);
            final rawList = decoded is Map && decoded['data'] is List
                ? decoded['data'] as List
                : (decoded is List ? decoded : const []);
            for (final item in rawList) {
              if (item is! Map) continue;
              final id =
                  (item['id'] as num?)?.toInt() ??
                  (item['residentId'] as num?)?.toInt() ??
                  0;
              if (id <= 0) continue;
              stubsById[id] = _ResidentStub(
                residentId: id,
                name:
                    item['name']?.toString() ??
                    item['fullName']?.toString() ??
                    'Resident #$id',
                roomNumber:
                    item['roomNumber']?.toString() ??
                    item['roomNo']?.toString(),
                age: (item['age'] as num?)?.toInt(),
                avatarUrl: item['avatarUrl']?.toString(),
                elderHomeName: item['elderHomeName']?.toString(),
              );
            }
          }
        } catch (_) {}
      }
    }

    // 3. Merge local EmotionalAssessmentService & SharedPreferences cache
    try {
      await EmotionalAssessmentService.loadElderAssessmentSummaries();
      for (final s
          in EmotionalAssessmentService.liveElderSummariesNotifier.value) {
        final id = int.tryParse(s['residentId']?.toString() ?? '') ?? 0;
        if (id > 0 && !stubsById.containsKey(id)) {
          stubsById[id] = _ResidentStub(
            residentId: id,
            name: s['residentName']?.toString().trim().isNotEmpty == true
                ? s['residentName'].toString().trim()
                : 'Resident #$id',
            roomNumber: s['roomNumber']?.toString(),
          );
        }
      }

      final prefs = await SharedPreferences.getInstance();
      for (final key in prefs.getKeys()) {
        int? parsedId;
        if (key.startsWith('carevora_daily_loneliness_v1_')) {
          parsedId = int.tryParse(
            key.replaceFirst('carevora_daily_loneliness_v1_', ''),
          );
        } else if (key.startsWith('carevora_ucla3_loneliness_v1_')) {
          parsedId = int.tryParse(
            key.replaceFirst('carevora_ucla3_loneliness_v1_', ''),
          );
        }
        if (parsedId != null &&
            parsedId > 0 &&
            !stubsById.containsKey(parsedId)) {
          stubsById[parsedId] = _ResidentStub(
            residentId: parsedId,
            name: 'Resident #$parsedId',
          );
        }
      }
    } catch (_) {}

    if (widget.initialResidentId != null &&
        widget.initialResidentId! > 0 &&
        !stubsById.containsKey(widget.initialResidentId!)) {
      stubsById[widget.initialResidentId!] = _ResidentStub(
        residentId: widget.initialResidentId!,
        name: 'Resident #${widget.initialResidentId}',
      );
    }

    if (stubsById.isEmpty) {
      if (mounted) {
        setState(() {
          _entries = const [];
          _isLoading = false;
        });
      }
      return;
    }

    try {
      final stubs = stubsById.values.toList();
      final summaries = await Future.wait(
        stubs.map(
          (stub) => LonelinessAssessmentService.fetchResidentSummary(
            residentId: stub.residentId,
            token: token,
            referenceDate: _selectedDate,
          ),
        ),
      );

      final loaded = <CaregiverResidentLonelinessEntry>[];
      for (int i = 0; i < stubs.length; i++) {
        final stub = stubs[i];
        loaded.add(
          CaregiverResidentLonelinessEntry(
            residentId: stub.residentId,
            name: stub.name,
            roomNumber: stub.roomNumber,
            age: stub.age,
            avatarUrl: stub.avatarUrl,
            elderHomeName: stub.elderHomeName,
            latestSocialScore: stub.latestSocialScore,
            summary: summaries[i],
          ),
        );
      }

      // Sort: initialResidentId first, then highest risk first, then name
      loaded.sort((a, b) {
        if (widget.initialResidentId != null) {
          if (a.residentId == widget.initialResidentId) return -1;
          if (b.residentId == widget.initialResidentId) return 1;
        }
        final riskOrder = _riskSortRank(a.riskLevelForDate(_selectedDateKey))
            .compareTo(_riskSortRank(b.riskLevelForDate(_selectedDateKey)));
        if (riskOrder != 0) return riskOrder;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });

      if (mounted) {
        setState(() {
          _entries = loaded;
          if (_selectedResidentId == null ||
              !loaded.any((e) => e.residentId == _selectedResidentId)) {
            _selectedResidentId = loaded.isNotEmpty
                ? loaded.first.residentId
                : null;
          }
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  int _riskSortRank(CaregiverLonelinessRisk risk) {
    switch (risk) {
      case CaregiverLonelinessRisk.high:
        return 0;
      case CaregiverLonelinessRisk.moderate:
        return 1;
      case CaregiverLonelinessRisk.low:
        return 2;
      case CaregiverLonelinessRisk.pending:
        return 3;
    }
  }

  List<CaregiverResidentLonelinessEntry> get _matchingResidents {
    final query = _searchController.text.trim().toLowerCase();
    if (query.isEmpty) return _entries;
    return _entries.where((e) {
      return e.name.toLowerCase().contains(query) ||
          (e.roomNumber ?? '').toLowerCase().contains(query) ||
          e.residentId.toString().contains(query);
    }).toList();
  }

  CaregiverResidentLonelinessEntry? get _activeResident {
    final list = _matchingResidents;
    if (list.isEmpty) return null;
    for (final e in list) {
      if (e.residentId == _selectedResidentId) return e;
    }
    return list.first;
  }

  void _shiftWeek(int deltaWeeks) {
    final next = _selectedDate.add(Duration(days: deltaWeeks * 7));
    final today = DateTime.now();
    final todayDate = DateTime(today.year, today.month, today.day);
    final candidate = DateTime(next.year, next.month, next.day);
    final clamped = candidate.isAfter(todayDate) ? todayDate : candidate;
    if (LonelinessAssessmentService.dateKeyFor(clamped) == _selectedDateKey &&
        deltaWeeks > 0) {
      return;
    }
    setState(() => _selectedDate = clamped);
    if (widget.initialEntries == null) {
      _loadDashboardData();
    }
  }

  bool get _canGoNextWeek {
    final today = DateTime.now();
    final todayStart = DateTime(today.year, today.month, today.day);
    final currentWeekEnd = _weekStart.add(const Duration(days: 6));
    return currentWeekEnd.isBefore(todayStart);
  }

  List<WeeklyLonelinessDaySummary> _buildWeekSummaries(
    CaregiverResidentLonelinessEntry entry,
  ) {
    final start = _weekStart;
    return List.generate(7, (i) {
      final date = start.add(Duration(days: i));
      final dateKey = LonelinessAssessmentService.dateKeyFor(date);
      final completed = entry.completedRecordsForDate(dateKey);
      if (completed.isEmpty) {
        return WeeklyLonelinessDaySummary(
          date: date,
          dateKey: dateKey,
          completedSessions: 0,
          avgPercent: null,
          avgRawScore: null,
          risk: CaregiverLonelinessRisk.pending,
        );
      }
      double sumPct = 0;
      double sumRaw = 0;
      for (final rec in completed) {
        final raw = (rec.totalScore ?? 0).toDouble();
        sumRaw += raw;
        sumPct += rec.normalizedScore ?? ((raw / 6.0) * 100.0);
      }
      final avgPct = sumPct / completed.length;
      final avgRaw = sumRaw / completed.length;
      final dayRisk = CaregiverResidentLonelinessEntry.riskForDailyAverage(
        avgPct,
      );
      return WeeklyLonelinessDaySummary(
        date: date,
        dateKey: dateKey,
        completedSessions: completed.length,
        avgPercent: avgPct,
        avgRawScore: avgRaw,
        risk: dayRisk,
      );
    });
  }

  String _formatWeekRange(DateTime weekStart, bool isSinhala) {
    final weekEnd = weekStart.add(const Duration(days: 6));
    const enMonths = [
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
    if (weekStart.month == weekEnd.month) {
      return '${weekStart.day} – ${weekEnd.day} ${enMonths[weekEnd.month - 1]} ${weekEnd.year}';
    }
    return '${weekStart.day} ${enMonths[weekStart.month - 1]} – ${weekEnd.day} ${enMonths[weekEnd.month - 1]} ${weekEnd.year}';
  }

  String _formatFullDayLabel(DateTime d, bool isSinhala) {
    const enDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const siDays = [
      'සඳුදා',
      'අඟහරුවාදා',
      'බදාදා',
      'බ්‍රහස්පතින්දා',
      'සිකුරාදා',
      'සෙනසුරාදා',
      'ඉරිදා',
    ];
    const enMonths = [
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
    if (isSinhala) {
      return '${siDays[d.weekday - 1]}, ${d.year} ${enMonths[d.month - 1]} ${d.day}';
    }
    return '${enDays[d.weekday - 1]}, ${d.day} ${enMonths[d.month - 1]} ${d.year}';
  }

  void _shiftDate(int deltaDays) {
    final next = _selectedDate.add(Duration(days: deltaDays));
    final today = DateTime.now();
    final todayStart = DateTime(today.year, today.month, today.day);
    final nextStart = DateTime(next.year, next.month, next.day);
    if (nextStart.isAfter(todayStart)) return;
    setState(() => _selectedDate = next);
    if (widget.initialEntries == null) {
      _loadDashboardData();
    }
  }

  bool get _isSelectedToday {
    final now = DateTime.now();
    return _selectedDate.year == now.year &&
        _selectedDate.month == now.month &&
        _selectedDate.day == now.day;
  }

  String _formatHeaderDate(DateTime dt, bool isSinhala) {
    if (isSinhala) {
      const siMonths = [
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
      return '${dt.year} ${siMonths[dt.month - 1]} ${dt.day}';
    }
    const enMonths = [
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
    return '${dt.day} ${enMonths[dt.month - 1]} ${dt.year}';
  }

  String _shortWeekday(DateTime d, bool isSinhala) {
    const enDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const siDays = ['සඳු', 'අඟ', 'බදා', 'බ්‍රහ', 'සිකු', 'සෙන', 'ඉරි'];
    return isSinhala ? siDays[d.weekday - 1] : enDays[d.weekday - 1];
  }

  @override
  Widget build(BuildContext context) {
    final isSinhala = ref.watch(languageProvider).isSinhala;
    final auth = ref.watch(authProvider).state;

    if (widget.initialEntries == null &&
        auth.token != null &&
        auth.token!.isNotEmpty &&
        auth.token != _lastLoadedToken &&
        !_isLoading) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadDashboardData();
      });
    }

    final activeResident = _activeResident;

    return ColoredBox(
      color: CaregiverLonelinessTheme.background,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 32),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1440),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 0. WELCOME HERO BANNER
                LonelinessSectionEntrance(
                  delayMs: 0,
                  child: LonelinessWelcomeBanner(
                    caregiverName: auth.userName ?? '',
                    dateLabel: _formatHeaderDate(_selectedDate, isSinhala),
                    isSelectedToday: _isSelectedToday,
                    isSinhala: isSinhala,
                    onPreviousDay: () => _shiftDate(-1),
                    onNextDay: _isSelectedToday ? null : () => _shiftDate(1),
                    onRefresh: widget.initialEntries == null
                        ? _loadDashboardData
                        : null,
                  ),
                ),
                const SizedBox(height: 16),

                // 1. CLEAN PAGE TITLE + SEARCH BAR
                _buildTopResidentSelectorBar(isSinhala: isSinhala),
                const SizedBox(height: 14),

                if (_isLoading)
                  _buildLoadingCard(isSinhala: isSinhala)
                else if (_errorMessage != null)
                  _buildErrorCard(isSinhala: isSinhala)
                else if (activeResident == null)
                  _buildEmptyCard(isSinhala: isSinhala)
                else
                  _buildWeeklyResidentDashboard(
                    entry: activeResident,
                    auth: auth,
                    isSinhala: isSinhala,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSearchField(bool isSinhala) {
    return TextField(
      controller: _searchController,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        hintText: isSinhala
            ? 'නම හෝ කාමරය සොයන්න...'
            : 'Search resident or room...',
        hintStyle: const TextStyle(
          fontSize: 12.5,
          color: CaregiverLonelinessTheme.textSecondary,
        ),
        prefixIcon: const Icon(
          LucideIcons.search,
          size: 16,
          color: CaregiverLonelinessTheme.textSecondary,
        ),
        isDense: true,
        filled: true,
        fillColor: CaregiverLonelinessTheme.background,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 10,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: CaregiverLonelinessTheme.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: CaregiverLonelinessTheme.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(
            color: CaregiverLonelinessTheme.primaryTeal,
            width: 1.4,
          ),
        ),
      ),
    );
  }

  Widget _buildTopResidentSelectorBar({required bool isSinhala}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        color: CaregiverLonelinessTheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: CaregiverLonelinessTheme.border, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: CaregiverLonelinessTheme.primaryTeal.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final bool isWide = constraints.maxWidth >= 760;
              final titleRow = Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: CaregiverLonelinessTheme.primaryTealTint,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: const Icon(
                      LucideIcons.heartHandshake,
                      size: 18,
                      color: CaregiverLonelinessTheme.primaryTeal,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isSinhala
                              ? 'නේවාසිකයින්ගේ තනිකම සහ දෛනික පරීක්ෂා'
                              : 'Resident Loneliness & Daily Check-in Hub',
                          style: const TextStyle(
                            fontSize: 17.5,
                            fontWeight: FontWeight.w800,
                            color: CaregiverLonelinessTheme.textPrimary,
                            letterSpacing: -0.25,
                          ),
                        ),
                        Text(
                          isSinhala
                              ? 'නේවාසිකයෙකු තෝරා සතියේ තනිකම ප්‍රවණතාව, වේල් 3 ලකුණු සහ UCLA-3 බලන්න'
                              : 'Select a resident to inspect weekly loneliness trends, 3 daily check-in scores, completion times, and Formal UCLA-3',
                          style: const TextStyle(
                            fontSize: 12,
                            color: CaregiverLonelinessTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );

              final searchAndRefresh = Row(
                mainAxisSize: isWide ? MainAxisSize.min : MainAxisSize.max,
                children: [
                  if (isWide)
                    SizedBox(width: 250, child: _buildSearchField(isSinhala))
                  else
                    Expanded(child: _buildSearchField(isSinhala)),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: isSinhala ? 'නැවුම් කරන්න' : 'Refresh',
                    onPressed: widget.initialEntries == null
                        ? _loadDashboardData
                        : null,
                    style: IconButton.styleFrom(
                      backgroundColor: CaregiverLonelinessTheme.primaryTealTint,
                      foregroundColor: CaregiverLonelinessTheme.primaryTeal,
                    ),
                    icon: const Icon(LucideIcons.refreshCw, size: 16),
                  ),
                ],
              );

              if (isWide) {
                return Row(
                  children: [
                    Expanded(child: titleRow),
                    const SizedBox(width: 16),
                    searchAndRefresh,
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  titleRow,
                  const SizedBox(height: 12),
                  searchAndRefresh,
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildWeeklyResidentDashboard({
    required CaregiverResidentLonelinessEntry entry,
    required AuthState auth,
    required bool isSinhala,
  }) {
    final weekDays = _buildWeekSummaries(entry);
    final weekRangeLabel = _formatWeekRange(_weekStart, isSinhala);
    final selectedDaySummary = weekDays[_selectedDayIndex];
    final selectedDateKey = selectedDaySummary.dateKey;
    final overallRisk = entry.riskLevelForDate(selectedDateKey);
    final overallRiskVis = LonelinessRiskVisual.of(
      overallRisk,
      isSinhala: isSinhala,
    );

    // Compute strictly real weekly KPIs (no fabricated numbers)
    final daysWithData = weekDays.where((d) => d.hasData).toList();
    double? weeklyAvgPct;
    WeeklyLonelinessDaySummary? bestDay; // lowest loneliness
    WeeklyLonelinessDaySummary? highestDay; // highest loneliness
    int totalWeekSessions = 0;
    for (final d in daysWithData) {
      totalWeekSessions += d.completedSessions;
      if (bestDay == null || d.avgPercent! < bestDay.avgPercent!) {
        bestDay = d;
      }
      if (highestDay == null || d.avgPercent! > highestDay.avgPercent!) {
        highestDay = d;
      }
    }
    if (daysWithData.isNotEmpty) {
      weeklyAvgPct =
          daysWithData.fold<double>(0, (s, d) => s + d.avgPercent!) /
          daysWithData.length;
    }

    final initials = entry.name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .take(2)
        .map((p) => p[0].toUpperCase())
        .join();

    final careHomeLabel =
        (entry.elderHomeName != null && entry.elderHomeName!.trim().isNotEmpty)
        ? entry.elderHomeName!.trim()
        : (auth.elderHomeName?.trim().isNotEmpty == true
              ? auth.elderHomeName!.trim()
              : 'Serene Valley Senior Living');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. SOFT LAVENDER RESIDENT HEADER BAR (MATCHES REFERENCE SCREENSHOT)
        LonelinessSectionEntrance(
          delayMs: 0,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [Color(0xFFF9F6FF), Color(0xFFF2ECFF)],
              ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: CaregiverLonelinessTheme.softSageBorder,
                width: 1.2,
              ),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final bool isWide = constraints.maxWidth >= 820;

                final residentInfo = Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: CaregiverLonelinessTheme.primaryTealBorder,
                          width: 1.5,
                        ),
                      ),
                      child: CarevoraAvatar(
                        avatarUrl: entry.avatarUrl,
                        radius: 22,
                        initials: initials.isEmpty ? 'R' : initials,
                        backgroundColor: CaregiverLonelinessTheme.surface,
                        foregroundColor: CaregiverLonelinessTheme.primaryTeal,
                      ),
                    ),
                    const SizedBox(width: 12),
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
                                entry.name,
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  color: CaregiverLonelinessTheme.textPrimary,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE9E0FF),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  isSinhala
                                      ? 'ID: ${entry.residentId}'
                                      : 'Resident ID: ${entry.residentId}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: CaregiverLonelinessTheme.primaryTeal,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            [
                              careHomeLabel,
                              if (entry.roomNumber != null &&
                                  entry.roomNumber!.isNotEmpty)
                                isSinhala
                                    ? 'කාමරය ${entry.roomNumber}'
                                    : 'Room ${entry.roomNumber}',
                              if (entry.age != null && entry.age! > 0)
                                isSinhala
                                    ? 'වයස ${entry.age}'
                                    : 'Age ${entry.age}',
                            ].join(' • '),
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: CaregiverLonelinessTheme.textBody,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );

                final weekPicker = Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: CaregiverLonelinessTheme.surface,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: const Color(0xFFE0D5FC)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: isSinhala ? 'පෙර සතිය' : 'Previous week',
                        onPressed: () => _shiftWeek(-1),
                        constraints: const BoxConstraints.tightFor(
                          width: 28,
                          height: 28,
                        ),
                        padding: EdgeInsets.zero,
                        icon: const Icon(
                          LucideIcons.chevronLeft,
                          size: 15,
                          color: CaregiverLonelinessTheme.textPrimary,
                        ),
                      ),
                      const Icon(
                        LucideIcons.calendarDays,
                        size: 14,
                        color: CaregiverLonelinessTheme.primaryTeal,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          weekRangeLabel,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: CaregiverLonelinessTheme.textPrimary,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: isSinhala ? 'ඊළඟ සතිය' : 'Next week',
                        onPressed: _canGoNextWeek ? () => _shiftWeek(1) : null,
                        constraints: const BoxConstraints.tightFor(
                          width: 28,
                          height: 28,
                        ),
                        padding: EdgeInsets.zero,
                        icon: Icon(
                          LucideIcons.chevronRight,
                          size: 15,
                          color: _canGoNextWeek
                              ? CaregiverLonelinessTheme.textPrimary
                              : CaregiverLonelinessTheme.textSecondary
                                    .withValues(alpha: 0.35),
                        ),
                      ),
                    ],
                  ),
                );

                final mottoRight = Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        isSinhala
                            ? 'සෑම සබඳතාවක්ම වටිනවා,\nසුවබර හෙටක් වෙනුවෙන්...'
                            : 'Every connection matters,\na calmer tomorrow...',
                        textAlign: isWide ? TextAlign.right : TextAlign.left,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontStyle: FontStyle.italic,
                          fontWeight: FontWeight.w600,
                          color: CaregiverLonelinessTheme.primaryTealDark,
                          height: 1.3,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Icon(
                      LucideIcons.heartHandshake,
                      size: 18,
                      color: CaregiverLonelinessTheme.primaryTeal,
                    ),
                  ],
                );

                if (isWide) {
                  return Row(
                    children: [
                      Expanded(flex: 4, child: residentInfo),
                      const SizedBox(width: 12),
                      weekPicker,
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 3,
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: mottoRight,
                        ),
                      ),
                    ],
                  );
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    residentInfo,
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [weekPicker, mottoRight],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 14),

        // 2. FOUR CRISP WEEKLY KPI SUMMARY CARDS (MATCHES REFERENCE SCREENSHOT)
        _buildFourWeeklyKpiRow(
          weeklyAvgPct: weeklyAvgPct,
          bestDay: bestDay,
          highestDay: highestDay,
          daysAssessedCount: daysWithData.length,
          totalWeekSessions: totalWeekSessions,
          isSinhala: isSinhala,
        ),
        const SizedBox(height: 16),

        // 3. DAILY LONELINESS TREND CHART CARD
        LonelinessSectionEntrance(
          delayMs: 60,
          child: WeeklyLonelinessTrendCard(
            days: weekDays,
            selectedDayIndex: _selectedDayIndex,
            isSinhala: isSinhala,
            onSelectDay: (idx) {
              setState(() {
                _selectedDate = _weekStart.add(Duration(days: idx));
              });
            },
          ),
        ),
        const SizedBox(height: 16),

        // 4. 7-DAY WEEKLY OVERVIEW CARD STRIP
        LonelinessSectionEntrance(
          delayMs: 90,
          child: WeeklyLonelinessOverviewStrip(
            days: weekDays,
            weekRangeLabel: weekRangeLabel,
            selectedDayIndex: _selectedDayIndex,
            isSinhala: isSinhala,
            onSelectDay: (idx) {
              setState(() {
                _selectedDate = _weekStart.add(Duration(days: idx));
              });
            },
          ),
        ),
        const SizedBox(height: 16),

        // 5. SELECTED DAY DEEP-DIVE CARD (3 SEPARATE TIME SLOTS + UCLA-3 + ANSWERS)
        LonelinessSectionEntrance(
          delayMs: 120,
          child: _buildSelectedDayDetailCard(
            entry: entry,
            weekDays: weekDays,
            selectedDaySummary: selectedDaySummary,
            overallRisk: overallRisk,
            overallRiskVis: overallRiskVis,
            totalWeekSessions: totalWeekSessions,
            initials: initials,
            isSinhala: isSinhala,
          ),
        ),

        // 6. SINGLE SOURCE OF TRUTH HANDOFF TO CARE PLANS (OPTION A)
        if (AppConfig.enableLonelinessInterventions) ...[
          const SizedBox(height: 18),
          LonelinessSectionEntrance(
            delayMs: 150,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: CaregiverLonelinessTheme.border,
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: CaregiverLonelinessTheme.primaryTeal
                        .withValues(alpha: 0.05),
                    blurRadius: 14,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final bool isWide = constraints.maxWidth >= 600;
                  final Widget info = Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: CaregiverLonelinessTheme.primaryTealTint,
                          borderRadius: BorderRadius.circular(13),
                          border: Border.all(
                            color: CaregiverLonelinessTheme.border,
                          ),
                        ),
                        child: const Icon(
                          LucideIcons.clipboardCheck,
                          color: CaregiverLonelinessTheme.primaryTeal,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isSinhala
                                  ? 'නිර්දේශ සහ ක්‍රියාකාරකම් අනුමත කිරීම් — සත්කාර සැලසුම් (Care Plans)'
                                  : 'Recommendations & Activity Approvals Live in Care Plans',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: CaregiverLonelinessTheme.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              isSinhala
                                  ? '${entry.name} සඳහා තනිකම අවම කිරීමේ නිර්දේශ, අනුමත කිරීම්, කාලසටහන් සහ ප්‍රතිපෝෂණ සියල්ලම Care Plans පිටුවෙන් පමණක් කළමනාකරණය කරන්න.'
                                  : 'Review personalized recommendations, approvals, scheduling, and feedback for ${entry.name} inside Care Plans.',
                              style: const TextStyle(
                                fontSize: 12.6,
                                color: CaregiverLonelinessTheme.textSecondary,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );

                  final Widget cta = FilledButton.icon(
                    onPressed: () => context.go(
                      '/dashboard/care-plans?residentId=${entry.residentId}&domain=3',
                    ),
                    icon: const Icon(LucideIcons.arrowRight, size: 15),
                    label: Text(
                      isSinhala
                          ? 'Care Plans හි විවෘත කරන්න'
                          : 'Open in Care Plans',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: CaregiverLonelinessTheme.primaryTeal,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  );

                  if (isWide) {
                    return Row(
                      children: [
                        Expanded(child: info),
                        const SizedBox(width: 16),
                        cta,
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [info, const SizedBox(height: 14), cta],
                  );
                },
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildFourWeeklyKpiRow({
    required double? weeklyAvgPct,
    required WeeklyLonelinessDaySummary? bestDay,
    required WeeklyLonelinessDaySummary? highestDay,
    required int daysAssessedCount,
    required int totalWeekSessions,
    required bool isSinhala,
  }) {
    final cards = [
      _WeeklyKpiCard(
        icon: LucideIcons.trophy,
        title: isSinhala ? 'සාමාන්‍ය තනිකම මට්ටම' : 'Average Loneliness Score',
        primaryValue: weeklyAvgPct != null ? '${weeklyAvgPct.round()}%' : '—',
        secondaryText: weeklyAvgPct != null
            ? (weeklyAvgPct <= 35
                  ? (isSinhala ? 'අවමයි' : 'Low')
                  : (weeklyAvgPct <= 65
                        ? (isSinhala ? 'මධ්‍යමයි' : 'Moderate')
                        : (isSinhala ? 'ඉහළයි' : 'High')))
            : (isSinhala ? 'දත්ත නැත' : 'No data'),
        secondaryIsChip: weeklyAvgPct != null,
        chipColor: weeklyAvgPct != null && weeklyAvgPct <= 35
            ? CaregiverLonelinessTheme.lowRiskFg
            : (weeklyAvgPct != null && weeklyAvgPct <= 65
                  ? CaregiverLonelinessTheme.moderateRiskFg
                  : CaregiverLonelinessTheme.highRiskFg),
        chipBg: weeklyAvgPct != null && weeklyAvgPct <= 35
            ? CaregiverLonelinessTheme.lowRiskBg
            : (weeklyAvgPct != null && weeklyAvgPct <= 65
                  ? CaregiverLonelinessTheme.moderateRiskBg
                  : CaregiverLonelinessTheme.highRiskBg),
      ),
      _WeeklyKpiCard(
        icon: LucideIcons.award,
        title: isSinhala ? 'හොඳම දිනය (අවම තනිකම)' : 'Best Day (Lowest)',
        primaryValue: bestDay != null ? '${bestDay.avgPercent!.round()}%' : '—',
        secondaryText: bestDay != null
            ? '(${_shortWeekday(bestDay.date, isSinhala)})'
            : (isSinhala ? 'දත්ත නැත' : 'Pending'),
      ),
      _WeeklyKpiCard(
        icon: LucideIcons.frown,
        title: isSinhala ? 'වැඩිම තනිකම දිනය' : 'Highest Risk Day',
        primaryValue: highestDay != null
            ? '${highestDay.avgPercent!.round()}%'
            : '—',
        secondaryText: highestDay != null
            ? '(${_shortWeekday(highestDay.date, isSinhala)})'
            : (isSinhala ? 'දත්ත නැත' : 'Pending'),
      ),
      _WeeklyKpiCard(
        icon: LucideIcons.clipboardCheck,
        title: isSinhala ? 'සම්පූර්ණ පරීක්ෂා' : 'Check-ins Completed',
        primaryValue: '$daysAssessedCount / 7',
        secondaryText: isSinhala
            ? 'වේල් $totalWeekSessions'
            : '$totalWeekSessions ${totalWeekSessions == 1 ? 'session' : 'sessions'}',
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final double w = constraints.maxWidth;
        final int cols = w >= 920 ? 4 : (w >= 520 ? 2 : 1);
        const double gap = 12;
        final double cardW = (w - gap * (cols - 1)) / cols;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: cards.map((c) => SizedBox(width: cardW, child: c)).toList(),
        );
      },
    );
  }

  Widget _buildSelectedDayDetailCard({
    required CaregiverResidentLonelinessEntry entry,
    required List<WeeklyLonelinessDaySummary> weekDays,
    required WeeklyLonelinessDaySummary selectedDaySummary,
    required CaregiverLonelinessRisk overallRisk,
    required LonelinessRiskVisual overallRiskVis,
    required int totalWeekSessions,
    required String initials,
    required bool isSinhala,
  }) {
    const Color deepViolet = Color(0xFF6741B8);
    const Color softLavender = Color(0xFFF5F1FF);
    const Color primaryText = Color(0xFF28243A);
    const Color secondaryText = Color(0xFF77748A);
    const Color cardBorder = Color(0xFFE9E3F5);

    final bool disableAnim =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final dateKey = selectedDaySummary.dateKey;
    final dayLabel = _formatFullDayLabel(selectedDaySummary.date, isSinhala);
    final completedTodayCount = selectedDaySummary.completedSessions;

    // Collect all week sessions when "All This Week" toggle is active
    final weekSessionRecords = <DailyLonelinessCheckInRecord>[];
    for (final d in weekDays) {
      for (final slot in LonelinessTimeSlot.values) {
        final rec = entry.recordForDateAndSlot(d.dateKey, slot);
        if (rec != null && rec.isCompleted) {
          weekSessionRecords.add(rec);
        }
      }
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: cardBorder, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: deepViolet.withValues(alpha: 0.06),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(21),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // A. PREMIUM RESIDENT INFORMATION HEADER
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFFFAF8FF), softLavender],
                ),
                border: Border(bottom: BorderSide(color: cardBorder)),
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final bool isWide = constraints.maxWidth >= 820;

                  final leftInfo = Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // Elevated ring-framed avatar
                      Container(
                        padding: const EdgeInsets.all(2.5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white,
                          border: Border.all(
                            color: deepViolet.withValues(alpha: 0.28),
                            width: 1.6,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: deepViolet.withValues(alpha: 0.10),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: CarevoraAvatar(
                          avatarUrl: entry.avatarUrl,
                          radius: 23,
                          initials: initials.isEmpty ? 'R' : initials,
                          backgroundColor: softLavender,
                          foregroundColor: deepViolet,
                        ),
                      ),
                      const SizedBox(width: 15),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 9,
                              runSpacing: 7,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text.rich(
                                  TextSpan(
                                    children: [
                                      TextSpan(
                                        text: entry.name,
                                        style: const TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.w800,
                                          color: primaryText,
                                          letterSpacing: -0.25,
                                        ),
                                      ),
                                      const TextSpan(
                                        text: '  •  ',
                                        style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w600,
                                          color: secondaryText,
                                        ),
                                      ),
                                      TextSpan(
                                        text: dayLabel,
                                        style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          color: secondaryText,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                // Animated Overall Risk Badge (always icon + text)
                                AnimatedSwitcher(
                                  duration: disableAnim
                                      ? Duration.zero
                                      : const Duration(milliseconds: 260),
                                  child: Container(
                                    key: ValueKey<String>(
                                      '${overallRisk.name}_$dateKey',
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 11,
                                      vertical: 4.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: overallRiskVis.bg,
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: overallRiskVis.border,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          overallRiskVis.icon,
                                          size: 13.5,
                                          color: overallRiskVis.fg,
                                        ),
                                        const SizedBox(width: 5.5),
                                        Flexible(
                                          child: Text(
                                            '${isSinhala ? 'අවදානම: ' : 'Risk: '}${overallRiskVis.label}',
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w800,
                                              color: overallRiskVis.fg,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                // Daily Average Badge (only when actual data exists)
                                if (selectedDaySummary.hasData)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10.5,
                                      vertical: 4.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: overallRiskVis.bg,
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: overallRiskVis.border,
                                      ),
                                    ),
                                    child: Text(
                                      isSinhala
                                          ? 'දෛනික සාමාන්‍යය: ${selectedDaySummary.avgPercent!.toStringAsFixed(1)}%'
                                          : 'Daily Avg: ${selectedDaySummary.avgPercent!.toStringAsFixed(1)}%',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: overallRiskVis.fg,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            // Animated 3-segment daily completion progress bar
                            Row(
                              children: [
                                for (int i = 0; i < 3; i++) ...[
                                  AnimatedContainer(
                                    duration: disableAnim
                                        ? Duration.zero
                                        : const Duration(milliseconds: 320),
                                    curve: Curves.easeOutCubic,
                                    width: i < completedTodayCount ? 28 : 22,
                                    height: 6.5,
                                    decoration: BoxDecoration(
                                      color: i < completedTodayCount
                                          ? deepViolet
                                          : const Color(0xFFE3DAF5),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                ],
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    isSinhala
                                        ? '$completedTodayCount / 3 දෛනික පරීක්ෂා සම්පූර්ණයි'
                                        : '$completedTodayCount / 3 Daily Check-ins Completed',
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: deepViolet,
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

                  final toggleControls = Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      // Selected Day vs All This Week segmented control
                      Container(
                        padding: const EdgeInsets.all(3.5),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: cardBorder),
                          boxShadow: [
                            BoxShadow(
                              color: deepViolet.withValues(alpha: 0.04),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _ModePillTab(
                              selected: !_showAllWeekSessions,
                              icon: LucideIcons.calendar,
                              label: _shortWeekday(
                                selectedDaySummary.date,
                                isSinhala,
                              ),
                              onTap: () =>
                                  setState(() => _showAllWeekSessions = false),
                            ),
                            _ModePillTab(
                              selected: _showAllWeekSessions,
                              icon: LucideIcons.layers,
                              label: isSinhala
                                  ? 'මුළු සතිය ($totalWeekSessions)'
                                  : 'All This Week ($totalWeekSessions)',
                              onTap: () =>
                                  setState(() => _showAllWeekSessions = true),
                            ),
                          ],
                        ),
                      ),
                      // Answers & History button with press scale + rotating chevron
                      _CardPressScale(
                        child: OutlinedButton.icon(
                          onPressed: () => setState(
                            () => _isDetailsExpanded = !_isDetailsExpanded,
                          ),
                          style: OutlinedButton.styleFrom(
                            backgroundColor: _isDetailsExpanded
                                ? deepViolet
                                : Colors.white,
                            foregroundColor: _isDetailsExpanded
                                ? Colors.white
                                : deepViolet,
                            side: BorderSide(
                              color: _isDetailsExpanded
                                  ? deepViolet
                                  : cardBorder,
                            ),
                            minimumSize: const Size(44, 40),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                          icon: AnimatedRotation(
                            turns: _isDetailsExpanded ? 0.5 : 0.0,
                            duration: disableAnim
                                ? Duration.zero
                                : const Duration(milliseconds: 240),
                            curve: Curves.easeOutCubic,
                            child: const Icon(
                              LucideIcons.chevronDown,
                              size: 15,
                            ),
                          ),
                          label: Text(
                            _isDetailsExpanded
                                ? (isSinhala ? 'විස්තර සඟවන්න' : 'Hide Details')
                                : (isSinhala
                                      ? 'පිළිතුරු සහ ඉතිහාසය'
                                      : 'Answers & History'),
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  );

                  if (isWide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(child: leftInfo),
                        const SizedBox(width: 16),
                        toggleControls,
                      ],
                    );
                  }

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      leftInfo,
                      const SizedBox(height: 14),
                      toggleControls,
                    ],
                  );
                },
              ),
            ),

            // B. CARD BODY: 3 SESSION CARDS + FORMAL UCLA-3 + EXPANDABLE GUIDANCE/HISTORY
            Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Smooth Selected Day / All This Week switcher
                  AnimatedSwitcher(
                    duration: disableAnim
                        ? Duration.zero
                        : const Duration(milliseconds: 280),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    child: !_showAllWeekSessions
                        ? KeyedSubtree(
                            key: ValueKey<String>('day_slots_$dateKey'),
                            child: LayoutBuilder(
                              builder: (context, constraints) {
                                final bool isThreeCol =
                                    constraints.maxWidth >= 780;
                                final slotCards = List.generate(
                                  LonelinessTimeSlot.values.length,
                                  (index) {
                                    final slot =
                                        LonelinessTimeSlot.values[index];
                                    final rec = entry.recordForDateAndSlot(
                                      dateKey,
                                      slot,
                                    );
                                    return LonelinessSectionEntrance(
                                      delayMs: index * 70,
                                      child: DailyCheckInSessionCard(
                                        slot: slot,
                                        record: rec,
                                        isSinhala: isSinhala,
                                        residentName: entry.name,
                                        dateLabel: dateKey,
                                      ),
                                    );
                                  },
                                );

                                if (isThreeCol) {
                                  return IntrinsicHeight(
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Expanded(child: slotCards[0]),
                                        const SizedBox(width: 14),
                                        Expanded(child: slotCards[1]),
                                        const SizedBox(width: 14),
                                        Expanded(child: slotCards[2]),
                                      ],
                                    ),
                                  );
                                }

                                return Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    slotCards[0],
                                    const SizedBox(height: 12),
                                    slotCards[1],
                                    const SizedBox(height: 12),
                                    slotCards[2],
                                  ],
                                );
                              },
                            ),
                          )
                        : KeyedSubtree(
                            key: ValueKey<String>(
                              'week_slots_${weekSessionRecords.length}',
                            ),
                            child: weekSessionRecords.isEmpty
                                ? Container(
                                    padding: const EdgeInsets.all(22),
                                    decoration: BoxDecoration(
                                      color: softLavender.withValues(
                                        alpha: 0.5,
                                      ),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(color: cardBorder),
                                    ),
                                    child: Text(
                                      isSinhala
                                          ? 'මෙම සතියේ සම්පූර්ණ කළ දෛනික පරීක්ෂා තවම නොමැත.'
                                          : 'No completed daily check-ins recorded in this week yet.',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        color: secondaryText,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  )
                                : LayoutBuilder(
                                    builder: (context, constraints) {
                                      final int cols =
                                          constraints.maxWidth >= 820
                                          ? 3
                                          : (constraints.maxWidth >= 540
                                                ? 2
                                                : 1);
                                      const double gap = 14;
                                      final double cardW =
                                          (constraints.maxWidth -
                                              gap * (cols - 1)) /
                                          cols;
                                      return Wrap(
                                        spacing: gap,
                                        runSpacing: gap,
                                        children: weekSessionRecords.map((rec) {
                                          return SizedBox(
                                            width: cardW,
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                        left: 4,
                                                        bottom: 5,
                                                      ),
                                                  child: Text(
                                                    rec.checkInDate,
                                                    style: const TextStyle(
                                                      fontSize: 11.5,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: deepViolet,
                                                    ),
                                                  ),
                                                ),
                                                DailyCheckInSessionCard(
                                                  slot: rec.timeSlot,
                                                  record: rec,
                                                  isSinhala: isSinhala,
                                                  residentName: entry.name,
                                                  dateLabel: rec.checkInDate,
                                                ),
                                              ],
                                            ),
                                          );
                                        }).toList(),
                                      );
                                    },
                                  ),
                          ),
                  ),

                  const SizedBox(height: 18),

                  // C. FORMAL UCLA-3 ASSESSMENT CARD (SEPARATED)
                  UclaAssessmentCard(
                    summary: entry.summary,
                    latestSocialScore: entry.latestSocialScore,
                    isSinhala: isSinhala,
                  ),

                  // D. SMOOTH EXPANDABLE CAREGIVER ACTION GUIDANCE + ANSWERS & HISTORY
                  AnimatedSize(
                    duration: disableAnim
                        ? Duration.zero
                        : const Duration(milliseconds: 280),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.topCenter,
                    child: _isDetailsExpanded
                        ? Padding(
                            padding: const EdgeInsets.only(top: 18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Divider(height: 1, color: cardBorder),
                                const SizedBox(height: 18),
                                CaregiverActionGuidanceCard(
                                  overallRisk: overallRisk,
                                  isSinhala: isSinhala,
                                  onOpenEmotionalView: () =>
                                      context.go('/dashboard/emotional'),
                                ),
                                const SizedBox(height: 16),
                                LonelinessHistorySection(
                                  entry: entry,
                                  dateKey: dateKey,
                                  isSinhala: isSinhala,
                                ),
                              ],
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadingCard({required bool isSinhala}) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      decoration: BoxDecoration(
        color: CaregiverLonelinessTheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: CaregiverLonelinessTheme.border),
      ),
      child: Column(
        children: [
          const CircularProgressIndicator(
            color: CaregiverLonelinessTheme.primaryTeal,
          ),
          const SizedBox(height: 14),
          Text(
            isSinhala
                ? 'නේවාසිකයින්ගේ තනිකම පරීක්ෂා දත්ත පූරණය වෙමින් පවතී...'
                : 'Loading resident loneliness trends and daily check-ins...',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: CaregiverLonelinessTheme.textBody,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorCard({required bool isSinhala}) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: CaregiverLonelinessTheme.highRiskBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: CaregiverLonelinessTheme.highRiskBorder),
      ),
      child: Column(
        children: [
          const Icon(
            LucideIcons.triangleAlert,
            size: 32,
            color: CaregiverLonelinessTheme.highRiskFg,
          ),
          const SizedBox(height: 10),
          Text(
            isSinhala
                ? 'දත්ත ලබාගැනීමේ දෝෂයකි'
                : 'Unable to load loneliness dashboard data',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: CaregiverLonelinessTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _errorMessage ?? '',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              color: CaregiverLonelinessTheme.textBody,
            ),
          ),
          const SizedBox(height: 14),
          ElevatedButton.icon(
            onPressed: _loadDashboardData,
            style: ElevatedButton.styleFrom(
              backgroundColor: CaregiverLonelinessTheme.primaryTeal,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            icon: const Icon(LucideIcons.refreshCw, size: 15),
            label: Text(isSinhala ? 'නැවත උත්සාහ කරන්න' : 'Try Again'),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyCard({required bool isSinhala}) {
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: CaregiverLonelinessTheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: CaregiverLonelinessTheme.border),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: CaregiverLonelinessTheme.primaryTealTint,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Icon(
              LucideIcons.heartHandshake,
              size: 32,
              color: CaregiverLonelinessTheme.primaryTeal,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            isSinhala
                ? 'ගැළපෙන නේවාසික වාර්තා හමු නොවීය'
                : 'No Matching Resident Records Found',
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: CaregiverLonelinessTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            isSinhala
                ? 'වැඩිහිටියන් දෛනික තනිකම පරීක්ෂාව හෝ UCLA-3 ඇගයීම සම්පූර්ණ කළ වහාම ඒවා මෙහි ස්වයංක්‍රීයව පෙන්වනු ඇත.'
                : 'As soon as residents complete their Morning, Afternoon, or Night loneliness check-ins or Formal UCLA-3 assessment, their scores and trends will appear here.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13.5,
              color: CaregiverLonelinessTheme.textBody,
            ),
          ),
        ],
      ),
    );
  }
}

class _WeeklyKpiCard extends StatelessWidget {
  const _WeeklyKpiCard({
    required this.icon,
    required this.title,
    required this.primaryValue,
    required this.secondaryText,
    this.secondaryIsChip = false,
    this.chipColor,
    this.chipBg,
  });

  final IconData icon;
  final String title;
  final String primaryValue;
  final String secondaryText;
  final bool secondaryIsChip;
  final Color? chipColor;
  final Color? chipBg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: CaregiverLonelinessTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: CaregiverLonelinessTheme.primaryTealBorder,
          width: 1.1,
        ),
        boxShadow: [
          BoxShadow(
            color: CaregiverLonelinessTheme.primaryTeal.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: CaregiverLonelinessTheme.primaryTealTint,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              icon,
              size: 18,
              color: CaregiverLonelinessTheme.primaryTeal,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: CaregiverLonelinessTheme.textSecondary,
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Text(
                      primaryValue,
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: CaregiverLonelinessTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(width: 7),
                    if (secondaryIsChip)
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2.5,
                          ),
                          decoration: BoxDecoration(
                            color:
                                chipBg ??
                                CaregiverLonelinessTheme.primaryTealTint,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            secondaryText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color:
                                  chipColor ??
                                  CaregiverLonelinessTheme.primaryTeal,
                            ),
                          ),
                        ),
                      )
                    else
                      Flexible(
                        child: Text(
                          secondaryText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: CaregiverLonelinessTheme.textSecondary,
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
}

class _ModePillTab extends StatelessWidget {
  const _ModePillTab({
    required this.selected,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final bool selected;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bool disableAnim =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return _CardPressScale(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: AnimatedContainer(
          duration: disableAnim
              ? Duration.zero
              : const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFF6741B8) : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 13.5,
                color: selected ? Colors.white : const Color(0xFF28243A),
              ),
              const SizedBox(width: 5.5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : const Color(0xFF28243A),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CardPressScale extends StatefulWidget {
  const _CardPressScale({required this.child});

  final Widget child;

  @override
  State<_CardPressScale> createState() => _CardPressScaleState();
}

class _CardPressScaleState extends State<_CardPressScale> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final bool disableAnim =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return Listener(
      onPointerDown: (_) => setState(() => _pressed = true),
      onPointerUp: (_) => setState(() => _pressed = false),
      onPointerCancel: (_) => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: (!disableAnim && _pressed) ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

class _ResidentStub {
  const _ResidentStub({
    required this.residentId,
    required this.name,
    this.roomNumber,
    this.age,
    this.avatarUrl,
    this.elderHomeName,
    this.latestSocialScore,
  });

  final int residentId;
  final String name;
  final String? roomNumber;
  final int? age;
  final String? avatarUrl;
  final String? elderHomeName;
  final double? latestSocialScore;
}
