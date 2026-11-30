import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/config/app_config.dart';

/// Clinical domain result after submitting an emotional wellness assessment.
class EmotionalAssessmentSubmissionResult {
  final int id;
  final int residentId;
  final double overallScore;
  final double emotionalScore;
  final double socialScore;
  final String status;
  final String riskLevel;
  final String trajectory;
  final String encouragingMessage;
  final bool facialCheckIncluded;
  final bool voiceCheckIncluded;

  const EmotionalAssessmentSubmissionResult({
    required this.id,
    required this.residentId,
    required this.overallScore,
    required this.emotionalScore,
    required this.socialScore,
    required this.status,
    required this.riskLevel,
    required this.trajectory,
    required this.encouragingMessage,
    this.facialCheckIncluded = false,
    this.voiceCheckIncluded = false,
  });

  factory EmotionalAssessmentSubmissionResult.fromJson(Map<String, dynamic> json) {
    return EmotionalAssessmentSubmissionResult(
      id: (json['id'] as num?)?.toInt() ?? 0,
      residentId: (json['residentId'] as num?)?.toInt() ?? 0,
      overallScore: (json['overallScore'] as num?)?.toDouble() ?? 0.0,
      emotionalScore: (json['emotionalScore'] as num?)?.toDouble() ?? 0.0,
      socialScore: (json['socialScore'] as num?)?.toDouble() ?? 0.0,
      status: json['status'] as String? ?? 'STABLE',
      riskLevel: json['riskLevel'] as String? ?? 'LOW',
      trajectory: json['trajectory'] as String? ?? 'STABLE',
      encouragingMessage: json['encouragingMessage'] as String? ?? '',
      facialCheckIncluded: json['facialCheckIncluded'] as bool? ?? false,
      voiceCheckIncluded: json['voiceCheckIncluded'] as bool? ?? false,
    );
  }
}

/// Custom exception for assessment submission failures.
class EmotionalAssessmentException implements Exception {
  final String message;
  final int? statusCode;

  const EmotionalAssessmentException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

/// Service handling score calculation and authenticated submission for emotional assessments.
class EmotionalAssessmentService {
  /// Question IDs with Negative Polarity (Reverse-Scored):
  /// Q4: "Do you often feel left out or lonely when people gather around?"
  /// Q5: "Do you find yourself spending most of your day alone in your room?"
  /// For these items, answering 'No' is favorable (wellness=1), and 'Yes' is adverse (wellness=0).
  static const Set<int> negativeQuestionIds = {4, 5};

  /// Question IDs with Positive Polarity:
  /// Q1, Q2, Q3, Q6, Q7, Q8, Q9, Q10.
  /// For these items, answering 'Yes' is favorable (wellness=1), and 'No' is adverse (wellness=0).
  static const Set<int> positiveQuestionIds = {1, 2, 3, 6, 7, 8, 9, 10};

  static String get baseUrl => AppConfig.backendBaseUrl;

  /// Validates that all questions from 1 to [totalQuestions] have been answered.
  static bool areAllQuestionsAnswered(
    Map<int, bool?> answers, {
    int totalQuestions = 10,
  }) {
    for (int i = 1; i <= totalQuestions; i++) {
      if (answers[i] == null) {
        return false;
      }
    }
    return true;
  }

  /// Returns a list of question IDs that have not yet been answered.
  static List<int> getUnansweredQuestions(
    Map<int, bool?> answers, {
    int totalQuestions = 10,
  }) {
    final List<int> missing = [];
    for (int i = 1; i <= totalQuestions; i++) {
      if (answers[i] == null) {
        missing.add(i);
      }
    }
    return missing;
  }

  /// Maps a question ID and boolean answer to the Spring Boot backend's selectedIndex contract.
  /// Backend expects `List<Integer>` answers where:
  ///   0 = Favorable/Wellness choice (0 deduction)
  ///   1 = Adverse/Risk choice (1 deduction)
  static int mapAnswerToBackendIndex(int questionId, bool answer) {
    if (negativeQuestionIds.contains(questionId)) {
      // Negative question (e.g. "Do you feel left out?"):
      // No is favorable (0), Yes is adverse (1).
      return answer ? 1 : 0;
    } else {
      // Positive question (e.g. "Are you feeling peaceful?"):
      // Yes is favorable (0), No is adverse (1).
      return answer ? 0 : 1;
    }
  }

  /// Calculates the standardized Questionnaire Emotional Wellness Score (0.0 to 100.0).
  /// Higher is better.
  /// Each favorable answer awards (100 / totalQuestions) points.
  static double calculateWellnessScore(
    Map<int, bool?> answers, {
    int totalQuestions = 10,
  }) {
    if (totalQuestions <= 0) return 0.0;
    double favorableCount = 0.0;

    for (int i = 1; i <= totalQuestions; i++) {
      final ans = answers[i];
      if (ans == null) continue;

      final backendIndex = mapAnswerToBackendIndex(i, ans);
      if (backendIndex == 0) {
        favorableCount += 1.0;
      }
    }

    final score = (favorableCount / totalQuestions) * 100.0;
    return double.parse(score.toStringAsFixed(1));
  }

  /// Calculates the Loneliness & Social Isolation Risk Score (0.0 to 100.0).
  /// Higher is worse.
  /// Risk Score = 100.0 - Wellness Score.
  static double calculateLonelinessRiskScore(double wellnessScore) {
    final risk = (100.0 - wellnessScore).clamp(0.0, 100.0);
    return double.parse(risk.toStringAsFixed(1));
  }

  /// Builds the `List<int>` answers payload matching Spring Boot AssessmentSubmissionRequest.
  static List<int> buildAnswersPayload(
    Map<int, bool?> answers, {
    int totalQuestions = 10,
  }) {
    final List<int> payload = [];
    for (int i = 1; i <= totalQuestions; i++) {
      final ans = answers[i];
      if (ans == null) {
        payload.add(1);
      } else {
        payload.add(mapAnswerToBackendIndex(i, ans));
      }
    }
    return payload;
  }

  /// Submits the completed assessment to Spring Boot endpoint POST /api/assessments/submit.
  static Future<EmotionalAssessmentSubmissionResult> submitAssessment({
    required int residentId,
    required List<int> answers,
    bool includeFacialCheck = false,
    bool includeVoiceCheck = false,
    double? facialScore,
    double? vocalScore,
    String? dominantEmotion,
    double? facialConfidence,
    Map<int, String>? negativeReasons,
    String? token,
  }) async {
    final uri = Uri.parse('$baseUrl/api/assessments/submit');
    final Map<String, String> headers = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };

    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }

    final Map<String, dynamic> bodyMap = {
      'residentId': residentId,
      'answers': answers,
      'includeFacialCheck': includeFacialCheck,
      'includeVoiceCheck': includeVoiceCheck,
      'facialScore': ?facialScore,
      'vocalScore': ?vocalScore,
      'dominantEmotion': ?dominantEmotion,
      'facialConfidence': ?facialConfidence,
    };

    final http.Response res;
    try {
      res = await http
          .post(uri, headers: headers, body: jsonEncode(bodyMap))
          .timeout(const Duration(seconds: 8));
    } catch (e) {
      throw EmotionalAssessmentException(
        'Unable to connect to Carevora server at $baseUrl. Please verify your connection.',
      );
    }

    Map<String, dynamic>? decoded;
    try {
      decoded = jsonDecode(res.body) as Map<String, dynamic>?;
    } catch (_) {}

    if (res.statusCode == 200 && decoded != null && decoded['success'] == true) {
      final data = decoded['data'] as Map<String, dynamic>;
      final result = EmotionalAssessmentSubmissionResult.fromJson(data);
      cacheLocalAssessment(residentId, {
        'id': result.id,
        'residentId': result.residentId,
        'overallScore': result.overallScore,
        'emotionalScore': result.emotionalScore,
        'socialScore': result.socialScore,
        'status': result.status,
        'riskLevel': result.riskLevel,
        'trajectory': result.trajectory,
        'encouragingMessage': result.encouragingMessage,
        'facialCheckIncluded': result.facialCheckIncluded,
        'voiceCheckIncluded': result.voiceCheckIncluded,
        'dominantEmotion': dominantEmotion,
        if (negativeReasons != null && negativeReasons.isNotEmpty)
          'negativeReasons': negativeReasons.map((k, v) => MapEntry(k.toString(), v)),
        'timestamp': DateTime.now().toIso8601String(),
        'assessedBy': 'Care Specialist',
      });
      return result;
    }

    final String message = decoded?['message'] as String? ??
        (res.statusCode == 401
            ? 'Authentication required. Please log in to save the assessment.'
            : res.statusCode == 403
                ? 'Permission denied: You are not authorized to record assessments for this resident.'
                : res.statusCode == 404
                    ? 'Resident record (ID: $residentId) was not found in the database.'
                    : 'Failed to save assessment to server (HTTP ${res.statusCode}).');

    throw EmotionalAssessmentException(message, statusCode: res.statusCode);
  }

  static final Map<int, List<Map<String, dynamic>>> _localSubmittedAssessments = {};
  static const String _elderSummaryStorageKey = 'carevora_elder_assessment_summaries_v1';

  /// Live reactive list of latest Elder Assessment Summaries shared with Caregivers.
  static final ValueNotifier<List<Map<String, dynamic>>> liveElderSummariesNotifier =
      ValueNotifier<List<Map<String, dynamic>>>(<Map<String, dynamic>>[]);

  static const Duration summaryRetentionPeriod = Duration(days: 30);

  static DateTime? _parseSummaryTimestamp(String? iso) {
    if (iso == null || iso.trim().isEmpty) return null;
    final parsed = DateTime.tryParse(iso.trim());
    return parsed?.toLocal();
  }

  static bool isSummaryWithinLastWeek(String? iso, {DateTime? now}) {
    final dt = _parseSummaryTimestamp(iso);
    if (dt == null) return false;
    final refNow = now ?? DateTime.now();
    return refNow.difference(dt) <= summaryRetentionPeriod;
  }

  static Map<String, dynamic> applyFixedMultimodalFormula(Map<String, dynamic> raw) {
    final copy = Map<String, dynamic>.from(raw);
    final double qScore = (copy['questionnaireWellness'] as num?)?.toDouble() ?? 0.0;
    final bool hasFacial = copy['hasFacialActivity'] == true;
    final double facialScore = hasFacial ? ((copy['facialScore'] as num?)?.toDouble() ?? 0.0) : 0.0;
    final bool hasVoice = copy['hasVoiceSession'] == true;
    final double voiceScore = hasVoice ? ((copy['voiceScore'] as num?)?.toDouble() ?? 0.0) : 0.0;

    const double effW_Q = 0.50;
    const double effW_F = 0.30;
    const double effW_V = 0.20;

    final double wellness = double.parse(
      ((effW_Q * qScore) + (effW_F * facialScore) + (effW_V * voiceScore))
          .clamp(0.0, 100.0)
          .toStringAsFixed(1),
    );
    final double risk = double.parse((100.0 - wellness).clamp(0.0, 100.0).toStringAsFixed(1));
    final String riskTier = risk >= 65.0
        ? 'High Risk'
        : (risk >= 40.0 ? 'Moderate Risk' : 'Low Risk');

    copy['effWeightQ'] = effW_Q;
    copy['effWeightF'] = effW_F;
    copy['effWeightV'] = effW_V;
    copy['facialScore'] = facialScore;
    copy['voiceScore'] = voiceScore;
    copy['wellnessScore'] = wellness;
    copy['lonelinessRisk'] = risk;
    copy['riskTier'] = riskTier;
    copy['isHighRisk'] = risk >= 65.0;
    copy['formulaSummary'] =
        'Formula: (50% × ${qScore.round()}%) + (30% × ${facialScore.round()}%) + (20% × ${voiceScore.round()}%) = $wellness%';
    return copy;
  }

  static List<Map<String, dynamic>> _pruneAndSortSevenDays(
    List<Map<String, dynamic>> items,
  ) {
    final now = DateTime.now();
    final filtered = items
        .where((item) => isSummaryWithinLastWeek(item['timestamp']?.toString(), now: now))
        .map((e) => applyFixedMultimodalFormula(e))
        .toList();
    filtered.sort((a, b) {
      final dtA = _parseSummaryTimestamp(a['timestamp']?.toString()) ?? DateTime.fromMillisecondsSinceEpoch(0);
      final dtB = _parseSummaryTimestamp(b['timestamp']?.toString()) ?? DateTime.fromMillisecondsSinceEpoch(0);
      return dtB.compareTo(dtA);
    });
    if (filtered.length > 100) {
      filtered.removeRange(100, filtered.length);
    }
    return filtered;
  }

  static Future<void> loadElderAssessmentSummaries() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final raw = prefs.getString(_elderSummaryStorageKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      final parsed = _pruneAndSortSevenDays(
        decoded
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList(),
      );
      final currentEncoded = jsonEncode(liveElderSummariesNotifier.value);
      final nextEncoded = jsonEncode(parsed);
      if (currentEncoded != nextEncoded) {
        liveElderSummariesNotifier.value = parsed;
      }
      if (decoded.length != parsed.length) {
        await prefs.setString(_elderSummaryStorageKey, nextEncoded);
      }
    } catch (_) {}
  }

  static Future<void> recordLiveElderAssessmentSummary(
    Map<String, dynamic> summary,
  ) async {
    final copy = Map<String, dynamic>.from(summary);
    final key = copy['summaryKey']?.toString();
    final backendId = copy['backendAssessmentId']?.toString();
    final updated = List<Map<String, dynamic>>.from(liveElderSummariesNotifier.value);
    if (key != null && key.isNotEmpty) {
      updated.removeWhere((item) => item['summaryKey']?.toString() == key);
    }
    if (backendId != null && backendId.isNotEmpty) {
      updated.removeWhere((item) => item['backendAssessmentId']?.toString() == backendId);
    }
    updated.insert(0, copy);
    final pruned = _pruneAndSortSevenDays(updated);
    liveElderSummariesNotifier.value = pruned;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_elderSummaryStorageKey, jsonEncode(pruned));
    } catch (_) {}
  }

  static Map<String, dynamic> _buildSummaryFromBackendRecord({
    required int residentId,
    required String residentName,
    required Map<String, dynamic> record,
  }) {
    final int assessmentId = (record['id'] as num?)?.toInt() ?? 0;
    final double fallbackScore = (record['emotionalScore'] as num?)?.toDouble() ??
        (record['overallScore'] as num?)?.toDouble() ??
        0.0;

    final List<Map<String, dynamic>> factors = record['contributingFactors'] is List
        ? List<Map<String, dynamic>>.from(
            (record['contributingFactors'] as List).whereType<Map>(),
          )
        : const [];

    double qScore = fallbackScore;
    bool hasFacial = false;
    double facialScore = 0.0;
    String dominantFaceEmotion = 'Not Recorded';
    double facialConf = 0.0;
    bool hasVoice = false;
    double voiceScore = 0.0;
    String voiceEmotion = 'Not Recorded';
    double voiceConf = 0.0;

    for (final factor in factors) {
      final cat = factor['category']?.toString().toLowerCase() ?? '';
      final fScore = (factor['score'] as num?)?.toDouble() ?? 0.0;
      final desc = factor['description']?.toString() ?? '';
      if (cat == 'questionnaire') {
        qScore = fScore;
      } else if (cat == 'facial') {
        hasFacial = true;
        facialScore = fScore;
        final emotionMatch = RegExp(r'detected\s+([A-Za-z_]+)', caseSensitive: false).firstMatch(desc);
        final observedMatch = RegExp(r'observed\s+([A-Za-z_]+)', caseSensitive: false).firstMatch(desc);
        dominantFaceEmotion = emotionMatch?.group(1)?.toUpperCase() ??
            observedMatch?.group(1)?.toUpperCase() ??
            'OBSERVED';
        final confMatch = RegExp(r'([0-9]+(?:\.[0-9]+)?)%\s*confidence', caseSensitive: false).firstMatch(desc);
        if (confMatch != null) {
          final pct = double.tryParse(confMatch.group(1) ?? '');
          if (pct != null) facialConf = pct / 100.0;
        }
      } else if (cat == 'voice') {
        hasVoice = true;
        voiceScore = fScore;
        voiceEmotion = 'Acoustic Prosody';
      }
    }

    const double effW_Q = 0.50;
    const double effW_F = 0.30;
    const double effW_V = 0.20;
    final double effFacial = hasFacial ? facialScore : 0.0;
    final double effVoice = hasVoice ? voiceScore : 0.0;

    final double wellness = double.parse(
      ((effW_Q * qScore) + (effW_F * effFacial) + (effW_V * effVoice)).clamp(0.0, 100.0).toStringAsFixed(1),
    );
    final double risk = double.parse((100.0 - wellness).clamp(0.0, 100.0).toStringAsFixed(1));
    final String riskTier = risk >= 65.0
        ? 'High Risk'
        : (risk >= 40.0 ? 'Moderate Risk' : 'Low Risk');

    final List<String> formulaParts = [
      '(50% × ${qScore.round()}%)',
      '(30% × ${effFacial.round()}%)',
      '(20% × ${effVoice.round()}%)',
    ];

    final int favorableCount = (qScore / 10.0).round().clamp(0, 10);
    final Map<String, dynamic> rawReasons = record['negativeReasons'] is Map
        ? Map<String, dynamic>.from(record['negativeReasons'] as Map)
        : <String, dynamic>{};

    return {
      'summaryKey': 'backend_${residentId}_$assessmentId',
      'backendAssessmentId': assessmentId,
      'residentId': residentId,
      'residentName': residentName,
      'timestamp': record['timestamp']?.toString() ?? DateTime.now().toIso8601String(),
      'wellnessScore': wellness,
      'lonelinessRisk': risk,
      'riskTier': riskTier,
      'isHighRisk': risk >= 65.0,
      'questionnaireWellness': qScore,
      'favorableCount': favorableCount,
      'skippedCount': 0,
      'answeredCount': 10,
      'totalQuestions': 10,
      'hasFacialActivity': hasFacial,
      'facialScore': facialScore,
      'dominantFaceEmotion': dominantFaceEmotion,
      'facialConf': facialConf,
      'hasVoiceSession': hasVoice,
      'voiceScore': voiceScore,
      'voiceEmotion': voiceEmotion,
      'voiceConf': voiceConf,
      'effWeightQ': effW_Q,
      'effWeightF': effW_F,
      'effWeightV': effW_V,
      'formulaSummary': 'Formula: ${formulaParts.join(' + ')} = $wellness%',
      'submitted': true,
      'negativeReasons': rawReasons,
    };
  }

  /// Syncs submitted Elder Assessment Summaries from the last 7 days from the backend
  /// and merges them with local SharedPreferences summaries so assessments remain
  /// visible across browser sessions/ports for up to one week.
  static Future<void> syncRecentBackendElderSummaries({
    String? token,
    Map<int, String>? fallbackResidents,
  }) async {
    try {
      await loadElderAssessmentSummaries();

      final Map<int, String> residentNames = {
        ...?fallbackResidents,
      };
      for (final item in liveElderSummariesNotifier.value) {
        final rId = (item['residentId'] as num?)?.toInt();
        final rName = item['residentName']?.toString();
        if (rId != null && rName != null && rName.isNotEmpty) {
          residentNames.putIfAbsent(rId, () => rName);
        }
      }

      final uri = Uri.parse('$baseUrl/api/residents');
      final Map<String, String> headers = {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      };
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }

      try {
        final res = await http.get(uri, headers: headers).timeout(const Duration(seconds: 6));
        if (res.statusCode == 200) {
          final decoded = jsonDecode(res.body);
          final list = decoded is Map ? decoded['data'] as List? : null;
          if (list != null) {
            for (final raw in list.whereType<Map>()) {
              final rId = (raw['id'] as num?)?.toInt();
              final rName = raw['name']?.toString();
              if (rId != null && rName != null && rName.isNotEmpty) {
                residentNames[rId] = rName;
              }
            }
          }
        }
      } catch (_) {}

      if (residentNames.isEmpty) return;

      final List<Map<String, dynamic>> backendSummaries = [];
      final entries = residentNames.entries.toList();
      final results = await Future.wait(
        entries.map((e) => fetchResidentAssessments(residentId: e.key, token: token)),
      );

      final now = DateTime.now();
      for (int i = 0; i < entries.length; i++) {
        final resId = entries[i].key;
        final resName = entries[i].value;
        for (final record in results[i]) {
          if (isSummaryWithinLastWeek(record['timestamp']?.toString(), now: now)) {
            backendSummaries.add(
              _buildSummaryFromBackendRecord(
                residentId: resId,
                residentName: resName,
                record: record,
              ),
            );
          }
        }
      }

      if (backendSummaries.isEmpty) return;

      final List<Map<String, dynamic>> currentLocal = _pruneAndSortSevenDays(
        liveElderSummariesNotifier.value,
      );
      final Set<String> localBackendIds = currentLocal
          .map((e) => e['backendAssessmentId']?.toString())
          .whereType<String>()
          .where((id) => id.isNotEmpty)
          .toSet();

      final List<Map<String, dynamic>> merged = List<Map<String, dynamic>>.from(currentLocal);
      for (final bItem in backendSummaries) {
        final bId = bItem['backendAssessmentId']?.toString();
        if (bId != null && localBackendIds.contains(bId)) {
          continue;
        }
        // Avoid keeping an unsubmitted live preview duplicate for an already submitted record
        final bResId = bItem['residentId']?.toString();
        final bTime = _parseSummaryTimestamp(bItem['timestamp']?.toString());
        if (bTime != null) {
          merged.removeWhere((localItem) {
            if (localItem['submitted'] == true) return false;
            if (localItem['residentId']?.toString() != bResId) return false;
            final lTime = _parseSummaryTimestamp(localItem['timestamp']?.toString());
            if (lTime == null) return false;
            return (lTime.difference(bTime).abs()) <= const Duration(minutes: 2);
          });
        }
        merged.add(bItem);
      }

      final sortedMerged = _pruneAndSortSevenDays(merged);
      final currentEncoded = jsonEncode(liveElderSummariesNotifier.value);
      final nextEncoded = jsonEncode(sortedMerged);
      if (currentEncoded != nextEncoded) {
        liveElderSummariesNotifier.value = sortedMerged;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_elderSummaryStorageKey, nextEncoded);
      }
    } catch (_) {}
  }

  static void cacheLocalAssessment(int residentId, Map<String, dynamic> record) {
    _localSubmittedAssessments.putIfAbsent(residentId, () => []);
    _localSubmittedAssessments[residentId]!.removeWhere((x) => x['id'] == record['id']);
    _localSubmittedAssessments[residentId]!.insert(0, record);
  }

  static List<Map<String, dynamic>> getLocalAssessments(int residentId) {
    return List.unmodifiable(_localSubmittedAssessments[residentId] ?? []);
  }

  /// Fetches historical assessments for a resident from GET /api/assessments/resident/{residentId}.
  static Future<List<Map<String, dynamic>>> fetchResidentAssessments({
    required int residentId,
    String? token,
  }) async {
    final uri = Uri.parse('$baseUrl/api/assessments/resident/$residentId');
    final Map<String, String> headers = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }

    List<Map<String, dynamic>> serverList = [];
    try {
      final res = await http.get(uri, headers: headers).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body) as Map<String, dynamic>?;
        if (decoded != null && decoded['success'] == true && decoded['data'] is List) {
          serverList = List<Map<String, dynamic>>.from(decoded['data'] as List);
        }
      }
    } catch (_) {}

    final localList = _localSubmittedAssessments[residentId] ?? [];
    final Map<String, Map<String, dynamic>> merged = {};
    for (final item in serverList) {
      final idKey = item['id']?.toString() ?? DateTime.now().microsecondsSinceEpoch.toString();
      merged[idKey] = item;
    }
    for (final item in localList) {
      final idKey = item['id']?.toString() ?? DateTime.now().microsecondsSinceEpoch.toString();
      merged[idKey] = item;
    }
    return merged.values.toList();
  }

  /// Fetches real RALPA trajectory prediction from GET /api/ai/trajectory/{residentId}.
  static Future<Map<String, dynamic>?> fetchRalpaTrajectory({
    required int residentId,
    String? token,
  }) async {
    final uri = Uri.parse('$baseUrl/api/ai/trajectory/$residentId');
    final Map<String, String> headers = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }

    try {
      final res = await http.get(uri, headers: headers).timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body) as Map<String, dynamic>?;
        if (decoded != null && decoded['success'] == true && decoded['data'] is Map) {
          return Map<String, dynamic>.from(decoded['data'] as Map);
        }
      }
    } catch (_) {}
    return null;
  }
}

