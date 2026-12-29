import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/localization/app_language.dart';
import '../../../core/localization/sinhala_name_transliterator.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/mock/mock_carevora_data.dart';
import '../../../data/models/carevora_models.dart';
import '../../assessment/application/cognitive_assessment_service.dart';
import '../../assessment/application/loneliness_assessment_service.dart';
import '../../auth/application/auth_controller.dart';

/// Shared real-time clinical alert synchronizer used by both the top-bar bell
/// badge (DashboardShell) and AlertsNotificationsPage so counts always match 100%.
class ClinicalAlertsSync {
  ClinicalAlertsSync._();

  static bool _isSyncing = false;
  static bool _hasSyncedOnce = false;
  static int? _lastSyncedHomeId;

  static bool get isSyncing => _isSyncing;

  static Future<void> sync(AuthState authState, {bool force = false}) async {
    if (authState.isElder) return;
    if (_isSyncing) return;

    final caregiverHomeId = authState.elderHomeId;
    if (_hasSyncedOnce && !force && _lastSyncedHomeId == caregiverHomeId) {
      return;
    }

    _isSyncing = true;
    try {
      await MockCarevoraData.loadAttendanceLog();

      // Remove any legacy hardcoded dummy alerts (ALT-1 / ALT-3) if still in memory after hot reload
      MockCarevoraData.alerts.removeWhere(
        (a) => a.id == 'ALT-1' || a.id == 'ALT-3',
      );

      String? token = authState.token;
      if (token == null || token.isEmpty) {
        if (authState.email != null && authState.email!.isNotEmpty) {
          token = await CognitiveAssessmentService.getCaregiverToken(
            email: authState.email!,
          );
        }
      }

      List<CognitiveResidentProfile> residents = [];
      try {
        residents = await CognitiveAssessmentService.fetchResidents(
          token: token,
        );
      } catch (_) {}

      if (residents.isNotEmpty) {
        // Rebuild the real cognitive & loneliness alerts cleanly for this care home
        MockCarevoraData.alerts.removeWhere(
          (a) => a.id.startsWith('ALT-COG') || a.id.startsWith('ALT-LON-'),
        );

        for (final res in residents) {
          // Scope strictly to the signed-in staff member's elder home when known
          if (caregiverHomeId != null &&
              res.elderHomeId != null &&
              res.elderHomeId != caregiverHomeId) {
            continue;
          }

          // --- 1. Loneliness High-Risk Alerts (Morning, Afternoon, Night & Formal UCLA-3) ---
          try {
            final lonSummary =
                await LonelinessAssessmentService.fetchResidentSummary(
                  residentId: res.id,
                  token: token,
                );
            final resName = res.name.trim().isNotEmpty
                ? res.name.trim()
                : 'Resident #${res.id}';
            final roomNo = res.roomNumber.trim();
            final roomSuffix = roomNo.isNotEmpty ? ' in Room $roomNo' : '';

            for (final slot in LonelinessTimeSlot.values) {
              final checkIn = lonSummary.todayCheckIns[slot];
              if (checkIn == null ||
                  !checkIn.isCompleted ||
                  (checkIn.totalScore ?? 0) < 5) {
                continue;
              }
              final slotLabel = slot.label(isSinhala: false);
              final pct = checkIn.normalizedScore?.toStringAsFixed(0) ??
                  (((checkIn.totalScore ?? 0) / 6.0) * 100).toStringAsFixed(0);
              String timeStr = 'Today';
              if (checkIn.updatedAt != null &&
                  checkIn.updatedAt!.trim().isNotEmpty) {
                final parsed = DateTime.tryParse(checkIn.updatedAt!)?.toLocal();
                if (parsed != null) {
                  final hh = parsed.hour.toString().padLeft(2, '0');
                  final mm = parsed.minute.toString().padLeft(2, '0');
                  timeStr = 'Today, $hh:$mm';
                }
              }
              MockCarevoraData.alerts.insert(
                0,
                AlertItem(
                  id: 'ALT-LON-DAILY-${res.id}-${slot.apiValue}-${checkIn.checkInDate}',
                  title: 'High Loneliness Risk ($slotLabel): $resName',
                  description:
                      '$slotLabel loneliness check-in recorded a High Risk score of ${checkIn.totalScore}/6 ($pct%) for $resName$roomSuffix. Prompt warm 1-on-1 caregiver companionship and follow-up recommended.',
                  severity: 'High',
                  timestamp: timeStr,
                  residentName: resName,
                  roomNo: roomNo.isNotEmpty ? roomNo : null,
                  residentAge: (res.age != null && res.age! > 0)
                      ? res.age
                      : null,
                  residentGender:
                      (res.gender != null && res.gender!.trim().isNotEmpty)
                      ? res.gender!.trim()
                      : null,
                  currentStatus: 'High Loneliness Risk ($slotLabel)',
                ),
              );
            }

            final ucla = lonSummary.latestFormalUcla3;
            if (ucla != null &&
                ucla.isCompleted &&
                (ucla.rawScore ?? 0) >= 6) {
              final pct = ucla.normalizedIndicator?.toStringAsFixed(0) ??
                  ((((ucla.rawScore ?? 3) - 3) / 6.0) * 100).toStringAsFixed(0);
              String uclaTime = ucla.assessedDate;
              if (ucla.assessedAt != null &&
                  ucla.assessedAt!.trim().isNotEmpty) {
                final local = DateTime.tryParse(ucla.assessedAt!)?.toLocal();
                if (local != null) {
                  final now = DateTime.now();
                  final isToday =
                      local.year == now.year &&
                      local.month == now.month &&
                      local.day == now.day;
                  final hh = local.hour.toString().padLeft(2, '0');
                  final mm = local.minute.toString().padLeft(2, '0');
                  uclaTime = isToday
                      ? 'Today, $hh:$mm'
                      : '${local.day}/${local.month}/${local.year}, $hh:$mm';
                }
              }
              MockCarevoraData.alerts.insert(
                0,
                AlertItem(
                  id: 'ALT-LON-UCLA3-${res.id}-${ucla.assessedDate}',
                  title: 'High Formal UCLA-3 Loneliness: $resName',
                  description:
                      'Formal UCLA-3 assessment recorded ${ucla.rawScore}/9 ($pct% — Lonely) for $resName$roomSuffix. Prompt caregiver companionship and care-plan review recommended.',
                  severity: 'High',
                  timestamp: uclaTime,
                  residentName: resName,
                  roomNo: roomNo.isNotEmpty ? roomNo : null,
                  residentAge: (res.age != null && res.age! > 0)
                      ? res.age
                      : null,
                  residentGender:
                      (res.gender != null && res.gender!.trim().isNotEmpty)
                      ? res.gender!.trim()
                      : null,
                  currentStatus: 'High Loneliness Risk (UCLA-3)',
                ),
              );
            }
          } catch (_) {}

          List<CognitiveSubmissionResult> history = [];
          try {
            history = await CognitiveAssessmentService.fetchHistory(
              residentId: res.id,
              token: token,
            );
          } catch (_) {}
          if (history.isEmpty) continue;

          // Skip in-progress or pending review sessions without finalized clinical scores
          final evaluatedAssessments = history
              .where(
                (h) =>
                    h.acrfScore != null ||
                    (h.status != null &&
                        h.status != 'IN_PROGRESS' &&
                        h.status != 'PENDING_CAREGIVER_REVIEW'),
              )
              .toList();

          final latest = evaluatedAssessments.isNotEmpty
              ? evaluatedAssessments.first
              : history.first;

          final bool isHighRisk =
              (latest.riskLevel?.toLowerCase().contains('high') ?? false) ||
              (latest.mlPrediction?.toLowerCase().contains('high') ?? false) ||
              (latest.alertTriggered == true) ||
              (latest.acrfScore != null && latest.acrfScore! < 50.0);

          if (!isHighRisk) continue;

          final resName =
              (res.name.trim().isNotEmpty ? res.name : latest.residentName)
                  .trim();
          final scoreVal = latest.acrfScore ?? 0.0;
          final scoreText = '${scoreVal.toStringAsFixed(1)}/100';
          final roomNo = res.roomNumber.trim();

          String formattedTime = 'Recent Assessment';
          if (latest.createdAt != null && latest.createdAt!.isNotEmpty) {
            try {
              final parsedDate = DateTime.parse(latest.createdAt!).toLocal();
              final now = DateTime.now();
              final isToday =
                  parsedDate.year == now.year &&
                  parsedDate.month == now.month &&
                  parsedDate.day == now.day;
              final hh = parsedDate.hour.toString().padLeft(2, '0');
              final mm = parsedDate.minute.toString().padLeft(2, '0');
              formattedTime = isToday
                  ? 'Today, $hh:$mm'
                  : '${parsedDate.day}/${parsedDate.month}/${parsedDate.year}, $hh:$mm';
            } catch (_) {
              formattedTime = latest.createdAt!;
            }
          }

          MockCarevoraData.alerts.insert(
            0,
            AlertItem(
              id: 'ALT-COG-REAL-${res.id}-${latest.id ?? 'latest'}',
              title: 'High Cognitive Impairment Risk: $resName',
              description: roomNo.isNotEmpty
                  ? 'Cognitive assessment score ($scoreText) indicates acute cognitive decline risk for $resName in Room $roomNo. Prompt caregiver review and clinical attention recommended.'
                  : 'Cognitive assessment score ($scoreText) indicates acute cognitive decline risk for $resName. Prompt caregiver review and clinical attention recommended.',
              severity: 'High',
              timestamp: formattedTime,
              residentName: resName,
              roomNo: roomNo.isNotEmpty ? roomNo : null,
              residentAge: (res.age != null && res.age! > 0) ? res.age : null,
              residentGender:
                  (res.gender != null && res.gender!.trim().isNotEmpty)
                  ? res.gender!.trim()
                  : null,
              currentStatus: 'High Cognitive Risk',
              cognitiveScore: scoreVal,
            ),
          );
        }
      }

      _hasSyncedOnce = true;
      _lastSyncedHomeId = caregiverHomeId;
      MockCarevoraData.notifyAlertsChanged();
    } catch (_) {
      MockCarevoraData.notifyAlertsChanged();
    } finally {
      _isSyncing = false;
    }
  }
}

class AlertsNotificationsPage extends ConsumerStatefulWidget {
  const AlertsNotificationsPage({super.key});

  @override
  ConsumerState<AlertsNotificationsPage> createState() =>
      _AlertsNotificationsPageState();
}

class _AlertsNotificationsPageState
    extends ConsumerState<AlertsNotificationsPage> {
  String _selectedFilter = 'Pending';
  bool? _isRefreshing;

  bool get _refreshing => _isRefreshing ?? false;

  String get _effectiveFilter {
    if (_selectedFilter == 'Pending' ||
        _selectedFilter == 'Urgent' ||
        _selectedFilter == 'Attended') {
      return _selectedFilter;
    }
    return 'Pending';
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshAlerts(force: false);
    });
  }

  Future<void> _refreshAlerts({bool force = false}) async {
    if (_refreshing) return;
    final authState = ref.read(authProvider).state;
    if (authState.isElder) return;

    if (mounted) setState(() => _isRefreshing = true);
    await ClinicalAlertsSync.sync(authState, force: force);
    if (mounted) setState(() => _isRefreshing = false);
  }

  String _nowFormattedDateTime() {
    final now = DateTime.now();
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
    final day = now.day.toString().padLeft(2, '0');
    final mon = months[now.month - 1];
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    return '$day $mon ${now.year}, $hh:$mm';
  }

  void _toggleAcknowledge(String alertId, String staffName) {
    setState(() {
      if (MockCarevoraData.acknowledgedAlertIds.contains(alertId)) {
        MockCarevoraData.acknowledgedAlertIds.remove(alertId);
        MockCarevoraData.alertAttendanceLog.remove(alertId);
      } else {
        MockCarevoraData.acknowledgedAlertIds.add(alertId);
        MockCarevoraData.alertAttendanceLog[alertId] = {
          'by': staffName,
          'time': _nowFormattedDateTime(),
        };
      }
    });
    MockCarevoraData.saveAttendanceLog();
    MockCarevoraData.notifyAlertsChanged();
  }

  void _markAllAttended(List<AlertItem> alerts, String staffName) {
    final nowStr = _nowFormattedDateTime();
    setState(() {
      for (final a in alerts) {
        MockCarevoraData.acknowledgedAlertIds.add(a.id);
        final existing = MockCarevoraData.alertAttendanceLog[a.id];
        if (existing == null || (existing['by']?.trim().isEmpty ?? true)) {
          MockCarevoraData.alertAttendanceLog[a.id] = {
            'by': staffName,
            'time': nowStr,
          };
        }
      }
    });
    MockCarevoraData.saveAttendanceLog();
    MockCarevoraData.notifyAlertsChanged();
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider).state;
    final isSi = ref.watch(languageProvider).isSinhala;

    // Clinical alerts and facility notifications are restricted to caregivers and staff
    if (authState.isElder) {
      return Center(
        child: Container(
          padding: const EdgeInsets.all(32),
          margin: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                LucideIcons.shieldCheck,
                size: 48,
                color: AppColors.primary,
              ),
              const SizedBox(height: 16),
              Text(
                isSi
                    ? 'සායනික දැනුම්දීම් කාර්ය මණ්ඩලයට පමණයි'
                    : 'Clinical Alerts are Staff-Only',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppColors.navy,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                isSi
                    ? 'සායනික දැනුම්දීම් කළමනාකරණය කරන්නේ සත්කාරක නිලධාරීන් සහ වෛද්‍යවරුන් විසිනි.'
                    : 'Alerts and clinical notifications are managed by caregivers and medical attendants.',
                style: const TextStyle(fontSize: 13, color: AppColors.muted),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: () => context.go('/dashboard/elder-home'),
                icon: const Icon(LucideIcons.arrowLeft, size: 16),
                label: Text(isSi ? 'මුල් පිටුවට යන්න' : 'Return to Home'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final rawCaregiverName =
        (authState.userName != null && authState.userName!.trim().isNotEmpty)
        ? authState.userName!.trim()
        : (isSi ? 'සත්කාරක නිලධාරී' : 'Caregiver');
    final careHomeName =
        (authState.elderHomeName != null &&
            authState.elderHomeName!.trim().isNotEmpty)
        ? authState.elderHomeName!.trim()
        : (isSi ? 'රැකවරණ මධ්‍යස්ථානය' : 'Care Facility');

    return ValueListenableBuilder<int>(
      valueListenable: MockCarevoraData.alertsVersion,
      builder: (context, _, __) {
        // Ensure zero dummy alerts ever appear
        final alerts = MockCarevoraData.alerts
            .where((a) => a.id != 'ALT-1' && a.id != 'ALT-3')
            .toList();

        final unattendedCount = alerts
            .where((a) => !MockCarevoraData.acknowledgedAlertIds.contains(a.id))
            .length;
        final attendedCount = alerts.length - unattendedCount;
        final urgentUnattendedCount = alerts
            .where(
              (a) =>
                  !MockCarevoraData.acknowledgedAlertIds.contains(a.id) &&
                  (a.severity.toLowerCase() == 'high' ||
                      a.title.contains('Urgent')),
            )
            .length;
        final totalUrgentCount = alerts
            .where(
              (a) =>
                  a.severity.toLowerCase() == 'high' ||
                  a.title.contains('Urgent'),
            )
            .length;

        final activeTab = _effectiveFilter;
        final filteredAlerts = alerts.where((a) {
          final isAck = MockCarevoraData.acknowledgedAlertIds.contains(a.id);
          if (activeTab == 'Pending') return !isAck;
          if (activeTab == 'Urgent') {
            return !isAck &&
                (a.severity.toLowerCase() == 'high' ||
                    a.title.contains('Urgent') ||
                    a.title.contains('Doctor'));
          }
          if (activeTab == 'Attended') return isAck;
          return !isAck;
        }).toList();

        // Find most recent staff member who attended an alert in this list
        String? lastAttendedBy;
        for (final a in alerts) {
          final log = MockCarevoraData.alertAttendanceLog[a.id];
          final by = log?['by']?.trim() ?? '';
          if (by.isNotEmpty) {
            lastAttendedBy = isSi
                ? SinhalaNameTransliterator.toSinhala(by, fallback: by)
                : by;
            break;
          }
        }

        return Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: _AlertsClinicalBackdrop(
                  hasUrgent: urgentUnattendedCount > 0,
                ),
              ),
            ),
            SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1280),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // 1. Sleek Gradient Header Banner
                      _buildHeaderBanner(
                        isSi: isSi,
                        unattendedCount: unattendedCount,
                        urgentUnattendedCount: urgentUnattendedCount,
                        careHomeName: careHomeName,
                      ),
                      const SizedBox(height: 20),

                      // 2. Responsive 3-Card Clinical Overview Row
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final m1 = _buildMetricCard(
                            title: isSi
                                ? 'නොවිසඳුණු දැනුම්දීම්'
                                : 'Unattended Alerts',
                            value: '$unattendedCount',
                            subtitle: isSi
                                ? 'මුළු සක්‍රීය දැනුම්දීම්: ${alerts.length}'
                                : 'Out of ${alerts.length} real active alerts',
                            icon: LucideIcons.bellRing,
                            accent: unattendedCount > 0
                                ? const Color(0xFFD97706)
                                : AppColors.primary,
                            gradient: const [
                              Color(0xFFFFFFFF),
                              Color(0xFFFFFFFF),
                            ],
                            borderColor: const Color(0xFFDCD3F8),
                          );
                          final m2 = _buildMetricCard(
                            title: isSi ? 'ඉහළ අවදානම්' : 'High-Risk Priority',
                            value: '$totalUrgentCount',
                            subtitle: isSi
                                ? 'සලකා බැලූ ප්‍රමාණය: $attendedCount'
                                : '$attendedCount attended by staff',
                            icon: LucideIcons.heartPulse,
                            accent: totalUrgentCount > 0
                                ? const Color(0xFFDC2626)
                                : AppColors.primary,
                            gradient: const [
                              Color(0xFFFFFFFF),
                              Color(0xFFFFFFFF),
                            ],
                            borderColor: const Color(0xFFDCD3F8),
                          );
                          final m3 = _buildMetricCard(
                            title: isSi
                                ? 'සලකා බැලූ දැනුම්දීම්'
                                : 'Attended & Resolved',
                            value: '$attendedCount / ${alerts.length}',
                            subtitle: lastAttendedBy != null
                                ? (isSi
                                      ? 'අවසන් වරට: $lastAttendedBy'
                                      : 'Last attended by $lastAttendedBy')
                                : (isSi
                                      ? 'තවම සලකා බැලීම් නැත'
                                      : 'No alerts attended yet'),
                            icon: LucideIcons.checkCheck,
                            accent: const Color(0xFF059669),
                            gradient: const [
                              Color(0xFFFFFFFF),
                              Color(0xFFFFFFFF),
                            ],
                            borderColor: const Color(0xFFDCD3F8),
                          );

                          if (constraints.maxWidth < 720) {
                            return Column(
                              children: [
                                m1,
                                const SizedBox(height: 12),
                                m2,
                                const SizedBox(height: 12),
                                m3,
                              ],
                            );
                          }
                          return IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(child: m1),
                                const SizedBox(width: 16),
                                Expanded(child: m2),
                                const SizedBox(width: 16),
                                Expanded(child: m3),
                              ],
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 22),

                      // 3. Clean 3-Tab Clinical Inbox Bar (No mixed 'All' clutter!)
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              _buildFilterPill(
                                keyVal: 'Pending',
                                label: isSi ? 'නොවිසඳුණු' : 'Pending',
                                count: unattendedCount,
                                accent: const Color(0xFF4F46E5),
                              ),
                              _buildFilterPill(
                                keyVal: 'Urgent',
                                label: isSi ? 'හදිසි පමණයි' : 'Urgent Only',
                                count: urgentUnattendedCount,
                                accent: const Color(0xFFDC2626),
                              ),
                              _buildFilterPill(
                                keyVal: 'Attended',
                                label: isSi
                                    ? 'සලකා බැලූ ඉතිහාසය'
                                    : 'Attended History',
                                count: attendedCount,
                                accent: const Color(0xFF059669),
                              ),
                            ],
                          ),
                          if (unattendedCount > 0)
                            Material(
                              color: const Color(0xFFECFDF5),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: const BorderSide(
                                  color: Color(0xFF6EE7B7),
                                  width: 1.3,
                                ),
                              ),
                              child: InkWell(
                                onTap: () =>
                                    _markAllAttended(alerts, rawCaregiverName),
                                borderRadius: BorderRadius.circular(12),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 9,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        LucideIcons.checkCheck,
                                        size: 15,
                                        color: Color(0xFF047857),
                                      ),
                                      const SizedBox(width: 7),
                                      Text(
                                        isSi
                                            ? 'සියල්ල සලකා බැලූ ලෙස සලකුණු කරන්න'
                                            : 'Mark All Attended',
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w800,
                                          color: Color(0xFF047857),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 18),

                      // 4. Alerts Feed or Clean Empty State
                      if (_refreshing && alerts.isEmpty)
                        _buildLoadingState(isSi)
                      else if (filteredAlerts.isEmpty)
                        _buildEmptyState(
                          isSi: isSi,
                          activeTab: activeTab,
                          attendedCount: attendedCount,
                        )
                      else
                        ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: filteredAlerts.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 14),
                          itemBuilder: (context, index) =>
                              _LiquidGlassAnimatedCard(
                                index: index + 3,
                                borderRadius: 20,
                                child: _buildAlertCard(
                                  alert: filteredAlerts[index],
                                  currentStaffName: rawCaregiverName,
                                  isSi: isSi,
                                ),
                              ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildHeaderBanner({
    required bool isSi,
    required int unattendedCount,
    required int urgentUnattendedCount,
    required String careHomeName,
  }) {
    final bool hasUrgent = urgentUnattendedCount > 0;
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: reduceMotion ? 1.0 : 0.0, end: 1.0),
      duration: Duration(milliseconds: reduceMotion ? 0 : 380),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) {
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, (1.0 - t) * 12.0),
            child: child,
          ),
        );
      },
      child: Container(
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
                    widthFactor: 0.68,
                    heightFactor: 1.0,
                    child: Image.asset(
                      'assets/images/clinical_alerts_hero.jpg',
                      fit: BoxFit.cover,
                      alignment: const Alignment(0.65, -0.02),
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
                      stops: const [0.0, 0.34, 0.46, 0.56, 1.0],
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
                          border: Border.all(color: const Color(0xFFE4DCF9)),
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
                            Text(
                              isSi
                                  ? 'CAREVORA • සායනික සත්කාර • $careHomeName'
                                  : 'CAREVORA • CLINICAL CARE • $careHomeName',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: AppColors.primary,
                                letterSpacing: 0.2,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          _AnimatedAlertBellBox(
                            isAcknowledged: false,
                            isUrgent: hasUrgent,
                            stripColor: hasUrgent
                                ? const Color(0xFFDC2626)
                                : AppColors.primary,
                            overrideIcon: hasUrgent
                                ? LucideIcons.bellRing
                                : LucideIcons.shieldCheck,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              isSi
                                  ? 'සායනික දැනුම්දීම් සහ අනතුරු ඇඟවීම්'
                                  : 'Alerts & Clinical Notifications',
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
                        isSi
                            ? '$careHomeName හි නේවාසිකයින්ගේ සජීවී සායනික දැනුම්දීම් පරීක්ෂා කර ඉක්මනින් ප්‍රතිචාර දක්වන්න.'
                            : 'Review and respond promptly to real-time resident clinical notifications for $careHomeName.',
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
                              color: hasUrgent
                                  ? const Color(0xFFFEF2F2)
                                  : const Color(0xFFECFDF5),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: hasUrgent
                                    ? const Color(0xFFFECACA)
                                    : const Color(0xFFA7F3D0),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  hasUrgent
                                      ? LucideIcons.alertTriangle
                                      : LucideIcons.checkCircle2,
                                  size: 15,
                                  color: hasUrgent
                                      ? const Color(0xFFDC2626)
                                      : const Color(0xFF059669),
                                ),
                                const SizedBox(width: 7),
                                Text(
                                  hasUrgent
                                      ? (isSi
                                            ? 'හදිසි අවධානය අවශ්‍යයි: $urgentUnattendedCount'
                                            : '$urgentUnattendedCount Urgent Attention Required')
                                      : (unattendedCount > 0
                                            ? (isSi
                                                  ? 'සක්‍රීය දැනුම්දීම්: $unattendedCount'
                                                  : '$unattendedCount Pending Notifications')
                                            : (isSi
                                                  ? 'දැනට හදිසි දැනුම්දීම් කිසිවක් නැත'
                                                  : 'No Urgent Notifications')),
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                    color: hasUrgent
                                        ? const Color(0xFFB91C1C)
                                        : const Color(0xFF047857),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          OutlinedButton.icon(
                            onPressed: _refreshing
                                ? null
                                : () => _refreshAlerts(force: true),
                            icon: _refreshing
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: AppColors.primary,
                                    ),
                                  )
                                : const Icon(LucideIcons.refreshCw, size: 14),
                            label: Text(isSi ? 'යාවත්කාලීන' : 'Refresh'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.primary,
                              backgroundColor: AppColors.lavenderBg.withValues(
                                alpha: 0.92,
                              ),
                              side: const BorderSide(color: Color(0xFFE4DCF9)),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 11,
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
      ),
    );
  }

  String _localizeAlertTitle(AlertItem alert, bool isSi) {
    if (!isSi) return alert.title;
    final rawName = (alert.residentName ?? '').trim();
    final siName = rawName.isNotEmpty
        ? SinhalaNameTransliterator.toSinhala(rawName, fallback: rawName)
        : '';

    final lower = alert.title.toLowerCase();
    if (lower.contains('high cognitive impairment risk') ||
        lower.contains('cognitive')) {
      return siName.isNotEmpty ? 'ඉහළ මතක අවදානම: $siName' : 'ඉහළ මතක අවදානම';
    }
    if (lower.contains('emotional') || lower.contains('distress')) {
      return siName.isNotEmpty
          ? 'මානසික අවදානම් දැනුම්දීම: $siName'
          : 'මානසික අවදානම් දැනුම්දීම';
    }
    if (lower.contains('doctor') || lower.contains('emergency')) {
      return siName.isNotEmpty
          ? 'හදිසි වෛද්‍ය අවධානය: $siName'
          : 'හදිසි වෛද්‍ය අවධානය';
    }
    return alert.title;
  }

  String _localizeAlertDescription(AlertItem alert, bool isSi) {
    if (!isSi) return alert.description;
    final rawName = (alert.residentName ?? '').trim();
    final siName = rawName.isNotEmpty
        ? SinhalaNameTransliterator.toSinhala(rawName, fallback: rawName)
        : 'නේවාසිකයා';
    final roomText = (alert.roomNo != null && alert.roomNo!.trim().isNotEmpty)
        ? ' (කාමරය ${alert.roomNo!.trim()})'
        : '';

    if (alert.cognitiveScore != null) {
      final scoreStr = '${alert.cognitiveScore!.toStringAsFixed(1)}/100';
      return '$siName$roomText ගේ මතක පරීක්ෂණ ලකුණු ($scoreStr) ඉහළ අවදානම් මට්ටමක් පෙන්වයි. ඉක්මන් භාරකරු පරීක්ෂාව සහ වෛද්‍ය අවධානය නිර්දේශ කෙරේ.';
    }
    final lower = alert.description.toLowerCase();
    if (lower.contains('emotional') || lower.contains('affect')) {
      return '$siName$roomText සඳහා මානසික සුවතා අවදානමක් හඳුනාගෙන ඇත. ඉක්මන් භාරකරු අවධානය නිර්දේශ කෙරේ.';
    }
    return alert.description;
  }

  String _localizeSeverity(String severity, bool isSi) {
    if (!isSi) return severity.toUpperCase();
    switch (severity.trim().toLowerCase()) {
      case 'high':
      case 'urgent':
        return 'ඉහළ';
      case 'moderate':
      case 'medium':
        return 'මධ්‍යම';
      case 'low':
        return 'අඩු';
      case 'reminder':
        return 'මතක් කිරීම';
      default:
        return severity;
    }
  }

  String _localizeTimestamp(String ts, bool isSi) {
    if (!isSi) return ts;
    if (ts.startsWith('Today,')) {
      return ts.replaceFirst('Today,', 'අද,');
    }
    if (ts == 'Recent Assessment') {
      return 'මෑත පරීක්ෂාව';
    }
    return ts;
  }

  Widget _buildAlertCard({
    required AlertItem alert,
    required String currentStaffName,
    required bool isSi,
  }) {
    final isUrgent =
        alert.severity.toLowerCase() == 'high' ||
        alert.title.contains('Urgent');
    final isAcknowledged = MockCarevoraData.acknowledgedAlertIds.contains(
      alert.id,
    );
    final attendanceEntry = MockCarevoraData.alertAttendanceLog[alert.id];
    final rawAttendedBy = (attendanceEntry?['by'] ?? '').trim();
    final attendedByDisplay = rawAttendedBy.isNotEmpty
        ? (isSi
              ? SinhalaNameTransliterator.toSinhala(
                  rawAttendedBy,
                  fallback: rawAttendedBy,
                )
              : rawAttendedBy)
        : null;
    final attendedAt = (attendanceEntry?['time'] ?? '').trim();
    final displayTitle = _localizeAlertTitle(alert, isSi);
    final displayDesc = _localizeAlertDescription(alert, isSi);
    final displaySeverity = _localizeSeverity(alert.severity, isSi);
    final displayTimestamp = _localizeTimestamp(alert.timestamp, isSi);
    final displayResidentName = alert.residentName != null
        ? (isSi
              ? SinhalaNameTransliterator.toSinhala(
                  alert.residentName!,
                  fallback: alert.residentName!,
                )
              : alert.residentName!)
        : null;

    final Color stripColor = isAcknowledged
        ? const Color(0xFF10B981)
        : (isUrgent ? const Color(0xFFE11D48) : const Color(0xFF6D28D9));
    final Color cardBg = isAcknowledged
        ? const Color(0xFFF8FFFC)
        : (isUrgent ? const Color(0xFFFFF8F9) : Colors.white);
    final Color cardBorder = isAcknowledged
        ? const Color(0xFFA7F3D0)
        : (isUrgent ? const Color(0xFFFECDD3) : const Color(0xFFE2E8F0));

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: cardBorder, width: 1.4),
        boxShadow: [
          BoxShadow(
            color: stripColor.withValues(alpha: 0.06),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(17),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _AnimatedAlertBellBox(
                        isAcknowledged: isAcknowledged,
                        isUrgent: isUrgent,
                        stripColor: stripColor,
                      ),
                      const SizedBox(width: 15),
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
                                  displayTitle,
                                  style: TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w900,
                                    color: isAcknowledged
                                        ? const Color(0xFF065F46)
                                        : (isUrgent
                                              ? const Color(0xFF881337)
                                              : const Color(0xFF1E1B4B)),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: stripColor,
                                    borderRadius: BorderRadius.circular(7),
                                  ),
                                  child: Text(
                                    isAcknowledged
                                        ? (isSi ? 'සලකා බැලුණි' : 'ATTENDED')
                                        : displaySeverity,
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(7),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        LucideIcons.clock,
                                        size: 11.5,
                                        color: Color(0xFF64748B),
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        displayTimestamp,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFF475569),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 7),
                            Text(
                              displayDesc,
                              style: const TextStyle(
                                fontSize: 13.5,
                                color: Color(0xFF475569),
                                height: 1.45,
                              ),
                            ),
                            if (displayResidentName != null ||
                                alert.roomNo != null ||
                                alert.cognitiveScore != null) ...[
                              const SizedBox(height: 11),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  if (displayResidentName != null)
                                    _buildDetailTag(
                                      icon: LucideIcons.user,
                                      label: displayResidentName,
                                      fg: const Color(0xFF4338CA),
                                      bg: const Color(0xFFEEF2FF),
                                    ),
                                  if (alert.roomNo != null)
                                    _buildDetailTag(
                                      icon: LucideIcons.doorClosed,
                                      label: isSi
                                          ? 'කාමරය ${alert.roomNo}'
                                          : 'Room ${alert.roomNo}',
                                      fg: const Color(0xFF0F766E),
                                      bg: const Color(0xFFCCFBF1),
                                    ),
                                  if (alert.residentAge != null)
                                    _buildDetailTag(
                                      icon: LucideIcons.calendar,
                                      label: isSi
                                          ? 'වයස ${alert.residentAge}'
                                          : 'Age ${alert.residentAge}${alert.residentGender != null ? ' • ${alert.residentGender}' : ''}',
                                      fg: const Color(0xFF475569),
                                      bg: const Color(0xFFF1F5F9),
                                    ),
                                  if (alert.cognitiveScore != null)
                                    _buildDetailTag(
                                      icon: LucideIcons.brain,
                                      label: isSi
                                          ? 'මතක ලකුණු: ${alert.cognitiveScore!.toStringAsFixed(1)} / 100'
                                          : 'Cognitive Score: ${alert.cognitiveScore!.toStringAsFixed(1)} / 100',
                                      fg: const Color(0xFF6D28D9),
                                      bg: const Color(0xFFEDE9FE),
                                    ),
                                  if (isAcknowledged)
                                    _buildDetailTag(
                                      icon: LucideIcons.userCheck,
                                      label: attendedByDisplay != null
                                          ? (isSi
                                                ? 'සලකා බැලුවේ: $attendedByDisplay${attendedAt.isNotEmpty ? ' • $attendedAt' : ''}'
                                                : 'Attended by $attendedByDisplay${attendedAt.isNotEmpty ? ' • $attendedAt' : ''}')
                                          : (isSi
                                                ? 'නිලධාරියෙකු විසින් සලකා බැලුණි'
                                                : 'Attended by Staff'),
                                      fg: const Color(0xFF047857),
                                      bg: const Color(0xFFD1FAE5),
                                    )
                                  else
                                    _buildDetailTag(
                                      icon: LucideIcons.clock,
                                      label: isSi
                                          ? 'භාරකරු අවධානය බලාපොරොත්තුවෙන්'
                                          : 'Awaiting Staff Response',
                                      fg: const Color(0xFFB45309),
                                      bg: const Color(0xFFFEF3C7),
                                    ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 14),
                      Material(
                        color: isAcknowledged
                            ? Colors.white
                            : const Color(0xFF6D28D9),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(
                            color: isAcknowledged
                                ? const Color(0xFFCBD5E1)
                                : const Color(0xFF6D28D9),
                            width: 1.3,
                          ),
                        ),
                        child: InkWell(
                          onTap: () =>
                              _toggleAcknowledge(alert.id, currentStaffName),
                          borderRadius: BorderRadius.circular(12),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  isAcknowledged
                                      ? LucideIcons.rotateCcw
                                      : LucideIcons.check,
                                  size: 14.5,
                                  color: isAcknowledged
                                      ? const Color(0xFF475569)
                                      : Colors.white,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  isAcknowledged
                                      ? (isSi ? 'නැවත ගන්න' : 'Reopen')
                                      : (isSi ? 'තහවුරු කරන්න' : 'Acknowledge'),
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                    color: isAcknowledged
                                        ? const Color(0xFF334155)
                                        : Colors.white,
                                  ),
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
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetailTag({
    required IconData icon,
    required String label,
    required Color fg,
    required Color bg,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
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

  Widget _buildLoadingState(bool isSi) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          const CircularProgressIndicator(color: AppColors.primary),
          const SizedBox(height: 14),
          Text(
            isSi
                ? 'සජීවී සායනික දැනුම්දීම් පරීක්ෂා කරමින්...'
                : 'Syncing live clinical notifications...',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: Color(0xFF475569),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState({
    required bool isSi,
    required String activeTab,
    required int attendedCount,
  }) {
    final bool isAttendedTab = activeTab == 'Attended';
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 46, horizontal: 28),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isAttendedTab
              ? const Color(0xFFDCD3F8)
              : const Color(0xFFA7F3D0),
          width: 1.2,
        ),
      ),
      child: Column(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: isAttendedTab
                  ? AppColors.lavenderBg
                  : const Color(0xFFECFDF5),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Icon(
              isAttendedTab ? LucideIcons.history : LucideIcons.shieldCheck,
              size: 28,
              color: isAttendedTab
                  ? AppColors.primary
                  : const Color(0xFF059669),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            isAttendedTab
                ? (isSi
                      ? 'තවම සලකා බැලූ ඉතිහාසයක් නැත'
                      : 'No Attended Alerts in History Yet')
                : (isSi
                      ? 'සියලුම දැනුම්දීම් සලකා බලා අවසන්!'
                      : 'All Clear — No Pending Clinical Alerts'),
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w900,
              color: Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 5),
          Text(
            isAttendedTab
                ? (isSi
                      ? 'නිලධාරීන් විසින් තහවුරු කරන දැනුම්දීම් දිනය හා වෙලාව සමඟ මෙහි සටහන් වේ.'
                      : 'Acknowledged resident alerts will appear here with staff name, date, and time.')
                : (isSi
                      ? 'දැනට හදිසි අවධානය අවශ්‍ය නොවිසඳුණු දැනුම්දීම් කිසිවක් නැත.'
                      : 'All active resident alerts have been attended or are currently stable.'),
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Color(0xFF64748B),
            ),
            textAlign: TextAlign.center,
          ),
          if (!isAttendedTab && attendedCount > 0) ...[
            const SizedBox(height: 16),
            Material(
              color: const Color(0xFFECFDF5),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: const BorderSide(color: Color(0xFF6EE7B7), width: 1.3),
              ),
              child: InkWell(
                onTap: () => setState(() => _selectedFilter = 'Attended'),
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 9,
                  ),
                  child: Text(
                    isSi
                        ? 'සලකා බැලූ ඉතිහාසය බලන්න ($attendedCount)'
                        : 'View Attended History ($attendedCount)',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF047857),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMetricCard({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color accent,
    required List<Color> gradient,
    required Color borderColor,
  }) {
    return _LiquidGlassAnimatedCard(
      index: title.length % 3,
      borderRadius: 18,
      accentColor: accent,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white.withValues(alpha: 0.86),
              const Color(0xFFF6F2FF).withValues(alpha: 0.72),
            ],
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.85),
            width: 1.2,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.11),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: accent.withValues(alpha: 0.22)),
              ),
              child: Icon(icon, color: accent, size: 22),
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
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    value,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: AppColors.navy,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.muted,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterPill({
    required String keyVal,
    required String label,
    required int count,
    required Color accent,
  }) {
    final isSelected = _effectiveFilter == keyVal;
    final IconData pillIcon = switch (keyVal) {
      'Urgent' => LucideIcons.alertTriangle,
      'Attended' => LucideIcons.checkCircle2,
      _ => LucideIcons.clock,
    };

    return InkWell(
      onTap: () => setState(() => _selectedFilter = keyVal),
      borderRadius: BorderRadius.circular(13),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: isSelected ? accent : Colors.white,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: isSelected ? accent : const Color(0xFFDCD3F8),
            width: 1.2,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(pillIcon, size: 14, color: isSelected ? Colors.white : accent),
            const SizedBox(width: 7),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: isSelected ? Colors.white : AppColors.navy,
              ),
            ),
            const SizedBox(width: 7),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: isSelected
                    ? Colors.white.withValues(alpha: 0.22)
                    : accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w900,
                  color: isSelected ? Colors.white : accent,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Subtle transparent liquid-glass frame + staggered entrance & hover animation
/// for Alerts & Clinical Notifications cards.
class _LiquidGlassAnimatedCard extends StatefulWidget {
  final int index;
  final double borderRadius;
  final Color? accentColor;
  final Widget child;

  const _LiquidGlassAnimatedCard({
    required this.index,
    required this.borderRadius,
    this.accentColor,
    required this.child,
  });

  @override
  State<_LiquidGlassAnimatedCard> createState() =>
      _LiquidGlassAnimatedCardState();
}

class _LiquidGlassAnimatedCardState extends State<_LiquidGlassAnimatedCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final accent = widget.accentColor ?? AppColors.primary;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: reduceMotion ? 1.0 : 0.0, end: 1.0),
        duration: Duration(
          milliseconds: reduceMotion ? 0 : 280 + (widget.index % 6) * 55,
        ),
        curve: Curves.easeOutCubic,
        builder: (context, t, child) {
          return Opacity(
            opacity: t.clamp(0.0, 1.0),
            child: Transform.translate(
              offset: Offset(0, (1.0 - t) * 12.0),
              child: child,
            ),
          );
        },
        child: AnimatedContainer(
          duration: Duration(milliseconds: reduceMotion ? 0 : 190),
          curve: Curves.easeOutCubic,
          transform: Matrix4.translationValues(
            0,
            (_hovered && !reduceMotion) ? -3.0 : 0.0,
            0,
          ),
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.borderRadius + 4),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withValues(alpha: 0.72),
                const Color(0xFFEDE8FF).withValues(alpha: 0.45),
                Colors.white.withValues(alpha: 0.58),
              ],
            ),
            border: Border.all(
              color: _hovered
                  ? accent.withValues(alpha: 0.45)
                  : const Color(0xFFDCD3F8).withValues(alpha: 0.85),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: (_hovered ? accent : AppColors.navy).withValues(
                  alpha: _hovered ? 0.12 : 0.05,
                ),
                blurRadius: _hovered ? 22 : 14,
                offset: Offset(0, _hovered ? 8 : 4),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(widget.borderRadius),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Clean flat CAREVORA page background matching Analytics Dashboard.
class _AlertsClinicalBackdrop extends StatelessWidget {
  final bool hasUrgent;

  const _AlertsClinicalBackdrop({required this.hasUrgent});

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(color: AppColors.page);
  }
}

class _AnimatedAlertBellBox extends StatefulWidget {
  final bool isAcknowledged;
  final bool isUrgent;
  final Color stripColor;
  final IconData? overrideIcon;

  const _AnimatedAlertBellBox({
    required this.isAcknowledged,
    required this.isUrgent,
    required this.stripColor,
    this.overrideIcon,
  });

  @override
  State<_AnimatedAlertBellBox> createState() => _AnimatedAlertBellBoxState();
}

class _AnimatedAlertBellBoxState extends State<_AnimatedAlertBellBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();
  }

  @override
  void didUpdateWidget(covariant _AnimatedAlertBellBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final shouldAnimate = !disableAnimations;

    final iconData =
        widget.overrideIcon ??
        (widget.isAcknowledged
            ? LucideIcons.checkCheck
            : (widget.isUrgent ? LucideIcons.bellRing : LucideIcons.info));

    if (!shouldAnimate) {
      return Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: widget.stripColor.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Icon(iconData, color: widget.stripColor, size: 21),
      );
    }

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = _controller.value;
        // Ringing shake in the first 60% of the cycle, calm pause in the rest
        final phase = (t * 8.0) % 1.0;
        final wave = phase < 0.25
            ? phase * 4.0
            : (phase < 0.75 ? 2.0 - phase * 4.0 : phase * 4.0 - 4.0);
        final shakeAngle = t < 0.6 ? 0.24 * (1.0 - t / 0.6) * wave : 0.0;
        // Smoothly pulse box color opacity as the bell rings
        final pulse = t < 0.5 ? (t / 0.5) : (1.0 - (t - 0.5) / 0.5);
        final bgAlpha = 0.10 + (0.24 * pulse);
        final borderAlpha = 0.18 + (0.38 * pulse);

        return Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: widget.stripColor.withValues(alpha: bgAlpha),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: widget.stripColor.withValues(alpha: borderAlpha),
            ),
          ),
          child: Transform.rotate(
            angle: shakeAngle,
            alignment: Alignment.topCenter,
            child: Icon(iconData, color: widget.stripColor, size: 21),
          ),
        );
      },
    );
  }
}
