import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/localization/app_language.dart';
import '../../../../core/localization/sinhala_name_transliterator.dart';
import '../../../../core/responsive/responsive_builder.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../shared/widgets/carevora_avatar.dart';
import '../../../auth/application/auth_controller.dart';
import '../../../doctor/application/doctor_providers.dart';
import '../../../doctor/domain/models.dart';
import '../../application/dose_schedule_service.dart';
import '../widgets/dose_detail_sheet.dart';
import '../widgets/dose_status_chip.dart';

class LiveMedicineBoardPage extends ConsumerStatefulWidget {
  const LiveMedicineBoardPage({super.key});

  @override
  ConsumerState<LiveMedicineBoardPage> createState() =>
      _LiveMedicineBoardPageState();
}

class _LiveMedicineBoardPageState extends ConsumerState<LiveMedicineBoardPage> {
  Timer? _refreshTimer;
  DateTime _now = DateTime.now();
  String _searchQuery = '';
  String _filterMode = 'ALL'; // ALL | PENDING | OVERDUE
  DoseSlot _selectedMobileSlot = DoseSlot.morning;

  @override
  void initState() {
    super.initState();
    _refreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
    _selectedMobileSlot = _currentActiveSlot();
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncBoard());
  }

  DoseSlot _currentActiveSlot() {
    final hour = DateTime.now().hour;
    if (hour >= 6 && hour < 12) return DoseSlot.morning;
    if (hour >= 12 && hour < 16) return DoseSlot.afternoon;
    if (hour >= 16 && hour < 20) return DoseSlot.evening;
    return DoseSlot.night;
  }

  Future<void> _syncBoard({bool force = false}) async {
    final token = ref.read(authProvider).state.token;
    await ref
        .read(mockDataRepositoryProvider)
        .syncFromBackend(token: token, force: force);
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  String _displayResidentName(Resident r, bool isSi) {
    final clean = r.name.trim();
    if (clean.isEmpty || clean == '-') {
      return isSi ? 'නේවාසිකයා #${r.id}' : 'Resident #${r.id}';
    }
    return isSi ? SinhalaNameTransliterator.toSinhala(clean) : clean;
  }

  String _slotTitle(DoseSlot slot, bool isSi) {
    return switch (slot) {
      DoseSlot.morning => isSi ? 'උදෑසන' : 'Morning',
      DoseSlot.afternoon => isSi ? 'දහවල්' : 'Afternoon',
      DoseSlot.evening => isSi ? 'සවස' : 'Evening',
      DoseSlot.night => isSi ? 'රාත්‍රී' : 'Night',
    };
  }

  IconData _slotIcon(DoseSlot slot) {
    return switch (slot) {
      DoseSlot.morning => LucideIcons.sunrise,
      DoseSlot.afternoon => LucideIcons.sun,
      DoseSlot.evening => LucideIcons.sunset,
      DoseSlot.night => LucideIcons.moon,
    };
  }

  Color _slotAccent(DoseSlot slot) {
    return switch (slot) {
      DoseSlot.morning => AppColors.primary,
      DoseSlot.afternoon => AppColors.primary,
      DoseSlot.evening => AppColors.primary,
      DoseSlot.night => AppColors.primaryDeep,
    };
  }

  String _formatHour(int h, int m) {
    final period = h >= 12 ? 'PM' : 'AM';
    final h12 = h % 12 == 0 ? 12 : h % 12;
    return '$h12:${m.toString().padLeft(2, '0')} $period';
  }

  void _openDoseDetailSheet(
    Resident resident,
    DoseSlot slot,
    List<DoseEvent> events,
  ) {
    final prescriptions = ref.read(prescriptionsProvider);
    final slotWindows = ref.read(slotWindowsProvider);
    final window = slotWindows.firstWhere((w) => w.slot == slot);
    final authState = ref.read(authProvider).state;
    final isReadOnly = authState.isDoctor;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => DoseDetailSheet(
        resident: resident,
        slot: slot,
        window: window,
        events: events,
        prescriptions: prescriptions,
        currentUser: authState.userName ?? 'Caregiver',
        isReadOnly: isReadOnly,
        onMarkStatus: (event, newStatus, note) async {
          await ref
              .read(mockDataRepositoryProvider)
              .markDoseStatusInDb(
                doseEventId: event.id,
                status: newStatus,
                givenBy: authState.userName ?? 'Caregiver',
                note: note,
                token: authState.token,
              );
          if (mounted) setState(() {});
        },
        onMarkAllGiven: () async {
          await ref
              .read(mockDataRepositoryProvider)
              .markAllResidentDosesForSlotInDb(
                residentId: resident.id,
                slot: slot,
                date: DateTime.now(),
                givenBy: authState.userName ?? 'Caregiver',
                token: authState.token,
              );
          if (mounted) setState(() {});
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider).state;
    final isSi = ref.watch(languageProvider).isSinhala;
    final repo = ref.watch(mockDataRepositoryProvider);
    final residents = repo.residents;
    final doseEvents = repo.doseEvents;
    final prescriptions = repo.prescriptions;
    final slotWindows = repo.slotWindows;

    final today = DateTime(_now.year, _now.month, _now.day);
    final todayEvents = doseEvents.where((e) {
      final ed = DateTime(e.date.year, e.date.month, e.date.day);
      return ed.isAtSameMomentAs(today);
    }).toList();

    final totalGivenCount = todayEvents
        .where((e) => e.status == DoseStatus.given)
        .length;
    final totalEventsCount = todayEvents.length;
    final pendingCount = todayEvents
        .where((e) => e.status == DoseStatus.pending)
        .length;
    final activeRxCount = prescriptions
        .where((p) => p.status == PrescriptionStatus.active)
        .length;

    int overdueCount = 0;
    for (final e in todayEvents) {
      final window = slotWindows.firstWhere((w) => w.slot == e.slot);
      final st = DoseScheduleService.calculateRealtimeSlotStatus(
        event: e,
        window: window,
        now: _now,
        graceMinutes: repo.overdueGraceMinutes,
      );
      if (st == 'overdue') overdueCount++;
    }

    return Stack(
      children: [
        // Background layer: soft healing aura washes & pulsing wellness rings
        const Positioned.fill(
          child: IgnorePointer(
            child: _MedicineBoardAmbientBackdrop(isForeground: false),
          ),
        ),
        SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 22, 24, 36),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1240),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 1. Aurora Header Banner (Resident Directory unified theme)
                  _buildAuroraHeader(auth, repo.isLoading, isSi),
                  const SizedBox(height: 18),

                  // 2. 3-Card Live KPI Summary Strip
                  _buildKpiStrip(
                    given: totalGivenCount,
                    total: totalEventsCount,
                    pending: pendingCount,
                    overdue: overdueCount,
                    activeRx: activeRxCount,
                    isSi: isSi,
                  ),
                  const SizedBox(height: 18),

                  // 3. Search & Quick Filter Card
                  _buildSearchFilterBar(
                    totalEventsCount,
                    pendingCount,
                    overdueCount,
                    isSi,
                  ),
                  const SizedBox(height: 20),

                  if (repo.isLoading && residents.isEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 64),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        children: [
                          const CircularProgressIndicator(
                            color: Color(0xFF4F46E5),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            isSi
                                ? 'අද දින බෙහෙත් කාලසටහන ලබාගනිමින්...'
                                : 'Syncing today\'s live medication board...',
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    )
                  else if (todayEvents.isEmpty)
                    _buildEmptyBoardCard(isSi)
                  else
                    ResponsiveBuilder(
                      mobile: (_) => _buildMobileSlotBoard(
                        residents,
                        todayEvents,
                        prescriptions,
                        slotWindows,
                        repo.overdueGraceMinutes,
                        auth,
                        isSi,
                      ),
                      tablet: (_) => _buildTabletBoard(
                        residents,
                        todayEvents,
                        prescriptions,
                        slotWindows,
                        repo.overdueGraceMinutes,
                        auth,
                        isSi,
                      ),
                      desktop: (_) => _buildDesktopBoard(
                        residents,
                        todayEvents,
                        prescriptions,
                        slotWindows,
                        repo.overdueGraceMinutes,
                        auth,
                        isSi,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAuroraHeader(AuthState auth, bool isLoading, bool isSi) {
    final homeName = (auth.elderHomeName ?? '').trim().isNotEmpty
        ? auth.elderHomeName!.trim()
        : 'Serenity Elder Home';
    final clockStr =
        '${_now.hour.toString().padLeft(2, '0')}:${_now.minute.toString().padLeft(2, '0')}';

    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 185),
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
          children: [
            Positioned.fill(
              child: Align(
                alignment: Alignment.centerRight,
                child: FractionallySizedBox(
                  widthFactor: 0.72,
                  heightFactor: 1.0,
                  child: Image.asset(
                    'assets/images/live_medicine_board_hero.jpg',
                    fit: BoxFit.cover,
                    alignment: const Alignment(0.75, -0.15),
                    filterQuality: FilterQuality.high,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    stops: const [0.0, 0.28, 0.40, 0.52, 1.0],
                    colors: [
                      const Color(0xFFF3EEFF),
                      const Color(0xFFFAF8FF),
                      Colors.white.withValues(alpha: 0.72),
                      Colors.transparent,
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 660),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.lavenderBg.withValues(alpha: 0.92),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFE4DCF9)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                LucideIcons.pill,
                                size: 13,
                                color: AppColors.primary,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                isSi
                                    ? 'සජීවී බෙහෙත් පුවරුව • $homeName'
                                    : 'LIVE MEDICINE BOARD • $homeName',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.88),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                LucideIcons.clock,
                                size: 12,
                                color: AppColors.primary,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                '${_now.day}/${_now.month}/${_now.year} • $clockStr',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.navy,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: AppColors.lavenderBg,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFE4DCF9)),
                          ),
                          child: const Icon(
                            LucideIcons.clipboardCheck,
                            color: AppColors.primary,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            isSi
                                ? 'දිනපතා බෙහෙත් පුවරුව'
                                : 'Live Medicine Board',
                            style: const TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w800,
                              color: AppColors.navy,
                              letterSpacing: -0.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      isSi
                          ? 'උදෑසන, දහවල්, සවස සහ රාත්‍රී බෙහෙත් ලබා දීම් සජීවීව සලකුණු කර දත්ත ගබඩාවේ සුරකින්න.'
                          : 'Track Morning, Afternoon, Evening, and Night doses in real time — every update is saved to the database.',
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: AppColors.body,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        ElevatedButton.icon(
                          onPressed: () => context.go('/dashboard/doctor'),
                          icon: const Icon(LucideIcons.filePlus2, size: 15),
                          label: Text(
                            isSi ? 'බෙහෙත් එක් කරන්න' : 'Add Prescription',
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            textStyle: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: () =>
                              context.go('/dashboard/medicine/history'),
                          icon: const Icon(LucideIcons.history, size: 15),
                          label: Text(isSi ? 'ඉතිහාසය' : 'History'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.navy,
                            backgroundColor: Colors.white.withValues(
                              alpha: 0.92,
                            ),
                            side: const BorderSide(color: Color(0xFFDCD3F8)),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            textStyle: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: isLoading
                              ? null
                              : () => _syncBoard(force: true),
                          icon: isLoading
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppColors.primary,
                                  ),
                                )
                              : const Icon(Icons.refresh_rounded, size: 16),
                          label: Text(isSi ? 'නැවුම්' : 'Refresh'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.primary,
                            backgroundColor: AppColors.lavenderBg.withValues(
                              alpha: 0.92,
                            ),
                            side: const BorderSide(color: Color(0xFFE4DCF9)),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            textStyle: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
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
    );
  }

  Widget _buildKpiStrip({
    required int given,
    required int total,
    required int pending,
    required int overdue,
    required int activeRx,
    required bool isSi,
  }) {
    final pct = total > 0 ? ((given / total) * 100).round() : 100;
    final progressValue = total > 0 ? (given / total).clamp(0.0, 1.0) : 1.0;

    final c1 = _buildKpiCard(
      title: isSi ? 'අද ලබා දුන් මාත්‍රා' : 'Today\'s Progress',
      value: '$given / $total',
      subtitle: isSi ? '$pct% සම්පූර්ණයි' : '$pct% completed today',
      icon: LucideIcons.checkCircle2,
      accent: const Color(0xFF059669),
      progress: progressValue,
    );
    final c2 = _buildKpiCard(
      title: isSi ? 'ඉතිරි / ප්‍රමාද වූ' : 'Pending & Overdue',
      value: '$pending',
      subtitle: overdue > 0
          ? (isSi
                ? 'ප්‍රමාද වූ මාත්‍රා $overdue ක් ඇත!'
                : '$overdue overdue right now')
          : (isSi ? 'ප්‍රමාද වීම් කිසිවක් නැත' : 'No overdue doses'),
      icon: overdue > 0 ? LucideIcons.alertTriangle : LucideIcons.clock,
      accent: overdue > 0
          ? const Color(0xFFDC2626)
          : (pending > 0 ? const Color(0xFFD97706) : AppColors.primary),
    );
    final c3 = _buildKpiCard(
      title: isSi ? 'සක්‍රීය බෙහෙත් වට්ටෝරු' : 'Active Prescriptions',
      value: '$activeRx',
      subtitle: isSi ? 'දත්ත ගබඩාවෙන් සජීවීව' : 'Synced live from database',
      icon: LucideIcons.pill,
      accent: AppColors.primary,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 720) {
          return Column(
            children: [
              c1,
              const SizedBox(height: 12),
              c2,
              const SizedBox(height: 12),
              c3,
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: c1),
            const SizedBox(width: 14),
            Expanded(child: c2),
            const SizedBox(width: 14),
            Expanded(child: c3),
          ],
        );
      },
    );
  }

  Widget _buildKpiCard({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color accent,
    double? progress,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFDCD3F8), width: 1.1),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.04),
            blurRadius: 14,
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
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: accent.withValues(alpha: 0.22)),
                ),
                child: Icon(icon, size: 21, color: accent),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.body,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      value,
                      style: TextStyle(
                        fontSize: 25,
                        fontWeight: FontWeight.w800,
                        color: accent == AppColors.primary
                            ? AppColors.navy
                            : accent,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.muted,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (progress != null) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: progress),
                duration: const Duration(milliseconds: 500),
                curve: Curves.easeOutCubic,
                builder: (context, val, _) {
                  return LinearProgressIndicator(
                    value: val,
                    minHeight: 5,
                    backgroundColor: const Color(0xFFEDE9FE),
                    valueColor: AlwaysStoppedAnimation<Color>(accent),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSearchFilterBar(int total, int pending, int overdue, bool isSi) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFDCD3F8), width: 1.1),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.03),
            blurRadius: 12,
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
          SizedBox(
            width: 340,
            child: TextField(
              onChanged: (v) => setState(() => _searchQuery = v),
              decoration: InputDecoration(
                hintText: isSi
                    ? 'නේවාසිකයාගේ නම හෝ කාමර අංකය...'
                    : 'Search by resident name or room number...',
                prefixIcon: const Icon(
                  LucideIcons.search,
                  size: 16,
                  color: AppColors.primary,
                ),
                isDense: true,
                filled: true,
                fillColor: AppColors.lavenderBg.withValues(alpha: 0.65),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFE4DCF9)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFE4DCF9)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(
                    color: AppColors.primary,
                    width: 1.4,
                  ),
                ),
              ),
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildFilterChip(
                'ALL',
                isSi ? 'සියල්ල ($total)' : 'All Doses ($total)',
                AppColors.primary,
              ),
              _buildFilterChip(
                'PENDING',
                isSi ? 'ඉතිරි ($pending)' : 'Pending Only ($pending)',
                const Color(0xFFD97706),
              ),
              _buildFilterChip(
                'OVERDUE',
                isSi ? 'ප්‍රමාද ($overdue)' : 'Overdue ($overdue)',
                const Color(0xFFDC2626),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String key, String label, Color color) {
    final active = _filterMode == key;
    return InkWell(
      onTap: () => setState(() => _filterMode = key),
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: active ? color : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: active ? color : const Color(0xFFDCD3F8)),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: active ? Colors.white : AppColors.navy,
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyBoardCard(bool isSi) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 52, horizontal: 24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: const BoxDecoration(
              color: Color(0xFFF5F3FF),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              LucideIcons.pill,
              size: 30,
              color: Color(0xFF4F46E5),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            isSi
                ? 'අද දිනට කාලසටහන් කළ බෙහෙත් නොමැත'
                : 'No Medicines Scheduled for Today Yet',
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            isSi
                ? 'Doctor Prescribing පිටුවෙන් බෙහෙත් වට්ටෝරුවක් ඇතුළත් කළ විගස එය මෙහි ස්වයංක්‍රීයව දිස්වේ.'
                : 'Add a prescription from the Doctor Prescribing page and today\'s Morning, Afternoon, Evening, and Night doses will appear here automatically.',
            style: const TextStyle(fontSize: 13, color: AppColors.muted),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 18),
          ElevatedButton.icon(
            onPressed: () => context.go('/dashboard/doctor'),
            icon: const Icon(LucideIcons.filePlus2, size: 16),
            label: Text(
              isSi
                  ? 'බෙහෙත් වට්ටෝරුවක් එක් කරන්න'
                  : 'Record First Prescription',
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF4F46E5),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDesktopBoard(
    List<Resident> residents,
    List<DoseEvent> todayEvents,
    List<Prescription> prescriptions,
    List<SlotWindow> windows,
    int grace,
    AuthState auth,
    bool isSi,
  ) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: DoseSlot.values.map((slot) {
          return Expanded(
            child: Padding(
              padding: EdgeInsets.only(right: slot == DoseSlot.night ? 0 : 14),
              child: _buildSlotColumn(
                slot,
                residents,
                todayEvents,
                prescriptions,
                windows.firstWhere((w) => w.slot == slot),
                grace,
                auth,
                isSi,
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildTabletBoard(
    List<Resident> residents,
    List<DoseEvent> todayEvents,
    List<Prescription> prescriptions,
    List<SlotWindow> windows,
    int grace,
    AuthState auth,
    bool isSi,
  ) {
    return Column(
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _buildSlotColumn(
                  DoseSlot.morning,
                  residents,
                  todayEvents,
                  prescriptions,
                  windows.firstWhere((w) => w.slot == DoseSlot.morning),
                  grace,
                  auth,
                  isSi,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: _buildSlotColumn(
                  DoseSlot.afternoon,
                  residents,
                  todayEvents,
                  prescriptions,
                  windows.firstWhere((w) => w.slot == DoseSlot.afternoon),
                  grace,
                  auth,
                  isSi,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _buildSlotColumn(
                  DoseSlot.evening,
                  residents,
                  todayEvents,
                  prescriptions,
                  windows.firstWhere((w) => w.slot == DoseSlot.evening),
                  grace,
                  auth,
                  isSi,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: _buildSlotColumn(
                  DoseSlot.night,
                  residents,
                  todayEvents,
                  prescriptions,
                  windows.firstWhere((w) => w.slot == DoseSlot.night),
                  grace,
                  auth,
                  isSi,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMobileSlotBoard(
    List<Resident> residents,
    List<DoseEvent> todayEvents,
    List<Prescription> prescriptions,
    List<SlotWindow> windows,
    int grace,
    AuthState auth,
    bool isSi,
  ) {
    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: DoseSlot.values.map((slot) {
              final sel = _selectedMobileSlot == slot;
              final accent = _slotAccent(slot);
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  selected: sel,
                  showCheckmark: false,
                  avatar: Icon(
                    _slotIcon(slot),
                    size: 15,
                    color: sel ? Colors.white : accent,
                  ),
                  label: Text(
                    _slotTitle(slot, isSi),
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: sel ? Colors.white : AppColors.navy,
                    ),
                  ),
                  selectedColor: accent,
                  onSelected: (_) => setState(() => _selectedMobileSlot = slot),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 14),
        _buildSlotColumn(
          _selectedMobileSlot,
          residents,
          todayEvents,
          prescriptions,
          windows.firstWhere((w) => w.slot == _selectedMobileSlot),
          grace,
          auth,
          isSi,
        ),
      ],
    );
  }

  Widget _buildSlotColumn(
    DoseSlot slot,
    List<Resident> residents,
    List<DoseEvent> todayEvents,
    List<Prescription> prescriptions,
    SlotWindow window,
    int grace,
    AuthState auth,
    bool isSi,
  ) {
    final slotEvents = todayEvents.where((e) => e.slot == slot).toList();
    final isNowSlot = _currentActiveSlot() == slot;
    final accent = _slotAccent(slot);

    final Map<String, List<DoseEvent>> grouped = {};
    for (final e in slotEvents) {
      grouped.putIfAbsent(e.residentId, () => []).add(e);
    }

    final cards = <Widget>[];
    final q = _searchQuery.trim().toLowerCase();

    for (final entry in grouped.entries) {
      final res =
          residents.where((r) => r.id == entry.key).firstOrNull ??
          Resident(
            id: entry.key,
            name: 'Resident #${entry.key}',
            roomNo: '-',
            age: 75,
            gender: 'Senior',
            allergies: const [],
          );

      if (q.isNotEmpty) {
        final siName = SinhalaNameTransliterator.toSinhala(res.name)
            .toLowerCase();
        if (!res.name.toLowerCase().contains(q) &&
            !siName.contains(q) &&
            !res.roomNo.toLowerCase().contains(q)) {
          continue;
        }
      }

      final rEvents = entry.value;
      String worstStatus = 'given';
      String? lateLabel;
      int priority = 0;

      for (final e in rEvents) {
        final st = DoseScheduleService.calculateRealtimeSlotStatus(
          event: e,
          window: window,
          now: _now,
          graceMinutes: grace,
        );
        int p = 0;
        if (st == 'overdue') {
          p = 4;
          final startDt = DateTime(
            _now.year,
            _now.month,
            _now.day,
            window.startHour,
            window.startMinute,
          );
          final mins = _now.difference(startDt).inMinutes;
          if (mins > 0) {
            lateLabel = mins >= 60
                ? '${mins ~/ 60}h ${mins % 60}m late'
                : '${mins}m late';
          }
        } else if (st == 'pending') {
          p = 3;
        } else if (st == 'upcoming') {
          p = 2;
        } else if (st == 'refused' || st == 'held') {
          p = 1;
        }
        if (p > priority) {
          priority = p;
          worstStatus = st;
        }
      }

      if (_filterMode == 'PENDING' && worstStatus == 'given') continue;
      if (_filterMode == 'OVERDUE' && worstStatus != 'overdue') continue;

      final givenCount = rEvents
          .where((e) => e.status == DoseStatus.given)
          .length;
      final hasPending = rEvents.any((e) => e.status == DoseStatus.pending);
      final medNames = rEvents.map((e) {
        final rx = prescriptions
            .where((p) => p.id == e.prescriptionId)
            .firstOrNull;
        return rx != null
            ? '${rx.medicineName} ${rx.strength}'.trim()
            : 'Medicine';
      }).toList();

      final cardIndex = cards.length;
      final glowColor = worstStatus == 'given'
          ? const Color(0xFF10B981)
          : (worstStatus == 'overdue' ? const Color(0xFFEF4444) : accent);

      cards.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: _FloatingMedicineCardWrapper(
            key: ValueKey('med_card_${slot.name}_${res.id}'),
            index: cardIndex + slot.index * 3,
            amplitude: 3.6,
            hoverLift: -4.5,
            glowColor: glowColor,
            borderRadius: 14,
            child: _buildModernDoseCard(
              resident: res,
              slot: slot,
              rEvents: rEvents,
              medNames: medNames,
              givenCount: givenCount,
              status: worstStatus,
              lateLabel: lateLabel,
              hasPending: hasPending,
              auth: auth,
              isSi: isSi,
            ),
          ),
        ),
      );
    }

    return _FloatingMedicineCardWrapper(
      key: ValueKey('med_slot_col_${slot.name}'),
      index: slot.index,
      amplitude: 2.6,
      hoverLift: -3.0,
      glowColor: isNowSlot ? const Color(0xFF4F46E5) : accent,
      borderRadius: 18,
      child: Container(
        constraints: const BoxConstraints(minHeight: 248),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.96),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isNowSlot ? AppColors.primary : const Color(0xFFDCD3F8),
            width: isNowSlot ? 1.8 : 1.1,
          ),
          boxShadow: [
            BoxShadow(
              color: (isNowSlot ? AppColors.primary : AppColors.navy)
                  .withValues(alpha: isNowSlot ? 0.08 : 0.03),
              blurRadius: 14,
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
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(_slotIcon(slot), size: 17, color: accent),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            _slotTitle(slot, isSi),
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14.5,
                              color: AppColors.navy,
                            ),
                          ),
                          if (isNowSlot) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFF4F46E5),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                isSi ? 'දැන්' : 'NOW',
                                style: const TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      Text(
                        '${_formatHour(window.startHour, window.startMinute)} – ${_formatHour(window.endHour, window.endMinute)}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.muted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${cards.length}',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                      color: accent,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 12),
            if (cards.isEmpty)
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 40),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: AppColors.lavenderBg,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          _slotIcon(slot),
                          size: 18,
                          color: AppColors.primary.withValues(alpha: 0.7),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        isSi
                            ? 'මෙම වේලාවට බෙහෙත් නැත'
                            : 'No doses in this slot',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              Column(children: cards),
          ],
        ),
      ),
    );
  }

  Widget _buildModernDoseCard({
    required Resident resident,
    required DoseSlot slot,
    required List<DoseEvent> rEvents,
    required List<String> medNames,
    required int givenCount,
    required String status,
    required String? lateLabel,
    required bool hasPending,
    required AuthState auth,
    required bool isSi,
  }) {
    final isGiven = status == 'given';
    final isOverdue = status == 'overdue';
    final bg = Colors.white.withValues(alpha: 0.96);
    final border = isGiven
        ? const Color(0xFFA7F3D0)
        : (isOverdue ? const Color(0xFFFECACA) : const Color(0xFFE4DCF9));
    final dName = _displayResidentName(resident, isSi);

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: () => _openDoseDetailSheet(resident, slot, rEvents),
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: border,
              width: isGiven || isOverdue ? 1.4 : 1.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CarevoraAvatar(
                    avatarUrl: resident.avatarUrl,
                    radius: 18,
                    initials: dName
                        .split(' ')
                        .where((p) => p.isNotEmpty)
                        .take(2)
                        .map((p) => p[0])
                        .join()
                        .toUpperCase(),
                    backgroundColor: isGiven
                        ? const Color(0xFFECFDF5)
                        : AppColors.lavenderBg,
                    foregroundColor: isGiven
                        ? const Color(0xFF059669)
                        : AppColors.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          dName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: AppColors.navy,
                          ),
                        ),
                        Text(
                          isSi
                              ? 'කාමරය ${resident.roomNo} • බෙහෙත් ${rEvents.length}'
                              : 'Room ${resident.roomNo} • ${rEvents.length} med(s)',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppColors.muted,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: medNames.take(3).map((m) {
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.lavenderBg.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFE4DCF9)),
                    ),
                    child: Text(
                      m,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.navy,
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 11),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  DoseStatusChip(status: status, lateLabel: lateLabel),
                  if (hasPending && !auth.isDoctor)
                    InkWell(
                      onTap: () async {
                        await ref
                            .read(mockDataRepositoryProvider)
                            .markAllResidentDosesForSlotInDb(
                              residentId: resident.id,
                              slot: slot,
                              date: DateTime.now(),
                              givenBy: auth.userName ?? 'Caregiver',
                              token: auth.token,
                            );
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              backgroundColor: const Color(0xFF059669),
                              duration: const Duration(seconds: 2),
                              content: Text(
                                isSi
                                    ? '$dName හට බෙහෙත් ලබා දුන් ලෙස සුරැකුවා ✓'
                                    : 'Marked given for $dName ✓',
                              ),
                            ),
                          );
                        }
                      },
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF059669),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          isSi ? 'දුන්නා ✓' : 'Give ✓',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    )
                  else
                    Text(
                      '$givenCount/${rEvents.length}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.muted,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Calm, professional staggered entrance + desktop hover-elevation wrapper.
/// Respects reduced-motion accessibility preferences without constant bobbing.
class _FloatingMedicineCardWrapper extends StatefulWidget {
  final int index;
  final double amplitude;
  final double hoverLift;
  final Color glowColor;
  final double borderRadius;
  final Widget child;

  const _FloatingMedicineCardWrapper({
    super.key,
    required this.index,
    this.amplitude = 0.0,
    this.hoverLift = -3.0,
    required this.glowColor,
    this.borderRadius = 16,
    required this.child,
  });

  @override
  State<_FloatingMedicineCardWrapper> createState() =>
      _FloatingMedicineCardWrapperState();
}

class _FloatingMedicineCardWrapperState
    extends State<_FloatingMedicineCardWrapper> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final entranceMs = reduceMotion ? 0 : 240 + (widget.index % 6) * 45;

    return RepaintBoundary(
      child: MouseRegion(
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: reduceMotion ? 1.0 : 0.0, end: 1.0),
          duration: Duration(milliseconds: entranceMs),
          curve: Curves.easeOutCubic,
          builder: (context, entrance, child) {
            return Opacity(
              opacity: entrance.clamp(0.0, 1.0),
              child: Transform.translate(
                offset: Offset(0, (1.0 - entrance) * 10.0),
                child: child,
              ),
            );
          },
          child: AnimatedContainer(
            duration: Duration(milliseconds: reduceMotion ? 0 : 180),
            curve: Curves.easeOutCubic,
            transform: Matrix4.translationValues(
              0,
              (_isHovered && !reduceMotion) ? widget.hoverLift : 0,
              0,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.borderRadius),
              boxShadow: _isHovered
                  ? [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.12),
                        blurRadius: 18,
                        offset: const Offset(0, 8),
                      ),
                    ]
                  : [
                      BoxShadow(
                        color: AppColors.navy.withValues(alpha: 0.04),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// Serene, restrained CAREVORA lavender/ivory ambient background wash.
/// Zero foreground clutter, zero distracting floating capsules or pulsing rings.
class _MedicineBoardAmbientBackdrop extends StatelessWidget {
  final bool isForeground;

  const _MedicineBoardAmbientBackdrop({this.isForeground = false});

  @override
  Widget build(BuildContext context) {
    if (isForeground) return const SizedBox.shrink();
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFCFBFF), Color(0xFFF6F3FF), Color(0xFFFAF9FD)],
        ),
      ),
    );
  }
}
