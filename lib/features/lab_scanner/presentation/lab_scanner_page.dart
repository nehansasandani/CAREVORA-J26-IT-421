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
import '../../auth/application/auth_controller.dart';
import '../application/lab_scanner_service.dart';
import '../domain/lab_scan_models.dart';

/// Independent Lab Report Scanner page:
///   1. Upload lab report photo / paste report text / load Sri Lankan sample report
///   2. OCR biomarker extraction with side-by-side human verification & editing
///   3. Hybrid Clinical Guidelines + Trained ML Ensemble multi-organ risk screening
///   4. Personalized bilingual (English + Sinhala) recommendations & longitudinal trend history
class LabScannerPage extends ConsumerStatefulWidget {
  final int? initialResidentId;

  const LabScannerPage({super.key, this.initialResidentId});

  @override
  ConsumerState<LabScannerPage> createState() => _LabScannerPageState();
}

class _LabScannerPageState extends ConsumerState<LabScannerPage> {
  final ImagePicker _picker = ImagePicker();
  final Map<String, TextEditingController> _bioControllers = {
    for (final spec in kLabBiomarkerSpecs) spec.key: TextEditingController(),
  };
  final TextEditingController _ageController = TextEditingController();

  List<LabResidentOption> _residents = const [];
  int? _selectedResidentId;
  String _selectedSex = 'female';
  bool _ageFromOcr = false;
  bool _sexFromOcr = false;

  // Active tab: 0 = New Lab Scan, 1 = History & Trends
  int _activeTab = 0;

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
  LabScanReportRecord? _activeReport;
  List<LabScanReportRecord> _history = const [];
  List<LabSampleReport> _samples = const [];
  String _recFilter = 'all'; // all | medical_followup | diet_plan | lifestyle_care
  String? _errorMessage;

  ProviderSubscription<AuthNotifier>? _authSub;
  bool _initTriggered = false;

  String? get _token => ref.read(authProvider).state.token;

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
    ]);
    if (!mounted) return;

    final residents = results[0] as List<LabResidentOption>;
    final samples = results[1] as List<LabSampleReport>;

    int? selected = widget.initialResidentId;
    if (selected == null || !residents.any((r) => r.id == selected)) {
      selected = residents.isNotEmpty ? residents.first.id : null;
    }

    setState(() {
      _residents = residents;
      _samples = samples;
      _selectedResidentId = selected;
      _loadingResidents = false;
    });

    if (selected != null) {
      _syncResidentDemographics(selected);
      await _loadResidentHistory(selected);
    }
  }

  void _syncResidentDemographics(int residentId) {
    final match = _residents.where((r) => r.id == residentId).firstOrNull;
    if (match?.age != null) {
      _ageController.text = match!.age.toString();
    }
  }

  Future<void> _loadResidentHistory(int residentId) async {
    setState(() {
      _loadingHistory = true;
    });
    final list = await LabScannerService.fetchResidentHistory(
      residentId: residentId,
      token: _token,
    );
    if (!mounted) return;
    setState(() {
      _history = list;
      _loadingHistory = false;
    });
  }

  // ------------------------------------------------------------------ OCR actions

  Future<void> _pickAndExtractImage(ImageSource source) async {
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
      _applyOcrResult(ocr);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _extractingOcr = false;
        _errorMessage = e.toString();
      });
    }
  }

  Future<void> _openPasteTextDialog(bool isSi) async {
    final controller = TextEditingController();
    final raw = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isSi ? 'රසායනාගාර වාර්තා පෙළ අලවන්න' : 'Paste Lab Report Text'),
        content: SizedBox(
          width: 480,
          child: TextField(
            controller: controller,
            maxLines: 10,
            decoration: InputDecoration(
              hintText: 'Fasting Blood Sugar 138 mg/dL\nHbA1c 7.1 %\nLDL Cholesterol 154 mg/dL\nSerum Creatinine 1.3 mg/dL',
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
            icon: const Icon(LucideIcons.scanText, size: 16),
            label: Text(isSi ? 'විශ්ලේෂණය කරන්න' : 'Extract Values'),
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
      _applyOcrResult(ocr);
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
    _applyOcrResult(syntheticOcr);
  }

  void _applyOcrResult(LabOcrExtractResult ocr) {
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
    });
  }

  void _clearScanForm() {
    for (final c in _bioControllers.values) {
      c.clear();
    }
    setState(() {
      _uploadedImageBytes = null;
      _sourceFileName = null;
      _ocrResult = null;
      _ocrItemsByKey = {};
      _ageFromOcr = false;
      _sexFromOcr = false;
      _activeReport = null;
      _errorMessage = null;
      _showRawOcr = false;
    });
    if (_selectedResidentId != null) {
      _syncResidentDemographics(_selectedResidentId!);
    }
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
    if (residentId == null) {
      setState(() => _errorMessage = isSi ? 'කරුණාකර නේවාසිකයෙකු තෝරන්න.' : 'Please select a resident first.');
      return;
    }
    final biomarkers = _collectEnteredBiomarkers();
    if (biomarkers.isEmpty) {
      setState(() => _errorMessage = isSi
          ? 'අවම වශයෙන් එක් රසායනාගාර අගයක්වත් ඇතුළත් කරන්න.'
          : 'Please scan a report or enter at least one biomarker value.');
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
        sourceFileName: _sourceFileName ?? 'Manual / OCR Lab Scan',
        token: _token,
      );
      if (!mounted) return;
      setState(() {
        _activeReport = saved;
        _analyzing = false;
        _recFilter = 'all';
      });
      await _loadResidentHistory(residentId);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _analyzing = false;
        _errorMessage = e.toString();
      });
    }
  }

  int get _currentStep {
    if (_activeReport != null) return 3;
    if (_ocrResult != null || _collectEnteredBiomarkers().isNotEmpty) return 2;
    return 1;
  }

  // ------------------------------------------------------------------ UI Build

  @override
  Widget build(BuildContext context) {
    final isSi = ref.watch(languageProvider).isSinhala;
    final width = MediaQuery.of(context).size.width;
    final isWide = width >= 980;

    return Scaffold(
      backgroundColor: AppColors.dashboardBg,
      body: SingleChildScrollView(
        padding: EdgeInsets.symmetric(horizontal: isWide ? 28 : 16, vertical: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeaderBanner(isSi, isWide),
            const SizedBox(height: 18),
            if (_errorMessage != null) ...[
              _buildErrorBanner(_errorMessage!),
              const SizedBox(height: 14),
            ],
            if (_activeTab == 0) ...[
              _buildStepperBar(isSi),
              const SizedBox(height: 18),
              _buildUploadZone(isSi, isWide),
              const SizedBox(height: 18),
              _buildVerificationSection(isSi, isWide),
              if (_activeReport != null) ...[
                const SizedBox(height: 22),
                _buildRiskAndRecommendationsDashboard(_activeReport!, isSi, isWide),
              ],
            ] else ...[
              _buildHistoryAndTrendsTab(isSi, isWide),
            ],
            const SizedBox(height: 36),
          ],
        ),
      ),
    );
  }

  Widget _buildHeaderBanner(bool isSi, bool isWide) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF312E81), Color(0xFF4F46E5), Color(0xFF0D9488)],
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 14,
            runSpacing: 12,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(LucideIcons.scanText, color: Colors.white, size: 26),
                  ),
                  const SizedBox(width: 14),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isSi ? 'රසායනාගාර වාර්තා ස්කෑනරය (OCR)' : 'Lab Report Scanner & Clinical AI',
                        style: AppTextStyles.h2.copyWith(color: Colors.white, fontSize: isWide ? 22 : 18),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        isSi
                            ? 'OCR අගයන් ලබා ගැනීම • Hybrid ML + වෛද්‍ය අවදානම් විශ්ලේෂණය • සත්කාර නිර්දේශ'
                            : 'OCR Biomarker Extraction • Hybrid Clinical Guidelines + ML Risk Engine • Care Recommendations',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.88),
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(LucideIcons.cpu, size: 14, color: Colors.white),
                    const SizedBox(width: 6),
                    Text(
                      isSi ? 'Hybrid AI • සැබෑ OCR' : 'Hybrid ML + Clinical Rules',
                      style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              // Resident dropdown
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: _loadingResidents
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                        child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                      )
                    : DropdownButtonHideUnderline(
                        child: DropdownButton<int>(
                          value: _selectedResidentId,
                          hint: Text(isSi ? 'නේවාසිකයා තෝරන්න' : 'Select Resident'),
                          items: _residents
                              .map((r) => DropdownMenuItem<int>(
                                    value: r.id,
                                    child: Text(
                                      '${r.name} (${r.roomNumber})',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.navy,
                                        fontSize: 13.5,
                                      ),
                                    ),
                                  ))
                              .toList(),
                          onChanged: (id) {
                            if (id == null) return;
                            setState(() {
                              _selectedResidentId = id;
                              _activeReport = null;
                            });
                            _syncResidentDemographics(id);
                            _loadResidentHistory(id);
                          },
                        ),
                      ),
              ),
              // View mode segmented buttons
              _headerTabPill(
                label: isSi ? 'නව වාර්තා ස්කෑන්' : 'New Lab Scan',
                icon: LucideIcons.scanLine,
                active: _activeTab == 0,
                onTap: () => setState(() => _activeTab = 0),
              ),
              _headerTabPill(
                label: isSi ? 'ඉතිහාසය සහ ප්‍රවණතා (${_history.length})' : 'History & Trends (${_history.length})',
                icon: LucideIcons.trendingUp,
                active: _activeTab == 1,
                onTap: () => setState(() => _activeTab = 1),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _headerTabPill({
    required String label,
    required IconData icon,
    required bool active,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: active ? Colors.white : Colors.white.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: active ? Colors.white : Colors.white.withValues(alpha: 0.25),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: active ? const Color(0xFF4F46E5) : Colors.white),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                color: active ? const Color(0xFF1E1B4B) : Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStepperBar(bool isSi) {
    final step = _currentStep;
    Widget item(int num, String label, IconData icon) {
      final done = step > num;
      final active = step == num;
      final color = done
          ? const Color(0xFF059669)
          : active
              ? const Color(0xFF4F46E5)
              : AppColors.muted;
      return Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: active
                ? const Color(0xFFEEF2FF)
                : done
                    ? const Color(0xFFECFDF5)
                    : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: color.withValues(alpha: active || done ? 0.45 : 0.2)),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 13,
                backgroundColor: color,
                child: done
                    ? const Icon(Icons.check, size: 15, color: Colors.white)
                    : Text('$num', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: color),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Row(
      children: [
        item(1, isSi ? '1. වාර්තාව උඩුගත කරන්න' : '1. Upload Report', LucideIcons.upload),
        const SizedBox(width: 10),
        item(2, isSi ? '2. OCR අගයන් තහවුරු කරන්න' : '2. Verify OCR Values', LucideIcons.checkSquare),
        const SizedBox(width: 10),
        item(3, isSi ? '3. අවදානම සහ නිර්දේශ' : '3. Risk & Recommendations', LucideIcons.heartPulse),
      ],
    );
  }

  Widget _buildErrorBanner(String msg) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.riskHighBg,
        borderRadius: BorderRadius.circular(12),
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

  Widget _buildUploadZone(bool isSi, bool isWide) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 12, offset: const Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.fileScan, color: Color(0xFF0D9488), size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isSi ? 'රසායනාගාර වාර්තාව ස්කෑන් කරන්න (JPG / PNG / පෙළ)' : 'Upload or Scan Clinical Lab Report',
                  style: AppTextStyles.h3.copyWith(fontSize: 16),
                ),
              ),
              if (_ocrResult != null || _collectEnteredBiomarkers().isNotEmpty)
                TextButton.icon(
                  onPressed: _clearScanForm,
                  icon: const Icon(LucideIcons.rotateCcw, size: 15),
                  label: Text(isSi ? 'මුල සිට' : 'Reset'),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            isSi
                ? 'Asiri, Nawaloka, Durdans, Lanka Hospitals හෝ රජයේ රෝහල් වාර්තා වලින් සීනි, කොලෙස්ටරෝල්, අක්මා සහ වකුගඩු අගයන් ස්වයංක්‍රීයව ලබා ගනී.'
                : 'Automatically extracts Blood Sugar (FBS, HbA1c), Lipid Profile (HDL, LDL, TG), Liver (ALT/SGPT, AST/SGOT, GGT), and Kidney (Creatinine, Urea) values with automatic SI unit conversion.',
            style: AppTextStyles.caption,
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            children: [
              ElevatedButton.icon(
                onPressed: _extractingOcr ? null : () => _pickAndExtractImage(ImageSource.gallery),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF4F46E5),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                icon: _extractingOcr
                    ? const SizedBox(
                        width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(LucideIcons.imagePlus, size: 18),
                label: Text(_extractingOcr
                    ? (isSi ? 'OCR කියවමින් පවතී...' : 'Scanning via OCR...')
                    : (isSi ? 'වාර්තා ඡායාරූපය තෝරන්න' : 'Upload Lab Report Image')),
              ),
              OutlinedButton.icon(
                onPressed: _extractingOcr ? null : () => _pickAndExtractImage(ImageSource.camera),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF0D9488),
                  side: const BorderSide(color: Color(0xFF0D9488)),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                icon: const Icon(LucideIcons.camera, size: 18),
                label: Text(isSi ? 'කැමරාවෙන් ගන්න' : 'Capture with Camera'),
              ),
              OutlinedButton.icon(
                onPressed: _extractingOcr ? null : () => _openPasteTextDialog(isSi),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.navy,
                  side: const BorderSide(color: AppColors.border),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                icon: const Icon(LucideIcons.clipboardPaste, size: 18),
                label: Text(isSi ? 'පෙළ අලවන්න' : 'Paste Lab Text'),
              ),
            ],
          ),
          if (_samples.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Divider(height: 1),
            const SizedBox(height: 12),
            Text(
              isSi ? 'ඉක්මන් ආදර්ශ වාර්තා (Demo):' : 'Quick Sri Lankan Sample Reports (Demo / Test):',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.body),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _samples
                  .map((s) => ActionChip(
                        avatar: const Icon(LucideIcons.flaskConical, size: 15, color: Color(0xFF4F46E5)),
                        label: Text(isSi ? s.titleSi : s.title, style: const TextStyle(fontSize: 12)),
                        backgroundColor: const Color(0xFFF5F3FF),
                        side: const BorderSide(color: Color(0xFFDDD6FE)),
                        onPressed: _extractingOcr ? null : () => _applySampleReport(s),
                      ))
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildVerificationSection(bool isSi, bool isWide) {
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
      crossAxisAlignment: CrossAxisAlignment.start,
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
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.eye, size: 17, color: Color(0xFF4F46E5)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isSi ? 'වාර්තා පෙරදසුන' : 'Report Preview & OCR Summary',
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
                _miniBadge(
                  'Engine: ${ocr.engine}',
                  const Color(0xFF4F46E5),
                  const Color(0xFFEEF2FF),
                ),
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
                icon: Icon(_showRawOcr ? LucideIcons.chevronUp : LucideIcons.chevronDown, size: 15),
                label: Text(_showRawOcr
                    ? (isSi ? 'මුල් OCR පෙළ සඟවන්න' : 'Hide Raw OCR Text')
                    : (isSi ? 'මුල් OCR පෙළ බලන්න' : 'View Raw OCR Text')),
              ),
              if (_showRawOcr)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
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
        ],
      ),
    );
  }

  Widget _buildBiomarkerEditorCard(bool isSi) {
    final panels = [
      ('glycemic', isSi ? 'රුධිර සීනි (Blood Sugar)' : 'Blood Sugar / Glycemic Panel', LucideIcons.droplets, const Color(0xFF7C3AED)),
      ('lipid', isSi ? 'කොලෙස්ටරෝල් (Lipid Profile)' : 'Lipid / Cardiovascular Profile', LucideIcons.heartPulse, const Color(0xFFE11D48)),
      ('liver', isSi ? 'අක්මා පරීක්ෂණ (Liver Panel)' : 'Liver / Hepatic Enzymes', LucideIcons.activity, const Color(0xFFD97706)),
      ('kidney', isSi ? 'වකුගඩු පරීක්ෂණ (Kidney Panel)' : 'Kidney / Renal Profile', LucideIcons.shieldCheck, const Color(0xFF0D9488)),
    ];

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.clipboardCheck, color: Color(0xFF4F46E5), size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isSi ? 'රසායනාගාර අගයන් තහවුරු හෝ සංස්කරණය කරන්න' : 'Verify & Edit Extracted Lab Biomarkers',
                  style: AppTextStyles.h3.copyWith(fontSize: 16),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            isSi
                ? 'අවදානම ගණනය කිරීමට පෙර OCR මගින් ලබාගත් අගයන් නිවැරදිදැයි පරීක්ෂා කරන්න (අවශ්‍ය නම් අතින් සංස්කරණය කළ හැක).'
                : 'Review OCR-detected values before running the Hybrid AI Risk Engine. You can edit or fill any field manually.',
            style: AppTextStyles.caption,
          ),
          const SizedBox(height: 14),
          // Resident Age & Sex row for accurate CKD-EPI 2021 eGFR
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: Wrap(
              spacing: 14,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  isSi ? 'eGFR ගණනය සඳහා:' : 'For CKD-EPI 2021 eGFR:',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.navy),
                ),
                SizedBox(
                  width: 110,
                  child: TextField(
                    controller: _ageController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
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
                    const Color(0xFF6D28D9),
                    const Color(0xFFEDE9FE),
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
                backgroundColor: const Color(0xFF0D9488),
                foregroundColor: Colors.white,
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
                    : (isSi ? 'අවදානම විශ්ලේෂණය කර නිර්දේශ ලබා ගන්න' : 'Analyze Risk & Generate Recommendations'),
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
      width: 220,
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
              fillColor: ocrItem != null ? const Color(0xFFF5F3FF) : const Color(0xFFFAFAFC),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(11),
                borderSide: BorderSide(
                  color: liveStatus != null && liveStatus != 'normal'
                      ? LabRiskTheme.tierColor(liveStatus).withValues(alpha: 0.6)
                      : ocrItem != null
                          ? const Color(0xFF8B5CF6)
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
                  _miniBadge(
                    'OCR ${(ocrItem.confidence * 100).round()}%',
                    const Color(0xFF6D28D9),
                    const Color(0xFFEDE9FE),
                  ),
                if (ocrItem?.converted == true)
                  _miniBadge(
                    'Converted (${ocrItem!.originalUnit})',
                    const Color(0xFFB45309),
                    const Color(0xFFFEF3C7),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // ------------------------------------------------------------------ Risk & Recommendations Dashboard

  Widget _buildRiskAndRecommendationsDashboard(LabScanReportRecord report, bool isSi, bool isWide) {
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
      crossAxisAlignment: CrossAxisAlignment.start,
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

        // Overall Wellness Score & Summary Card
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: tierColor.withValues(alpha: 0.35), width: 1.4),
            boxShadow: [
              BoxShadow(color: tierColor.withValues(alpha: 0.08), blurRadius: 18, offset: const Offset(0, 6)),
            ],
          ),
          child: Wrap(
            spacing: 24,
            runSpacing: 16,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              // Circular wellness score gauge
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
                        Text(
                          '/ 100',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.muted),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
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
                          report.evaluationMode == 'hybrid_clinical_ml'
                              ? 'Hybrid Clinical + ML'
                              : 'Clinical Guidelines',
                          const Color(0xFF4F46E5),
                          const Color(0xFFEEF2FF),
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
                          ? '${report.residentName ?? 'නේවාසිකයා'} — රසායනාගාර සෞඛ්‍ය සාරාංශය'
                          : '${report.residentName ?? 'Resident'} — Clinical Lab Risk Summary',
                      style: AppTextStyles.h3.copyWith(fontSize: 17),
                    ),
                    const SizedBox(height: 8),
                    // Derived clinical indices strip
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
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () => context.go('/dashboard/care-plans?residentId=${report.residentId}&domain=3'),
                          icon: const Icon(LucideIcons.clipboardList, size: 15),
                          label: Text(isSi ? 'සත්කාර සැලසුමේ බලන්න' : 'Open in Care Plans'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => context.go('/dashboard/reports'),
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
        const SizedBox(height: 18),

        // 4 Organ Domain Cards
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

        // Personalized Recommendations Section
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border),
          ),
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
                      const Icon(LucideIcons.sparkles, color: Color(0xFF7C3AED), size: 20),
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
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    const Icon(LucideIcons.info, size: 15, color: AppColors.muted),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        isSi
                            ? (report.disclaimerSi.isNotEmpty ? report.disclaimerSi : report.disclaimer)
                            : report.disclaimer,
                        style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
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

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: domain.assessed ? color.withValues(alpha: 0.35) : AppColors.border),
      ),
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
        color: const Color(0xFFFAFAFD),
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
      return const Center(
        child: Padding(padding: EdgeInsets.all(48), child: CircularProgressIndicator()),
      );
    }

    if (_history.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(36),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          children: [
            const Icon(LucideIcons.fileSearch, size: 42, color: AppColors.muted),
            const SizedBox(height: 12),
            Text(
              isSi ? 'මෙම නේවාසිකයා සඳහා සුරැකි රසායනාගාර වාර්තා නොමැත.' : 'No Lab Reports Scanned Yet for This Resident',
              style: AppTextStyles.h4,
            ),
            const SizedBox(height: 8),
            ElevatedButton.icon(
              onPressed: () => setState(() => _activeTab = 0),
              icon: const Icon(LucideIcons.scanText, size: 16),
              label: Text(isSi ? 'පළමු වාර්තාව ස්කෑන් කරන්න' : 'Scan First Lab Report'),
            ),
          ],
        ),
      );
    }

    final chrono = _history.reversed.toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (chrono.length >= 2) ...[
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.border),
            ),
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
                      gridData: FlGridData(show: true, horizontalInterval: 25),
                      borderData: FlBorderData(show: false),
                      titlesData: FlTitlesData(
                        rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                        leftTitles: AxisTitles(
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
                          color: const Color(0xFF0D9488),
                          barWidth: 3.2,
                          dotData: const FlDotData(show: true),
                          belowBarData: BarAreaData(
                            show: true,
                            color: const Color(0xFF0D9488).withValues(alpha: 0.14),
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
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
            ),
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
                    });
                  },
                  icon: const Icon(LucideIcons.externalLink, size: 15),
                  label: Text(isSi ? 'බලන්න' : 'View'),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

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
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(8),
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
