import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/localization/app_language.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/carevora_avatar.dart';
import '../../auth/application/auth_controller.dart';
import '../application/lab_scanner_service.dart';
import '../domain/lab_scan_models.dart';

/// Independent Lab Report Scanner — Modern 3-Step Clinical AI Wizard:
///   • Hub Screen: Choose a resident (shows live latest Lab Risk badge per resident)
///   • Step 1: Focused OCR Scanner Dropzone (Image / Camera / Paste Text / Sri Lankan Samples)
///   • Step 2: Dedicated Side-by-Side OCR Verification & Editing Panel
///   • Step 3: Full-Page Hybrid Clinical + ML Risk Dashboard & Bilingual Recommendations
///   • History Tab: Resident longitudinal wellness chart & saved scan reports
class LabScannerPage extends ConsumerStatefulWidget {
  final int? initialResidentId;

  const LabScannerPage({super.key, this.initialResidentId});

  @override
  ConsumerState<LabScannerPage> createState() => _LabScannerPageState();
}

class _LabScannerPageState extends ConsumerState<LabScannerPage> {
  final ImagePicker _picker = ImagePicker();
  final ScrollController _scrollController = ScrollController();
  final Map<String, TextEditingController> _bioControllers = {
    for (final spec in kLabBiomarkerSpecs) spec.key: TextEditingController(),
  };
  final TextEditingController _ageController = TextEditingController();

  List<LabResidentOption> _residents = const [];
  Map<int, ResidentLabSnapshot> _snapshotsByResidentId = {};
  int? _selectedResidentId;
  String _selectedSex = 'female';
  bool _ageFromOcr = false;
  bool _sexFromOcr = false;

  // View mode when a resident is selected: 0 = Wizard Flow, 1 = History & Trends
  int _activeTab = 0;

  // True 3-Step Wizard step: 0 = Upload/Scan, 1 = Verify OCR Values, 2 = Risk & Recommendations
  int _wizardStep = 0;

  // OCR & review state
  Uint8List? _uploadedImageBytes;
  String? _sourceFileName;
  LabOcrExtractResult? _ocrResult;
  Map<String, LabOcrItem> _ocrItemsByKey = {};
  bool _extractingOcr = false;
  bool _showRawOcr = false;

  // Analysis & history state
  bool _loadingResidents = true;
  bool _analyzing = false;
  bool _loadingHistory = false;
  int _historyRequestSeq = 0;
  LabScanReportRecord? _activeReport;
  List<LabScanReportRecord> _history = const [];
  List<LabSampleReport> _samples = const [];
  String _recFilter = 'all';
  String? _errorMessage;

  ProviderSubscription<AuthNotifier>? _authSub;
  bool _initTriggered = false;

  static const Color _brandPurple = AppColors.primary; // #6C3FC5
  static const Color _brandViolet = Color(0xFF7C3AED);
  static const Color _brandIndigo = Color(0xFF4F46E5);
  static const Color _brandTeal = Color(0xFF0D9488);

  String? get _token => ref.read(authProvider).state.token;

  LabResidentOption? get _selectedResident {
    final id = _selectedResidentId;
    if (id == null) return null;
    return _residents.where((r) => r.id == id).firstOrNull;
  }

  @override
  void initState() {
    super.initState();
    if (_token != null) {
      _kickoffLoad();
    } else {
      _authSub = ref.listenManual(authProvider, (_, next) {
        if (next.state.token != null) _kickoffLoad();
      });
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) _kickoffLoad();
      });
    }
  }

  void _kickoffLoad() {
    if (_initTriggered) return;
    _initTriggered = true;
    _authSub?.close();
    _loadInitialData();
  }

  @override
  void dispose() {
    _authSub?.close();
    _scrollController.dispose();
    _ageController.dispose();
    for (final c in _bioControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    final token = _token;
    final results = await Future.wait([
      LabScannerService.fetchResidents(token: token),
      LabScannerService.fetchSamples(token: token),
      LabScannerService.fetchFacilitySummary(token: token),
    ]);
    if (!mounted) return;

    final residents = results[0] as List<LabResidentOption>;
    final samples = results[1] as List<LabSampleReport>;
    final facilitySummary = results[2] as LabFacilitySummary?;

    final snapMap = <int, ResidentLabSnapshot>{};
    if (facilitySummary != null) {
      for (final s in facilitySummary.residentSnapshots) {
        snapMap[s.residentId] = s;
      }
    }

    int? initialSelected;
    if (widget.initialResidentId != null &&
        residents.any((r) => r.id == widget.initialResidentId)) {
      initialSelected = widget.initialResidentId;
    }

    setState(() {
      _residents = residents;
      _samples = samples;
      _snapshotsByResidentId = snapMap;
      _selectedResidentId = initialSelected;
      _wizardStep = 0;
      _loadingResidents = false;
    });

    if (initialSelected != null) {
      _syncResidentDemographics(initialSelected);
      await _loadResidentHistory(initialSelected);
    }
  }

  Future<void> _refreshFacilitySnapshots() async {
    final summary = await LabScannerService.fetchFacilitySummary(token: _token);
    if (!mounted || summary == null) return;
    setState(() {
      _snapshotsByResidentId = {
        for (final s in summary.residentSnapshots) s.residentId: s,
      };
    });
  }

  void _syncResidentDemographics(int residentId) {
    final match = _residents.where((r) => r.id == residentId).firstOrNull;
    if (match?.age != null) {
      _ageController.text = match!.age.toString();
    } else {
      _ageController.clear();
    }
  }

  void _scrollToTop() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOut,
      );
    }
  }

  /// Switch resident cleanly: resets entire wizard state so previous resident's data never leaks.
  Future<void> _onSelectResident(int? id) async {
    if (id == _selectedResidentId) return;

    for (final c in _bioControllers.values) {
      c.clear();
    }
    _ageController.clear();

    setState(() {
      _selectedResidentId = id;
      _selectedSex = 'female';
      _ageFromOcr = false;
      _sexFromOcr = false;
      _activeTab = 0;
      _wizardStep = 0;
      _uploadedImageBytes = null;
      _sourceFileName = null;
      _ocrResult = null;
      _ocrItemsByKey = {};
      _extractingOcr = false;
      _showRawOcr = false;
      _activeReport = null;
      _history = const [];
      _recFilter = 'all';
      _errorMessage = null;
      _loadingHistory = id != null;
    });

    _scrollToTop();

    if (id != null) {
      _syncResidentDemographics(id);
      await _loadResidentHistory(id);
    }
  }

  Future<void> _loadResidentHistory(int residentId) async {
    final reqSeq = ++_historyRequestSeq;
    if (mounted) {
      setState(() => _loadingHistory = true);
    }
    final list = await LabScannerService.fetchResidentHistory(
      residentId: residentId,
      token: _token,
    );
    if (!mounted || reqSeq != _historyRequestSeq || _selectedResidentId != residentId) {
      return;
    }
    setState(() {
      _history = list;
      _loadingHistory = false;
    });
  }

  /// Always resets form + OCR and returns cleanly to Step 1 (Upload/Scan).
  void _startFreshScan() {
    for (final c in _bioControllers.values) {
      c.clear();
    }
    setState(() {
      _activeTab = 0;
      _wizardStep = 0;
      _uploadedImageBytes = null;
      _sourceFileName = null;
      _ocrResult = null;
      _ocrItemsByKey = {};
      _ageFromOcr = false;
      _sexFromOcr = false;
      _activeReport = null;
      _errorMessage = null;
      _showRawOcr = false;
      _recFilter = 'all';
    });
    if (_selectedResidentId != null) {
      _syncResidentDemographics(_selectedResidentId!);
    }
    _scrollToTop();
  }

  // ------------------------------------------------------------------ OCR actions

  Future<void> _pickAndExtractImage(ImageSource source) async {
    if (_selectedResidentId == null) return;
    try {
      final picked = await _picker.pickImage(source: source, imageQuality: 92);
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      final filename = picked.name.isNotEmpty ? picked.name : 'lab_report.jpg';

      setState(() {
        _uploadedImageBytes = bytes;
        _sourceFileName = filename;
        _extractingOcr = true;
        _errorMessage = null;
        _activeReport = null;
      });

      final ocr = await LabScannerService.extractFromBytes(
        bytes: bytes,
        filename: filename,
        token: _token,
      );
      if (!mounted) return;
      _applyOcrAndAdvance(ocr);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _extractingOcr = false;
        _errorMessage = e.toString();
      });
    }
  }

  Future<void> _openPasteTextDialog(bool isSi) async {
    if (_selectedResidentId == null) return;
    final controller = TextEditingController();
    final raw = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(isSi ? 'රසායනාගාර වාර්තා පෙළ අලවන්න' : 'Paste Lab Report Text'),
        content: SizedBox(
          width: 480,
          child: TextField(
            controller: controller,
            maxLines: 10,
            decoration: InputDecoration(
              hintText:
                  'Age / Sex: 72 Yrs / Male\nFasting Blood Sugar 138 mg/dL\nHbA1c 7.1 %\nLDL Cholesterol 154 mg/dL\nSerum Creatinine 1.3 mg/dL',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(isSi ? 'අවලංගු කරන්න' : 'Cancel'),
          ),
          ElevatedButton.icon(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            style: ElevatedButton.styleFrom(backgroundColor: _brandPurple, foregroundColor: Colors.white),
            icon: const Icon(LucideIcons.scanText, size: 16),
            label: Text(isSi ? 'අගයන් ලබා ගන්න' : 'Extract Values'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (raw == null || raw.isEmpty) return;

    setState(() {
      _uploadedImageBytes = null;
      _sourceFileName = 'Pasted Lab Report';
      _extractingOcr = true;
      _errorMessage = null;
      _activeReport = null;
    });

    try {
      final ocr = await LabScannerService.parseRawText(rawText: raw, token: _token);
      if (!mounted) return;
      _applyOcrAndAdvance(ocr);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _extractingOcr = false;
        _errorMessage = e.toString();
      });
    }
  }

  void _applySampleReport(LabSampleReport sample) {
    final syntheticOcr = LabOcrExtractResult(
      filename: sample.title,
      sourceType: 'sample',
      engine: 'carevora_parser',
      detectedCount: sample.detectedCount,
      panelsDetected: sample.items.map((e) => e.panel).toSet().toList(),
      extractedAge: sample.extractedAge,
      extractedSex: sample.extractedSex,
      biomarkers: sample.biomarkers,
      items: sample.items,
      warnings: sample.warnings,
      rawText: sample.rawText,
    );
    setState(() {
      _uploadedImageBytes = null;
      _sourceFileName = sample.title;
      _activeReport = null;
      _errorMessage = null;
    });
    _applyOcrAndAdvance(syntheticOcr);
  }

  void _applyOcrAndAdvance(LabOcrExtractResult ocr) {
    for (final c in _bioControllers.values) {
      c.clear();
    }
    final byKey = <String, LabOcrItem>{};
    for (final item in ocr.items) {
      byKey[item.key] = item;
      final ctrl = _bioControllers[item.key];
      if (ctrl != null) {
        ctrl.text = item.value % 1 == 0
            ? item.value.toStringAsFixed(0)
            : item.value.toString();
      }
    }
    bool ageDetected = false;
    bool sexDetected = false;
    if (ocr.extractedAge != null) {
      _ageController.text = ocr.extractedAge.toString();
      ageDetected = true;
    } else if (_selectedResidentId != null) {
      _syncResidentDemographics(_selectedResidentId!);
    }
    if (ocr.extractedSex == 'male' || ocr.extractedSex == 'female') {
      _selectedSex = ocr.extractedSex!;
      sexDetected = true;
    }
    setState(() {
      _ocrResult = ocr;
      _ocrItemsByKey = byKey;
      _ageFromOcr = ageDetected;
      _sexFromOcr = sexDetected;
      _extractingOcr = false;
      _wizardStep = 1; // Advance cleanly to Step 2 (Verification)!
    });
    _scrollToTop();
  }

  Map<String, double> _collectEnteredBiomarkers() {
    final map = <String, double>{};
    for (final spec in kLabBiomarkerSpecs) {
      final raw = _bioControllers[spec.key]?.text.trim() ?? '';
      if (raw.isEmpty) continue;
      final parsed = double.tryParse(raw.replaceAll(',', '.'));
      if (parsed != null && parsed >= 0) {
        map[spec.key] = parsed;
      }
    }
    return map;
  }

  Future<void> _runHybridAnalysis(bool isSi) async {
    final residentId = _selectedResidentId;
    if (residentId == null) return;

    final biomarkers = _collectEnteredBiomarkers();
    if (biomarkers.isEmpty) {
      setState(() => _errorMessage = isSi
          ? 'අවම වශයෙන් එක් රසායනාගාර අගයක්වත් ඇතුළත් කරන්න.'
          : 'Please enter or scan at least one biomarker value.');
      return;
    }

    setState(() {
      _analyzing = true;
      _errorMessage = null;
    });

    try {
      final age = double.tryParse(_ageController.text.trim());
      final saved = await LabScannerService.analyzeAndSave(
        residentId: residentId,
        biomarkers: biomarkers,
        age: age,
        sex: _selectedSex,
        sourceFileName: _sourceFileName ?? 'Lab Report Scan',
        token: _token,
      );
      if (!mounted || _selectedResidentId != residentId) return;
      setState(() {
        _activeReport = saved;
        _analyzing = false;
        _recFilter = 'all';
        _wizardStep = 2; // Advance cleanly to Step 3 (Risk & Recommendations)!
      });
      _scrollToTop();
      await Future.wait([
        _loadResidentHistory(residentId),
        _refreshFacilitySnapshots(),
      ]);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _analyzing = false;
        _errorMessage = e.toString();
      });
    }
  }

  // ------------------------------------------------------------------ Main Build

  @override
  Widget build(BuildContext context) {
    final isSi = ref.watch(languageProvider).isSinhala;
    final width = MediaQuery.of(context).size.width;
    final isWide = width >= 980;

    return Scaffold(
      backgroundColor: AppColors.dashboardBg,
      body: Stack(
        children: [
          const Positioned.fill(
            child: IgnorePointer(
              child: _LabScannerAnimatedBackdrop(),
            ),
          ),
          SingleChildScrollView(
            controller: _scrollController,
            padding: EdgeInsets.symmetric(horizontal: isWide ? 28 : 16, vertical: 20),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1240),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildFullWidthHeader(isSi, isWide),
                    const SizedBox(height: 18),
                    if (_errorMessage != null) ...[
                      _buildErrorBanner(_errorMessage!),
                      const SizedBox(height: 14),
                    ],
                    if (_selectedResidentId == null)
                      _buildResidentHubGrid(isSi)
                    else ...[
                      _buildSelectedResidentBar(isSi),
                      const SizedBox(height: 16),
                      if (_activeTab == 1)
                        _buildHistoryAndTrendsTab(isSi, isWide)
                      else ...[
                        _buildInteractiveWizardStepper(isSi),
                        const SizedBox(height: 18),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 240),
                          child: _wizardStep == 0
                              ? KeyedSubtree(
                                  key: const ValueKey('step_0'),
                                  child: _buildStep1UploadDropzone(isSi, isWide),
                                )
                              : _wizardStep == 1
                                  ? KeyedSubtree(
                                      key: const ValueKey('step_1'),
                                      child: _buildStep2VerificationView(isSi, isWide),
                                    )
                                  : KeyedSubtree(
                                      key: const ValueKey('step_2'),
                                      child: _activeReport != null
                                          ? _buildStep3RiskDashboard(_activeReport!, isSi, isWide)
                                          : _buildStep1UploadDropzone(isSi, isWide),
                                    ),
                        ),
                      ],
                    ],
                    const SizedBox(height: 36),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------ Full-Width Header

  Widget _buildFullWidthHeader(bool isSi, bool isWide) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF4C1D95), _brandPurple, _brandViolet, Color(0xFF0D9488)],
          stops: [0.0, 0.35, 0.72, 1.0],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: _brandPurple.withValues(alpha: 0.22),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
            ),
            child: const Icon(LucideIcons.scanText, color: Colors.white, size: 28),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isSi ? 'රසායනාගාර වාර්තා ස්කෑනරය (OCR)' : 'Lab Report Scanner & Clinical AI',
                  style: AppTextStyles.h2.copyWith(color: Colors.white, fontSize: isWide ? 22 : 18),
                ),
                const SizedBox(height: 4),
                Text(
                  isSi
                      ? 'OCR අගයන් ලබා ගැනීම • Hybrid ML + වෛද්‍ය අවදානම් විශ්ලේෂණය • සත්කාර නිර්දේශ'
                      : 'OCR Biomarker Extraction • Hybrid Clinical Guidelines + ML Risk Engine • Care Recommendations',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: 12.5),
                ),
              ],
            ),
          ),
          if (isWide) ...[
            const SizedBox(width: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: Colors.white.withValues(alpha: 0.32)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(LucideIcons.sparkles, size: 14, color: Colors.white),
                  const SizedBox(width: 7),
                  Text(
                    isSi ? 'Hybrid AI • සැබෑ OCR' : 'Hybrid ML + Clinical Rules',
                    style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ------------------------------------------------------------------ Resident Hub (Unselected State)

  Widget _buildResidentHubGrid(bool isSi) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: _glassCardDeco(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(LucideIcons.users, color: _brandPurple, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isSi ? 'රසායනාගාර පරීක්ෂාව සඳහා නේවාසිකයා තෝරන්න' : 'Choose a Resident to Scan or Review Lab Reports',
                      style: AppTextStyles.h3.copyWith(fontSize: 17, color: AppColors.navy),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      isSi
                          ? 'ඔබගේ වැඩිහිටි නිවාසයේ නේවාසිකයන්ගේ නවතම රසායනාගාර තත්ත්වය පහතින් දැක්වේ.'
                          : 'Click any resident card below to open their dedicated 3-step OCR Lab Scanner & trend history.',
                      style: AppTextStyles.caption,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (_loadingResidents)
            const Center(child: Padding(padding: EdgeInsets.all(36), child: CircularProgressIndicator()))
          else if (_residents.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFFF5F3FF),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                isSi ? 'ඔබගේ ගිණුම සඳහා නේවාසිකයන් හමු නොවීය.' : 'No residents found for your care home account.',
                style: const TextStyle(color: AppColors.body, fontWeight: FontWeight.w600),
              ),
            )
          else
            LayoutBuilder(
              builder: (ctx, c) {
                final cols = c.maxWidth >= 980 ? 3 : (c.maxWidth >= 620 ? 2 : 1);
                final cardW = (c.maxWidth - (cols - 1) * 14) / cols;
                return Wrap(
                  spacing: 14,
                  runSpacing: 14,
                  children: _residents.map((r) {
                    final snap = _snapshotsByResidentId[r.id];
                    final tier = snap?.overallRiskTier ?? 'UNSCANNED';
                    final tColor = LabRiskTheme.tierColor(tier);
                    final tBg = LabRiskTheme.tierBg(tier);
                    final initials = r.name
                        .trim()
                        .split(RegExp(r'\s+'))
                        .where((p) => p.isNotEmpty)
                        .take(2)
                        .map((p) => p[0].toUpperCase())
                        .join();

                    return SizedBox(
                      width: cardW,
                      child: InkWell(
                        onTap: () => _onSelectResident(r.id),
                        borderRadius: BorderRadius.circular(18),
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFAF9FD),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: const Color(0xFFDDD6FE)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(2),
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: Border.all(color: const Color(0xFFDDD6FE), width: 1.5),
                                    ),
                                    child: CarevoraAvatar(
                                      avatarUrl: r.avatarUrl,
                                      radius: 22,
                                      initials: initials.isNotEmpty ? initials : 'R',
                                      backgroundColor: AppColors.primarySoft,
                                      foregroundColor: _brandPurple,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          r.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: AppColors.navy),
                                        ),
                                        Text(
                                          '${isSi ? 'කාමරය' : 'Room'} ${r.roomNumber}'
                                          '${r.age != null ? ' • ${r.age} yrs' : ''}',
                                          style: const TextStyle(fontSize: 11.5, color: AppColors.muted, fontWeight: FontWeight.w600),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Icon(LucideIcons.arrowRight, size: 17, color: _brandPurple),
                                ],
                              ),
                              const SizedBox(height: 12),
                              const Divider(height: 1, color: Color(0xFFECE8F7)),
                              const SizedBox(height: 10),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  _miniBadge(LabRiskTheme.tierLabel(tier, isSinhala: isSi), tColor, tBg),
                                  if (snap?.wellnessScore != null)
                                    Text(
                                      '${isSi ? 'ලකුණු' : 'Score'}: ${snap!.wellnessScore!.toStringAsFixed(0)}%',
                                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: tColor),
                                    )
                                  else
                                    Text(
                                      isSi ? 'ස්කෑන් කරන්න →' : 'Start OCR Scan →',
                                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: _brandPurple),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                );
              },
            ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------ Selected Resident Context Strip

  Widget _buildSelectedResidentBar(bool isSi) {
    final res = _selectedResident;
    final initials = (res?.name ?? 'R')
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .take(2)
        .map((p) => p[0].toUpperCase())
        .join();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: _glassCardDeco(),
      child: Wrap(
        spacing: 12,
        runSpacing: 10,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              OutlinedButton.icon(
                onPressed: () => _onSelectResident(null),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _brandPurple,
                  side: const BorderSide(color: Color(0xFFDDD6FE)),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                ),
                icon: const Icon(LucideIcons.arrowLeft, size: 15),
                label: Text(isSi ? 'නේවාසිකයන්' : 'All Residents', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
              ),
              const SizedBox(width: 12),
              CarevoraAvatar(
                avatarUrl: res?.avatarUrl,
                radius: 19,
                initials: initials,
                backgroundColor: AppColors.primarySoft,
                foregroundColor: _brandPurple,
              ),
              const SizedBox(width: 10),
              // Quick resident switcher dropdown
              DropdownButtonHideUnderline(
                child: DropdownButton<int>(
                  value: _selectedResidentId,
                  items: _residents
                      .map((r) => DropdownMenuItem<int>(
                            value: r.id,
                            child: Text(
                              '${r.name}  •  Room ${r.roomNumber}',
                              style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.navy, fontSize: 14),
                            ),
                          ))
                      .toList(),
                  onChanged: (id) => _onSelectResident(id),
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ElevatedButton.icon(
                onPressed: _startFreshScan,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _activeTab == 0 ? _brandPurple : const Color(0xFFF5F3FF),
                  foregroundColor: _activeTab == 0 ? Colors.white : _brandPurple,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11),
                    side: const BorderSide(color: Color(0xFFDDD6FE)),
                  ),
                ),
                icon: const Icon(LucideIcons.scanLine, size: 15),
                label: Text(isSi ? 'නව වාර්තා ස්කෑන්' : 'New Lab Scan', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
              ),
              ElevatedButton.icon(
                onPressed: () => setState(() => _activeTab = 1),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _activeTab == 1 ? _brandPurple : const Color(0xFFF5F3FF),
                  foregroundColor: _activeTab == 1 ? Colors.white : _brandPurple,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11),
                    side: const BorderSide(color: Color(0xFFDDD6FE)),
                  ),
                ),
                icon: const Icon(LucideIcons.trendingUp, size: 15),
                label: Text(
                  isSi ? 'ඉතිහාසය (${_history.length})' : 'History & Trends (${_history.length})',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------ Interactive 3-Step Stepper

  Widget _buildInteractiveWizardStepper(bool isSi) {
    Widget stepTile(int idx, String label, bool enabled) {
      final done = _wizardStep > idx;
      final active = _wizardStep == idx;
      final color = done
          ? const Color(0xFF059669)
          : active
              ? _brandPurple
              : AppColors.muted;
      return Expanded(
        child: InkWell(
          onTap: enabled ? () => setState(() => _wizardStep = idx) : null,
          borderRadius: BorderRadius.circular(14),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: active
                  ? const Color(0xFFF5F3FF)
                  : done
                      ? const Color(0xFFECFDF5)
                      : Colors.white.withValues(alpha: 0.9),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: active ? _brandPurple : color.withValues(alpha: done ? 0.5 : 0.2),
                width: active ? 1.5 : 1.0,
              ),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 13,
                  backgroundColor: color,
                  child: done
                      ? const Icon(Icons.check, size: 15, color: Colors.white)
                      : Text('${idx + 1}', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: color),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        stepTile(0, isSi ? '1. වාර්තාව ස්කෑන් කරන්න' : '1. Scan Lab Report', true),
        const SizedBox(width: 10),
        stepTile(1, isSi ? '2. OCR අගයන් තහවුරු කරන්න' : '2. Review OCR Values', true),
        const SizedBox(width: 10),
        stepTile(2, isSi ? '3. අවදානම සහ නිර්දේශ' : '3. AI Risk & Care Plan', _activeReport != null),
      ],
    );
  }

  // ------------------------------------------------------------------ STEP 1: Clean Focused Scanner Dropzone

  Widget _buildStep1UploadDropzone(bool isSi, bool isWide) {
    final res = _selectedResident;
    final latestPast = _history.isNotEmpty ? _history.first : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: EdgeInsets.all(isWide ? 32 : 20),
          decoration: _glassCardDeco(),
          child: _extractingOcr
              ? Column(
                  children: [
                    const SizedBox(height: 18),
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(color: AppColors.primarySoft, shape: BoxShape.circle),
                      child: const SizedBox(
                        width: 38,
                        height: 38,
                        child: CircularProgressIndicator(strokeWidth: 3.5, color: _brandPurple),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      isSi ? 'රසායනාගාර වාර්තාව OCR මගින් කියවමින් පවතී...' : 'Scanning Lab Report with OpenCV & RapidOCR...',
                      style: AppTextStyles.h3.copyWith(fontSize: 17, color: AppColors.navy),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      isSi
                          ? 'සීනි, කොලෙස්ටරෝල්, අක්මා, වකුගඩු අගයන් සහ වයස/ස්ත්‍රී පුරුෂ භාවය හඳුනා ගනිමින්...'
                          : 'Detecting biomarkers, reference ranges, SI unit conversions, and Age/Sex headers...',
                      style: AppTextStyles.caption,
                    ),
                    const SizedBox(height: 18),
                  ],
                )
              : Column(
                  children: [
                    // Focused clinical dropzone visual
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 30),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFFFAF8FF), Color(0xFFF3EEFF), Color(0xFFF0FDFA)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0xFFC4B5FD), width: 1.5),
                      ),
                      child: Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(colors: [_brandPurple, _brandIndigo]),
                              borderRadius: BorderRadius.circular(18),
                              boxShadow: [
                                BoxShadow(
                                  color: _brandPurple.withValues(alpha: 0.25),
                                  blurRadius: 16,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: const Icon(LucideIcons.fileScan, color: Colors.white, size: 32),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            isSi
                                ? '${res?.name ?? 'නේවාසිකයා'} ගේ රසායනාගාර වාර්තාව උඩුගත කරන්න'
                                : 'Scan Clinical Lab Report for ${res?.name ?? 'Resident'}',
                            style: AppTextStyles.h3.copyWith(fontSize: 18, color: AppColors.navy),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 6),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 620),
                            child: Text(
                              isSi
                                  ? 'Asiri, Nawaloka, Durdans, Lanka Hospitals හෝ රජයේ රෝහල් රුධිර වාර්තා ඡායාරූපයක් උඩුගත කරන්න. අගයන් ස්වයංක්‍රීයව ඊළඟ පියවරේදී පිරවේ.'
                                  : 'Upload a clear photo of any blood report (Blood Sugar, Lipid Profile, Liver, Kidney). Values & units auto-extract into Step 2 for quick verification.',
                              style: AppTextStyles.caption,
                              textAlign: TextAlign.center,
                            ),
                          ),
                          const SizedBox(height: 22),
                          Wrap(
                            spacing: 12,
                            runSpacing: 10,
                            alignment: WrapAlignment.center,
                            children: [
                              ElevatedButton.icon(
                                onPressed: () => _pickAndExtractImage(ImageSource.gallery),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: _brandPurple,
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 15),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                                ),
                                icon: const Icon(LucideIcons.imagePlus, size: 18),
                                label: Text(
                                  isSi ? 'වාර්තා ඡායාරූපය තෝරන්න' : 'Upload Lab Report Photo',
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                                ),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => _pickAndExtractImage(ImageSource.camera),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: _brandTeal,
                                  backgroundColor: Colors.white,
                                  side: const BorderSide(color: _brandTeal, width: 1.3),
                                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                                ),
                                icon: const Icon(LucideIcons.camera, size: 18),
                                label: Text(isSi ? 'කැමරාවෙන් ගන්න' : 'Capture Camera', style: const TextStyle(fontWeight: FontWeight.w700)),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => _openPasteTextDialog(isSi),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: _brandPurple,
                                  backgroundColor: Colors.white,
                                  side: const BorderSide(color: Color(0xFFDDD6FE), width: 1.3),
                                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                                ),
                                icon: const Icon(LucideIcons.clipboardPaste, size: 18),
                                label: Text(isSi ? 'පෙළ අලවන්න' : 'Paste Report Text', style: const TextStyle(fontWeight: FontWeight.w700)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          TextButton.icon(
                            onPressed: () => setState(() => _wizardStep = 1),
                            icon: const Icon(LucideIcons.edit3, size: 14, color: AppColors.muted),
                            label: Text(
                              isSi ? 'වාර්තාවක් නොමැතිව අතින් අගයන් ඇතුළත් කරන්න →' : 'Or enter biomarker values manually without a photo →',
                              style: const TextStyle(fontSize: 12, color: AppColors.body, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Built-in Sri Lankan Demo Sample Cards
                    if (_samples.isNotEmpty) ...[
                      const SizedBox(height: 22),
                      Row(
                        children: [
                          const Icon(LucideIcons.flaskConical, size: 16, color: _brandPurple),
                          const SizedBox(width: 8),
                          Text(
                            isSi ? 'ඉක්මන් ශ්‍රී ලාංකික ආදර්ශ වාර්තා (One-Click Demo)' : 'Quick Sri Lankan Sample Lab Reports (One-Click Demo)',
                            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppColors.navy),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      LayoutBuilder(
                        builder: (ctx, c) {
                          final cols = c.maxWidth >= 820 ? 3 : 1;
                          final w = (c.maxWidth - (cols - 1) * 12) / cols;
                          return Wrap(
                            spacing: 12,
                            runSpacing: 12,
                            children: _samples.map((s) {
                              final isHigh = s.id.contains('elevated');
                              final isHealthy = s.id.contains('healthy');
                              final accent = isHigh
                                  ? const Color(0xFFEF4444)
                                  : isHealthy
                                      ? const Color(0xFF10B981)
                                      : _brandIndigo;
                              final tag = isHigh
                                  ? (isSi ? 'ඉහළ අවදානම්' : 'High Risk Demo')
                                  : isHealthy
                                      ? (isSi ? 'සාමාන්‍ය' : 'Healthy Demo')
                                      : (isSi ? 'SI ඒකක පරිවර්තනය' : 'SI Unit Convert');
                              return SizedBox(
                                width: w,
                                child: InkWell(
                                  onTap: () => _applySampleReport(s),
                                  borderRadius: BorderRadius.circular(14),
                                  child: Container(
                                    padding: const EdgeInsets.all(14),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFAF9FD),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(color: const Color(0xFFDDD6FE)),
                                    ),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                          children: [
                                            _miniBadge(tag, accent, accent.withValues(alpha: 0.12)),
                                            Text(
                                              '${s.detectedCount} markers',
                                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.muted),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          isSi ? s.titleSi : s.title,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: AppColors.navy),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          );
                        },
                      ),
                    ],
                  ],
                ),
        ),

        // Compact latest scan banner if resident already has a past scan
        if (latestPast != null) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: _glassCardDeco(),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: LabRiskTheme.tierBg(latestPast.overallRiskTier),
                  child: Text(
                    latestPast.overallWellnessScore.toStringAsFixed(0),
                    style: TextStyle(
                      color: LabRiskTheme.tierColor(latestPast.overallRiskTier),
                      fontWeight: FontWeight.w900,
                      fontSize: 15,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            isSi ? 'නවතම සුරැකි වාර්තාව' : 'Most Recent Saved Lab Report',
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: AppColors.navy),
                          ),
                          _miniBadge(
                            LabRiskTheme.tierLabel(latestPast.overallRiskTier, isSinhala: isSi),
                            LabRiskTheme.tierColor(latestPast.overallRiskTier),
                            LabRiskTheme.tierBg(latestPast.overallRiskTier),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${latestPast.sourceFileName ?? 'Lab Scan'}  •  ${latestPast.biomarkers.length} biomarkers  •  ${latestPast.abnormalCount} abnormal',
                        style: AppTextStyles.caption,
                      ),
                    ],
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () {
                    setState(() {
                      _activeReport = latestPast;
                      _wizardStep = 2;
                    });
                    _scrollToTop();
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _brandPurple,
                    side: const BorderSide(color: Color(0xFFDDD6FE)),
                  ),
                  icon: const Icon(LucideIcons.eye, size: 15),
                  label: Text(isSi ? 'වාර්තාව බලන්න' : 'View Last Report'),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  // ------------------------------------------------------------------ STEP 2: Dedicated Side-by-Side Review

  Widget _buildStep2VerificationView(bool isSi, bool isWide) {
    final leftPreview = _buildPreviewCard(isSi);
    final rightForm = _buildBiomarkerEditorCard(isSi);

    if (isWide && (_uploadedImageBytes != null || _ocrResult != null)) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 340, child: leftPreview),
          const SizedBox(width: 18),
          Expanded(child: rightForm),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_uploadedImageBytes != null || _ocrResult != null) ...[
          leftPreview,
          const SizedBox(height: 16),
        ],
        rightForm,
      ],
    );
  }

  Widget _buildPreviewCard(bool isSi) {
    final ocr = _ocrResult;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _glassCardDeco(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.eye, size: 17, color: _brandPurple),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isSi ? 'වාර්තා පෙරදසුන' : 'Scanned Report Preview',
                  style: AppTextStyles.h4.copyWith(fontSize: 14.5),
                ),
              ),
            ],
          ),
          if (_sourceFileName != null) ...[
            const SizedBox(height: 4),
            Text(_sourceFileName!, style: AppTextStyles.caption, maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
          const SizedBox(height: 12),
          if (_uploadedImageBytes != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Container(
                constraints: const BoxConstraints(maxHeight: 280),
                width: double.infinity,
                color: const Color(0xFFF8FAFC),
                child: Image.memory(_uploadedImageBytes!, fit: BoxFit.contain),
              ),
            ),
          if (ocr != null) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _miniBadge(
                  isSi ? '${ocr.detectedCount} අගයන් හමුවිය' : '${ocr.detectedCount} Biomarkers Detected',
                  const Color(0xFF059669),
                  const Color(0xFFD1FAE5),
                ),
                _miniBadge('Engine: ${ocr.engine}', _brandPurple, AppColors.primarySoft),
              ],
            ),
            if (ocr.warnings.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFFDE68A)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: ocr.warnings
                      .map((w) => Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(LucideIcons.info, size: 14, color: Color(0xFFD97706)),
                                const SizedBox(width: 6),
                                Expanded(child: Text(w, style: const TextStyle(fontSize: 11.5, color: Color(0xFF92400E)))),
                              ],
                            ),
                          ))
                      .toList(),
                ),
              ),
            ],
            if (ocr.rawText.isNotEmpty) ...[
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: () => setState(() => _showRawOcr = !_showRawOcr),
                icon: Icon(_showRawOcr ? LucideIcons.chevronUp : LucideIcons.chevronDown, size: 15, color: _brandPurple),
                label: Text(
                  _showRawOcr
                      ? (isSi ? 'මුල් OCR පෙළ සඟවන්න' : 'Hide Raw OCR Text')
                      : (isSi ? 'මුල් OCR පෙළ බලන්න' : 'View Raw OCR Text'),
                  style: const TextStyle(color: _brandPurple),
                ),
              ),
              if (_showRawOcr)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFAF9FD),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: SelectableText(
                    ocr.rawText,
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 11, color: AppColors.navy),
                  ),
                ),
            ],
          ],
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _startFreshScan,
              style: OutlinedButton.styleFrom(
                foregroundColor: _brandPurple,
                side: const BorderSide(color: Color(0xFFDDD6FE)),
              ),
              icon: const Icon(LucideIcons.arrowLeft, size: 15),
              label: Text(isSi ? 'වෙනත් වාර්තාවක් ස්කෑන් කරන්න' : 'Scan Different Report'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBiomarkerEditorCard(bool isSi) {
    final panels = [
      ('glycemic', isSi ? 'රුධිර සීනි (Blood Sugar)' : 'Blood Sugar / Glycemic Panel', LucideIcons.droplets, _brandViolet),
      ('lipid', isSi ? 'කොලෙස්ටරෝල් (Lipid Profile)' : 'Lipid / Cardiovascular Profile', LucideIcons.heartPulse, const Color(0xFFE11D48)),
      ('liver', isSi ? 'අක්මා පරීක්ෂණ (Liver Panel)' : 'Liver / Hepatic Enzymes', LucideIcons.activity, const Color(0xFFD97706)),
      ('kidney', isSi ? 'වකුගඩු පරීක්ෂණ (Kidney Panel)' : 'Kidney / Renal Profile', LucideIcons.shieldCheck, _brandTeal),
    ];

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: _glassCardDeco(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(11)),
                child: const Icon(LucideIcons.clipboardCheck, color: _brandPurple, size: 19),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isSi ? 'රසායනාගාර අගයන් තහවුරු හෝ සංස්කරණය කරන්න' : 'Verify & Edit Extracted Lab Biomarkers',
                      style: AppTextStyles.h3.copyWith(fontSize: 16),
                    ),
                    Text(
                      isSi
                          ? 'අවදානම ගණනය කිරීමට පෙර OCR මගින් ලබාගත් අගයන් නිවැරදිදැයි පරීක්ෂා කරන්න.'
                          : 'Review OCR-detected values before running the Hybrid AI Risk Engine.',
                      style: AppTextStyles.caption,
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: _startFreshScan,
                icon: const Icon(LucideIcons.arrowLeft, size: 15, color: _brandPurple),
                label: Text(isSi ? 'ආපසු' : 'Back', style: const TextStyle(color: _brandPurple, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF5F3FF),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: const Color(0xFFDDD6FE)),
            ),
            child: Wrap(
              spacing: 14,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  isSi ? 'eGFR ගණනය සඳහා:' : 'For CKD-EPI 2021 eGFR:',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.navy),
                ),
                SizedBox(
                  width: 112,
                  child: TextField(
                    controller: _ageController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: (_) => setState(() => _ageFromOcr = false),
                    decoration: InputDecoration(
                      labelText: isSi ? 'වයස' : 'Age',
                      suffixText: 'yrs',
                      isDense: true,
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
                Wrap(
                  spacing: 6,
                  children: [
                    ChoiceChip(
                      label: Text(isSi ? 'කාන්තා' : 'Female'),
                      selected: _selectedSex == 'female',
                      selectedColor: AppColors.primarySoft,
                      onSelected: (_) => setState(() {
                        _selectedSex = 'female';
                        _sexFromOcr = false;
                      }),
                    ),
                    ChoiceChip(
                      label: Text(isSi ? 'පිරිමි' : 'Male'),
                      selected: _selectedSex == 'male',
                      selectedColor: AppColors.primarySoft,
                      onSelected: (_) => setState(() {
                        _selectedSex = 'male';
                        _sexFromOcr = false;
                      }),
                    ),
                  ],
                ),
                if (_ageFromOcr || _sexFromOcr)
                  _miniBadge(
                    isSi
                        ? 'OCR මගින් ලබාගත්: ${_ageFromOcr ? 'වයස' : ''}${_ageFromOcr && _sexFromOcr ? ' & ' : ''}${_sexFromOcr ? 'ස්ත්‍රී/පුරුෂ' : ''}'
                        : 'OCR Auto-filled: ${_ageFromOcr ? 'Age' : ''}${_ageFromOcr && _sexFromOcr ? ' & ' : ''}${_sexFromOcr ? 'Sex' : ''}',
                    _brandPurple,
                    Colors.white,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          for (final p in panels) ...[
            _buildBiomarkerPanelGroup(p.$1, p.$2, p.$3, p.$4, isSi),
            const SizedBox(height: 14),
          ],
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _analyzing ? null : () => _runHybridAnalysis(isSi),
              style: ElevatedButton.styleFrom(
                backgroundColor: _brandPurple,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              icon: _analyzing
                  ? const SizedBox(
                      width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(LucideIcons.sparkles, size: 19),
              label: Text(
                _analyzing
                    ? (isSi ? 'Hybrid AI විශ්ලේෂණය කරමින්...' : 'Running Hybrid Clinical + ML Risk Analysis...')
                    : (isSi ? 'අවදානම විශ්ලේෂණය කර නිර්දේශ ලබා ගන්න →' : 'Analyze Risk & Generate Recommendations →'),
                style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBiomarkerPanelGroup(
    String panelKey,
    String title,
    IconData icon,
    Color accent,
    bool isSi,
  ) {
    final specs = kLabBiomarkerSpecs.where((s) => s.panel == panelKey).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 16, color: accent),
            const SizedBox(width: 7),
            Text(title, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: accent)),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 10,
          children: specs.map((spec) => _buildBiomarkerField(spec, isSi)).toList(),
        ),
      ],
    );
  }

  Widget _buildBiomarkerField(LabBiomarkerSpec spec, bool isSi) {
    final ctrl = _bioControllers[spec.key]!;
    final ocrItem = _ocrItemsByKey[spec.key];
    final parsedVal = double.tryParse(ctrl.text.trim().replaceAll(',', '.'));
    final liveStatus = parsedVal != null ? spec.classifyValue(parsedVal) : null;

    return SizedBox(
      width: 222,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: ctrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d\.,]'))],
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: isSi ? spec.labelSi : spec.label,
              suffixText: spec.unit,
              helperText: 'Ref: ${spec.referenceRange}',
              helperStyle: const TextStyle(fontSize: 10.5),
              isDense: true,
              filled: true,
              fillColor: ocrItem != null ? const Color(0xFFF5F3FF) : const Color(0xFFFAFAFD),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(11),
                borderSide: BorderSide(
                  color: liveStatus != null && liveStatus != 'normal'
                      ? LabRiskTheme.tierColor(liveStatus).withValues(alpha: 0.65)
                      : ocrItem != null
                          ? _brandViolet
                          : AppColors.border,
                ),
              ),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(11)),
            ),
          ),
          if (liveStatus != null || ocrItem != null) ...[
            const SizedBox(height: 4),
            Wrap(
              spacing: 5,
              runSpacing: 4,
              children: [
                if (liveStatus != null)
                  _miniBadge(
                    liveStatus.toUpperCase(),
                    LabRiskTheme.tierColor(liveStatus),
                    LabRiskTheme.tierBg(liveStatus),
                  ),
                if (ocrItem != null)
                  _miniBadge('OCR ${(ocrItem.confidence * 100).round()}%', _brandPurple, AppColors.primarySoft),
                if (ocrItem?.converted == true)
                  _miniBadge('Converted (${ocrItem!.originalUnit})', const Color(0xFFB45309), const Color(0xFFFEF3C7)),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // ------------------------------------------------------------------ STEP 3: Full-Page Risk & Recommendations

  Widget _buildStep3RiskDashboard(LabScanReportRecord report, bool isSi, bool isWide) {
    final tierColor = LabRiskTheme.tierColor(report.overallRiskTier);
    final tierBg = LabRiskTheme.tierBg(report.overallRiskTier);
    final egfr = report.derivedIndices['egfr_ckd_epi_2021'];
    final ckdStage = report.derivedIndices['ckd_stage'];
    final tgHdl = report.derivedIndices['tg_hdl_ratio'];
    final nonHdl = report.derivedIndices['non_hdl_cholesterol'];
    final astAlt = report.derivedIndices['ast_alt_ratio'];

    final filteredRecs = _recFilter == 'all'
        ? report.recommendations
        : report.recommendations.where((r) => r.category == _recFilter).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (report.criticalAlertTriggered) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFFEE2E2),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFDC2626), width: 1.5),
            ),
            child: Row(
              children: [
                const Icon(LucideIcons.alertOctagon, color: Color(0xFFB91C1C), size: 26),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isSi ? 'හදිසි වෛද්‍ය අවධානය අවශ්‍යයි!' : 'URGENT CLINICAL ALERT TRIGGERED',
                        style: const TextStyle(color: Color(0xFF991B1B), fontWeight: FontWeight.w900, fontSize: 14),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        isSi
                            ? 'මෙම වාර්තාවේ හදිසි අවදානම් අගයන් හමු වී ඇත. සත්කාරක දැනුම්දීමක් ස්වයංක්‍රීයව නිකුත් කරන ලදී — වහාම වෛද්‍යවරයා දැනුවත් කරන්න.'
                            : 'Critical biomarker thresholds were detected. A high-priority Caregiver Alert has been raised automatically — please notify the attending doctor promptly.',
                        style: const TextStyle(color: Color(0xFF7F1D1D), fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],

        // Overall Wellness Score Card
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.96),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: tierColor.withValues(alpha: 0.35), width: 1.4),
            boxShadow: [
              BoxShadow(color: tierColor.withValues(alpha: 0.10), blurRadius: 20, offset: const Offset(0, 8)),
            ],
          ),
          child: Wrap(
            spacing: 24,
            runSpacing: 16,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 108,
                height: 108,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 104,
                      height: 104,
                      child: CircularProgressIndicator(
                        value: (report.overallWellnessScore / 100.0).clamp(0.0, 1.0),
                        strokeWidth: 10,
                        backgroundColor: tierBg,
                        valueColor: AlwaysStoppedAnimation<Color>(tierColor),
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          report.overallWellnessScore.toStringAsFixed(0),
                          style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: tierColor),
                        ),
                        const Text('/ 100', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.muted)),
                      ],
                    ),
                  ],
                ),
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                          decoration: BoxDecoration(color: tierBg, borderRadius: BorderRadius.circular(999)),
                          child: Text(
                            LabRiskTheme.tierLabel(report.overallRiskTier, isSinhala: isSi),
                            style: TextStyle(color: tierColor, fontWeight: FontWeight.w800, fontSize: 12.5),
                          ),
                        ),
                        _miniBadge(
                          report.evaluationMode == 'hybrid_clinical_ml' ? 'Hybrid Clinical + ML' : 'Clinical Guidelines',
                          _brandPurple,
                          AppColors.primarySoft,
                        ),
                        _miniBadge(
                          isSi
                              ? 'අසාමාන්‍ය අගයන්: ${report.abnormalCount}'
                              : 'Abnormal Biomarkers: ${report.abnormalCount}',
                          report.abnormalCount > 0 ? const Color(0xFFD97706) : const Color(0xFF059669),
                          report.abnormalCount > 0 ? const Color(0xFFFEF3C7) : const Color(0xFFD1FAE5),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      isSi
                          ? '${report.residentName ?? _selectedResident?.name ?? 'නේවාසිකයා'} — රසායනාගාර සෞඛ්‍ය සාරාංශය'
                          : '${report.residentName ?? _selectedResident?.name ?? 'Resident'} — Clinical Lab Risk Summary',
                      style: AppTextStyles.h3.copyWith(fontSize: 17.5),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        if (egfr != null)
                          _indexChip('eGFR (CKD-EPI)', '$egfr mL/min${ckdStage != null ? ' • $ckdStage' : ''}'),
                        if (nonHdl != null) _indexChip('Non-HDL', '$nonHdl mg/dL'),
                        if (tgHdl != null) _indexChip('TG/HDL Ratio', '$tgHdl'),
                        if (astAlt != null) _indexChip('AST/ALT Ratio', '$astAlt'),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        ElevatedButton.icon(
                          onPressed: _startFreshScan,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _brandPurple,
                            foregroundColor: Colors.white,
                            elevation: 0,
                          ),
                          icon: const Icon(LucideIcons.scanLine, size: 15),
                          label: Text(isSi ? 'තවත් වාර්තාවක් ස්කෑන් කරන්න' : 'Scan Another Report'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => context.go('/dashboard/care-plans?residentId=${report.residentId}&domain=3'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _brandPurple,
                            side: const BorderSide(color: Color(0xFFDDD6FE)),
                          ),
                          icon: const Icon(LucideIcons.clipboardList, size: 15),
                          label: Text(isSi ? 'සත්කාර සැලසුමේ බලන්න' : 'Open in Care Plans'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => context.go('/dashboard/reports'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _brandIndigo,
                            side: const BorderSide(color: Color(0xFFDDD6FE)),
                          ),
                          icon: const Icon(LucideIcons.barChart3, size: 15),
                          label: Text(isSi ? 'ප්‍රගති පුවරුව' : 'View Facility Analytics'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        Text(
          isSi ? 'අවයව පද්ධති අනුව අවදානම් විශ්ලේෂණය' : 'Multi-Organ Risk Breakdown (Clinical Guidelines + ML)',
          style: AppTextStyles.h3.copyWith(fontSize: 16),
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (ctx, constraints) {
            final cols = constraints.maxWidth >= 820 ? 2 : 1;
            final cardWidth = cols == 2 ? (constraints.maxWidth - 14) / 2 : constraints.maxWidth;
            return Wrap(
              spacing: 14,
              runSpacing: 14,
              children: LabScanReportRecord.domainOrder
                  .where((k) => report.domains.containsKey(k))
                  .map((k) => SizedBox(
                        width: cardWidth,
                        child: _buildDomainCard(report.domains[k]!, isSi),
                      ))
                  .toList(),
            );
          },
        ),
        const SizedBox(height: 22),

        // Personalized Recommendations Card
        Container(
          padding: const EdgeInsets.all(20),
          decoration: _glassCardDeco(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(LucideIcons.sparkles, color: _brandPurple, size: 20),
                      const SizedBox(width: 8),
                      Text(
                        isSi ? 'පුද්ගලීකරණය කළ සත්කාර නිර්දේශ' : 'Personalized Clinical & Care Recommendations',
                        style: AppTextStyles.h3.copyWith(fontSize: 16),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _recFilterChip('all', isSi ? 'සියල්ල' : 'All'),
                      _recFilterChip('medical_followup', isSi ? 'වෛද්‍ය උපදෙස්' : 'Medical Follow-up'),
                      _recFilterChip('diet_plan', isSi ? 'ආහාර සැලසුම' : 'Sri Lankan Diet'),
                      _recFilterChip('lifestyle_care', isSi ? 'දෛනික සත්කාර' : 'Daily Care'),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (filteredRecs.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    isSi ? 'මෙම කාණ්ඩය සඳහා විශේෂ නිර්දේශ නොමැත.' : 'No specific recommendations in this category.',
                    style: AppTextStyles.caption,
                  ),
                )
              else
                ...filteredRecs.map((rec) => _buildRecommendationCard(rec, isSi)),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: const Color(0xFFF5F3FF), borderRadius: BorderRadius.circular(10)),
                child: Row(
                  children: [
                    const Icon(LucideIcons.info, size: 15, color: _brandPurple),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        isSi
                            ? (report.disclaimerSi.isNotEmpty ? report.disclaimerSi : report.disclaimer)
                            : report.disclaimer,
                        style: const TextStyle(fontSize: 11.5, color: AppColors.body),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDomainCard(LabDomainRisk domain, bool isSi) {
    final color = LabRiskTheme.tierColor(domain.riskTier);
    final bg = LabRiskTheme.tierBg(domain.riskTier);
    final icon = switch (domain.key) {
      'glycemic' => LucideIcons.droplets,
      'cardiovascular' => LucideIcons.heartPulse,
      'liver' => LucideIcons.activity,
      _ => LucideIcons.shieldCheck,
    };

    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.96),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: domain.assessed ? color.withValues(alpha: 0.35) : AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(height: 4, color: domain.assessed ? color : AppColors.border),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
                        child: Icon(icon, size: 18, color: color),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          isSi ? domain.titleSi : domain.title,
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: AppColors.navy),
                        ),
                      ),
                      _miniBadge(LabRiskTheme.tierLabel(domain.riskTier, isSinhala: isSi), color, bg),
                    ],
                  ),
                  if (domain.assessed) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: ((domain.wellnessScore ?? 50) / 100.0).clamp(0.0, 1.0),
                              minHeight: 7,
                              backgroundColor: bg,
                              valueColor: AlwaysStoppedAnimation<Color>(color),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          '${(domain.wellnessScore ?? 0).toStringAsFixed(0)}%',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: color),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Guideline Risk: ${(domain.guidelineScore * 100).round()}%'
                      '${domain.mlRiskScore != null ? '  •  ML Risk: ${(domain.mlRiskScore! * 100).round()}%' : ''}'
                      '${domain.egfr != null ? '  •  eGFR: ${domain.egfr}' : ''}',
                      style: const TextStyle(fontSize: 11, color: AppColors.muted, fontWeight: FontWeight.w600),
                    ),
                  ],
                  const SizedBox(height: 10),
                  ...(isSi ? domain.driversSi : domain.drivers).map(
                    (d) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('• ', style: TextStyle(color: color, fontWeight: FontWeight.w900)),
                          Expanded(child: Text(d, style: const TextStyle(fontSize: 12.5, color: AppColors.body))),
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
    );
  }

  Widget _buildRecommendationCard(LabRecommendationItem rec, bool isSi) {
    final pColor = switch (rec.priority.toUpperCase()) {
      'URGENT' => const Color(0xFFB91C1C),
      'HIGH' => const Color(0xFFEF4444),
      'MEDIUM' => const Color(0xFFD97706),
      _ => const Color(0xFF059669),
    };
    final pBg = switch (rec.priority.toUpperCase()) {
      'URGENT' => const Color(0xFFFEE2E2),
      'HIGH' => const Color(0xFFFEF2F2),
      'MEDIUM' => const Color(0xFFFEF3C7),
      _ => const Color(0xFFD1FAE5),
    };
    final catIcon = switch (rec.category) {
      'medical_followup' => LucideIcons.stethoscope,
      'diet_plan' => LucideIcons.utensils,
      _ => LucideIcons.footprints,
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFAF9FD),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: pColor.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(color: pBg, borderRadius: BorderRadius.circular(10)),
            child: Icon(catIcon, size: 18, color: pColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      isSi ? rec.titleSi : rec.title,
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: AppColors.navy),
                    ),
                    _miniBadge(rec.priority, pColor, pBg),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  isSi ? rec.descriptionSi : rec.description,
                  style: const TextStyle(fontSize: 12.5, color: AppColors.body, height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------ History & Trends Tab

  Widget _buildHistoryAndTrendsTab(bool isSi, bool isWide) {
    if (_loadingHistory) {
      return Container(
        padding: const EdgeInsets.all(48),
        decoration: _glassCardDeco(),
        child: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_history.isEmpty) {
      final res = _selectedResident;
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(36),
        decoration: _glassCardDeco(),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(16)),
              child: const Icon(LucideIcons.fileSearch, size: 34, color: _brandPurple),
            ),
            const SizedBox(height: 12),
            Text(
              isSi
                  ? '${res?.name ?? 'මෙම නේවාසිකයා'} සඳහා සුරැකි රසායනාගාර වාර්තා නොමැත.'
                  : 'No Lab Reports Scanned Yet for ${res?.name ?? 'This Resident'}',
              style: AppTextStyles.h4,
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: _startFreshScan,
              style: ElevatedButton.styleFrom(backgroundColor: _brandPurple, foregroundColor: Colors.white),
              icon: const Icon(LucideIcons.scanText, size: 16),
              label: Text(isSi ? 'පළමු වාර්තාව ස්කෑන් කරන්න' : 'Scan First Lab Report'),
            ),
          ],
        ),
      );
    }

    final chrono = _history.reversed.toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (chrono.length >= 2) ...[
          Container(
            padding: const EdgeInsets.all(20),
            decoration: _glassCardDeco(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isSi ? 'රසායනාගාර සෞඛ්‍ය ලකුණු ප්‍රවණතාව (0–100)' : 'Lab Wellness Score Trend Over Time (0–100)',
                  style: AppTextStyles.h3.copyWith(fontSize: 15.5),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  height: 210,
                  child: LineChart(
                    LineChartData(
                      minY: 0,
                      maxY: 100,
                      gridData: const FlGridData(show: true, horizontalInterval: 25),
                      borderData: FlBorderData(show: false),
                      titlesData: FlTitlesData(
                        rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                        leftTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: true, reservedSize: 34, interval: 25),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            interval: 1,
                            getTitlesWidget: (val, _) {
                              final i = val.toInt();
                              if (i < 0 || i >= chrono.length) return const SizedBox.shrink();
                              final d = chrono[i].createdAt?.toLocal();
                              final lbl = d != null ? '${d.month}/${d.day}' : '#${i + 1}';
                              return Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(lbl, style: const TextStyle(fontSize: 10.5, color: AppColors.muted)),
                              );
                            },
                          ),
                        ),
                      ),
                      lineBarsData: [
                        LineChartBarData(
                          spots: [
                            for (int i = 0; i < chrono.length; i++)
                              FlSpot(i.toDouble(), chrono[i].overallWellnessScore),
                          ],
                          isCurved: true,
                          color: _brandPurple,
                          barWidth: 3.2,
                          dotData: const FlDotData(show: true),
                          belowBarData: BarAreaData(
                            show: true,
                            color: _brandPurple.withValues(alpha: 0.14),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        ..._history.map((rec) {
          final color = LabRiskTheme.tierColor(rec.overallRiskTier);
          final bg = LabRiskTheme.tierBg(rec.overallRiskTier);
          final dt = rec.createdAt?.toLocal();
          final dateText = dt != null
              ? '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}'
              : 'Recent';
          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: _glassCardDeco(),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: bg,
                  child: Text(
                    rec.overallWellnessScore.toStringAsFixed(0),
                    style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 15),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            rec.sourceFileName ?? 'Lab Scan #${rec.id}',
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: AppColors.navy),
                          ),
                          _miniBadge(LabRiskTheme.tierLabel(rec.overallRiskTier, isSinhala: isSi), color, bg),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$dateText  •  ${rec.biomarkers.length} biomarkers  •  ${rec.abnormalCount} abnormal',
                        style: AppTextStyles.caption,
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: () {
                    setState(() {
                      _activeReport = rec;
                      _activeTab = 0;
                      _wizardStep = 2;
                    });
                    _scrollToTop();
                  },
                  icon: const Icon(LucideIcons.externalLink, size: 15, color: _brandPurple),
                  label: Text(isSi ? 'බලන්න' : 'View', style: const TextStyle(color: _brandPurple, fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  // ------------------------------------------------------------------ Shared UI Helpers

  Widget _buildErrorBanner(String msg) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.riskHighBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.riskHigh.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(LucideIcons.alertTriangle, color: AppColors.riskHigh, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(msg, style: const TextStyle(color: Color(0xFF991B1B), fontSize: 13, fontWeight: FontWeight.w600)),
          ),
          IconButton(
            onPressed: () => setState(() => _errorMessage = null),
            icon: const Icon(Icons.close, size: 16, color: Color(0xFF991B1B)),
          ),
        ],
      ),
    );
  }

  BoxDecoration _glassCardDeco() => BoxDecoration(
        color: Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE5DEFA)),
        boxShadow: [
          BoxShadow(
            color: _brandPurple.withValues(alpha: 0.05),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      );

  Widget _recFilterChip(String key, String label) {
    final active = _recFilter == key;
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 11.5)),
      selected: active,
      selectedColor: AppColors.primarySoft,
      onSelected: (_) => setState(() => _recFilter = key),
    );
  }

  Widget _indexChip(String title, String val) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFF5F3FF),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFDDD6FE)),
      ),
      child: Text(
        '$title: $val',
        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.navy),
      ),
    );
  }

  Widget _miniBadge(String label, Color fg, Color bg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(label, style: TextStyle(color: fg, fontSize: 10.5, fontWeight: FontWeight.w800)),
    );
  }
}

/// ---------------------------------------------------------------------------
/// Subtle Carevora Animated Clinical Lab Backdrop
/// Breathing lavender/teal aurora orbs, drifting biomarker nodes & soft scan wave.
/// ---------------------------------------------------------------------------
class _LabScannerAnimatedBackdrop extends StatefulWidget {
  const _LabScannerAnimatedBackdrop();

  @override
  State<_LabScannerAnimatedBackdrop> createState() => _LabScannerAnimatedBackdropState();
}

class _LabScannerAnimatedBackdropState extends State<_LabScannerAnimatedBackdrop>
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
            painter: _LabAuroraMoleculePainter(progress: _controller.value),
            size: Size.infinite,
          );
        },
      ),
    );
  }
}

class _LabAuroraMoleculePainter extends CustomPainter {
  final double progress;

  const _LabAuroraMoleculePainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress * 2 * math.pi;

    final orb1Center = Offset(
      size.width * (0.14 + 0.05 * math.sin(t)),
      size.height * (0.18 + 0.04 * math.cos(t)),
    );
    final orb2Center = Offset(
      size.width * (0.86 + 0.04 * math.cos(t * 0.8)),
      size.height * (0.28 + 0.06 * math.sin(t * 0.9)),
    );
    final orb3Center = Offset(
      size.width * (0.52 + 0.06 * math.sin(t * 0.6)),
      size.height * (0.82 + 0.04 * math.cos(t * 0.7)),
    );

    _drawGlowOrb(canvas, orb1Center, size.shortestSide * 0.38, const Color(0xFF8B5CF6).withValues(alpha: 0.08));
    _drawGlowOrb(canvas, orb2Center, size.shortestSide * 0.34, const Color(0xFF14B8A6).withValues(alpha: 0.075));
    _drawGlowOrb(canvas, orb3Center, size.shortestSide * 0.32, const Color(0xFF6366F1).withValues(alpha: 0.06));

    final wavePaint = Paint()
      ..color = const Color(0xFF7C3AED).withValues(alpha: 0.07)
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke;

    final path = Path();
    final baseY = size.height * 0.56;
    for (double x = 0; x <= size.width; x += 14) {
      final y = baseY +
          math.sin((x / size.width) * 4 * math.pi + t) * 16 +
          math.cos((x / size.width) * 2 * math.pi - t * 0.7) * 9;
      if (x == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(path, wavePaint);

    const nodeSeeds = [
      (0.10, 0.36, 0.6, 5.5),
      (0.22, 0.68, 1.4, 4.5),
      (0.35, 0.22, 2.1, 4.0),
      (0.68, 0.18, 0.9, 5.0),
      (0.84, 0.52, 2.7, 5.5),
      (0.76, 0.78, 1.8, 4.5),
      (0.46, 0.74, 3.2, 4.0),
      (0.92, 0.20, 0.4, 4.0),
    ];

    final points = <Offset>[];
    final dotPaint = Paint()..style = PaintingStyle.fill;
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;

    for (int i = 0; i < nodeSeeds.length; i++) {
      final (nx, ny, phase, r) = nodeSeeds[i];
      final dx = math.sin(t + phase) * 14;
      final dy = math.cos(t * 0.85 + phase) * 12;
      final pt = Offset(size.width * nx + dx, size.height * ny + dy);
      points.add(pt);

      final isTeal = i.isOdd;
      final baseColor = isTeal ? const Color(0xFF0D9488) : const Color(0xFF7C3AED);
      dotPaint.color = baseColor.withValues(alpha: 0.16);
      ringPaint.color = baseColor.withValues(alpha: 0.11);
      canvas.drawCircle(pt, r, dotPaint);
      canvas.drawCircle(pt, r + 5.5, ringPaint);
    }

    final linkPaint = Paint()
      ..color = const Color(0xFF6C3FC5).withValues(alpha: 0.06)
      ..strokeWidth = 1.0;
    for (int i = 0; i < points.length; i++) {
      for (int j = i + 1; j < points.length; j++) {
        final dist = (points[i] - points[j]).distance;
        if (dist < size.width * 0.26) {
          canvas.drawLine(points[i], points[j], linkPaint);
        }
      }
    }
  }

  void _drawGlowOrb(Canvas canvas, Offset center, double radius, Color color) {
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [color, color.withValues(alpha: 0.0)],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, paint);
  }

  @override
  bool shouldRepaint(covariant _LabAuroraMoleculePainter oldDelegate) =>
      oldDelegate.progress != progress;
}
