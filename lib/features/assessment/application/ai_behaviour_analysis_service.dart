import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import '../../../core/config/app_config.dart';
import '../domain/ai_behaviour_models.dart';
import '../domain/behaviour_patterns_models.dart';
import 'behaviour_patterns_service.dart';
import 'emotional_assessment_service.dart';
import 'social_audit_service.dart';

class AiBehaviourApiException implements Exception {
  final String message;
  final int? statusCode;

  const AiBehaviourApiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

/// HTTP client service communicating with Carevora AI's dedicated
/// `/api/ml/behaviour/*` endpoints without mocking results when offline.
class AiBehaviourAnalysisService {
  AiBehaviourAnalysisService._();

  static const int maxVideoBytes = 80 * 1024 * 1024;
  static const List<String> allowedVideoExtensions = [
    '.mp4',
    '.mov',
    '.m4v',
    '.webm',
  ];

  static String get _baseUrl => AppConfig.aiServiceBaseUrl;

  /// Validates extension and file size before transmitting a video payload.
  static String? validateVideoFile({
    required String filename,
    required int byteLength,
    bool isSinhala = false,
  }) {
    final lower = filename.trim().toLowerCase();
    final hasAllowedExt =
        allowedVideoExtensions.any((ext) => lower.endsWith(ext));
    if (!hasAllowedExt) {
      return isSinhala
          ? 'සහාය දක්වන්නේ MP4, MOV, M4V හෝ WEBM වීඩියෝ ගොනු පමණි.'
          : 'Unsupported video format. Please select an MP4, MOV, M4V, or WEBM file.';
    }
    if (byteLength <= 0) {
      return isSinhala
          ? 'තෝරාගත් වීඩියෝ ගොනුව හිස්ය.'
          : 'Selected video file is empty or unreadable.';
    }
    if (byteLength > maxVideoBytes) {
      return isSinhala
          ? 'වීඩියෝ ගොනුව 80 MB සීමාව ඉක්මවයි.'
          : 'Video exceeds the 80 MB maximum size limit.';
    }
    return null;
  }

  static Map<String, String> _authHeaders({
    required String role,
    String? token,
  }) {
    final headers = <String, String>{
      'Accept': 'application/json',
      'X-User-Role': role,
    };
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  /// Streams a single live camera frame to `/api/ml/behaviour/analyze-frame`.
  static Future<AiBehaviourAnalysisReport> analyzeLiveFrame({
    required int residentId,
    required String sessionId,
    required Uint8List jpegBytes,
    required double frameTimestampSec,
    required String userRole,
    required bool consentGranted,
    bool finalize = false,
    String? token,
    http.Client? client,
  }) async {
    if (!consentGranted) {
      throw const AiBehaviourApiException(
        'Informed consent is required before live camera behaviour analysis.',
      );
    }

    final uri = Uri.parse('$_baseUrl/api/ml/behaviour/analyze-frame');
    final request = http.MultipartRequest('POST', uri)
      ..headers.addAll(_authHeaders(role: userRole, token: token))
      ..fields['resident_id'] = residentId.toString()
      ..fields['session_id'] = sessionId
      ..fields['frame_timestamp'] = frameTimestampSec.toStringAsFixed(3)
      ..fields['finalize'] = finalize.toString()
      ..fields['consent_granted'] = 'true'
      ..files.add(
        http.MultipartFile.fromBytes(
          'file',
          jpegBytes,
          filename: 'live_frame.jpg',
        ),
      );

    final httpClient = client ?? http.Client();
    try {
      final streamed = await httpClient
          .send(request)
          .timeout(const Duration(seconds: 15));
      final body = await streamed.stream.bytesToString();
      final decoded = jsonDecode(body) as Map<String, dynamic>?;
      if (streamed.statusCode != 200 || decoded == null) {
        final detail = decoded?['detail']?.toString() ??
            'Frame analysis request failed (${streamed.statusCode}).';
        throw AiBehaviourApiException(detail, statusCode: streamed.statusCode);
      }
      final reportJson = decoded['report'] as Map<String, dynamic>?;
      if (reportJson == null) {
        throw const AiBehaviourApiException('Invalid response format from AI service.');
      }
      return AiBehaviourAnalysisReport.fromJson(reportJson);
    } catch (e) {
      if (e is AiBehaviourApiException) rethrow;
      throw AiBehaviourApiException(
        'Cannot reach AI behaviour analyzer at $_baseUrl: $e',
      );
    } finally {
      if (client == null) httpClient.close();
    }
  }

  /// Uploads a validated video clip to `/api/ml/behaviour/analyze-video`.
  static Future<AiBehaviourAnalysisReport> analyzeUploadedVideo({
    required int residentId,
    required String filename,
    required Uint8List videoBytes,
    required String userRole,
    required bool consentGranted,
    double sampleFps = 2.0,
    bool retainRawVideo = false,
    String? token,
    http.Client? client,
  }) async {
    if (!consentGranted) {
      throw const AiBehaviourApiException(
        'Informed consent is required before uploading and analyzing resident video.',
      );
    }
    final validationErr = validateVideoFile(
      filename: filename,
      byteLength: videoBytes.length,
    );
    if (validationErr != null) {
      throw AiBehaviourApiException(validationErr, statusCode: 400);
    }

    final uri = Uri.parse('$_baseUrl/api/ml/behaviour/analyze-video');
    final request = http.MultipartRequest('POST', uri)
      ..headers.addAll(_authHeaders(role: userRole, token: token))
      ..fields['resident_id'] = residentId.toString()
      ..fields['sample_fps'] = sampleFps.toStringAsFixed(1)
      ..fields['consent_granted'] = 'true'
      ..fields['retain_raw_video'] = retainRawVideo.toString()
      ..files.add(
        http.MultipartFile.fromBytes(
          'file',
          videoBytes,
          filename: filename,
        ),
      );

    final httpClient = client ?? http.Client();
    try {
      final streamed = await httpClient
          .send(request)
          .timeout(const Duration(seconds: 90));
      final body = await streamed.stream.bytesToString();
      final decoded = jsonDecode(body) as Map<String, dynamic>?;
      if (streamed.statusCode != 200 || decoded == null) {
        final detail = decoded?['detail']?.toString() ??
            'Video analysis failed (${streamed.statusCode}).';
        throw AiBehaviourApiException(detail, statusCode: streamed.statusCode);
      }
      final reportJson = decoded['report'] as Map<String, dynamic>?;
      if (reportJson == null) {
        throw const AiBehaviourApiException('Missing report in AI service response.');
      }
      return AiBehaviourAnalysisReport.fromJson(reportJson);
    } catch (e) {
      if (e is AiBehaviourApiException) rethrow;
      throw AiBehaviourApiException(
        'Cannot reach AI video analysis endpoint at $_baseUrl: $e',
      );
    } finally {
      if (client == null) httpClient.close();
    }
  }

  /// Fetches resident-specific Camera AI behaviour analysis history.
  static Future<AiBehaviourHistoryBundle> fetchResidentHistory({
    required int residentId,
    required String userRole,
    String? token,
    http.Client? client,
  }) async {
    final uri =
        Uri.parse('$_baseUrl/api/ml/behaviour/resident/$residentId/history');
    final httpClient = client ?? http.Client();
    try {
      final res = await httpClient
          .get(uri, headers: _authHeaders(role: userRole, token: token))
          .timeout(const Duration(seconds: 10));
      final decoded = jsonDecode(res.body) as Map<String, dynamic>?;
      if (res.statusCode != 200 || decoded == null) {
        throw AiBehaviourApiException(
          decoded?['detail']?.toString() ??
              'Failed to load resident behaviour history (${res.statusCode}).',
          statusCode: res.statusCode,
        );
      }
      final list = (decoded['analyses'] as List? ?? const [])
          .whereType<Map>()
          .map(
            (e) =>
                AiBehaviourAnalysisReport.fromJson(Map<String, dynamic>.from(e)),
          )
          .toList();
      return AiBehaviourHistoryBundle(
        residentId: (decoded['resident_id'] as num?)?.toInt() ?? residentId,
        baselineStatus: decoded['baseline_status']?.toString() ??
            'BASELINE_ESTABLISHING',
        baselineObservationsCount:
            (decoded['baseline_observations_count'] as num?)?.toInt() ?? 0,
        analyses: list,
      );
    } catch (e) {
      if (e is AiBehaviourApiException) rethrow;
      throw AiBehaviourApiException(
        'Cannot connect to AI history endpoint at $_baseUrl: $e',
      );
    } finally {
      if (client == null) httpClient.close();
    }
  }

  /// Deletes an analysis report explicitly when requested by an authorized Caregiver/Doctor.
  static Future<bool> deleteAnalysis({
    required String analysisId,
    required String userRole,
    String? token,
    http.Client? client,
  }) async {
    final uri = Uri.parse('$_baseUrl/api/ml/behaviour/analysis/$analysisId');
    final httpClient = client ?? http.Client();
    try {
      final res = await httpClient
          .delete(uri, headers: _authHeaders(role: userRole, token: token))
          .timeout(const Duration(seconds: 10));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    } finally {
      if (client == null) httpClient.close();
    }
  }

  /// Reads all 4 distinct Carevora data sources separately without merging them into one score.
  static Future<SeparatedResidentProvenanceView> loadSeparatedProvenance({
    required int residentId,
    required String userRole,
    String? token,
  }) async {
    AiBehaviourAnalysisReport? latestCamAi;
    try {
      final hist = await fetchResidentHistory(
        residentId: residentId,
        userRole: userRole,
        token: token,
      );
      if (hist.analyses.isNotEmpty) latestCamAi = hist.analyses.first;
    } catch (_) {}

    String? facialEmotion;
    double? facialScore;
    try {
      final emos = await EmotionalAssessmentService.fetchResidentAssessments(
        residentId: residentId,
        token: token,
      );
      if (emos.isNotEmpty) {
        final first = emos.first;
        facialEmotion = first['primaryEmotion']?.toString() ??
            first['status']?.toString();
        facialScore = (first['facialScore'] as num?)?.toDouble() ??
            (first['overallScore'] as num?)?.toDouble();
      }
    } catch (_) {}

    double? socialScore;
    String? socialDate;
    try {
      final residents = await SocialAuditService.fetchResidentAuditDirectory(
        token: token,
      );
      final match = residents.where((r) => r.residentId == residentId);
      if (match.isNotEmpty) {
        socialScore = match.first.latestSocialScore;
        socialDate = match.first.latestAuditDate?.toIso8601String();
      }
    } catch (_) {}

    final manualAll = await BehaviourPatternsService.loadObservations();
    final manualResident =
        manualAll.where((o) => o.residentId == residentId).toList();
    final changedCount =
        manualResident.where((o) => o.status.highlightsChange).length;

    return SeparatedResidentProvenanceView(
      latestCameraAi: latestCamAi,
      existingFacialEmotionLabel: facialEmotion,
      existingFacialScore: facialScore,
      existingSocialAuditScore: socialScore,
      existingSocialAuditDate: socialDate,
      manualObservationsCount: manualResident.length,
      manualChangedCount: changedCount,
    );
  }
}
