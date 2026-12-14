import 'package:flutter/material.dart';

/// Metadata definition for each clinical biomarker supported by Lab Report Scanner.
class LabBiomarkerSpec {
  final String key;
  final String label;
  final String labelSi;
  final String panel; // 'glycemic' | 'lipid' | 'liver' | 'kidney'
  final String unit;
  final String referenceRange;
  final double? normalLow;
  final double? normalHigh;
  final double? borderlineHigh;
  final double? criticalHigh;
  final double? criticalLow;

  const LabBiomarkerSpec({
    required this.key,
    required this.label,
    required this.labelSi,
    required this.panel,
    required this.unit,
    required this.referenceRange,
    this.normalLow,
    this.normalHigh,
    this.borderlineHigh,
    this.criticalHigh,
    this.criticalLow,
  });

  String classifyValue(double value) {
    if (criticalHigh != null && value >= criticalHigh!) return 'critical';
    if (criticalLow != null && value <= criticalLow!) return 'critical';
    if (key == 'hdl') {
      if (value < 40) return 'low';
      if (value < 50) return 'borderline';
      return 'normal';
    }
    if (normalLow != null && value < normalLow!) return 'low';
    if (borderlineHigh != null && value > borderlineHigh!) return 'high';
    if (normalHigh != null && value > normalHigh!) return 'borderline';
    return 'normal';
  }
}

const List<LabBiomarkerSpec> kLabBiomarkerSpecs = [
  LabBiomarkerSpec(
    key: 'fasting_glucose',
    label: 'Fasting Blood Glucose (FBS)',
    labelSi: 'නිරාහාර රුධිර සීනි (FBS)',
    panel: 'glycemic',
    unit: 'mg/dL',
    referenceRange: '70 – 99 mg/dL',
    normalLow: 70,
    normalHigh: 99.9,
    borderlineHigh: 125.9,
    criticalHigh: 250,
    criticalLow: 55,
  ),
  LabBiomarkerSpec(
    key: 'hba1c',
    label: 'HbA1c',
    labelSi: 'HbA1c (මාස 3 සීනි මට්ටම)',
    panel: 'glycemic',
    unit: '%',
    referenceRange: '< 5.7 %',
    normalHigh: 5.69,
    borderlineHigh: 6.49,
    criticalHigh: 9.5,
  ),
  LabBiomarkerSpec(
    key: 'random_glucose',
    label: 'Random / PP Glucose',
    labelSi: 'අහඹු රුධිර සීනි (RBS/PPBS)',
    panel: 'glycemic',
    unit: 'mg/dL',
    referenceRange: '< 140 mg/dL',
    normalLow: 70,
    normalHigh: 139.9,
    borderlineHigh: 199.9,
    criticalHigh: 300,
    criticalLow: 55,
  ),
  LabBiomarkerSpec(
    key: 'total_cholesterol',
    label: 'Total Cholesterol',
    labelSi: 'සම්පූර්ණ කොලෙස්ටරෝල්',
    panel: 'lipid',
    unit: 'mg/dL',
    referenceRange: '< 200 mg/dL',
    normalHigh: 199.9,
    borderlineHigh: 239.9,
    criticalHigh: 320,
  ),
  LabBiomarkerSpec(
    key: 'hdl',
    label: 'HDL Cholesterol',
    labelSi: 'හොඳ කොලෙස්ටරෝල් (HDL)',
    panel: 'lipid',
    unit: 'mg/dL',
    referenceRange: '>= 45 mg/dL',
    normalLow: 45,
    criticalLow: 25,
  ),
  LabBiomarkerSpec(
    key: 'ldl',
    label: 'LDL Cholesterol',
    labelSi: 'නරක කොලෙස්ටරෝල් (LDL)',
    panel: 'lipid',
    unit: 'mg/dL',
    referenceRange: '< 100 mg/dL',
    normalHigh: 99.9,
    borderlineHigh: 159.9,
    criticalHigh: 190,
  ),
  LabBiomarkerSpec(
    key: 'triglycerides',
    label: 'Triglycerides (TG)',
    labelSi: 'ට්‍රයිග්ලිසරයිඩ් (TG)',
    panel: 'lipid',
    unit: 'mg/dL',
    referenceRange: '< 150 mg/dL',
    normalHigh: 149.9,
    borderlineHigh: 199.9,
    criticalHigh: 500,
  ),
  LabBiomarkerSpec(
    key: 'alt',
    label: 'ALT (SGPT)',
    labelSi: 'ALT (SGPT — අක්මා)',
    panel: 'liver',
    unit: 'U/L',
    referenceRange: '7 – 45 U/L',
    normalHigh: 45,
    borderlineHigh: 80,
    criticalHigh: 150,
  ),
  LabBiomarkerSpec(
    key: 'ast',
    label: 'AST (SGOT)',
    labelSi: 'AST (SGOT — අක්මා)',
    panel: 'liver',
    unit: 'U/L',
    referenceRange: '8 – 40 U/L',
    normalHigh: 40,
    borderlineHigh: 75,
    criticalHigh: 150,
  ),
  LabBiomarkerSpec(
    key: 'ggt',
    label: 'Gamma GT (GGT)',
    labelSi: 'GGT එන්සයිමය',
    panel: 'liver',
    unit: 'U/L',
    referenceRange: '8 – 55 U/L',
    normalHigh: 55,
    borderlineHigh: 95,
    criticalHigh: 180,
  ),
  LabBiomarkerSpec(
    key: 'creatinine',
    label: 'Serum Creatinine',
    labelSi: 'සීරම් ක්‍රියැටිනින් (වකුගඩු)',
    panel: 'kidney',
    unit: 'mg/dL',
    referenceRange: '0.6 – 1.2 mg/dL',
    normalLow: 0.5,
    normalHigh: 1.2,
    borderlineHigh: 1.5,
    criticalHigh: 3.0,
  ),
  LabBiomarkerSpec(
    key: 'urea',
    label: 'Blood Urea',
    labelSi: 'රුධිර යූරියා',
    panel: 'kidney',
    unit: 'mg/dL',
    referenceRange: '15 – 45 mg/dL',
    normalLow: 10,
    normalHigh: 45,
    borderlineHigh: 60,
    criticalHigh: 100,
  ),
];

class LabResidentOption {
  final int id;
  final String name;
  final String roomNumber;
  final int? age;
  final String? avatarUrl;

  const LabResidentOption({
    required this.id,
    required this.name,
    required this.roomNumber,
    this.age,
    this.avatarUrl,
  });

  factory LabResidentOption.fromJson(Map<String, dynamic> json) {
    final user = json['user'] is Map ? (json['user'] as Map).cast<String, dynamic>() : null;
    final firstName = user?['firstName'] as String? ?? json['firstName'] as String? ?? '';
    final lastName = user?['lastName'] as String? ?? json['lastName'] as String? ?? '';
    final combined = '$firstName $lastName'.trim();
    final name = (json['name'] as String?) ??
        (json['fullName'] as String?) ??
        (combined.isNotEmpty ? combined : 'Resident #${json['id']}');
    final avatar = (json['avatarUrl'] as String?) ?? (user?['avatarUrl'] as String?);
    return LabResidentOption(
      id: (json['id'] as num).toInt(),
      name: name,
      roomNumber: (json['roomNumber'] ?? json['roomNo'] ?? 'Room --').toString(),
      age: (json['age'] as num?)?.toInt(),
      avatarUrl: (avatar != null && avatar.trim().isNotEmpty) ? avatar : null,
    );
  }
}

class LabOcrItem {
  final String key;
  final String label;
  final String panel;
  final double value;
  final String unit;
  final double originalValue;
  final String originalUnit;
  final bool converted;
  final double confidence;
  final String matchedLine;
  final String status;
  final String referenceRange;

  const LabOcrItem({
    required this.key,
    required this.label,
    required this.panel,
    required this.value,
    required this.unit,
    required this.originalValue,
    required this.originalUnit,
    required this.converted,
    required this.confidence,
    required this.matchedLine,
    required this.status,
    required this.referenceRange,
  });

  factory LabOcrItem.fromJson(Map<String, dynamic> json) => LabOcrItem(
        key: json['key']?.toString() ?? '',
        label: json['label']?.toString() ?? '',
        panel: json['panel']?.toString() ?? '',
        value: (json['value'] as num?)?.toDouble() ?? 0.0,
        unit: json['unit']?.toString() ?? '',
        originalValue: (json['original_value'] as num?)?.toDouble() ??
            (json['value'] as num?)?.toDouble() ??
            0.0,
        originalUnit: json['original_unit']?.toString() ?? json['unit']?.toString() ?? '',
        converted: json['converted'] == true,
        confidence: (json['confidence'] as num?)?.toDouble() ?? 0.9,
        matchedLine: json['matched_line']?.toString() ?? '',
        status: json['status']?.toString() ?? 'normal',
        referenceRange: json['reference_range']?.toString() ?? '',
      );
}

class LabOcrExtractResult {
  final String filename;
  final String sourceType;
  final String engine;
  final int detectedCount;
  final List<String> panelsDetected;
  final int? extractedAge;
  final String? extractedSex;
  final Map<String, double> biomarkers;
  final List<LabOcrItem> items;
  final List<String> warnings;
  final String rawText;

  const LabOcrExtractResult({
    required this.filename,
    required this.sourceType,
    required this.engine,
    required this.detectedCount,
    required this.panelsDetected,
    this.extractedAge,
    this.extractedSex,
    required this.biomarkers,
    required this.items,
    required this.warnings,
    required this.rawText,
  });

  factory LabOcrExtractResult.fromJson(Map<String, dynamic> json) {
    final rawBio = (json['biomarkers'] as Map?)?.cast<String, dynamic>() ?? const {};
    final bioMap = <String, double>{};
    for (final e in rawBio.entries) {
      if (e.value is num) bioMap[e.key] = (e.value as num).toDouble();
    }
    return LabOcrExtractResult(
      filename: json['filename']?.toString() ?? 'Lab Report',
      sourceType: json['source_type']?.toString() ?? 'image',
      engine: json['engine']?.toString() ?? 'rapidocr',
      detectedCount: (json['detected_count'] as num?)?.toInt() ?? bioMap.length,
      panelsDetected: (json['panels_detected'] as List? ?? const []).map((e) => e.toString()).toList(),
      extractedAge: (json['extracted_age'] as num?)?.toInt(),
      extractedSex: json['extracted_sex']?.toString().toLowerCase(),
      biomarkers: bioMap,
      items: (json['items'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => LabOcrItem.fromJson(e.cast<String, dynamic>()))
          .toList(),
      warnings: (json['warnings'] as List? ?? const []).map((e) => e.toString()).toList(),
      rawText: json['raw_text']?.toString() ?? '',
    );
  }
}

class LabSampleReport {
  final String id;
  final String title;
  final String titleSi;
  final String rawText;
  final int detectedCount;
  final int? extractedAge;
  final String? extractedSex;
  final Map<String, double> biomarkers;
  final List<LabOcrItem> items;
  final List<String> warnings;

  const LabSampleReport({
    required this.id,
    required this.title,
    required this.titleSi,
    required this.rawText,
    required this.detectedCount,
    this.extractedAge,
    this.extractedSex,
    required this.biomarkers,
    required this.items,
    required this.warnings,
  });

  factory LabSampleReport.fromJson(Map<String, dynamic> json) {
    final rawBio = (json['biomarkers'] as Map?)?.cast<String, dynamic>() ?? const {};
    final bioMap = <String, double>{};
    for (final e in rawBio.entries) {
      if (e.value is num) bioMap[e.key] = (e.value as num).toDouble();
    }
    return LabSampleReport(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? 'Sample Lab Report',
      titleSi: json['title_si']?.toString() ?? json['title']?.toString() ?? '',
      rawText: json['raw_text']?.toString() ?? '',
      detectedCount: (json['detected_count'] as num?)?.toInt() ?? bioMap.length,
      extractedAge: (json['extracted_age'] as num?)?.toInt(),
      extractedSex: json['extracted_sex']?.toString().toLowerCase(),
      biomarkers: bioMap,
      items: (json['items'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => LabOcrItem.fromJson(e.cast<String, dynamic>()))
          .toList(),
      warnings: (json['warnings'] as List? ?? const []).map((e) => e.toString()).toList(),
    );
  }
}

class LabDomainRisk {
  final String key;
  final String title;
  final String titleSi;
  final bool assessed;
  final String riskTier; // LOW | WATCH | HIGH | CRITICAL | NOT_ASSESSED
  final double hybridRiskScore;
  final double guidelineScore;
  final double? mlRiskScore;
  final double? wellnessScore;
  final double? egfr;
  final String? ckdStage;
  final List<String> drivers;
  final List<String> driversSi;

  const LabDomainRisk({
    required this.key,
    required this.title,
    required this.titleSi,
    required this.assessed,
    required this.riskTier,
    required this.hybridRiskScore,
    required this.guidelineScore,
    this.mlRiskScore,
    this.wellnessScore,
    this.egfr,
    this.ckdStage,
    this.drivers = const [],
    this.driversSi = const [],
  });

  factory LabDomainRisk.fromJson(String key, Map<String, dynamic> json) => LabDomainRisk(
        key: key,
        title: json['title']?.toString() ?? key,
        titleSi: json['title_si']?.toString() ?? json['title']?.toString() ?? key,
        assessed: json['assessed'] == true,
        riskTier: json['risk_tier']?.toString() ?? 'NOT_ASSESSED',
        hybridRiskScore: (json['hybrid_risk_score'] as num?)?.toDouble() ?? 0.0,
        guidelineScore: (json['guideline_score'] as num?)?.toDouble() ?? 0.0,
        mlRiskScore: (json['ml_risk_score'] as num?)?.toDouble(),
        wellnessScore: (json['wellness_score'] as num?)?.toDouble(),
        egfr: (json['egfr'] as num?)?.toDouble(),
        ckdStage: json['ckd_stage']?.toString(),
        drivers: (json['drivers'] as List? ?? const []).map((e) => e.toString()).toList(),
        driversSi: (json['drivers_si'] as List? ?? const []).map((e) => e.toString()).toList(),
      );
}

class LabRecommendationItem {
  final String category; // 'medical_followup' | 'diet_plan' | 'lifestyle_care'
  final String priority; // 'URGENT' | 'HIGH' | 'MEDIUM' | 'LOW'
  final String domain;
  final String title;
  final String titleSi;
  final String description;
  final String descriptionSi;

  const LabRecommendationItem({
    required this.category,
    required this.priority,
    required this.domain,
    required this.title,
    required this.titleSi,
    required this.description,
    required this.descriptionSi,
  });

  factory LabRecommendationItem.fromJson(Map<String, dynamic> json) => LabRecommendationItem(
        category: json['category']?.toString() ?? 'lifestyle_care',
        priority: json['priority']?.toString() ?? 'MEDIUM',
        domain: json['domain']?.toString() ?? 'overall',
        title: json['title']?.toString() ?? '',
        titleSi: json['title_si']?.toString() ?? json['title']?.toString() ?? '',
        description: json['description']?.toString() ?? '',
        descriptionSi: json['description_si']?.toString() ?? json['description']?.toString() ?? '',
      );
}

class LabScanReportRecord {
  final int id;
  final int residentId;
  final String? residentName;
  final String? roomNumber;
  final String? scannedBy;
  final String? sourceFileName;
  final String? engineVersion;
  final String evaluationMode;
  final double overallWellnessScore;
  final String overallRiskTier; // LOW | WATCH | HIGH | CRITICAL
  final String glycemicTier;
  final String cardiovascularTier;
  final String liverTier;
  final String kidneyTier;
  final int abnormalCount;
  final bool criticalAlertTriggered;
  final Map<String, double> biomarkers;
  final Map<String, LabDomainRisk> domains;
  final Map<String, dynamic> derivedIndices;
  final List<LabOcrItem> biomarkerStatuses;
  final List<LabOcrItem> abnormalBiomarkers;
  final List<LabRecommendationItem> recommendations;
  final String disclaimer;
  final String disclaimerSi;
  final DateTime? createdAt;

  const LabScanReportRecord({
    required this.id,
    required this.residentId,
    this.residentName,
    this.roomNumber,
    this.scannedBy,
    this.sourceFileName,
    this.engineVersion,
    required this.evaluationMode,
    required this.overallWellnessScore,
    required this.overallRiskTier,
    required this.glycemicTier,
    required this.cardiovascularTier,
    required this.liverTier,
    required this.kidneyTier,
    required this.abnormalCount,
    required this.criticalAlertTriggered,
    required this.biomarkers,
    required this.domains,
    required this.derivedIndices,
    required this.biomarkerStatuses,
    required this.abnormalBiomarkers,
    required this.recommendations,
    required this.disclaimer,
    required this.disclaimerSi,
    this.createdAt,
  });

  static const domainOrder = ['glycemic', 'cardiovascular', 'liver', 'kidney'];

  factory LabScanReportRecord.fromJson(Map<String, dynamic> json) {
    final analysis = (json['analysis'] as Map?)?.cast<String, dynamic>() ?? const {};
    final rawDomains = (analysis['domains'] as Map?)?.cast<String, dynamic>() ?? const {};
    final parsedDomains = <String, LabDomainRisk>{};
    for (final k in domainOrder) {
      if (rawDomains[k] is Map) {
        parsedDomains[k] = LabDomainRisk.fromJson(k, (rawDomains[k] as Map).cast<String, dynamic>());
      }
    }

    final rawBio = (json['biomarkers'] as Map?)?.cast<String, dynamic>() ?? const {};
    final bioMap = <String, double>{};
    for (final e in rawBio.entries) {
      if (e.value is num) bioMap[e.key] = (e.value as num).toDouble();
    }

    return LabScanReportRecord(
      id: (json['id'] as num?)?.toInt() ?? 0,
      residentId: (json['residentId'] as num?)?.toInt() ?? 0,
      residentName: json['residentName']?.toString(),
      roomNumber: json['roomNumber']?.toString(),
      scannedBy: json['scannedBy']?.toString(),
      sourceFileName: json['sourceFileName']?.toString(),
      engineVersion: json['engineVersion']?.toString(),
      evaluationMode: analysis['evaluation_mode']?.toString() ?? 'hybrid_clinical_ml',
      overallWellnessScore: (json['overallWellnessScore'] as num?)?.toDouble() ??
          (analysis['overall_wellness_score'] as num?)?.toDouble() ??
          0.0,
      overallRiskTier: (json['overallRiskTier'] ?? analysis['overall_risk_tier'] ?? 'LOW').toString().toUpperCase(),
      glycemicTier: (json['glycemicTier'] ?? 'NOT_ASSESSED').toString().toUpperCase(),
      cardiovascularTier: (json['cardiovascularTier'] ?? 'NOT_ASSESSED').toString().toUpperCase(),
      liverTier: (json['liverTier'] ?? 'NOT_ASSESSED').toString().toUpperCase(),
      kidneyTier: (json['kidneyTier'] ?? 'NOT_ASSESSED').toString().toUpperCase(),
      abnormalCount: (json['abnormalCount'] as num?)?.toInt() ??
          (analysis['abnormal_count'] as num?)?.toInt() ??
          0,
      criticalAlertTriggered: json['criticalAlertTriggered'] == true ||
          analysis['critical_alert_triggered'] == true,
      biomarkers: bioMap,
      domains: parsedDomains,
      derivedIndices: (analysis['derived_indices'] as Map?)?.cast<String, dynamic>() ?? const {},
      biomarkerStatuses: (analysis['biomarker_statuses'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => LabOcrItem.fromJson(e.cast<String, dynamic>()))
          .toList(),
      abnormalBiomarkers: (analysis['abnormal_biomarkers'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => LabOcrItem.fromJson(e.cast<String, dynamic>()))
          .toList(),
      recommendations: (analysis['recommendations'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => LabRecommendationItem.fromJson(e.cast<String, dynamic>()))
          .toList(),
      disclaimer: analysis['disclaimer']?.toString() ?? '',
      disclaimerSi: analysis['disclaimer_si']?.toString() ?? '',
      createdAt: json['createdAt'] != null ? DateTime.tryParse(json['createdAt'].toString()) : null,
    );
  }
}

class ResidentLabSnapshot {
  final int residentId;
  final String residentName;
  final String roomNumber;
  final int? latestReportId;
  final double? wellnessScore;
  final String overallRiskTier; // CRITICAL | HIGH | WATCH | LOW | UNSCANNED
  final String? glycemicTier;
  final String? cardiovascularTier;
  final String? liverTier;
  final String? kidneyTier;
  final int? abnormalCount;
  final bool criticalAlertTriggered;
  final DateTime? lastScannedAt;

  const ResidentLabSnapshot({
    required this.residentId,
    required this.residentName,
    required this.roomNumber,
    this.latestReportId,
    this.wellnessScore,
    required this.overallRiskTier,
    this.glycemicTier,
    this.cardiovascularTier,
    this.liverTier,
    this.kidneyTier,
    this.abnormalCount,
    this.criticalAlertTriggered = false,
    this.lastScannedAt,
  });

  factory ResidentLabSnapshot.fromJson(Map<String, dynamic> json) => ResidentLabSnapshot(
        residentId: (json['residentId'] as num?)?.toInt() ?? 0,
        residentName: json['residentName']?.toString() ?? 'Resident',
        roomNumber: json['roomNumber']?.toString() ?? '--',
        latestReportId: (json['latestReportId'] as num?)?.toInt(),
        wellnessScore: (json['wellnessScore'] as num?)?.toDouble(),
        overallRiskTier: (json['overallRiskTier'] ?? 'UNSCANNED').toString().toUpperCase(),
        glycemicTier: json['glycemicTier']?.toString(),
        cardiovascularTier: json['cardiovascularTier']?.toString(),
        liverTier: json['liverTier']?.toString(),
        kidneyTier: json['kidneyTier']?.toString(),
        abnormalCount: (json['abnormalCount'] as num?)?.toInt(),
        criticalAlertTriggered: json['criticalAlertTriggered'] == true,
        lastScannedAt:
            json['lastScannedAt'] != null ? DateTime.tryParse(json['lastScannedAt'].toString()) : null,
      );
}

class LabFacilitySummary {
  final int totalResidents;
  final int scannedResidents;
  final int totalReports;
  final double? averageWellnessScore;
  final int lowRiskCount;
  final int watchRiskCount;
  final int highRiskCount;
  final int criticalRiskCount;
  final Map<String, int> abnormalBiomarkerCounts;
  final List<ResidentLabSnapshot> residentSnapshots;

  const LabFacilitySummary({
    required this.totalResidents,
    required this.scannedResidents,
    required this.totalReports,
    this.averageWellnessScore,
    required this.lowRiskCount,
    required this.watchRiskCount,
    required this.highRiskCount,
    required this.criticalRiskCount,
    required this.abnormalBiomarkerCounts,
    required this.residentSnapshots,
  });

  factory LabFacilitySummary.fromJson(Map<String, dynamic> json) {
    final rawCounts = (json['abnormalBiomarkerCounts'] as Map?)?.cast<String, dynamic>() ?? const {};
    final counts = <String, int>{};
    for (final e in rawCounts.entries) {
      if (e.value is num) counts[e.key] = (e.value as num).toInt();
    }
    return LabFacilitySummary(
      totalResidents: (json['totalResidents'] as num?)?.toInt() ?? 0,
      scannedResidents: (json['scannedResidents'] as num?)?.toInt() ?? 0,
      totalReports: (json['totalReports'] as num?)?.toInt() ?? 0,
      averageWellnessScore: (json['averageWellnessScore'] as num?)?.toDouble(),
      lowRiskCount: (json['lowRiskCount'] as num?)?.toInt() ?? 0,
      watchRiskCount: (json['watchRiskCount'] as num?)?.toInt() ?? 0,
      highRiskCount: (json['highRiskCount'] as num?)?.toInt() ?? 0,
      criticalRiskCount: (json['criticalRiskCount'] as num?)?.toInt() ?? 0,
      abnormalBiomarkerCounts: counts,
      residentSnapshots: (json['residentSnapshots'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => ResidentLabSnapshot.fromJson(e.cast<String, dynamic>()))
          .toList(),
    );
  }
}

/// Shared color & label helpers for Lab Report Scanner risk tiers across pages.
class LabRiskTheme {
  LabRiskTheme._();

  static Color tierColor(String tier) {
    switch (tier.toUpperCase()) {
      case 'CRITICAL':
        return const Color(0xFFB91C1C);
      case 'HIGH':
        return const Color(0xFFEF4444);
      case 'WATCH':
      case 'MODERATE':
      case 'BORDERLINE':
        return const Color(0xFFD97706);
      case 'LOW':
      case 'NORMAL':
        return const Color(0xFF059669);
      default:
        return const Color(0xFF64748B);
    }
  }

  static Color tierBg(String tier) {
    switch (tier.toUpperCase()) {
      case 'CRITICAL':
        return const Color(0xFFFEE2E2);
      case 'HIGH':
        return const Color(0xFFFEF2F2);
      case 'WATCH':
      case 'MODERATE':
      case 'BORDERLINE':
        return const Color(0xFFFEF3C7);
      case 'LOW':
      case 'NORMAL':
        return const Color(0xFFD1FAE5);
      default:
        return const Color(0xFFF1F5F9);
    }
  }

  static String tierLabel(String tier, {bool isSinhala = false}) {
    switch (tier.toUpperCase()) {
      case 'CRITICAL':
        return isSinhala ? 'හදිසි අවදානම්' : 'Critical Risk';
      case 'HIGH':
        return isSinhala ? 'ඉහළ අවදානම්' : 'High Risk';
      case 'WATCH':
        return isSinhala ? 'අවධානය' : 'Watch';
      case 'LOW':
        return isSinhala ? 'අඩු අවදානම්' : 'Low Risk';
      case 'UNSCANNED':
        return isSinhala ? 'පරීක්ෂා නොකළ' : 'Not Scanned';
      default:
        return isSinhala ? 'තක්සේරු නොකළ' : 'Not Assessed';
    }
  }
}
