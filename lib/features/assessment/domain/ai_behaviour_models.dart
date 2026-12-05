// Grounded data models for Carevora AI Behaviour Analysis (Camera & Video Upload).
// Mirrors `carevora-ai-service/behaviour_analyzer/behaviour_models.py`.

class AiBehaviourIndicator {
  final String indicatorId;
  final String indicatorName;
  final String category; // body_posture | body_movement | hand_gestures
  final double measuredMetric;
  final String metricUnit;
  final double? baselineValue;
  final double observationDuration;
  final double detectionConfidence;
  final String status; // normal | reduced | increased | changed | baseline_establishing | insufficient_quality
  final String baselineState; // BASELINE_ESTABLISHING | WITHIN_BASELINE | DEVIATION_NOTED
  final String timestamp;
  final String dataSource;
  final String explanation;
  final String limitations;

  const AiBehaviourIndicator({
    required this.indicatorId,
    required this.indicatorName,
    required this.category,
    required this.measuredMetric,
    required this.metricUnit,
    this.baselineValue,
    required this.observationDuration,
    required this.detectionConfidence,
    required this.status,
    required this.baselineState,
    required this.timestamp,
    required this.dataSource,
    required this.explanation,
    required this.limitations,
  });

  factory AiBehaviourIndicator.fromJson(Map<String, dynamic> json) {
    return AiBehaviourIndicator(
      indicatorId: json['indicator_id']?.toString() ?? '',
      indicatorName: json['indicator_name']?.toString() ?? '',
      category: json['category']?.toString() ?? 'body_posture',
      measuredMetric: (json['measured_metric'] as num?)?.toDouble() ?? 0.0,
      metricUnit: json['metric_unit']?.toString() ?? '',
      baselineValue: (json['baseline_value'] as num?)?.toDouble(),
      observationDuration:
          (json['observation_duration'] as num?)?.toDouble() ?? 0.0,
      detectionConfidence:
          (json['detection_confidence'] as num?)?.toDouble() ?? 0.0,
      status: json['status']?.toString() ?? 'insufficient_quality',
      baselineState:
          json['baseline_state']?.toString() ?? 'BASELINE_ESTABLISHING',
      timestamp: json['timestamp']?.toString() ?? '',
      dataSource: json['data_source']?.toString() ??
          'Camera AI - MediaPipe Pose & Hands',
      explanation: json['explanation']?.toString() ?? '',
      limitations: json['limitations']?.toString() ?? '',
    );
  }
}

class AiLandmarkOverlay {
  final bool poseDetected;
  final int poseLandmarkCount;
  final bool leftHandDetected;
  final bool rightHandDetected;
  final double poseVisibilityAvg;
  final List<List<double>> normalizedPosePoints;
  final List<List<double>> normalizedLeftHandPoints;
  final List<List<double>> normalizedRightHandPoints;

  const AiLandmarkOverlay({
    required this.poseDetected,
    this.poseLandmarkCount = 0,
    this.leftHandDetected = false,
    this.rightHandDetected = false,
    this.poseVisibilityAvg = 0.0,
    this.normalizedPosePoints = const [],
    this.normalizedLeftHandPoints = const [],
    this.normalizedRightHandPoints = const [],
  });

  static List<List<double>> _parsePoints(dynamic raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<List>()
        .map(
          (pt) => pt.map((v) => (v as num).toDouble()).toList(),
        )
        .toList();
  }

  factory AiLandmarkOverlay.fromJson(Map<String, dynamic> json) {
    return AiLandmarkOverlay(
      poseDetected: json['pose_detected'] == true,
      poseLandmarkCount: (json['pose_landmark_count'] as num?)?.toInt() ?? 0,
      leftHandDetected: json['left_hand_detected'] == true,
      rightHandDetected: json['right_hand_detected'] == true,
      poseVisibilityAvg:
          (json['pose_visibility_avg'] as num?)?.toDouble() ?? 0.0,
      normalizedPosePoints: _parsePoints(json['normalized_pose_points']),
      normalizedLeftHandPoints:
          _parsePoints(json['normalized_left_hand_points']),
      normalizedRightHandPoints:
          _parsePoints(json['normalized_right_hand_points']),
    );
  }
}

class AiQualityContext {
  final int framesProcessed;
  final int framesWithPose;
  final int framesWithHands;
  final double samplingFps;
  final double recordingDurationSec;
  final String cameraAngleNote;
  final bool qualityAdequate;
  final String qualityNote;
  final bool rawMediaRetained;

  const AiQualityContext({
    required this.framesProcessed,
    required this.framesWithPose,
    required this.framesWithHands,
    required this.samplingFps,
    required this.recordingDurationSec,
    required this.cameraAngleNote,
    required this.qualityAdequate,
    required this.qualityNote,
    this.rawMediaRetained = false,
  });

  factory AiQualityContext.fromJson(Map<String, dynamic> json) {
    return AiQualityContext(
      framesProcessed: (json['frames_processed'] as num?)?.toInt() ?? 0,
      framesWithPose: (json['frames_with_pose'] as num?)?.toInt() ?? 0,
      framesWithHands: (json['frames_with_hands'] as num?)?.toInt() ?? 0,
      samplingFps: (json['sampling_fps'] as num?)?.toDouble() ?? 1.0,
      recordingDurationSec:
          (json['recording_duration_sec'] as num?)?.toDouble() ?? 0.0,
      cameraAngleNote: json['camera_angle_note']?.toString() ?? '',
      qualityAdequate: json['quality_adequate'] == true,
      qualityNote: json['quality_note']?.toString() ?? '',
      rawMediaRetained: json['raw_media_retained'] == true,
    );
  }
}

class AiBehaviourAnalysisReport {
  final String analysisId;
  final int residentId;
  final String sourceType; // live_camera | uploaded_video
  final String status; // completed | partial_quality | insufficient_data
  final String timestamp;
  final String baselineStatus; // BASELINE_ESTABLISHING | WITHIN_BASELINE | DEVIATION_NOTED
  final int baselineObservationsCount;
  final String methodologyDisclosure;
  final String nonDiagnosticNotice;
  final AiQualityContext qualityContext;
  final AiLandmarkOverlay? latestLandmarks;
  final List<AiBehaviourIndicator> indicators;
  final Map<String, dynamic> dataProvenance;

  const AiBehaviourAnalysisReport({
    required this.analysisId,
    required this.residentId,
    required this.sourceType,
    required this.status,
    required this.timestamp,
    required this.baselineStatus,
    required this.baselineObservationsCount,
    required this.methodologyDisclosure,
    required this.nonDiagnosticNotice,
    required this.qualityContext,
    this.latestLandmarks,
    required this.indicators,
    this.dataProvenance = const {},
  });

  factory AiBehaviourAnalysisReport.fromJson(Map<String, dynamic> json) {
    final rawInds = json['indicators'] as List? ?? const [];
    final rawLm = json['latest_landmarks'];
    return AiBehaviourAnalysisReport(
      analysisId: json['analysis_id']?.toString() ?? '',
      residentId: (json['resident_id'] as num?)?.toInt() ?? 0,
      sourceType: json['source_type']?.toString() ?? 'live_camera',
      status: json['status']?.toString() ?? 'insufficient_data',
      timestamp: json['timestamp']?.toString() ?? '',
      baselineStatus:
          json['baseline_status']?.toString() ?? 'BASELINE_ESTABLISHING',
      baselineObservationsCount:
          (json['baseline_observations_count'] as num?)?.toInt() ?? 0,
      methodologyDisclosure: json['methodology_disclosure']?.toString() ?? '',
      nonDiagnosticNotice: json['non_diagnostic_notice']?.toString() ?? '',
      qualityContext: AiQualityContext.fromJson(
        Map<String, dynamic>.from(json['quality_context'] as Map? ?? const {}),
      ),
      latestLandmarks: rawLm is Map
          ? AiLandmarkOverlay.fromJson(Map<String, dynamic>.from(rawLm))
          : null,
      indicators: rawInds
          .whereType<Map>()
          .map((e) => AiBehaviourIndicator.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      dataProvenance: Map<String, dynamic>.from(
        json['data_provenance'] as Map? ?? const {},
      ),
    );
  }
}

class AiBehaviourHistoryBundle {
  final int residentId;
  final String baselineStatus;
  final int baselineObservationsCount;
  final List<AiBehaviourAnalysisReport> analyses;

  const AiBehaviourHistoryBundle({
    required this.residentId,
    required this.baselineStatus,
    required this.baselineObservationsCount,
    required this.analyses,
  });
}

/// Strictly separated provenance container (never merged into a clinical diagnosis score).
class SeparatedResidentProvenanceView {
  final AiBehaviourAnalysisReport? latestCameraAi;
  final String? existingFacialEmotionLabel;
  final double? existingFacialScore;
  final double? existingSocialAuditScore;
  final String? existingSocialAuditDate;
  final int manualObservationsCount;
  final int manualChangedCount;

  const SeparatedResidentProvenanceView({
    this.latestCameraAi,
    this.existingFacialEmotionLabel,
    this.existingFacialScore,
    this.existingSocialAuditScore,
    this.existingSocialAuditDate,
    this.manualObservationsCount = 0,
    this.manualChangedCount = 0,
  });
}
