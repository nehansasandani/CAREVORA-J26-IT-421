import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/localization/app_language.dart';
import '../../../core/theme/app_colors.dart';
import '../../auth/application/auth_controller.dart';
import '../application/ai_behaviour_analysis_service.dart';
import '../application/automatic_facial_capture_service.dart';
import '../application/behaviour_patterns_service.dart';
import '../application/social_audit_service.dart';
import '../domain/ai_behaviour_models.dart';
import 'widgets/behaviour_patterns/ai_behaviour_history_tab.dart';
import 'widgets/behaviour_patterns/ai_indicator_cards.dart';
import 'widgets/behaviour_patterns/ai_live_camera_tab.dart';
import 'widgets/behaviour_patterns/ai_video_upload_tab.dart';

/// Independent AI Behaviour Analysis Page (Live Camera + Uploaded Video + History).
///
/// Strictly separated from existing Facial Emotion AI, Voice Analysis, RALPA,
/// Emotional Wellness, Social Audit, and manual Behaviour Patterns checklists.
class AiBehaviourAnalysisPage extends ConsumerStatefulWidget {
  final String? initialResidentId;
  final FacialCameraAdapter? cameraAdapterOverride;
  final Future<PickedVideoPayload?> Function()? videoPickerOverride;
  final Future<AiBehaviourAnalysisReport> Function({
    required int residentId,
    required String sessionId,
    required Uint8List jpegBytes,
    required double frameTimestampSec,
    required String userRole,
    required bool consentGranted,
    bool finalize,
    String? token,
  })? liveFrameAnalyzerOverride;
  final Future<AiBehaviourAnalysisReport> Function({
    required int residentId,
    required String filename,
    required Uint8List videoBytes,
    required String userRole,
    required bool consentGranted,
    double sampleFps,
    bool retainRawVideo,
    String? token,
  })? videoAnalyzerOverride;

  const AiBehaviourAnalysisPage({
    super.key,
    this.initialResidentId,
    this.cameraAdapterOverride,
    this.videoPickerOverride,
    this.liveFrameAnalyzerOverride,
    this.videoAnalyzerOverride,
  });

  @override
  ConsumerState<AiBehaviourAnalysisPage> createState() =>
      _AiBehaviourAnalysisPageState();
}

class _AiBehaviourAnalysisPageState
    extends ConsumerState<AiBehaviourAnalysisPage> {
  // 0 = Live Camera, 1 = Upload Video, 2 = Behaviour Analysis History
  int _activeTabIndex = 0;

  List<ResidentAuditDirectoryItem> _residents = [];
  int _selectedResidentId = 1;
  bool _isBootstrapping = true;
  bool _isLoadingHistory = false;
  String? _historyError;
  AiBehaviourHistoryBundle? _historyBundle;
  SeparatedResidentProvenanceView? _provenanceView;

  @override
  void initState() {
    super.initState();
    if (widget.initialResidentId != null) {
      final parsed = int.tryParse(widget.initialResidentId!);
      if (parsed != null) _selectedResidentId = parsed;
    }
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    final auth = ref.read(authProvider).state;
    final residents =
        await BehaviourPatternsService.fetchResidents(token: auth.token);
    if (mounted) {
      setState(() {
        _residents = residents;
        if (residents.isNotEmpty &&
            !residents.any((r) => r.residentId == _selectedResidentId)) {
          _selectedResidentId = residents.first.residentId;
        }
        _isBootstrapping = false;
      });
    }
    await _loadResidentData();
  }

  Future<void> _loadResidentData() async {
    final auth = ref.read(authProvider).state;
    if (!auth.isCaregiver && !auth.isDoctor) return;
    final role = auth.isDoctor ? 'doctor' : 'caregiver';

    setState(() {
      _isLoadingHistory = true;
      _historyError = null;
    });

    AiBehaviourHistoryBundle? bundle;
    String? histErr;
    try {
      bundle = await AiBehaviourAnalysisService.fetchResidentHistory(
        residentId: _selectedResidentId,
        userRole: role,
        token: auth.token,
      );
    } catch (e) {
      histErr = e.toString();
    }

    final prov = await AiBehaviourAnalysisService.loadSeparatedProvenance(
      residentId: _selectedResidentId,
      userRole: role,
      token: auth.token,
    );

    if (mounted) {
      setState(() {
        _historyBundle = bundle;
        _historyError = histErr;
        _provenanceView = prov;
        _isLoadingHistory = false;
      });
    }
  }

  Future<void> _onDeleteAnalysis(String analysisId) async {
    final auth = ref.read(authProvider).state;
    final role = auth.isDoctor ? 'doctor' : 'caregiver';
    final deleted = await AiBehaviourAnalysisService.deleteAnalysis(
      analysisId: analysisId,
      userRole: role,
      token: auth.token,
    );
    if (deleted) {
      await _loadResidentData();
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider).state;
    final si = ref.watch(languageProvider).isSinhala;

    // Role restriction: strictly Caregiver & Doctor accounts only
    if (!auth.isCaregiver && !auth.isDoctor) {
      return Container(
        color: AppColors.lavenderBg,
        padding: const EdgeInsets.all(24),
        child: Center(
          child: Container(
            constraints: const BoxConstraints(maxWidth: 460),
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  LucideIcons.shieldAlert,
                  size: 32,
                  color: AppColors.primary,
                ),
                const SizedBox(height: 12),
                Text(
                  si
                      ? 'භාරකරුවන් සහ වෛද්‍යවරුන් සඳහා පමණි'
                      : 'Caregiver & Doctor Access Only',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  si
                      ? 'AI කැමරා/වීඩියෝ හැසිරීම් විශ්ලේෂණ මෙවලම වෙත ප්‍රවේශ විය හැක්කේ සත්කාරක හා වෛද්‍ය ගිණුම් හරහා පමණි.'
                      : 'AI Behaviour Analysis (Live Camera & Video Upload) is restricted to authorized Caregiver and Doctor accounts.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.body,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: () => context.go('/dashboard/elder-home'),
                  icon: const Icon(LucideIcons.arrowLeft, size: 16),
                  label: Text(si ? 'මුල් පිටුවට' : 'Return Home'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final roleStr = auth.isDoctor ? 'doctor' : 'caregiver';
    final selectedResident = _residents.isEmpty
        ? null
        : _residents.firstWhere(
            (r) => r.residentId == _selectedResidentId,
            orElse: () => _residents.first,
          );
    final resName = selectedResident?.name ?? 'Resident #$_selectedResidentId';

    return Container(
      color: AppColors.lavenderBg,
      child: _isBootstrapping
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1220),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // 1. Carevora Purple Header + Resident Picker + Back to Behaviour Patterns Link
                      Container(
                        padding: const EdgeInsets.all(22),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [AppColors.primary, AppColors.primaryDeep],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: [
                            BoxShadow(
                              color:
                                  AppColors.primaryDeep.withValues(alpha: 0.24),
                              blurRadius: 22,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 14,
                          runSpacing: 12,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 50,
                                  height: 50,
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: const Icon(
                                    LucideIcons.scanSearch,
                                    color: Colors.white,
                                    size: 25,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        si
                                            ? 'AI හැසිරීම් විශ්ලේෂණය (Live Camera & Video)'
                                            : 'AI Behaviour Analysis (Camera & Video)',
                                        style: const TextStyle(
                                          fontSize: 20,
                                          fontWeight: FontWeight.w900,
                                          color: Colors.white,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        si
                                            ? 'MediaPipe Pose & Hands මගින් ඉරියව්, ශරීර චලන සහ අත් චලන නිරීක්ෂණ දර්ශක (වෛද්‍ය රෝග විනිශ්චයක් නොවේ).'
                                            : 'Geometric & temporal MediaPipe Pose/Hands indicators across posture, movement & hand gestures (non-diagnostic).',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: Colors.white
                                              .withValues(alpha: 0.90),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                if (_residents.isNotEmpty)
                                  Container(
                                    constraints:
                                        const BoxConstraints(maxWidth: 250),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                    decoration: BoxDecoration(
                                      color:
                                          Colors.white.withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: Colors.white
                                            .withValues(alpha: 0.30),
                                      ),
                                    ),
                                    child: DropdownButtonHideUnderline(
                                      child: DropdownButton<int>(
                                        isExpanded: true,
                                        value: _selectedResidentId,
                                        dropdownColor: AppColors.primaryDeep,
                                        iconEnabledColor: Colors.white,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.white,
                                        ),
                                        items: _residents
                                            .map(
                                              (r) => DropdownMenuItem<int>(
                                                value: r.residentId,
                                                child: Text(
                                                  '${r.name} (Rm ${r.roomNumber})',
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ),
                                            )
                                            .toList(),
                                        onChanged: (val) {
                                          if (val != null) {
                                            setState(
                                              () => _selectedResidentId = val,
                                            );
                                            _loadResidentData();
                                          }
                                        },
                                      ),
                                    ),
                                  ),
                                OutlinedButton.icon(
                                  onPressed: () =>
                                      context.go('/dashboard/behaviour-patterns'),
                                  icon: const Icon(
                                    LucideIcons.clipboardCheck,
                                    size: 15,
                                  ),
                                  label: Text(
                                    si
                                        ? 'සත්කාරක Checklist / Quiz'
                                        : 'Manual Checklist & Quiz',
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: Colors.white,
                                    side: BorderSide(
                                      color:
                                          Colors.white.withValues(alpha: 0.50),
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
                      const SizedBox(height: 14),

                      // 2. Strictly Separated 4-Source Provenance View
                      if (_provenanceView != null) ...[
                        SeparatedProvenanceGrid(
                          view: _provenanceView!,
                          isSinhala: si,
                        ),
                        const SizedBox(height: 14),
                      ],

                      // 3. Clean 3-Tab Switcher (Live Camera | Upload Video | History)
                      _buildTabs(si),
                      const SizedBox(height: 14),

                      // 4. Tab Content
                      if (_activeTabIndex == 0)
                        AiLiveCameraTab(
                          key: ValueKey('cam-$_selectedResidentId'),
                          residentId: _selectedResidentId,
                          residentName: resName,
                          userRole: roleStr,
                          authToken: auth.token,
                          cameraAdapter: widget.cameraAdapterOverride,
                          frameAnalyzer: widget.liveFrameAnalyzerOverride,
                          onReportCompleted: (_) => _loadResidentData(),
                          isSinhala: si,
                        )
                      else if (_activeTabIndex == 1)
                        AiVideoUploadTab(
                          key: ValueKey('vid-$_selectedResidentId'),
                          residentId: _selectedResidentId,
                          residentName: resName,
                          userRole: roleStr,
                          authToken: auth.token,
                          videoPickerOverride: widget.videoPickerOverride,
                          videoAnalyzer: widget.videoAnalyzerOverride,
                          onReportCompleted: (_) => _loadResidentData(),
                          isSinhala: si,
                        )
                      else
                        AiBehaviourHistoryTab(
                          historyBundle: _historyBundle,
                          isLoading: _isLoadingHistory,
                          errorMessage: _historyError,
                          onRefresh: _loadResidentData,
                          onDeleteAnalysis: _onDeleteAnalysis,
                          isSinhala: si,
                        ),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildTabs(bool si) {
    final tabs = [
      (icon: LucideIcons.video, label: si ? 'සජීවී කැමරාව (Live Camera)' : 'Live Camera'),
      (icon: LucideIcons.upload, label: si ? 'වීඩියෝ උඩුගත කිරීම (Upload Video)' : 'Upload Video'),
      (
        icon: LucideIcons.history,
        label: si
            ? 'හැසිරීම් විශ්ලේෂණ ඉතිහාසය'
            : 'Behaviour Analysis History',
      ),
    ];

    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: List.generate(tabs.length, (i) {
        final active = _activeTabIndex == i;
        return InkWell(
          onTap: () => setState(() => _activeTabIndex = i),
          borderRadius: BorderRadius.circular(14),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            decoration: BoxDecoration(
              color: active ? AppColors.primary : Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: active ? AppColors.primary : AppColors.border,
                width: 1.4,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  tabs[i].icon,
                  size: 16,
                  color: active ? Colors.white : AppColors.primary,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    tabs[i].label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: active ? Colors.white : AppColors.navy,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      }),
    );
  }
}
