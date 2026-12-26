import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/config/app_config.dart';

/// Time slots for the rotating CAREVORA Daily Loneliness Check-in.
enum LonelinessTimeSlot { morning, afternoon, night }

extension LonelinessTimeSlotX on LonelinessTimeSlot {
  String get apiValue {
    switch (this) {
      case LonelinessTimeSlot.morning:
        return 'MORNING';
      case LonelinessTimeSlot.afternoon:
        return 'AFTERNOON';
      case LonelinessTimeSlot.night:
        return 'NIGHT';
    }
  }

  String label({required bool isSinhala}) {
    switch (this) {
      case LonelinessTimeSlot.morning:
        return isSinhala ? 'උදෑසන' : 'Morning';
      case LonelinessTimeSlot.afternoon:
        return isSinhala ? 'දහවල්' : 'Afternoon';
      case LonelinessTimeSlot.night:
        return isSinhala ? 'රාත්‍රී' : 'Night';
    }
  }

  String get emoji {
    switch (this) {
      case LonelinessTimeSlot.morning:
        return '🌅';
      case LonelinessTimeSlot.afternoon:
        return '☀️';
      case LonelinessTimeSlot.night:
        return '🌙';
    }
  }

  static LonelinessTimeSlot fromDateTime(DateTime dt) {
    if (dt.hour < 12) return LonelinessTimeSlot.morning;
    if (dt.hour < 17) return LonelinessTimeSlot.afternoon;
    return LonelinessTimeSlot.night;
  }

  static LonelinessTimeSlot fromApi(String raw) {
    switch (raw.trim().toUpperCase()) {
      case 'MORNING':
        return LonelinessTimeSlot.morning;
      case 'AFTERNOON':
        return LonelinessTimeSlot.afternoon;
      case 'NIGHT':
      default:
        return LonelinessTimeSlot.night;
    }
  }
}

/// Response options for the custom Daily Loneliness Check-in.
enum DailyLonelinessOption { rarely, sometimes, often }

extension DailyLonelinessOptionX on DailyLonelinessOption {
  String get apiValue {
    switch (this) {
      case DailyLonelinessOption.rarely:
        return 'RARELY';
      case DailyLonelinessOption.sometimes:
        return 'SOMETIMES';
      case DailyLonelinessOption.often:
        return 'OFTEN';
    }
  }

  String label({required bool isSinhala}) {
    switch (this) {
      case DailyLonelinessOption.rarely:
        return isSinhala ? 'නැහැ' : 'Rarely';
      case DailyLonelinessOption.sometimes:
        return isSinhala ? 'සමහර විට' : 'Sometimes';
      case DailyLonelinessOption.often:
        return isSinhala ? 'ඔව්' : 'Often';
    }
  }

  static DailyLonelinessOption? fromApi(String? raw) {
    if (raw == null) return null;
    switch (raw.trim().toUpperCase()) {
      case 'RARELY':
        return DailyLonelinessOption.rarely;
      case 'SOMETIMES':
        return DailyLonelinessOption.sometimes;
      case 'OFTEN':
        return DailyLonelinessOption.often;
      default:
        return null;
    }
  }
}

/// Definition of a rotating Daily Loneliness Check-in item (proposed CAREVORA
/// daily check-in; not a clinically validated UCLA scale item).
class DailyLonelinessQuestion {
  final String id;
  final LonelinessTimeSlot slot;
  final String textSi;
  final String textEn;

  /// When true, protective/connectedness wording is reverse-scored so higher
  /// item scores consistently indicate greater loneliness (Often=0, Sometimes=1, Rarely=2).
  /// When false (direct loneliness wording), Rarely=0, Sometimes=1, Often=2.
  final bool reverseScored;

  const DailyLonelinessQuestion({
    required this.id,
    required this.slot,
    required this.textSi,
    required this.textEn,
    required this.reverseScored,
  });

  String text({required bool isSinhala}) => isSinhala ? textSi : textEn;
}

/// Verified Three-Item UCLA Loneliness Scale item (Hughes, Waite, Hawkley, & Cacioppo, 2004).
class Ucla3Question {
  final String id;
  final String originalEnglish;

  /// Working Sinhala translation — requires formal translation, back-translation,
  /// and elderly comprehension testing prior to clinical validation claims.
  final String workingSinhala;

  const Ucla3Question({
    required this.id,
    required this.originalEnglish,
    required this.workingSinhala,
  });

  String text({required bool isSinhala}) =>
      isSinhala ? workingSinhala : originalEnglish;
}

class DailyLonelinessItemResponse {
  final String questionId;
  final DailyLonelinessOption? responseOption;
  final int? itemScore;
  final bool reverseScored;
  final String completionStatus; // COMPLETED or INCOMPLETE

  const DailyLonelinessItemResponse({
    required this.questionId,
    this.responseOption,
    this.itemScore,
    required this.reverseScored,
    required this.completionStatus,
  });

  Map<String, dynamic> toJson() => {
    'questionId': questionId,
    'responseOption': responseOption?.apiValue,
    'itemScore': itemScore,
    'reverseScored': reverseScored,
    'completionStatus': completionStatus,
  };

  factory DailyLonelinessItemResponse.fromJson(Map<String, dynamic> json) {
    return DailyLonelinessItemResponse(
      questionId: json['questionId']?.toString() ?? '',
      responseOption: DailyLonelinessOptionX.fromApi(
        json['responseOption']?.toString(),
      ),
      itemScore: (json['itemScore'] as num?)?.toInt(),
      reverseScored: json['reverseScored'] == true,
      completionStatus: json['completionStatus']?.toString() ?? 'INCOMPLETE',
    );
  }
}

class DailyLonelinessCheckInRecord {
  final int? id;
  final int residentId;
  final String checkInDate; // YYYY-MM-DD
  final LonelinessTimeSlot timeSlot;
  final String completionStatus; // COMPLETED or INCOMPLETE
  final int answeredCount;
  final int totalQuestions;
  final int? totalScore; // 0..6 when COMPLETED; null when INCOMPLETE
  final double? normalizedScore; // 0..100 linear scaling; null when INCOMPLETE
  final List<DailyLonelinessItemResponse> responses;
  final String? updatedAt;

  const DailyLonelinessCheckInRecord({
    this.id,
    required this.residentId,
    required this.checkInDate,
    required this.timeSlot,
    required this.completionStatus,
    required this.answeredCount,
    this.totalQuestions = 3,
    this.totalScore,
    this.normalizedScore,
    this.responses = const [],
    this.updatedAt,
  });

  bool get isCompleted => completionStatus == 'COMPLETED';

  Map<String, dynamic> toJson() => {
    if (id != null) 'id': id,
    'residentId': residentId,
    'checkInDate': checkInDate,
    'timeSlot': timeSlot.apiValue,
    'completionStatus': completionStatus,
    'answeredCount': answeredCount,
    'totalQuestions': totalQuestions,
    'totalScore': totalScore,
    'normalizedScore': normalizedScore,
    'responses': responses.map((r) => r.toJson()).toList(),
    if (updatedAt != null) 'updatedAt': updatedAt,
  };

  factory DailyLonelinessCheckInRecord.fromJson(Map<String, dynamic> json) {
    final rawResp = json['responses'] is List ? json['responses'] as List : [];
    return DailyLonelinessCheckInRecord(
      id: (json['id'] as num?)?.toInt(),
      residentId: (json['residentId'] as num?)?.toInt() ?? 0,
      checkInDate: json['checkInDate']?.toString() ?? '',
      timeSlot: LonelinessTimeSlotX.fromApi(
        json['timeSlot']?.toString() ?? 'MORNING',
      ),
      completionStatus: json['completionStatus']?.toString() ?? 'INCOMPLETE',
      answeredCount: (json['answeredCount'] as num?)?.toInt() ?? 0,
      totalQuestions: (json['totalQuestions'] as num?)?.toInt() ?? 3,
      totalScore: (json['totalScore'] as num?)?.toInt(),
      normalizedScore: (json['normalizedScore'] as num?)?.toDouble(),
      responses: rawResp
          .whereType<Map>()
          .map(
            (m) => DailyLonelinessItemResponse.fromJson(
              Map<String, dynamic>.from(m),
            ),
          )
          .toList(),
      updatedAt: json['updatedAt']?.toString(),
    );
  }
}

class FormalUcla3Record {
  final int? id;
  final int residentId;
  final String assessedDate; // YYYY-MM-DD
  final int? q1LackCompanionship; // 1..3
  final int? q2FeelLeftOut; // 1..3
  final int? q3FeelIsolated; // 1..3
  final int? rawScore; // 3..9 when COMPLETED; null when INCOMPLETE
  final double? normalizedIndicator; // ((raw - 3)/6)*100; null when INCOMPLETE
  final String category; // NOT_LONELY, LONELY, PENDING
  final String completionStatus; // COMPLETED, INCOMPLETE
  final String languageCode;
  final String? administeredBy;
  final String? notes;
  final String? assessedAt;

  const FormalUcla3Record({
    this.id,
    required this.residentId,
    required this.assessedDate,
    this.q1LackCompanionship,
    this.q2FeelLeftOut,
    this.q3FeelIsolated,
    this.rawScore,
    this.normalizedIndicator,
    required this.category,
    required this.completionStatus,
    this.languageCode = 'en',
    this.administeredBy,
    this.notes,
    this.assessedAt,
  });

  bool get isCompleted => completionStatus == 'COMPLETED' && rawScore != null;

  Map<String, dynamic> toJson() => {
    if (id != null) 'id': id,
    'residentId': residentId,
    'assessedDate': assessedDate,
    'q1LackCompanionship': q1LackCompanionship,
    'q2FeelLeftOut': q2FeelLeftOut,
    'q3FeelIsolated': q3FeelIsolated,
    'rawScore': rawScore,
    'normalizedIndicator': normalizedIndicator,
    'category': category,
    'completionStatus': completionStatus,
    'languageCode': languageCode,
    if (administeredBy != null) 'administeredBy': administeredBy,
    if (notes != null) 'notes': notes,
    if (assessedAt != null) 'assessedAt': assessedAt,
  };

  factory FormalUcla3Record.fromJson(Map<String, dynamic> json) {
    return FormalUcla3Record(
      id: (json['id'] as num?)?.toInt(),
      residentId: (json['residentId'] as num?)?.toInt() ?? 0,
      assessedDate: json['assessedDate']?.toString() ?? '',
      q1LackCompanionship: (json['q1LackCompanionship'] as num?)?.toInt(),
      q2FeelLeftOut: (json['q2FeelLeftOut'] as num?)?.toInt(),
      q3FeelIsolated: (json['q3FeelIsolated'] as num?)?.toInt(),
      rawScore: (json['rawScore'] as num?)?.toInt(),
      normalizedIndicator: (json['normalizedIndicator'] as num?)?.toDouble(),
      category: json['category']?.toString() ?? 'PENDING',
      completionStatus: json['completionStatus']?.toString() ?? 'INCOMPLETE',
      languageCode: json['languageCode']?.toString() ?? 'en',
      administeredBy: json['administeredBy']?.toString(),
      notes: json['notes']?.toString(),
      assessedAt: json['assessedAt']?.toString(),
    );
  }
}

class ResidentLonelinessSummary {
  final int residentId;
  final FormalUcla3Record? latestFormalUcla3;
  final List<FormalUcla3Record> formalUcla3History;
  final int ucla3FrequencyDays;
  final String? nextRecommendedUcla3Date;
  final bool ucla3Due;
  final Map<LonelinessTimeSlot, DailyLonelinessCheckInRecord> todayCheckIns;
  final List<DailyLonelinessCheckInRecord> dailyCheckInHistory;
  final String ralpaIntegrationStatus;
  final bool syncedFromBackend;

  const ResidentLonelinessSummary({
    required this.residentId,
    this.latestFormalUcla3,
    this.formalUcla3History = const [],
    this.ucla3FrequencyDays = 7,
    this.nextRecommendedUcla3Date,
    this.ucla3Due = true,
    this.todayCheckIns = const {},
    this.dailyCheckInHistory = const [],
    this.ralpaIntegrationStatus = 'Preserved: Existing RALPA 149-feature ML prediction pipeline is unchanged; Formal UCLA-3 and Daily Check-in are displayed separately.',
    this.syncedFromBackend = false,
  });

  factory ResidentLonelinessSummary.fromJson(
    Map<String, dynamic> json, {
    bool syncedFromBackend = true,
  }) {
    final rawUclaHistory = json['formalUcla3History'] is List
        ? json['formalUcla3History'] as List
        : [];
    final rawDailyHistory = json['dailyCheckInHistory'] is List
        ? json['dailyCheckInHistory'] as List
        : [];
    final todayMap = <LonelinessTimeSlot, DailyLonelinessCheckInRecord>{};
    if (json['todayCheckIns'] is Map) {
      (json['todayCheckIns'] as Map).forEach((k, v) {
        if (v is Map) {
          todayMap[LonelinessTimeSlotX.fromApi(
            k.toString(),
          )] = DailyLonelinessCheckInRecord.fromJson(
            Map<String, dynamic>.from(v),
          );
        }
      });
    }

    return ResidentLonelinessSummary(
      residentId: (json['residentId'] as num?)?.toInt() ?? 0,
      latestFormalUcla3: json['latestFormalUcla3'] is Map
          ? FormalUcla3Record.fromJson(
              Map<String, dynamic>.from(json['latestFormalUcla3'] as Map),
            )
          : null,
      formalUcla3History: rawUclaHistory
          .whereType<Map>()
          .map((m) => FormalUcla3Record.fromJson(Map<String, dynamic>.from(m)))
          .toList(),
      ucla3FrequencyDays: (json['ucla3FrequencyDays'] as num?)?.toInt() ?? 7,
      nextRecommendedUcla3Date: json['nextRecommendedUcla3Date']?.toString(),
      ucla3Due: json['ucla3Due'] != false,
      todayCheckIns: todayMap,
      dailyCheckInHistory: rawDailyHistory
          .whereType<Map>()
          .map(
            (m) => DailyLonelinessCheckInRecord.fromJson(
              Map<String, dynamic>.from(m),
            ),
          )
          .toList(),
      ralpaIntegrationStatus:
          json['ralpaIntegrationStatus']?.toString() ??
          'Preserved: Existing RALPA 149-feature ML pipeline is unchanged.',
      syncedFromBackend: syncedFromBackend,
    );
  }
}

class LonelinessAssessmentException implements Exception {
  final String message;
  final int? statusCode;
  final String? errorCode;

  const LonelinessAssessmentException(
    this.message, {
    this.statusCode,
    this.errorCode,
  });

  bool get isDuplicate =>
      statusCode == 409 || errorCode?.startsWith('DUPLICATE') == true;

  @override
  String toString() => message;
}

/// Dedicated Loneliness Assessment Service (Option B).
///
/// Strictly separates:
///   1. Daily Loneliness Check-in (proposed CAREVORA rotating daily questions)
///   2. Formal UCLA-3 Loneliness Assessment (Hughes, Waite, Hawkley, & Cacioppo, 2004)
/// Does NOT modify Q1-Q10 Emotional Wellness, Overall Wellness, or Social Isolation.
class LonelinessAssessmentService {
  static String get baseUrl => AppConfig.backendBaseUrl;
  static const String _localDailyKeyPrefix = 'carevora_daily_loneliness_v1_';
  static const String _localUcla3KeyPrefix = 'carevora_ucla3_loneliness_v1_';

  /// Rotating CAREVORA Daily Loneliness Check-in questions (NOT clinically validated UCLA-3).
  static const List<DailyLonelinessQuestion> dailyQuestions = [
    // Morning Check-in
    DailyLonelinessQuestion(
      id: 'M1',
      slot: LonelinessTimeSlot.morning,
      textSi: 'අද උදෑසන ඔබට කෙනෙකු සමඟ කතාබහ කිරීමට හෝ කාලය ගත කිරීමට කැමැත්තක් දැනෙනවාද?',
      textEn: 'This morning, do you feel like talking or spending time with someone?',
      reverseScored: true,
    ),
    DailyLonelinessQuestion(
      id: 'M2',
      slot: LonelinessTimeSlot.morning,
      textSi: 'අද ඔබට තනිකමක් දැනෙනවාද?',
      textEn: 'Do you feel lonely today?',
      reverseScored: false,
    ),
    DailyLonelinessQuestion(
      id: 'M3',
      slot: LonelinessTimeSlot.morning,
      textSi: 'අද ඔබට සමීප කෙනෙකුගේ ආදරය සහ සහයෝගය ලැබෙන බව දැනෙනවාද?',
      textEn: 'Today, do you feel you receive love and support from someone close to you?',
      reverseScored: true,
    ),

    // Afternoon Check-in
    DailyLonelinessQuestion(
      id: 'A1',
      slot: LonelinessTimeSlot.afternoon,
      textSi: 'අද දහවල් ඔබ සමඟ කතාබහ කිරීමට කෙනෙකු සිටින බව දැනෙනවාද?',
      textEn: 'This afternoon, do you feel there is someone you can talk with?',
      reverseScored: true,
    ),
    DailyLonelinessQuestion(
      id: 'A2',
      slot: LonelinessTimeSlot.afternoon,
      textSi: 'අනෙක් අය සමඟ සිටියත් ඔබට තනිවී සිටින බවක් දැනෙනවාද?',
      textEn: 'Even when you are with others, do you feel alone?',
      reverseScored: false,
    ),
    DailyLonelinessQuestion(
      id: 'A3',
      slot: LonelinessTimeSlot.afternoon,
      textSi: 'අද ඔබට අන් අය සමඟ සම්බන්ධ වී සිටින බවක් දැනෙනවාද?',
      textEn: 'Today, do you feel connected with others?',
      reverseScored: true,
    ),

    // Night Check-in
    DailyLonelinessQuestion(
      id: 'N1',
      slot: LonelinessTimeSlot.night,
      textSi: 'අද දවස තුළ ඔබට අවශ්‍ය තරම් කෙනෙකු සමඟ කතාබහ කිරීමට හැකි වුණාද?',
      textEn: 'During today, were you able to talk with someone as much as you wanted?',
      reverseScored: true,
    ),
    DailyLonelinessQuestion(
      id: 'N2',
      slot: LonelinessTimeSlot.night,
      textSi: 'අද දවසේ ඔබට තනිකමක් දැනුණු අවස්ථා තිබුණාද?',
      textEn: 'Were there moments today when you felt lonely?',
      reverseScored: false,
    ),
    DailyLonelinessQuestion(
      id: 'N3',
      slot: LonelinessTimeSlot.night,
      textSi: 'අද දවස අවසානයේ ඔබට ආදරණීය සම්බන්ධතා ඇති බව දැනෙනවාද?',
      textEn: 'At the end of today, do you feel you have loving relationships?',
      reverseScored: true,
    ),
  ];

  /// Original Three-Item UCLA Loneliness Scale (Hughes, Waite, Hawkley, & Cacioppo, 2004).
  static const String ucla3LeadInEn =
      'The following questions are about how you feel about different aspects of your life. For each one, tell me how often you feel that way.';
  static const String ucla3LeadInSi =
      'පහත ප්‍රශ්න ඔබේ ජීවිතයේ විවිධ අංශ පිළිබඳව ඔබට දැනෙන ආකාරය විමසයි. එක් එක් ප්‍රශ්නය සඳහා ඔබට එසේ දැනෙන වාර ගණන තෝරන්න.';

  static const List<Ucla3Question> ucla3Questions = [
    Ucla3Question(
      id: 'UCLA3_Q1',
      originalEnglish: 'How often do you feel that you lack companionship?',
      workingSinhala: 'ඔබට හිතවත් ඇසුරක් අඩු බව කොපමණ වාරයක් දැනෙනවාද?',
    ),
    Ucla3Question(
      id: 'UCLA3_Q2',
      originalEnglish: 'How often do you feel left out?',
      workingSinhala: 'ඔබව කොන් වී ඇති බව කොපමණ වාරයක් දැනෙනවාද?',
    ),
    Ucla3Question(
      id: 'UCLA3_Q3',
      originalEnglish: 'How often do you feel isolated from others?',
      workingSinhala: 'අන් අයගෙන් හුදකලා වී ඇති බව කොපමණ වාරයක් දැනෙනවාද?',
    ),
  ];

  static List<DailyLonelinessQuestion> questionsForSlot(
    LonelinessTimeSlot slot,
  ) => dailyQuestions.where((q) => q.slot == slot).toList(growable: false);

  static String dateKeyFor(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Scores a single Daily Loneliness Check-in item (0, 1, or 2; higher = higher loneliness signal).
  /// Returns null when option is null (never fabricates 0 for missing responses).
  static int? scoreDailyItem(
    DailyLonelinessQuestion question,
    DailyLonelinessOption? option,
  ) {
    if (option == null) return null;
    final int base;
    switch (option) {
      case DailyLonelinessOption.rarely:
        base = 0;
        break;
      case DailyLonelinessOption.sometimes:
        base = 1;
        break;
      case DailyLonelinessOption.often:
        base = 2;
        break;
    }
    return question.reverseScored ? (2 - base) : base;
  }

  /// Builds a local DailyLonelinessCheckInRecord using exact scoring rules.
  /// Never assigns 0 when incomplete.
  static DailyLonelinessCheckInRecord evaluateDailyCheckIn({
    required int residentId,
    required LonelinessTimeSlot slot,
    required Map<String, DailyLonelinessOption?> answers,
    DateTime? date,
  }) {
    final targetDate = dateKeyFor(date ?? DateTime.now());
    final slotQuestions = questionsForSlot(slot);
    final items = <DailyLonelinessItemResponse>[];
    int answered = 0;
    int sum = 0;
    for (final q in slotQuestions) {
      final opt = answers[q.id];
      final score = scoreDailyItem(q, opt);
      final done = score != null;
      if (done) {
        answered++;
        sum += score;
      }
      items.add(
        DailyLonelinessItemResponse(
          questionId: q.id,
          responseOption: opt,
          itemScore: score,
          reverseScored: q.reverseScored,
          completionStatus: done ? 'COMPLETED' : 'INCOMPLETE',
        ),
      );
    }
    final allDone = answered == slotQuestions.length;
    return DailyLonelinessCheckInRecord(
      residentId: residentId,
      checkInDate: targetDate,
      timeSlot: slot,
      completionStatus: allDone ? 'COMPLETED' : 'INCOMPLETE',
      answeredCount: answered,
      totalQuestions: slotQuestions.length,
      totalScore: allDone ? sum : null,
      normalizedScore: allDone
          ? double.parse(((sum / 6.0) * 100.0).toStringAsFixed(1))
          : null,
      responses: items,
      updatedAt: DateTime.now().toIso8601String(),
    );
  }

  /// Evaluates Formal UCLA-3 Loneliness Assessment (Hughes et al., 2004).
  /// Valid item scores are strictly 1 (Hardly ever), 2 (Some of the time), 3 (Often).
  /// Returns rawScore = null and category = 'PENDING' when any item is missing.
  static FormalUcla3Record evaluateFormalUcla3({
    required int residentId,
    int? q1LackCompanionship,
    int? q2FeelLeftOut,
    int? q3FeelIsolated,
    DateTime? date,
    String languageCode = 'en',
    String? notes,
  }) {
    for (final v in [q1LackCompanionship, q2FeelLeftOut, q3FeelIsolated]) {
      if (v != null && (v < 1 || v > 3)) {
        throw ArgumentError('UCLA-3 item responses must be 1, 2, or 3.');
      }
    }
    final allPresent =
        q1LackCompanionship != null &&
        q2FeelLeftOut != null &&
        q3FeelIsolated != null;
    final int? raw = allPresent
        ? (q1LackCompanionship + q2FeelLeftOut + q3FeelIsolated)
        : null;
    final double? norm = raw != null
        ? double.parse((((raw - 3.0) / 6.0) * 100.0).toStringAsFixed(1))
        : null;
    final String category = raw == null
        ? 'PENDING'
        : (raw >= 6 ? 'LONELY' : 'NOT_LONELY');

    return FormalUcla3Record(
      residentId: residentId,
      assessedDate: dateKeyFor(date ?? DateTime.now()),
      q1LackCompanionship: q1LackCompanionship,
      q2FeelLeftOut: q2FeelLeftOut,
      q3FeelIsolated: q3FeelIsolated,
      rawScore: raw,
      normalizedIndicator: norm,
      category: category,
      completionStatus: allPresent ? 'COMPLETED' : 'INCOMPLETE',
      languageCode: languageCode,
      notes: notes,
      assessedAt: DateTime.now().toIso8601String(),
    );
  }

  static Map<String, String> _headers(String? token) => {
    'Content-Type': 'application/json',
    if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
  };

  static Future<DailyLonelinessCheckInRecord> submitDailyCheckIn({
    required int residentId,
    required LonelinessTimeSlot slot,
    required Map<String, DailyLonelinessOption?> answers,
    DateTime? date,
    bool allowReassessment = false,
    String? token,
    http.Client? client,
  }) async {
    final evaluated = evaluateDailyCheckIn(
      residentId: residentId,
      slot: slot,
      answers: answers,
      date: date,
    );

    // Local duplicate check before offline fallback
    final localList = await _loadLocalDailyCheckIns(residentId);
    final existingLocal = localList.where(
      (r) =>
          r.checkInDate == evaluated.checkInDate &&
          r.timeSlot == evaluated.timeSlot &&
          r.isCompleted,
    );
    if (existingLocal.isNotEmpty && !allowReassessment) {
      throw LonelinessAssessmentException(
        'Daily Loneliness Check-in for ${slot.apiValue} on ${evaluated.checkInDate} has already been completed.',
        statusCode: 409,
        errorCode: 'DUPLICATE_CHECK_IN',
      );
    }

    final payload = <String, dynamic>{
      'checkInDate': evaluated.checkInDate,
      'timeSlot': slot.apiValue,
      'allowReassessment': allowReassessment,
      'responses': {
        for (final entry in answers.entries)
          if (entry.value != null) entry.key: entry.value!.apiValue,
      },
    };

    final httpClient = client ?? http.Client();
    try {
      final res = await httpClient
          .post(
            Uri.parse(
              '$baseUrl/api/residents/$residentId/loneliness/daily-check-ins',
            ),
            headers: _headers(token),
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 10));

      if (res.statusCode == 409) {
        final body = _tryDecode(res.body);
        throw LonelinessAssessmentException(
          body?['message']?.toString() ?? 'Duplicate daily check-in.',
          statusCode: 409,
          errorCode: 'DUPLICATE_CHECK_IN',
        );
      }
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final body = _tryDecode(res.body);
        if (body != null && body['data'] is Map) {
          final saved = DailyLonelinessCheckInRecord.fromJson(
            Map<String, dynamic>.from(body['data'] as Map),
          );
          await _upsertLocalDailyCheckIn(residentId, saved);
          return saved;
        }
      }
    } on LonelinessAssessmentException {
      rethrow;
    } catch (_) {
      // Offline / backend unreachable fallback: persist locally cleanly
    } finally {
      if (client == null) httpClient.close();
    }

    await _upsertLocalDailyCheckIn(residentId, evaluated);
    return evaluated;
  }

  static Future<FormalUcla3Record> submitFormalUcla3({
    required int residentId,
    int? q1LackCompanionship,
    int? q2FeelLeftOut,
    int? q3FeelIsolated,
    DateTime? date,
    String languageCode = 'en',
    String? notes,
    bool allowReassessment = false,
    String? token,
    http.Client? client,
  }) async {
    final evaluated = evaluateFormalUcla3(
      residentId: residentId,
      q1LackCompanionship: q1LackCompanionship,
      q2FeelLeftOut: q2FeelLeftOut,
      q3FeelIsolated: q3FeelIsolated,
      date: date,
      languageCode: languageCode,
      notes: notes,
    );

    final localList = await _loadLocalUcla3(residentId);
    final duplicateToday = localList.any(
      (r) => r.assessedDate == evaluated.assessedDate && r.isCompleted,
    );
    if (duplicateToday && !allowReassessment) {
      throw LonelinessAssessmentException(
        'Formal UCLA-3 Loneliness Assessment has already been completed on ${evaluated.assessedDate}.',
        statusCode: 409,
        errorCode: 'DUPLICATE_UCLA3',
      );
    }

    final payload = <String, dynamic>{
      'assessedDate': evaluated.assessedDate,
      'q1LackCompanionship': q1LackCompanionship,
      'q2FeelLeftOut': q2FeelLeftOut,
      'q3FeelIsolated': q3FeelIsolated,
      'languageCode': languageCode,
      if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      'allowReassessment': allowReassessment,
    };

    final httpClient = client ?? http.Client();
    try {
      final res = await httpClient
          .post(
            Uri.parse('$baseUrl/api/residents/$residentId/loneliness/ucla3'),
            headers: _headers(token),
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 10));

      if (res.statusCode == 409) {
        final body = _tryDecode(res.body);
        throw LonelinessAssessmentException(
          body?['message']?.toString() ?? 'Duplicate UCLA-3 assessment.',
          statusCode: 409,
          errorCode: 'DUPLICATE_UCLA3',
        );
      }
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final body = _tryDecode(res.body);
        if (body != null && body['data'] is Map) {
          final saved = FormalUcla3Record.fromJson(
            Map<String, dynamic>.from(body['data'] as Map),
          );
          await _prependLocalUcla3(residentId, saved);
          return saved;
        }
      }
    } on LonelinessAssessmentException {
      rethrow;
    } catch (_) {
      // Offline fallback: persist locally
    } finally {
      if (client == null) httpClient.close();
    }

    await _prependLocalUcla3(residentId, evaluated);
    return evaluated;
  }

  static Future<ResidentLonelinessSummary> fetchResidentSummary({
    required int residentId,
    String? token,
    DateTime? referenceDate,
    int fallbackFrequencyDays = 7,
    http.Client? client,
  }) async {
    final todayKey = dateKeyFor(referenceDate ?? DateTime.now());
    final httpClient = client ?? http.Client();
    try {
      final uri = Uri.parse(
        '$baseUrl/api/residents/$residentId/loneliness/summary?date=$todayKey',
      );
      final res = await httpClient
          .get(uri, headers: _headers(token))
          .timeout(const Duration(seconds: 8));
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final body = _tryDecode(res.body);
        if (body != null && body['data'] is Map) {
          final remote = ResidentLonelinessSummary.fromJson(
            Map<String, dynamic>.from(body['data'] as Map),
            syncedFromBackend: true,
          );
          await _saveLocalCache(residentId, remote);
          return remote;
        }
      }
    } catch (_) {
      // Fall back to local cache without fabricating any scores
    } finally {
      if (client == null) httpClient.close();
    }

    final localDaily = await _loadLocalDailyCheckIns(residentId);
    final localUcla3 = await _loadLocalUcla3(residentId);
    final completedUcla3 = localUcla3.where((r) => r.isCompleted).toList();
    final latestUcla = completedUcla3.isNotEmpty ? completedUcla3.first : null;

    final todayMap = <LonelinessTimeSlot, DailyLonelinessCheckInRecord>{};
    for (final item in localDaily) {
      if (item.checkInDate == todayKey) {
        todayMap[item.timeSlot] = item;
      }
    }

    String? nextDate;
    bool due = true;
    if (latestUcla != null) {
      final parsed = DateTime.tryParse(latestUcla.assessedDate);
      if (parsed != null) {
        final next = parsed.add(Duration(days: fallbackFrequencyDays));
        nextDate = dateKeyFor(next);
        final todayDt = DateTime.tryParse(todayKey) ?? DateTime.now();
        due = !todayDt.isBefore(next);
      }
    } else {
      nextDate = todayKey;
    }

    return ResidentLonelinessSummary(
      residentId: residentId,
      latestFormalUcla3: latestUcla,
      formalUcla3History: localUcla3,
      ucla3FrequencyDays: fallbackFrequencyDays,
      nextRecommendedUcla3Date: nextDate,
      ucla3Due: due,
      todayCheckIns: todayMap,
      dailyCheckInHistory: localDaily,
      syncedFromBackend: false,
    );
  }

  static Map<String, dynamic>? _tryDecode(String raw) {
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
    } catch (_) {
      return null;
    }
  }

  static Future<List<DailyLonelinessCheckInRecord>> _loadLocalDailyCheckIns(
    int residentId,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_localDailyKeyPrefix$residentId');
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map(
            (m) => DailyLonelinessCheckInRecord.fromJson(
              Map<String, dynamic>.from(m),
            ),
          )
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<void> _upsertLocalDailyCheckIn(
    int residentId,
    DailyLonelinessCheckInRecord record,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final existing = List<DailyLonelinessCheckInRecord>.from(
        await _loadLocalDailyCheckIns(residentId),
      );
      existing.removeWhere(
        (r) =>
            r.checkInDate == record.checkInDate &&
            r.timeSlot == record.timeSlot,
      );
      existing.insert(0, record);
      await prefs.setString(
        '$_localDailyKeyPrefix$residentId',
        jsonEncode(existing.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  static Future<List<FormalUcla3Record>> _loadLocalUcla3(int residentId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_localUcla3KeyPrefix$residentId');
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((m) => FormalUcla3Record.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<void> _prependLocalUcla3(
    int residentId,
    FormalUcla3Record record,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final existing = List<FormalUcla3Record>.from(
        await _loadLocalUcla3(residentId),
      );
      existing.insert(0, record);
      await prefs.setString(
        '$_localUcla3KeyPrefix$residentId',
        jsonEncode(existing.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  static Future<void> _saveLocalCache(
    int residentId,
    ResidentLonelinessSummary summary,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        '$_localDailyKeyPrefix$residentId',
        jsonEncode(summary.dailyCheckInHistory.map((e) => e.toJson()).toList()),
      );
      await prefs.setString(
        '$_localUcla3KeyPrefix$residentId',
        jsonEncode(summary.formalUcla3History.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }
}
