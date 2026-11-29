import 'dart:async';
import 'dart:math' as math;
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
  ConsumerState<LiveMedicineBoardPage> createState() => _LiveMedicineBoardPageState();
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
    await ref.read(mockDataRepositoryProvider).syncFromBackend(
          token: token,
          force: force,
        );
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  String _displayResidentName(Resident r, bool isSi) {
    final clean = r.name.trim();
    if (clean.isEmpty || clean == '-') return isSi ? 'නේවාසිකයා #${r.id}' : 'Resident #${r.id}';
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
      DoseSlot.morning => const Color(0xFFD97706),
      DoseSlot.afternoon => const Color(0xFF0284C7),
      DoseSlot.evening => const Color(0xFF7C3AED),
      DoseSlot.night => const Color(0xFF0D9488),
    };
  }

  String _formatHour(int h, int m) {
    final period = h >= 12 ? 'PM' : 'AM';
    final h12 = h % 12 == 0 ? 12 : h % 12;
    return '$h12:${m.toString().padLeft(2, '0')} $period';
  }

  void _openDoseDetailSheet(Resident resident, DoseSlot slot, List<DoseEvent> events) {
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
          await ref.read(mockDataRepositoryProvider).markDoseStatusInDb(
                doseEventId: event.id,
                status: newStatus,
                givenBy: authState.userName ?? 'Caregiver',
                note: note,
                token: authState.token,
              );
          if (mounted) setState(() {});
        },
        onMarkAllGiven: () async {
          await ref.read(mockDataRepositoryProvider).markAllResidentDosesForSlotInDb(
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

    final totalGivenCount = todayEvents.where((e) => e.status == DoseStatus.given).length;
    final totalEventsCount = todayEvents.length;
    final pendingCount = todayEvents.where((e) => e.status == DoseStatus.pending).length;
    final activeRxCount = prescriptions.where((p) => p.status == PrescriptionStatus.active).length;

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
              constraints: const BoxConstraints(maxWidth: 1280),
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
                  _buildSearchFilterBar(totalEventsCount, pendingCount, overdueCount, isSi),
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
                          const CircularProgressIndicator(color: Color(0xFF4F46E5)),
                          const SizedBox(height: 14),
                          Text(
                            isSi ? 'අද දින බෙහෙත් කාලසටහන ලබාගනිමින්...' : 'Syncing today\'s live medication board...',
                            style: const TextStyle(fontSize: 13, color: AppColors.muted),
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
        // Foreground translucent overlay: drifting pastel capsules, healing crosses & sparkles floating gently over cards
        const Positioned.fill(
          child: IgnorePointer(
            child: _MedicineBoardAmbientBackdrop(isForeground: true),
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
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF312E81),
            Color(0xFF6D28D9),
            Color(0xFF0D9488),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF4F46E5).withValues(alpha: 0.22),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 16,
        runSpacing: 14,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.26)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(LucideIcons.pill, size: 13, color: Colors.white),
                          const SizedBox(width: 6),
                          Text(
                            isSi ? 'සජීවී බෙහෙත් පුවරුව • $homeName' : 'LIVE MEDICINE BOARD • $homeName',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(LucideIcons.clock, size: 12, color: Color(0xFFA7F3D0)),
                          const SizedBox(width: 5),
                          Text(
                            '${_now.day}/${_now.month}/${_now.year} • $clockStr',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.26)),
                      ),
                      child: const Icon(LucideIcons.clipboardCheck, color: Colors.white, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        isSi ? 'දිනපතා බෙහෙත් පුවරුව' : 'Live Medicine Board',
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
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
                  style: TextStyle(fontSize: 13, color: Colors.white.withValues(alpha: 0.88), height: 1.4),
                ),
              ],
            ),
          ),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              ElevatedButton.icon(
                onPressed: () => context.go('/dashboard/doctor'),
                icon: const Icon(LucideIcons.filePlus2, size: 15),
                label: Text(isSi ? 'බෙහෙත් එක් කරන්න' : 'Add Prescription'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: const Color(0xFF4F46E5),
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                  textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                ),
              ),
              OutlinedButton.icon(
                onPressed: () => context.go('/dashboard/medicine/history'),
                icon: const Icon(LucideIcons.history, size: 15),
                label: Text(isSi ? 'ඉතිහාසය' : 'History'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: BorderSide(color: Colors.white.withValues(alpha: 0.35)),
                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                  textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ),
              OutlinedButton.icon(
                onPressed: isLoading ? null : () => _syncBoard(force: true),
                icon: isLoading
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.refresh_rounded, size: 16),
                label: Text(isSi ? 'නැවුම්' : 'Refresh'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: BorderSide(color: Colors.white.withValues(alpha: 0.35)),
                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                  textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ],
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

    final c1 = _buildKpiCard(
      title: isSi ? 'අද ලබා දුන් මාත්‍රා' : 'Today\'s Progress',
      value: '$given / $total',
      subtitle: isSi ? '$pct% සම්පූර්ණයි' : '$pct% completed today',
      icon: LucideIcons.checkCircle2,
      accent: const Color(0xFF059669),
      grad: const [Color(0xFFECFDF5), Color(0xFFF0FDF4)],
      border: const Color(0xFFA7F3D0),
    );
    final c2 = _buildKpiCard(
      title: isSi ? 'ඉතිරි / ප්‍රමාද වූ' : 'Pending & Overdue',
      value: '$pending',
      subtitle: overdue > 0
          ? (isSi ? 'ප්‍රමාද වූ මාත්‍රා $overdue ක් ඇත!' : '$overdue overdue right now')
          : (isSi ? 'ප්‍රමාද වීම් කිසිවක් නැත' : 'No overdue doses'),
      icon: overdue > 0 ? LucideIcons.alertTriangle : LucideIcons.clock,
      accent: overdue > 0 ? const Color(0xFFEA580C) : const Color(0xFF4F46E5),
      grad: overdue > 0
          ? const [Color(0xFFFFF7ED), Color(0xFFFEF2F2)]
          : const [Color(0xFFF5F3FF), Color(0xFFEEF2FF)],
      border: overdue > 0 ? const Color(0xFFFED7AA) : const Color(0xFFDDD6FE),
    );
    final c3 = _buildKpiCard(
      title: isSi ? 'සක්‍රීය බෙහෙත් වට්ටෝරු' : 'Active Prescriptions',
      value: '$activeRx',
      subtitle: isSi ? 'දත්ත ගබඩාවෙන් සජීවීව' : 'Synced live from database',
      icon: LucideIcons.pill,
      accent: const Color(0xFF4F46E5),
      grad: const [Color(0xFFF5F3FF), Color(0xFFEEF2FF)],
      border: const Color(0xFFDDD6FE),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 720) {
          return Column(
            children: [c1, const SizedBox(height: 12), c2, const SizedBox(height: 12), c3],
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
    required List<Color> grad,
    required Color border,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: grad, begin: Alignment.topLeft, end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: border, width: 1.2),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.9),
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
                Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.body)),
                const SizedBox(height: 2),
                Text(value, style: TextStyle(fontSize: 23, fontWeight: FontWeight.w900, color: accent, height: 1.1)),
                const SizedBox(height: 2),
                Text(subtitle, style: const TextStyle(fontSize: 11.5, color: AppColors.muted, fontWeight: FontWeight.w500)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchFilterBar(int total, int pending, int overdue, bool isSi) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 10,
        children: [
          SizedBox(
            width: 320,
            child: TextField(
              onChanged: (v) => setState(() => _searchQuery = v),
              decoration: InputDecoration(
                hintText: isSi ? 'නේවාසිකයාගේ නම හෝ කාමර අංකය...' : 'Search by resident name or room number...',
                prefixIcon: const Icon(LucideIcons.search, size: 16, color: Color(0xFF4F46E5)),
                isDense: true,
                filled: true,
                fillColor: const Color(0xFFF8F7FF),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
              ),
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildFilterChip('ALL', isSi ? 'සියල්ල ($total)' : 'All Doses ($total)', const Color(0xFF4F46E5)),
              _buildFilterChip('PENDING', isSi ? 'ඉතිරි ($pending)' : 'Pending Only ($pending)', const Color(0xFFD97706)),
              _buildFilterChip('OVERDUE', isSi ? 'ප්‍රමාද ($overdue)' : 'Overdue ($overdue)', const Color(0xFFDC2626)),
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
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration: BoxDecoration(
          color: active ? color : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: active ? color : AppColors.border),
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
            child: const Icon(LucideIcons.pill, size: 30, color: Color(0xFF4F46E5)),
          ),
          const SizedBox(height: 14),
          Text(
            isSi ? 'අද දිනට කාලසටහන් කළ බෙහෙත් නොමැත' : 'No Medicines Scheduled for Today Yet',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.navy),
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
            label: Text(isSi ? 'බෙහෙත් වට්ටෝරුවක් එක් කරන්න' : 'Record First Prescription'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF4F46E5),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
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
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: DoseSlot.values.map((slot) {
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(right: slot == DoseSlot.night ? 0 : 12),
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
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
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
            const SizedBox(width: 12),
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
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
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
            const SizedBox(width: 12),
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
                  avatar: Icon(_slotIcon(slot), size: 15, color: sel ? Colors.white : accent),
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
      final res = residents.where((r) => r.id == entry.key).firstOrNull ??
          Resident(
            id: entry.key,
            name: 'Resident #${entry.key}',
            roomNo: '-',
            age: 75,
            gender: 'Senior',
            allergies: const [],
          );

      if (q.isNotEmpty) {
        final siName = SinhalaNameTransliterator.toSinhala(res.name).toLowerCase();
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
          final startDt = DateTime(_now.year, _now.month, _now.day, window.startHour, window.startMinute);
          final mins = _now.difference(startDt).inMinutes;
          if (mins > 0) {
            lateLabel = mins >= 60 ? '${mins ~/ 60}h ${mins % 60}m late' : '${mins}m late';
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

      final givenCount = rEvents.where((e) => e.status == DoseStatus.given).length;
      final hasPending = rEvents.any((e) => e.status == DoseStatus.pending);
      final medNames = rEvents.map((e) {
        final rx = prescriptions.where((p) => p.id == e.prescriptionId).firstOrNull;
        return rx != null ? '${rx.medicineName} ${rx.strength}'.trim() : 'Medicine';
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
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isNowSlot ? const Color(0xFF4F46E5) : AppColors.border,
          width: isNowSlot ? 1.8 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: (isNowSlot ? const Color(0xFF4F46E5) : Colors.black).withValues(alpha: isNowSlot ? 0.09 : 0.03),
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
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: AppColors.navy),
                        ),
                        if (isNowSlot) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFF4F46E5),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              isSi ? 'දැන්' : 'NOW',
                              style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: Colors.white),
                            ),
                          ),
                        ],
                      ],
                    ),
                    Text(
                      '${_formatHour(window.startHour, window.startMinute)} – ${_formatHour(window.endHour, window.endMinute)}',
                      style: const TextStyle(fontSize: 11, color: AppColors.muted, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${cards.length}',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: accent),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1),
          const SizedBox(height: 12),
          if (cards.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: Text(
                  isSi ? 'මෙම වේලාවට බෙහෙත් නැත' : 'No doses in this slot',
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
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
    final bg = isGiven
        ? const Color(0xFFF0FDF4)
        : (isOverdue ? const Color(0xFFFEF2F2) : const Color(0xFFFAF9FF));
    final border = isGiven
        ? const Color(0xFF86EFAC)
        : (isOverdue ? const Color(0xFFFCA5A5) : const Color(0xFFDDD6FE));
    final dName = _displayResidentName(resident, isSi);

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: () => _openDoseDetailSheet(resident, slot, rEvents),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: border, width: isGiven || isOverdue ? 1.5 : 1.0),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CarevoraAvatar(
                    avatarUrl: resident.avatarUrl,
                    radius: 17,
                    initials: dName.split(' ').where((p) => p.isNotEmpty).take(2).map((p) => p[0]).join().toUpperCase(),
                    backgroundColor: isGiven ? const Color(0xFFDCFCE7) : const Color(0xFFEDE9FE),
                    foregroundColor: isGiven ? const Color(0xFF059669) : const Color(0xFF4F46E5),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          dName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppColors.navy),
                        ),
                        Text(
                          isSi
                              ? 'කාමරය ${resident.roomNo} • බෙහෙත් ${rEvents.length}'
                              : 'Room ${resident.roomNo} • ${rEvents.length} med(s)',
                          style: const TextStyle(fontSize: 11, color: AppColors.muted, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 5,
                runSpacing: 5,
                children: medNames.take(3).map((m) {
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Text(
                      m,
                      style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppColors.navy),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  DoseStatusChip(status: status, lateLabel: lateLabel),
                  if (hasPending && !auth.isDoctor)
                    InkWell(
                      onTap: () async {
                        await ref.read(mockDataRepositoryProvider).markAllResidentDosesForSlotInDb(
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
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                        decoration: BoxDecoration(
                          color: const Color(0xFF059669),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          isSi ? 'දුන්නා ✓' : 'Give ✓',
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.white),
                        ),
                      ),
                    )
                  else
                    Text(
                      '$givenCount/${rEvents.length}',
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: AppColors.muted),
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

/// Smooth staggered floating + hover-lift card wrapper for Live Medicine Board.
/// Keeps Transform.translate outside AnimatedContainer for silky 60fps Flutter Web rendering.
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
    this.amplitude = 3.5,
    this.hoverLift = -4.0,
    required this.glowColor,
    this.borderRadius = 16,
    required this.child,
  });

  @override
  State<_FloatingMedicineCardWrapper> createState() =>
      _FloatingMedicineCardWrapperState();
}

class _FloatingMedicineCardWrapperState
    extends State<_FloatingMedicineCardWrapper>
    with SingleTickerProviderStateMixin {
  late final AnimationController _floatCtrl;
  bool _isHovered = false;

  @override
  void initState() {
    super.initState();
    final durationMs = 3400 + (widget.index % 4) * 420;
    _floatCtrl = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: durationMs),
    )..repeat();
  }

  @override
  void dispose() {
    _floatCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final phase = widget.index * 0.92;

    return RepaintBoundary(
      child: MouseRegion(
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.0, end: 1.0),
          duration: Duration(milliseconds: 280 + (widget.index % 6) * 55),
          curve: Curves.easeOutCubic,
          builder: (context, entrance, child) {
            return Opacity(
              opacity: entrance.clamp(0.0, 1.0),
              child: Transform.translate(
                offset: Offset(0, (1.0 - entrance) * 12.0),
                child: child,
              ),
            );
          },
          child: AnimatedBuilder(
            animation: _floatCtrl,
            builder: (context, child) {
              final wave = math.sin(_floatCtrl.value * 2 * math.pi + phase);
              final floatY = _isHovered ? 0.0 : wave * widget.amplitude;
              return Transform.translate(
                offset: Offset(0, floatY),
                child: child,
              );
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 210),
              curve: Curves.easeOutCubic,
              transform: Matrix4.translationValues(0, _isHovered ? widget.hoverLift : 0, 0),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(widget.borderRadius),
                boxShadow: _isHovered
                    ? [
                        BoxShadow(
                          color: widget.glowColor.withValues(alpha: 0.22),
                          blurRadius: 20,
                          spreadRadius: 0.5,
                          offset: const Offset(0, 10),
                        ),
                      ]
                    : [
                        BoxShadow(
                          color: widget.glowColor.withValues(alpha: 0.07),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
              ),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Unique Live Medicine Board ambient animation:
/// Background: soft pastel healing aura halos + pulsing wellness heartbeat waves.
/// Foreground (floating gently OVER cards): translucent two-tone pastel medicine
/// capsules, glowing medical crosses (+), and rising soft care sparkles.
class _MedicineBoardAmbientBackdrop extends StatefulWidget {
  final bool isForeground;

  const _MedicineBoardAmbientBackdrop({this.isForeground = false});

  @override
  State<_MedicineBoardAmbientBackdrop> createState() =>
      _MedicineBoardAmbientBackdropState();
}

class _MedicineBoardAmbientBackdropState
    extends State<_MedicineBoardAmbientBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 24),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return CustomPaint(
            painter: _MedicineBoardAmbientPainter(
              t: _controller.value,
              isForeground: widget.isForeground,
            ),
            size: Size.infinite,
          );
        },
      ),
    );
  }
}

class _MedicineBoardAmbientPainter extends CustomPainter {
  final double t;
  final bool isForeground;

  const _MedicineBoardAmbientPainter({
    required this.t,
    this.isForeground = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final angle = t * 2 * math.pi;

    if (!isForeground) {
      // Soft healing pastel corner halos
      _drawAura(
        canvas,
        Offset(size.width * 0.06 + math.sin(angle) * 24, size.height * 0.16),
        220,
        const Color(0xFF6366F1).withValues(alpha: 0.10),
      );
      _drawAura(
        canvas,
        Offset(size.width * 0.94 + math.cos(angle) * 24, size.height * 0.22),
        230,
        const Color(0xFF0D9488).withValues(alpha: 0.10),
      );
      _drawAura(
        canvas,
        Offset(size.width * 0.08, size.height * 0.86 + math.sin(angle * 0.8) * 20),
        215,
        const Color(0xFF0EA5E9).withValues(alpha: 0.09),
      );
      _drawAura(
        canvas,
        Offset(size.width * 0.93, size.height * 0.84 + math.cos(angle * 0.9) * 20),
        220,
        const Color(0xFFEC4899).withValues(alpha: 0.085),
      );

      // Gentle pulsing care-rhythm ripple rings on left & right margins
      _drawPulseRings(
        canvas,
        Offset(22, size.height * 0.44),
        t,
        const Color(0xFF6D28D9),
      );
      _drawPulseRings(
        canvas,
        Offset(size.width - 22, size.height * 0.62),
        (t + 0.5) % 1.0,
        const Color(0xFF0D9488),
      );
      return;
    }

    // FOREGROUND OVERLAY (drifts softly OVER cards without blocking taps!)
    // 1. Floating translucent two-tone pastel medicine capsules
    const capsules = [
      (0.06, 0.14, 0.00, 1.00, Color(0xFF6366F1), Color(0xFF2DD4BF)),
      (0.93, 0.20, 0.18, 0.92, Color(0xFFEC4899), Color(0xFFA78BFA)),
      (0.27, 0.42, 0.34, 0.82, Color(0xFF0D9488), Color(0xFF38BDF8)),
      (0.74, 0.36, 0.52, 0.86, Color(0xFF8B5CF6), Color(0xFFF472B6)),
      (0.51, 0.68, 0.68, 0.80, Color(0xFF0EA5E9), Color(0xFF34D399)),
      (0.14, 0.78, 0.82, 0.90, Color(0xFFF59E0B), Color(0xFFFB7185)),
      (0.86, 0.76, 0.44, 0.88, Color(0xFF4F46E5), Color(0xFF14B8A6)),
    ];

    for (final cap in capsules) {
      final (rx, startY, shift, scale, c1, c2) = cap;
      final lt = (t + shift) % 1.0;
      final yPos = ((startY - lt * 0.48) % 1.0 + 1.0) % 1.0;
      final swayX = math.sin(lt * 2 * math.pi + rx * 6.0) * 20.0;
      final rot = math.sin(lt * 2 * math.pi + rx * 3.5) * 0.65 + 0.45;
      final edgeFade = (yPos < 0.08)
          ? (yPos / 0.08)
          : (yPos > 0.92 ? ((1.0 - yPos) / 0.08) : 1.0);

      _drawPastelCapsule(
        canvas,
        Offset(size.width * rx + swayX, size.height * yPos),
        length: 20.0 * scale,
        thickness: 9.2 * scale,
        rotation: rot,
        leftColor: c1.withValues(alpha: 0.22 * edgeFade),
        rightColor: c2.withValues(alpha: 0.20 * edgeFade),
      );
    }

    // 2. Soft floating healing crosses (+) & 4-point care sparkles over the board
    const accents = [
      (0.19, 0.28, 0.12, Color(0xFF0D9488), true),
      (0.62, 0.24, 0.28, Color(0xFF6D28D9), false),
      (0.40, 0.56, 0.48, Color(0xFFEC4899), true),
      (0.82, 0.52, 0.66, Color(0xFF0EA5E9), false),
      (0.04, 0.58, 0.78, Color(0xFF10B981), false),
      (0.96, 0.40, 0.90, Color(0xFFF59E0B), true),
      (0.32, 0.84, 0.22, Color(0xFF6366F1), false),
      (0.68, 0.82, 0.60, Color(0xFF14B8A6), true),
    ];

    for (final a in accents) {
      final (rx, startY, shift, color, isCross) = a;
      final lt = (t + shift) % 1.0;
      final yPos = ((startY - lt * 0.36) % 1.0 + 1.0) % 1.0;
      final sway = math.cos(lt * 2 * math.pi + rx * 5.0) * 14.0;
      final pulse = 0.45 + 0.55 * (0.5 + 0.5 * math.sin(lt * 4 * math.pi));
      final edgeFade = (yPos < 0.08)
          ? (yPos / 0.08)
          : (yPos > 0.92 ? ((1.0 - yPos) / 0.08) : 1.0);
      final center = Offset(size.width * rx + sway, size.height * yPos);
      final col = color.withValues(alpha: (0.17 + pulse * 0.17) * edgeFade);

      if (isCross) {
        final arm = 5.5 + pulse * 2.2;
        final p = Paint()
          ..color = col
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(Offset(center.dx - arm, center.dy), Offset(center.dx + arm, center.dy), p);
        canvas.drawLine(Offset(center.dx, center.dy - arm), Offset(center.dx, center.dy + arm), p);
      } else {
        _drawSparkleStar(canvas, center, 5.2 + pulse * 2.4, col);
      }
    }
  }

  void _drawAura(Canvas canvas, Offset center, double radius, Color color) {
    final p = Paint()
      ..shader = RadialGradient(
        colors: [color, color.withValues(alpha: 0.0)],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, p);
  }

  void _drawPulseRings(Canvas canvas, Offset center, double phase, Color color) {
    for (int i = 0; i < 3; i++) {
      final p = (phase + i / 3.0) % 1.0;
      final r = 14.0 + p * 54.0;
      final alpha = (1.0 - p) * 0.16;
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = color.withValues(alpha: alpha),
      );
    }
  }

  void _drawPastelCapsule(
    Canvas canvas,
    Offset center, {
    required double length,
    required double thickness,
    required double rotation,
    required Color leftColor,
    required Color rightColor,
  }) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(rotation);

    final halfL = length / 2;
    final halfT = thickness / 2;
    final fullRect = RRect.fromRectAndRadius(
      Rect.fromLTRB(-halfL, -halfT, halfL, halfT),
      Radius.circular(halfT),
    );

    canvas.save();
    canvas.clipRRect(fullRect);
    canvas.drawRect(Rect.fromLTRB(-halfL, -halfT, 0, halfT), Paint()..color = leftColor);
    canvas.drawRect(Rect.fromLTRB(0, -halfT, halfL, halfT), Paint()..color = rightColor);
    // Subtle glossy capsule highlight
    canvas.drawLine(
      Offset(-halfL * 0.6, -halfT * 0.45),
      Offset(halfL * 0.55, -halfT * 0.45),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.35)
        ..strokeWidth = 1.3
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();

    canvas.drawRRect(
      fullRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = Colors.white.withValues(alpha: 0.35),
    );
    canvas.restore();
  }

  void _drawSparkleStar(Canvas canvas, Offset c, double r, Color color) {
    final path = Path()
      ..moveTo(c.dx, c.dy - r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx + r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx - r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _MedicineBoardAmbientPainter oldDelegate) =>
      oldDelegate.t != t || oldDelegate.isForeground != isForeground;
}
