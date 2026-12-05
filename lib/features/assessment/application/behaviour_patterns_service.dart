import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../domain/behaviour_patterns_models.dart';
import '../data/behaviour_patterns_catalog.dart';
import 'emotional_assessment_service.dart';
import 'social_audit_service.dart';

/// Isolated service for the Carevora Behaviour Patterns module (Option A).
///
/// Strictly separated from existing Facial Emotion AI, Voice Analysis, RALPA,
/// Emotional Wellness, and Social Audit endpoints/tables. Persists observations
/// and scenario quiz mastery locally in dedicated SharedPreferences keys.
class BehaviourPatternsService {
  BehaviourPatternsService._();

  static const String _observationsStorageKey =
      'carevora_behaviour_observations_v1';
  static const String _quizProgressStorageKey =
      'carevora_behaviour_quiz_answers_v1';

  /// Fetches the existing resident directory read-only from SocialAuditService
  /// (which includes built-in fallback residents when offline).
  static Future<List<ResidentAuditDirectoryItem>> fetchResidents({
    String? token,
  }) {
    return SocialAuditService.fetchResidentAuditDirectory(token: token);
  }

  /// Optionally loads the latest existing AI-generated emotional assessment
  /// snapshot (READ-ONLY) so doctors/caregivers can see it distinctly alongside
  /// human-recorded posture/gesture/social observations.
  ///
  /// IMPORTANT: Existing AI models ONLY cover Facial & Vocal emotional cues and
  /// NEVER detect body posture or hand gestures.
  static Future<ExistingAiReferenceSnapshot?> fetchReadOnlyExistingAiSnapshot({
    required int residentId,
    String? token,
  }) async {
    try {
      final list = await EmotionalAssessmentService.fetchResidentAssessments(
        residentId: residentId,
        token: token,
      );
      if (list.isEmpty) return null;
      list.sort((a, b) {
        final da = DateTime.tryParse(a['createdAt']?.toString() ?? '') ??
            DateTime(2000);
        final db = DateTime.tryParse(b['createdAt']?.toString() ?? '') ??
            DateTime(2000);
        return db.compareTo(da);
      });
      final latest = list.first;
      return ExistingAiReferenceSnapshot(
        primaryEmotion: latest['primaryEmotion']?.toString() ??
            latest['status']?.toString() ??
            'Calm',
        overallScore: (latest['overallScore'] as num?)?.toDouble(),
        createdAt: DateTime.tryParse(latest['createdAt']?.toString() ?? ''),
        facialIncluded: latest['facialCheckIncluded'] == true,
        voiceIncluded: latest['voiceCheckIncluded'] == true,
      );
    } catch (_) {
      return null;
    }
  }

  /// Loads caregiver-recorded and baseline historical observations from isolated local storage.
  static Future<List<BehaviourObservationRecord>> loadObservations() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_observationsStorageKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as List<dynamic>;
        final records = decoded
            .map(
              (item) => BehaviourObservationRecord.fromJson(
                Map<String, dynamic>.from(item as Map),
              ),
            )
            .toList()
          ..sort((a, b) => b.observedAt.compareTo(a.observedAt));
        return records;
      }
    } catch (_) {}

    final seeded = _buildSeededHistoricalBaselines();
    await _saveAllObservations(seeded);
    return seeded;
  }

  /// Saves a new observation or updates an existing record in-place.
  static Future<List<BehaviourObservationRecord>> upsertObservation(
    BehaviourObservationRecord record,
  ) async {
    final current = await loadObservations();
    final idx = current.indexWhere((r) => r.id == record.id);
    if (idx >= 0) {
      current[idx] = record.copyWith(updatedAt: DateTime.now());
    } else {
      current.insert(0, record);
    }
    current.sort((a, b) => b.observedAt.compareTo(a.observedAt));
    await _saveAllObservations(current);
    return current;
  }

  static Future<void> _saveAllObservations(
    List<BehaviourObservationRecord> records,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _observationsStorageKey,
        jsonEncode(records.map((r) => r.toJson()).toList()),
      );
    } catch (_) {}
  }

  /// Loads quiz selected option indices keyed by `BehaviourQuizScenario.id`.
  static Future<Map<String, int>> loadQuizAnswers() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_quizProgressStorageKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        return decoded.map(
          (key, value) => MapEntry(key, (value as num).toInt()),
        );
      }
    } catch (_) {}
    return {};
  }

  static Future<void> saveQuizAnswers(Map<String, int> answers) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_quizProgressStorageKey, jsonEncode(answers));
    } catch (_) {}
  }

  /// Computes category-wise mastery completion stats (correct / total) from quiz answers.
  static Map<BehaviourCategory, ({int answered, int correct, int total})>
      computeCategoryMastery(Map<String, int> answers) {
    final result =
        <BehaviourCategory, ({int answered, int correct, int total})>{};
    for (final category in BehaviourCategory.values) {
      final items = BehaviourPatternsCatalog.quizzesFor(category);
      int answered = 0;
      int correct = 0;
      for (final q in items) {
        if (answers.containsKey(q.id)) {
          answered++;
          if (answers[q.id] == q.correctIndex) correct++;
        }
      }
      result[category] = (
        answered: answered,
        correct: correct,
        total: items.length,
      );
    }
    return result;
  }

  static List<BehaviourObservationRecord> _buildSeededHistoricalBaselines() {
    final now = DateTime.now();
    return [
      BehaviourObservationRecord(
        id: 'hist-base-1',
        residentId: 1,
        residentName: 'Sarah Jenkins',
        category: BehaviourCategory.bodyPosture,
        behaviourId: 'posture_normally_sitting',
        behaviourTitle: 'Normally sitting',
        status: ObservationStatus.normal,
        observedAt: now.subtract(const Duration(days: 4, hours: 3)),
        notes:
            'Sat comfortably upright in lounge armchair for morning tea; shifted posture independently.',
        contextualInfo: 'After Meal / Hydration',
        recordedBy: 'K. Bandara',
        recordedByRole: 'Caregiver',
        provenance: ObservationProvenance.historicalBaseline,
      ),
      BehaviourObservationRecord(
        id: 'hist-base-2',
        residentId: 2,
        residentName: 'Arthur Pendelton',
        category: BehaviourCategory.socialInteraction,
        behaviourId: 'social_group_activities',
        behaviourTitle: 'Participation in group activities',
        status: ObservationStatus.reduced,
        observedAt: now.subtract(const Duration(days: 2, hours: 5)),
        notes:
            'Joined afternoon music circle briefly (10 mins) then preferred quiet corner seating.',
        contextualInfo: 'Poor Sleep / Fatigue',
        recordedBy: 'M. Silva',
        recordedByRole: 'Caregiver',
        provenance: ObservationProvenance.historicalBaseline,
      ),
      BehaviourObservationRecord(
        id: 'hist-base-3',
        residentId: 9001,
        residentName: 'Mr. James Perera',
        category: BehaviourCategory.gestureMovement,
        behaviourId: 'gesture_hand_gestures',
        behaviourTitle: 'Hand gestures',
        status: ObservationStatus.normal,
        observedAt: now.subtract(const Duration(days: 1, hours: 6)),
        notes:
            'Used expressive natural hand motions while sharing stories about gardening.',
        contextualInfo: 'Recent Family Visit / Grief',
        recordedBy: 'N. Perera',
        recordedByRole: 'Caregiver',
        provenance: ObservationProvenance.caregiverRecorded,
      ),
      BehaviourObservationRecord(
        id: 'hist-base-4',
        residentId: 2,
        residentName: 'Arthur Pendelton',
        category: BehaviourCategory.nonVerbalEmotional,
        behaviourId: 'nonverbal_conversation_cues',
        behaviourTitle: 'Facial and body-language changes during conversations',
        status: ObservationStatus.changed,
        observedAt: now.subtract(const Duration(hours: 14)),
        notes:
            'Stated he felt fine when asked, though shoulders appeared tense and eye contact was brief.',
        contextualInfo: 'Hearing Aid / Glasses Missing',
        recordedBy: 'N. Perera',
        recordedByRole: 'Caregiver',
        provenance: ObservationProvenance.caregiverRecorded,
      ),
    ];
  }
}
