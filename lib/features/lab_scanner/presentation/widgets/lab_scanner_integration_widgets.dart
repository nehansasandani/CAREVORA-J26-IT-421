import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../shared/widgets/carevora_avatar.dart';
import '../../application/lab_scanner_service.dart';
import '../../domain/lab_scan_models.dart';

/// ---------------------------------------------------------------------------
/// 1. RESIDENT DIRECTORY — 4th Tab: "Lab Reports" (රසායනාගාර වාර්තා)
/// ---------------------------------------------------------------------------
class ResidentLabReportTabView extends StatefulWidget {
  final int residentId;
  final String residentName;
  final bool isSinhala;
  final String? token;

  const ResidentLabReportTabView({
    super.key,
    required this.residentId,
    required this.residentName,
    required this.isSinhala,
    this.token,
  });

  @override
  State<ResidentLabReportTabView> createState() => _ResidentLabReportTabViewState();
}

class _ResidentLabReportTabViewState extends State<ResidentLabReportTabView> {
  bool _loading = true;
  List<LabScanReportRecord> _history = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant ResidentLabReportTabView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.residentId != widget.residentId || oldWidget.token != widget.token) {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final items = await LabScannerService.fetchResidentHistory(
      residentId: widget.residentId,
      token: widget.token,
    );
    if (!mounted) return;
    setState(() {
      _history = items;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isSi = widget.isSinhala;
    if (_loading) {
      return Container(
        padding: const EdgeInsets.all(36),
        decoration: _cardDeco(),
        child: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_history.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(28),
        decoration: _cardDeco(),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFCCFBF1),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(LucideIcons.scanText, size: 32, color: Color(0xFF0D9488)),
            ),
            const SizedBox(height: 12),
            Text(
              isSi ? 'රසායනාගාර වාර්තා තවම ස්කෑන් කර නැත' : 'No Lab Reports Scanned Yet',
              style: AppTextStyles.h4,
            ),
            const SizedBox(height: 6),
            Text(
              isSi
                  ? '${widget.residentName} සඳහා රුධිර වාර්තාවක් OCR මගින් ස්කෑන් කර අවදානම් මට්ටම සහ නිර්දේශ ලබා ගන්න.'
                  : 'Scan a clinical blood report via OCR to evaluate Glycemic, Lipid, Liver, and Kidney risks for ${widget.residentName}.',
              style: AppTextStyles.caption,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () => context.go('/dashboard/lab-scanner?residentId=${widget.residentId}'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0D9488),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              icon: const Icon(LucideIcons.scanText, size: 17),
              label: Text(isSi ? 'රසායනාගාර වාර්තාවක් ස්කෑන් කරන්න' : 'Scan Lab Report via OCR'),
            ),
          ],
        ),
      );
    }

    final latest = _history.first;
    final color = LabRiskTheme.tierColor(latest.overallRiskTier);
    final bg = LabRiskTheme.tierBg(latest.overallRiskTier);
    final egfr = latest.derivedIndices['egfr_ckd_epi_2021'];

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: _cardDeco(),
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
                  CircleAvatar(
                    radius: 26,
                    backgroundColor: bg,
                    child: Text(
                      latest.overallWellnessScore.toStringAsFixed(0),
                      style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 18),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            isSi ? 'නවතම රසායනාගාර අවදානම් සාරාංශය' : 'Latest OCR Lab Risk Summary',
                            style: AppTextStyles.h3.copyWith(fontSize: 16),
                          ),
                          _pill(LabRiskTheme.tierLabel(latest.overallRiskTier, isSinhala: isSi), color, bg),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${latest.sourceFileName ?? 'Lab Scan'}  •  ${_history.length} ${isSi ? 'වාර්තා' : 'scans'}'
                        '${egfr != null ? '  •  eGFR: $egfr' : ''}',
                        style: AppTextStyles.caption,
                      ),
                    ],
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => context.go('/dashboard/care-plans?residentId=${widget.residentId}&domain=3'),
                    icon: const Icon(LucideIcons.clipboardList, size: 15),
                    label: Text(isSi ? 'සත්කාර සැලසුම' : 'Lab Care Plan'),
                  ),
                  ElevatedButton.icon(
                    onPressed: () => context.go('/dashboard/lab-scanner?residentId=${widget.residentId}'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0D9488),
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(LucideIcons.scanText, size: 15),
                    label: Text(isSi ? 'නව ස්කෑන්' : 'Scan New Report'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          // 4 Organ risk chips
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              _organStatusChip(isSi ? 'රුධිර සීනි' : 'Glycemic', latest.glycemicTier, isSi),
              _organStatusChip(isSi ? 'හෘද / ලිපිඩ' : 'Cardiovascular', latest.cardiovascularTier, isSi),
              _organStatusChip(isSi ? 'අක්මාව' : 'Liver', latest.liverTier, isSi),
              _organStatusChip(isSi ? 'වකුගඩු' : 'Kidney', latest.kidneyTier, isSi),
            ],
          ),
          if (latest.abnormalBiomarkers.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              isSi ? 'අවධානය යොමු කළ යුතු අගයන්:' : 'Flagged Abnormal Biomarkers:',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: AppColors.navy),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: latest.abnormalBiomarkers
                  .map((b) => Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: LabRiskTheme.tierBg(b.status),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: LabRiskTheme.tierColor(b.status).withValues(alpha: 0.3)),
                        ),
                        child: Text(
                          '${b.label}: ${b.value} ${b.unit} (${b.status.toUpperCase()})',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: LabRiskTheme.tierColor(b.status),
                          ),
                        ),
                      ))
                  .toList(),
            ),
          ],
          if (latest.recommendations.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              isSi ? 'ප්‍රධාන නිර්දේශ:' : 'Top Clinical Recommendations:',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: AppColors.navy),
            ),
            const SizedBox(height: 8),
            ...latest.recommendations.take(3).map(
                  (rec) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          LucideIcons.checkCircle2,
                          size: 16,
                          color: LabRiskTheme.tierColor(rec.priority == 'URGENT' ? 'CRITICAL' : rec.priority),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isSi ? rec.titleSi : rec.title,
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: AppColors.navy),
                              ),
                              Text(
                                isSi ? rec.descriptionSi : rec.description,
                                style: const TextStyle(fontSize: 12, color: AppColors.body),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
          ],
        ],
      ),
    );
  }
}

/// ---------------------------------------------------------------------------
/// 2. CARE PLANS — 4th Domain Card: "Lab Care Plan" (රසායනාගාර සත්කාර)
/// ---------------------------------------------------------------------------
class CarePlanLabProtocolCard extends StatefulWidget {
  final int residentId;
  final String residentName;
  final bool isSinhala;
  final String? token;

  const CarePlanLabProtocolCard({
    super.key,
    required this.residentId,
    required this.residentName,
    required this.isSinhala,
    this.token,
  });

  @override
  State<CarePlanLabProtocolCard> createState() => _CarePlanLabProtocolCardState();
}

class _CarePlanLabProtocolCardState extends State<CarePlanLabProtocolCard> {
  bool _loading = true;
  LabScanReportRecord? _latest;
  Set<String> _checkedItems = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant CarePlanLabProtocolCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.residentId != widget.residentId || oldWidget.token != widget.token) {
      _load();
    }
  }

  String _prefsKey(int reportId) => 'lab_care_plan_checked_${widget.residentId}_$reportId';

  Future<void> _load() async {
    setState(() => _loading = true);
    final latest = await LabScannerService.fetchResidentLatest(
      residentId: widget.residentId,
      token: widget.token,
    );
    Set<String> checked = {};
    if (latest != null) {
      final prefs = await SharedPreferences.getInstance();
      checked = (prefs.getStringList(_prefsKey(latest.id)) ?? const []).toSet();
    }
    if (!mounted) return;
    setState(() {
      _latest = latest;
      _checkedItems = checked;
      _loading = false;
    });
  }

  Future<void> _toggleAction(String key) async {
    final report = _latest;
    if (report == null) return;
    setState(() {
      if (_checkedItems.contains(key)) {
        _checkedItems.remove(key);
      } else {
        _checkedItems.add(key);
      }
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_prefsKey(report.id), _checkedItems.toList());
  }

  @override
  Widget build(BuildContext context) {
    final isSi = widget.isSinhala;
    if (_loading) {
      return Container(
        padding: const EdgeInsets.all(36),
        decoration: _cardDeco(),
        child: const Center(child: CircularProgressIndicator()),
      );
    }

    final report = _latest;
    if (report == null) {
      return Container(
        padding: const EdgeInsets.all(28),
        decoration: _cardDeco(),
        child: Column(
          children: [
            const Icon(LucideIcons.scanText, size: 36, color: Color(0xFF0D9488)),
            const SizedBox(height: 10),
            Text(
              isSi ? 'රසායනාගාර සත්කාර සැලසුම තවම සාදා නැත' : 'No Lab-Based Care Plan Available Yet',
              style: AppTextStyles.h4,
            ),
            const SizedBox(height: 6),
            Text(
              isSi
                  ? '${widget.residentName} ගේ රසායනාගාර වාර්තාවක් ස්කෑන් කළ පසු වෛද්‍ය, ආහාර සහ දෛනික සත්කාර පිරික්සුම් ලැයිස්තුව ස්වයංක්‍රීයව මෙහි දිස්වේ.'
                  : 'Scan a lab report for ${widget.residentName} to auto-generate a personalized medical, dietary, and caregiver monitoring checklist.',
              style: AppTextStyles.caption,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () => context.go('/dashboard/lab-scanner?residentId=${widget.residentId}'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0D9488),
                foregroundColor: Colors.white,
              ),
              icon: const Icon(LucideIcons.scanText, size: 16),
              label: Text(isSi ? 'රසායනාගාර වාර්තාව ස්කෑන් කරන්න' : 'Open Lab Report Scanner'),
            ),
          ],
        ),
      );
    }

    final color = LabRiskTheme.tierColor(report.overallRiskTier);
    final bg = LabRiskTheme.tierBg(report.overallRiskTier);
    final totalRecs = report.recommendations.length;
    final completedCount = _checkedItems.length.clamp(0, totalRecs);

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: _cardDeco(),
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
                  Container(
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
                    child: Icon(LucideIcons.scanText, color: color, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isSi ? 'රසායනාගාර සත්කාර සහ ආහාර සැලසුම' : 'Clinical Lab & Biomarker Care Protocol',
                        style: AppTextStyles.h3.copyWith(fontSize: 16.5),
                      ),
                      const SizedBox(height: 2),
                      Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _pill(LabRiskTheme.tierLabel(report.overallRiskTier, isSinhala: isSi), color, bg),
                          Text(
                            '${isSi ? 'සෞඛ්‍ය ලකුණු' : 'Lab Wellness'}: ${report.overallWellnessScore.toStringAsFixed(0)}/100',
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: AppColors.navy),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
              ElevatedButton.icon(
                onPressed: () => context.go('/dashboard/lab-scanner?residentId=${widget.residentId}'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0D9488),
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(LucideIcons.scanLine, size: 15),
                label: Text(isSi ? 'නව වාර්තාවක් ස්කෑන් කරන්න' : 'Scan Updated Report'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              _organStatusChip(isSi ? 'රුධිර සීනි' : 'Glycemic', report.glycemicTier, isSi),
              _organStatusChip(isSi ? 'හෘද / ලිපිඩ' : 'Cardiovascular', report.cardiovascularTier, isSi),
              _organStatusChip(isSi ? 'අක්මාව' : 'Liver', report.liverTier, isSi),
              _organStatusChip(isSi ? 'වකුගඩු' : 'Kidney', report.kidneyTier, isSi),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: Text(
                  isSi ? 'සත්කාරක ක්‍රියාමාර්ග පිරික්සුම් ලැයිස්තුව' : 'Caregiver Action Checklist (From Latest Lab Scan)',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: AppColors.navy),
                ),
              ),
              _pill(
                '$completedCount / $totalRecs ${isSi ? 'සම්පූර්ණයි' : 'Done'}',
                const Color(0xFF0D9488),
                const Color(0xFFCCFBF1),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...List.generate(report.recommendations.length, (i) {
            final rec = report.recommendations[i];
            final itemKey = '${rec.category}_${rec.domain}_$i';
            final checked = _checkedItems.contains(itemKey);
            final catLabel = switch (rec.category) {
              'medical_followup' => isSi ? 'වෛද්‍ය' : 'Medical',
              'diet_plan' => isSi ? 'ආහාර' : 'Diet',
              _ => isSi ? 'දෛනික' : 'Care',
            };
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: checked ? const Color(0xFFF0FDF4) : const Color(0xFFFAFAFD),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: checked ? const Color(0xFF86EFAC) : AppColors.border,
                ),
              ),
              child: CheckboxListTile(
                value: checked,
                onChanged: (_) => _toggleAction(itemKey),
                activeColor: const Color(0xFF059669),
                controlAffinity: ListTileControlAffinity.leading,
                title: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      isSi ? rec.titleSi : rec.title,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        decoration: checked ? TextDecoration.lineThrough : null,
                        color: checked ? AppColors.muted : AppColors.navy,
                      ),
                    ),
                    _pill(catLabel, const Color(0xFF4F46E5), const Color(0xFFEEF2FF)),
                    _pill(
                      rec.priority,
                      LabRiskTheme.tierColor(rec.priority == 'URGENT' ? 'CRITICAL' : rec.priority),
                      LabRiskTheme.tierBg(rec.priority == 'URGENT' ? 'CRITICAL' : rec.priority),
                    ),
                  ],
                ),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    isSi ? rec.descriptionSi : rec.description,
                    style: const TextStyle(fontSize: 12, color: AppColors.body),
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}

/// ---------------------------------------------------------------------------
/// 3. ANALYTICS DASHBOARD — Facility-Wide Lab Report & Biomarker Analytics
///    Strictly scoped to the logged-in Elder Care Home & matched to Carevora's
///    lavender-indigo-teal executive dashboard theme.
/// ---------------------------------------------------------------------------
class FacilityLabAnalyticsSection extends StatefulWidget {
  final bool isSinhala;
  final String? token;
  final String? facilityName;
  final Set<int>? allowedResidentIds;
  final Map<int, String?>? avatarUrlsByResidentId;

  const FacilityLabAnalyticsSection({
    super.key,
    required this.isSinhala,
    this.token,
    this.facilityName,
    this.allowedResidentIds,
    this.avatarUrlsByResidentId,
  });

  @override
  State<FacilityLabAnalyticsSection> createState() => _FacilityLabAnalyticsSectionState();
}

class _FacilityLabAnalyticsSectionState extends State<FacilityLabAnalyticsSection> {
  bool _loading = true;
  LabFacilitySummary? _summary;
  String _rowFilter = 'ALL'; // ALL | SCANNED | UNSCANNED

  static const Color _brandPurple = AppColors.primary;
  static const Color _brandIndigo = Color(0xFF4F46E5);
  static const Color _brandTeal = Color(0xFF0D9488);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant FacilityLabAnalyticsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.token != widget.token) {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final summary = await LabScannerService.fetchFacilitySummary(token: widget.token);
    if (!mounted) return;
    setState(() {
      _summary = summary;
      _loading = false;
    });
  }

  /// Apply client-side Elder Care Home scope safeguard on top of backend scoping,
  /// so counts, averages, donut chart, and resident rows always match this exact home.
  LabFacilitySummary? _scopedSummary() {
    final raw = _summary;
    if (raw == null) return null;
    final allowed = widget.allowedResidentIds;
    if (allowed == null || allowed.isEmpty) return raw;

    final filtered = raw.residentSnapshots
        .where((s) => allowed.contains(s.residentId))
        .toList();

    int low = 0, watch = 0, high = 0, critical = 0, scanned = 0;
    double scoreSum = 0;
    int scoreCount = 0;

    for (final snap in filtered) {
      final tier = snap.overallRiskTier.toUpperCase();
      if (tier == 'UNSCANNED') continue;
      scanned++;
      if (snap.wellnessScore != null) {
        scoreSum += snap.wellnessScore!;
        scoreCount++;
      }
      switch (tier) {
        case 'CRITICAL':
          critical++;
          break;
        case 'HIGH':
          high++;
          break;
        case 'WATCH':
          watch++;
          break;
        default:
          low++;
      }
    }

    return LabFacilitySummary(
      totalResidents: filtered.length,
      scannedResidents: scanned,
      totalReports: scanned == raw.scannedResidents ? raw.totalReports : scanned,
      averageWellnessScore: scoreCount > 0 ? double.parse((scoreSum / scoreCount).toStringAsFixed(1)) : null,
      lowRiskCount: low,
      watchRiskCount: watch,
      highRiskCount: high,
      criticalRiskCount: critical,
      abnormalBiomarkerCounts: scanned > 0 ? raw.abnormalBiomarkerCounts : const {},
      residentSnapshots: filtered,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isSi = widget.isSinhala;
    final scoped = _scopedSummary();
    final unscannedCount = scoped != null ? (scoped.totalResidents - scoped.scannedResidents).clamp(0, 9999) : 0;

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFF5F3FF), Color(0xFFFFFFFF), Color(0xFFF0FDFA)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFDDD6FE), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: _brandPurple.withValues(alpha: 0.08),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Executive themed header row
          Wrap(
            spacing: 12,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [_brandPurple, _brandIndigo],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(13),
                      boxShadow: [
                        BoxShadow(
                          color: _brandPurple.withValues(alpha: 0.24),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: const Icon(LucideIcons.scanText, color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            isSi ? 'රසායනාගාර වාර්තා විශ්ලේෂණය (OCR)' : 'Clinical Lab & Biomarker Analytics',
                            style: const TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                          if (widget.facilityName != null && widget.facilityName!.isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                              decoration: BoxDecoration(
                                color: AppColors.primarySoft,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                widget.facilityName!,
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: _brandPurple,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        isSi
                            ? 'මෙම වැඩිහිටි නිවාසයේ නේවාසිකයන්ගේ OCR රුධිර වාර්තා සහ Hybrid AI අවදානම් දත්ත'
                            : 'Scoped to your elder care home residents • OCR Biomarkers + Hybrid Clinical/ML Engine',
                        style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
                      ),
                    ],
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (scoped != null && unscannedCount > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF3C7),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFFCD34D)),
                      ),
                      child: Text(
                        isSi ? 'තවම ස්කෑන් නොකළ: $unscannedCount' : '$unscannedCount not scanned yet',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFFB45309),
                        ),
                      ),
                    ),
                  IconButton(
                    onPressed: _load,
                    tooltip: isSi ? 'නැවුම් කරන්න' : 'Refresh',
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white,
                      side: const BorderSide(color: Color(0xFFE2E8F0)),
                    ),
                    icon: const Icon(LucideIcons.refreshCw, size: 16, color: _brandIndigo),
                  ),
                  ElevatedButton.icon(
                    onPressed: () => context.go('/dashboard/lab-scanner'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _brandPurple,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                      textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                    ),
                    icon: const Icon(LucideIcons.scanLine, size: 15),
                    label: Text(isSi ? 'වාර්තා ස්කෑන් කරන්න' : 'Open Lab Scanner'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 18),
          if (_loading)
            const Center(child: Padding(padding: EdgeInsets.all(28), child: CircularProgressIndicator()))
          else if (scoped == null || scoped.totalResidents == 0)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                children: [
                  const Icon(LucideIcons.flaskConical, color: _brandPurple, size: 26),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      isSi
                          ? 'මෙම වැඩිහිටි නිවාසයේ නේවාසිකයන් සඳහා තවම රසායනාගාර වාර්තා දත්ත නොමැත.'
                          : 'No lab scan data is available for this elder care home yet.',
                      style: const TextStyle(fontSize: 13, color: AppColors.body),
                    ),
                  ),
                ],
              ),
            )
          else
            _buildSummaryBody(scoped, isSi),
        ],
      ),
    );
  }

  Widget _buildSummaryBody(LabFacilitySummary s, bool isSi) {
    final highPlusCrit = s.highRiskCount + s.criticalRiskCount;
    final topAbnormals = s.abnormalBiomarkerCounts.entries.take(5).toList();
    final maxAbnormal = topAbnormals.isNotEmpty ? topAbnormals.first.value : 1;

    final visibleSnapshots = switch (_rowFilter) {
      'SCANNED' => s.residentSnapshots.where((r) => r.overallRiskTier != 'UNSCANNED').toList(),
      'UNSCANNED' => s.residentSnapshots.where((r) => r.overallRiskTier == 'UNSCANNED').toList(),
      _ => s.residentSnapshots,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 4 Carevora-themed KPI Bento Cards with top accent bar
        LayoutBuilder(
          builder: (ctx, c) {
            final cols = c.maxWidth >= 900 ? 4 : (c.maxWidth >= 520 ? 2 : 1);
            final cardW = (c.maxWidth - (cols - 1) * 14) / cols;
            return Wrap(
              spacing: 14,
              runSpacing: 14,
              children: [
                SizedBox(
                  width: cardW,
                  child: _themedKpiCard(
                    label: isSi ? 'ස්කෑන් කළ නේවාසිකයන්' : 'Residents Scanned',
                    value: '${s.scannedResidents} / ${s.totalResidents}',
                    caption: isSi ? 'මෙම නිවාසය තුළ' : 'In your care home',
                    accent: _brandPurple,
                    icon: LucideIcons.users,
                  ),
                ),
                SizedBox(
                  width: cardW,
                  child: _themedKpiCard(
                    label: isSi ? 'සාමාන්‍ය සෞඛ්‍ය ලකුණු' : 'Avg Lab Wellness',
                    value: s.averageWellnessScore != null ? '${s.averageWellnessScore!.toStringAsFixed(1)}%' : '--',
                    caption: isSi ? 'Hybrid AI සාමාන්‍යය' : 'Hybrid AI average',
                    accent: _brandTeal,
                    icon: LucideIcons.heartPulse,
                  ),
                ),
                SizedBox(
                  width: cardW,
                  child: _themedKpiCard(
                    label: isSi ? 'ඉහළ / හදිසි අවදානම්' : 'High / Critical Flags',
                    value: '$highPlusCrit',
                    caption: highPlusCrit > 0
                        ? (isSi ? 'වෛද්‍ය අවධානය අවශ්‍යයි' : 'Needs clinical review')
                        : (isSi ? 'සියල්ල ස්ථාවරයි' : 'All clear currently'),
                    accent: highPlusCrit > 0 ? const Color(0xFFEF4444) : const Color(0xFF10B981),
                    icon: LucideIcons.alertTriangle,
                  ),
                ),
                SizedBox(
                  width: cardW,
                  child: _themedKpiCard(
                    label: isSi ? 'මුළු වාර්තා ගණන' : 'Total Lab Reports',
                    value: '${s.totalReports}',
                    caption: isSi ? 'OCR සුරැකි වාර්තා' : 'Saved OCR scans',
                    accent: _brandIndigo,
                    icon: LucideIcons.fileText,
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 18),

        // Risk Distribution Donut + Top Abnormal Biomarkers
        LayoutBuilder(
          builder: (ctx, c) {
            final sideBySide = c.maxWidth >= 780;
            final donutCard = Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(LucideIcons.pieChart, size: 16, color: _brandPurple),
                      const SizedBox(width: 8),
                      Text(
                        isSi ? 'අවදානම් මට්ටම් ව්‍යාප්තිය' : 'Lab Risk Tier Distribution',
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: Color(0xFF0F172A)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (s.scannedResidents == 0)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 28),
                      child: Center(
                        child: Text(
                          isSi ? 'තවම ස්කෑන් කළ වාර්තා නොමැත' : 'Scan a resident report to populate risk distribution.',
                          style: AppTextStyles.caption,
                        ),
                      ),
                    )
                  else
                    Row(
                      children: [
                        SizedBox(
                          width: 144,
                          height: 144,
                          child: PieChart(
                            PieChartData(
                              centerSpaceRadius: 36,
                              sectionsSpace: 2,
                              sections: [
                                if (s.lowRiskCount > 0)
                                  PieChartSectionData(
                                    value: s.lowRiskCount.toDouble(),
                                    color: const Color(0xFF10B981),
                                    title: '${s.lowRiskCount}',
                                    titleStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12),
                                    radius: 34,
                                  ),
                                if (s.watchRiskCount > 0)
                                  PieChartSectionData(
                                    value: s.watchRiskCount.toDouble(),
                                    color: const Color(0xFFF59E0B),
                                    title: '${s.watchRiskCount}',
                                    titleStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12),
                                    radius: 34,
                                  ),
                                if (s.highRiskCount > 0)
                                  PieChartSectionData(
                                    value: s.highRiskCount.toDouble(),
                                    color: const Color(0xFFEF4444),
                                    title: '${s.highRiskCount}',
                                    titleStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12),
                                    radius: 34,
                                  ),
                                if (s.criticalRiskCount > 0)
                                  PieChartSectionData(
                                    value: s.criticalRiskCount.toDouble(),
                                    color: const Color(0xFF991B1B),
                                    title: '${s.criticalRiskCount}',
                                    titleStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12),
                                    radius: 34,
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 20),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _legendRow(isSi ? 'අඩු අවදානම්' : 'Low Risk', s.lowRiskCount, const Color(0xFF10B981)),
                              _legendRow(isSi ? 'අවධානය' : 'Watch', s.watchRiskCount, const Color(0xFFF59E0B)),
                              _legendRow(isSi ? 'ඉහළ අවදානම්' : 'High Risk', s.highRiskCount, const Color(0xFFEF4444)),
                              _legendRow(isSi ? 'හදිසි අවදානම්' : 'Critical', s.criticalRiskCount, const Color(0xFF991B1B)),
                            ],
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            );

            final abnormalCard = Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(LucideIcons.activity, size: 16, color: _brandIndigo),
                      const SizedBox(width: 8),
                      Text(
                        isSi ? 'වැඩිපුරම හමු වූ අසාමාන්‍ය අගයන්' : 'Most Frequent Abnormal Biomarkers',
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: Color(0xFF0F172A)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (topAbnormals.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF5F3FF),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          const Icon(LucideIcons.checkCircle2, size: 18, color: Color(0xFF10B981)),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              isSi
                                  ? 'ස්කෑන් කළ නේවාසිකයන් අතර අසාමාන්‍ය රසායනාගාර අගයන් කිසිවක් වාර්තා වී නැත.'
                                  : 'No abnormal biomarkers flagged across scanned residents in your care home.',
                              style: const TextStyle(fontSize: 12.5, color: Color(0xFF475569)),
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    ...topAbnormals.map((e) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(e.key, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF0F172A))),
                                  ),
                                  Text(
                                    '${e.value} ${isSi ? 'දෙනෙක්' : 'residents'}',
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: _brandPurple),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 5),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: LinearProgressIndicator(
                                  value: (e.value / maxAbnormal).clamp(0.12, 1.0),
                                  minHeight: 7,
                                  backgroundColor: AppColors.primarySoft,
                                  valueColor: const AlwaysStoppedAnimation<Color>(_brandPurple),
                                ),
                              ),
                            ],
                          ),
                        )),
                ],
              ),
            );

            if (sideBySide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: donutCard),
                  const SizedBox(width: 14),
                  Expanded(child: abnormalCard),
                ],
              );
            }
            return Column(
              children: [
                donutCard,
                const SizedBox(height: 12),
                abnormalCard,
              ],
            );
          },
        ),
        const SizedBox(height: 18),

        // Resident Clinical Lab Priority Matrix (Scoped strictly to this elder care home)
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE2E8F0)),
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
                      const Icon(LucideIcons.clipboardList, size: 17, color: _brandPurple),
                      const SizedBox(width: 8),
                      Text(
                        isSi
                            ? 'මෙම නිවාසයේ නේවාසිකයන්ගේ රසායනාගාර තත්ත්වය (${s.totalResidents})'
                            : 'Care Home Resident Lab Priority Matrix (${s.totalResidents})',
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: Color(0xFF0F172A)),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 6,
                    children: [
                      _filterPill('ALL', isSi ? 'සියල්ල (${s.totalResidents})' : 'All (${s.totalResidents})'),
                      _filterPill('SCANNED', isSi ? 'ස්කෑන් කළ (${s.scannedResidents})' : 'Scanned (${s.scannedResidents})'),
                      _filterPill('UNSCANNED', isSi ? 'නොකළ (${s.totalResidents - s.scannedResidents})' : 'Pending (${s.totalResidents - s.scannedResidents})'),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (visibleSnapshots.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Text(
                    isSi ? 'මෙම පෙරහන සඳහා නේවාසිකයන් නොමැත.' : 'No residents match this filter.',
                    style: AppTextStyles.caption,
                  ),
                )
              else
                ...visibleSnapshots.map((snap) {
                  final tColor = LabRiskTheme.tierColor(snap.overallRiskTier);
                  final tBg = LabRiskTheme.tierBg(snap.overallRiskTier);
                  final initials = snap.residentName
                      .trim()
                      .split(RegExp(r'\s+'))
                      .where((p) => p.isNotEmpty)
                      .take(2)
                      .map((p) => p[0].toUpperCase())
                      .join();
                  return InkWell(
                    onTap: () => context.go('/dashboard/lab-scanner?residentId=${snap.residentId}'),
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFAF9FD),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFECE8F7)),
                      ),
                      child: Row(
                        children: [
                          CarevoraAvatar(
                            avatarUrl: widget.avatarUrlsByResidentId?[snap.residentId],
                            radius: 18,
                            initials: initials.isNotEmpty ? initials : 'R',
                            backgroundColor: AppColors.primarySoft,
                            foregroundColor: _brandPurple,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  snap.residentName,
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: Color(0xFF0F172A)),
                                ),
                                const SizedBox(height: 2),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      '${isSi ? 'කාමරය' : 'Room'} ${snap.roomNumber}',
                                      style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B), fontWeight: FontWeight.w600),
                                    ),
                                    if (snap.overallRiskTier != 'UNSCANNED' && snap.abnormalCount != null)
                                      Text(
                                        '• ${snap.abnormalCount} ${isSi ? 'අසාමාන්‍ය අගයන්' : 'abnormal'}',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: (snap.abnormalCount ?? 0) > 0 ? const Color(0xFFD97706) : const Color(0xFF059669),
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          if (snap.wellnessScore != null)
                            Padding(
                              padding: const EdgeInsets.only(right: 12),
                              child: Text(
                                '${snap.wellnessScore!.toStringAsFixed(0)}%',
                                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: tColor),
                              ),
                            ),
                          _pill(LabRiskTheme.tierLabel(snap.overallRiskTier, isSinhala: isSi), tColor, tBg),
                          const SizedBox(width: 8),
                          const Icon(LucideIcons.chevronRight, size: 16, color: _brandPurple),
                        ],
                      ),
                    ),
                  );
                }),
            ],
          ),
        ),
      ],
    );
  }

  Widget _filterPill(String key, String label) {
    final active = _rowFilter == key;
    return InkWell(
      onTap: () => setState(() => _rowFilter = key),
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(
          color: active ? _brandPurple : const Color(0xFFF5F3FF),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: active ? _brandPurple : const Color(0xFFDDD6FE)),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: active ? Colors.white : _brandPurple,
          ),
        ),
      ),
    );
  }

  Widget _themedKpiCard({
    required String label,
    required String value,
    required String caption,
    required Color accent,
    required IconData icon,
  }) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(height: 4, color: accent),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(icon, size: 18, color: accent),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          value,
                          style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: accent),
                        ),
                        Text(
                          label,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          caption,
                          style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: Color(0xFF64748B)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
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

  Widget _legendRow(String label, int count, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        children: [
          Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 8),
          Expanded(child: Text(label, style: const TextStyle(fontSize: 12.5, color: Color(0xFF475569), fontWeight: FontWeight.w600))),
          Text('$count', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: color)),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Shared internal UI helpers
// ---------------------------------------------------------------------------

BoxDecoration _cardDeco() => BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: AppColors.border),
      boxShadow: [
        BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 12, offset: const Offset(0, 4)),
      ],
    );

Widget _pill(String text, Color fg, Color bg) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(text, style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.w800)),
    );

Widget _organStatusChip(String label, String tier, bool isSi) {
  final c = LabRiskTheme.tierColor(tier);
  final bg = LabRiskTheme.tierBg(tier);
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: c.withValues(alpha: 0.25)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 7, height: 7, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(
          '$label: ${LabRiskTheme.tierLabel(tier, isSinhala: isSi)}',
          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: c),
        ),
      ],
    ),
  );
}
