import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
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
/// ---------------------------------------------------------------------------
class FacilityLabAnalyticsSection extends StatefulWidget {
  final bool isSinhala;
  final String? token;

  const FacilityLabAnalyticsSection({
    super.key,
    required this.isSinhala,
    this.token,
  });

  @override
  State<FacilityLabAnalyticsSection> createState() => _FacilityLabAnalyticsSectionState();
}

class _FacilityLabAnalyticsSectionState extends State<FacilityLabAnalyticsSection> {
  bool _loading = true;
  LabFacilitySummary? _summary;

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

  @override
  Widget build(BuildContext context) {
    final isSi = widget.isSinhala;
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
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFCCFBF1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(LucideIcons.scanText, color: Color(0xFF0D9488), size: 22),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isSi ? 'රසායනාගාර වාර්තා සහ ජෛව දර්ශක විශ්ලේෂණය' : 'Clinical Lab Report & Biomarker Analytics',
                        style: AppTextStyles.h3.copyWith(fontSize: 17),
                      ),
                      Text(
                        isSi
                            ? 'OCR රසායනාගාර ස්කෑන් සහ Hybrid AI අවදානම් දත්ත මත පදනම්ව'
                            : 'Live facility insights from Lab Report Scanner (OCR + Hybrid Clinical/ML Engine)',
                        style: AppTextStyles.caption,
                      ),
                    ],
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                children: [
                  IconButton(
                    onPressed: _load,
                    tooltip: isSi ? 'නැවුම් කරන්න' : 'Refresh',
                    icon: const Icon(LucideIcons.refreshCw, size: 18),
                  ),
                  ElevatedButton.icon(
                    onPressed: () => context.go('/dashboard/lab-scanner'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0D9488),
                      foregroundColor: Colors.white,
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
          else if (_summary == null || _summary!.scannedResidents == 0)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  const Icon(LucideIcons.flaskConical, color: Color(0xFF0D9488), size: 28),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      isSi
                          ? 'තවම කිසිදු නේවාසිකයෙකුගේ රසායනාගාර වාර්තාවක් ස්කෑන් කර නැත. Lab Report Scanner පිටුවෙන් පළමු වාර්තාව ස්කෑන් කළ පසු ප්‍රස්ථාර මෙහි දිස්වේ.'
                          : 'No lab reports have been scanned across the facility yet. Scan a resident lab report to populate live biomarker risk charts here.',
                      style: const TextStyle(fontSize: 13, color: AppColors.body),
                    ),
                  ),
                ],
              ),
            )
          else
            _buildSummaryBody(_summary!, isSi),
        ],
      ),
    );
  }

  Widget _buildSummaryBody(LabFacilitySummary s, bool isSi) {
    final highPlusCrit = s.highRiskCount + s.criticalRiskCount;
    final topAbnormals = s.abnormalBiomarkerCounts.entries.take(5).toList();
    final maxAbnormal = topAbnormals.isNotEmpty ? topAbnormals.first.value : 1;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // KPI Strip
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _kpiBox(
              isSi ? 'ස්කෑන් කළ නේවාසිකයන්' : 'Residents Scanned',
              '${s.scannedResidents} / ${s.totalResidents}',
              const Color(0xFF4F46E5),
              LucideIcons.users,
            ),
            _kpiBox(
              isSi ? 'සාමාන්‍ය සෞඛ්‍ය ලකුණු' : 'Avg Lab Wellness',
              s.averageWellnessScore != null ? '${s.averageWellnessScore!.toStringAsFixed(1)}%' : '--',
              const Color(0xFF0D9488),
              LucideIcons.heartPulse,
            ),
            _kpiBox(
              isSi ? 'ඉහළ / හදිසි අවදානම්' : 'High / Critical Flags',
              '$highPlusCrit',
              highPlusCrit > 0 ? const Color(0xFFEF4444) : const Color(0xFF059669),
              LucideIcons.alertTriangle,
            ),
            _kpiBox(
              isSi ? 'මුළු වාර්තා ගණන' : 'Total Lab Reports',
              '${s.totalReports}',
              const Color(0xFF7C3AED),
              LucideIcons.fileText,
            ),
          ],
        ),
        const SizedBox(height: 18),
        // Risk Distribution Donut + Top Abnormal Biomarkers
        LayoutBuilder(
          builder: (ctx, c) {
            final sideBySide = c.maxWidth >= 780;
            final donutCard = Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFFAFAFD),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isSi ? 'අවදානම් මට්ටම් ව්‍යාප්තිය' : 'Lab Risk Tier Distribution',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: AppColors.navy),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      SizedBox(
                        width: 140,
                        height: 140,
                        child: PieChart(
                          PieChartData(
                            centerSpaceRadius: 34,
                            sectionsSpace: 2,
                            sections: [
                              if (s.lowRiskCount > 0)
                                PieChartSectionData(
                                  value: s.lowRiskCount.toDouble(),
                                  color: const Color(0xFF059669),
                                  title: '${s.lowRiskCount}',
                                  titleStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12),
                                  radius: 34,
                                ),
                              if (s.watchRiskCount > 0)
                                PieChartSectionData(
                                  value: s.watchRiskCount.toDouble(),
                                  color: const Color(0xFFD97706),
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
                      const SizedBox(width: 18),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _legendRow(isSi ? 'අඩු අවදානම්' : 'Low Risk', s.lowRiskCount, const Color(0xFF059669)),
                            _legendRow(isSi ? 'අවධානය' : 'Watch', s.watchRiskCount, const Color(0xFFD97706)),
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
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFFAFAFD),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isSi ? 'වැඩිපුරම හමු වූ අසාමාන්‍ය අගයන්' : 'Most Frequent Abnormal Biomarkers',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: AppColors.navy),
                  ),
                  const SizedBox(height: 12),
                  if (topAbnormals.isEmpty)
                    Text(
                      isSi ? 'අසාමාන්‍ය අගයන් කිසිවක් වාර්තා වී නැත.' : 'No abnormal biomarkers flagged across scanned residents.',
                      style: AppTextStyles.caption,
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
                                    child: Text(e.key, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.navy)),
                                  ),
                                  Text(
                                    '${e.value} ${isSi ? 'දෙනෙක්' : 'residents'}',
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFFD97706)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(5),
                                child: LinearProgressIndicator(
                                  value: (e.value / maxAbnormal).clamp(0.1, 1.0),
                                  minHeight: 7,
                                  backgroundColor: const Color(0xFFFEF3C7),
                                  valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFFD97706)),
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
        // Resident Lab Risk Priority Matrix
        Text(
          isSi ? 'නේවාසිකයන් අනුව රසායනාගාර අවදානම් තත්ත්වය' : 'Resident Clinical Lab Priority Matrix',
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: AppColors.navy),
        ),
        const SizedBox(height: 10),
        ...s.residentSnapshots.take(8).map((snap) {
          final tColor = LabRiskTheme.tierColor(snap.overallRiskTier);
          final tBg = LabRiskTheme.tierBg(snap.overallRiskTier);
          return InkWell(
            onTap: () => context.go('/dashboard/lab-scanner?residentId=${snap.residentId}'),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          snap.residentName,
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: AppColors.navy),
                        ),
                        Text(snap.roomNumber, style: const TextStyle(fontSize: 11.5, color: AppColors.muted)),
                      ],
                    ),
                  ),
                  if (snap.wellnessScore != null)
                    Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: Text(
                        '${snap.wellnessScore!.toStringAsFixed(0)}%',
                        style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: tColor),
                      ),
                    ),
                  _pill(LabRiskTheme.tierLabel(snap.overallRiskTier, isSinhala: isSi), tColor, tBg),
                  const SizedBox(width: 8),
                  const Icon(LucideIcons.chevronRight, size: 16, color: AppColors.muted),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _kpiBox(String label, String value, Color accent, IconData icon) {
    return Container(
      width: 210,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: accent.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, size: 18, color: accent),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: accent)),
                Text(label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.body), maxLines: 1, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        ],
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
          Expanded(child: Text(label, style: const TextStyle(fontSize: 12.5, color: AppColors.body))),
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
