import 'dart:convert';
import 'dart:typed_data';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:carevora/features/assessment/application/ai_behaviour_analysis_service.dart';
import 'package:carevora/features/assessment/application/automatic_facial_capture_service.dart';
import 'package:carevora/features/assessment/domain/ai_behaviour_models.dart';
import 'package:carevora/features/assessment/presentation/ai_behaviour_analysis_page.dart';
import 'package:carevora/features/assessment/presentation/widgets/behaviour_patterns/ai_video_upload_tab.dart';
import 'package:carevora/shared/widgets/desktop_sidebar.dart';

class _FakeCameraAdapter implements FacialCameraAdapter {
  final bool shouldFailInit;
  final Uint8List? frameBytes;
  bool _initialized = false;
  bool disposed = false;
  String? _lastError;

  _FakeCameraAdapter({
    this.shouldFailInit = false,
    Uint8List? frameBytes,
  }) : frameBytes = frameBytes ?? Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]);

  @override
  bool get isInitialized => _initialized;

  @override
  String? get lastError => _lastError;

  @override
  CameraController? get controller => null;

  @override
  Future<bool> initialize() async {
    if (shouldFailInit) {
      _initialized = false;
      _lastError = 'Camera permission denied by user.';
      return false;
    }
    _initialized = true;
    _lastError = null;
    return true;
  }

  @override
  Future<Uint8List?> captureFrame() async {
    if (!_initialized) return null;
    return frameBytes;
  }

  @override
  Future<void> dispose() async {
    _initialized = false;
    disposed = true;
  }
}

AiBehaviourAnalysisReport _buildSampleReport({
  required String sourceType,
  String baselineStatus = 'BASELINE_ESTABLISHING',
}) {
  return AiBehaviourAnalysisReport(
    analysisId: 'test_${sourceType}_1',
    residentId: 1,
    sourceType: sourceType,
    status: 'completed',
    timestamp: '2026-12-05T11:30:00Z',
    baselineStatus: baselineStatus,
    baselineObservationsCount: 1,
    methodologyDisclosure:
        'Computed using MediaPipe Pose & Hands landmark extraction plus deterministic geometric/temporal rules (no custom deep learning classifier trained).',
    nonDiagnosticNotice:
        'Camera AI indicators are observational movement signals only and do not diagnose medical conditions.',
    qualityContext: const AiQualityContext(
      framesProcessed: 6,
      framesWithPose: 6,
      framesWithHands: 4,
      samplingFps: 2.0,
      recordingDurationSec: 5.0,
      cameraAngleNote: 'Frontal/near-frontal upper-body framing (shoulder span 0.24).',
      qualityAdequate: true,
      qualityNote: 'Adequate tracking (6/6 pose frames, avg visibility 0.91).',
      rawMediaRetained: false,
    ),
    latestLandmarks: const AiLandmarkOverlay(
      poseDetected: true,
      poseLandmarkCount: 11,
      leftHandDetected: true,
      rightHandDetected: false,
      poseVisibilityAvg: 0.91,
      normalizedPosePoints: [
        [0, 0.50, 0.30, 0.95],
        [11, 0.40, 0.45, 0.92],
        [12, 0.60, 0.45, 0.92],
        [23, 0.43, 0.72, 0.89],
        [24, 0.57, 0.72, 0.89],
      ],
      normalizedLeftHandPoints: [
        [0.35, 0.62, 0.0],
      ],
    ),
    indicators: const [
      AiBehaviourIndicator(
        indicatorId: 'posture_head_down',
        indicatorName: 'Head-down posture',
        category: 'body_posture',
        measuredMetric: 0.29,
        metricUnit: 'norm_drop_ratio',
        baselineValue: null,
        observationDuration: 5.0,
        detectionConfidence: 0.88,
        status: 'changed',
        baselineState: 'BASELINE_ESTABLISHING',
        timestamp: '2026-12-05T11:30:00Z',
        dataSource: 'Camera AI - MediaPipe Pose & Hands',
        explanation: 'Forward/downward head tilt observed during sample.',
        limitations: 'Observational geometric signal only.',
      ),
      AiBehaviourIndicator(
        indicatorId: 'movement_reduced_body',
        indicatorName: 'Reduced body movement',
        category: 'body_movement',
        measuredMetric: 0.014,
        metricUnit: 'norm_units_per_sec',
        baselineValue: null,
        observationDuration: 5.0,
        detectionConfidence: 0.86,
        status: 'baseline_establishing',
        baselineState: 'BASELINE_ESTABLISHING',
        timestamp: '2026-12-05T11:30:00Z',
        dataSource: 'Camera AI - MediaPipe Pose & Hands',
        explanation: 'Establishing personal movement baseline (1/3 sessions).',
        limitations: 'Observational geometric signal only.',
      ),
      AiBehaviourIndicator(
        indicatorId: 'hand_repetitive_movements',
        indicatorName: 'Repetitive hand movements',
        category: 'hand_gestures',
        measuredMetric: 1.0,
        metricUnit: 'osc_cycles',
        baselineValue: null,
        observationDuration: 5.0,
        detectionConfidence: 0.82,
        status: 'normal',
        baselineState: 'BASELINE_ESTABLISHING',
        timestamp: '2026-12-05T11:30:00Z',
        dataSource: 'Camera AI - MediaPipe Pose & Hands',
        explanation: 'Measured 1 directional hand oscillation cycle.',
        limitations: 'Observational geometric signal only.',
      ),
    ],
    dataProvenance: const {
      'camera_ai': 'MediaPipe Pose + Hands geometric & temporal metrics',
    },
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({
      'carevora_app_language': 'en',
    });
  });

  group('1. Service Validation & HTTP API Client', () {
    test('validateVideoFile enforces extensions, empty check, and 80 MB cap in EN & SI', () {
      expect(
        AiBehaviourAnalysisService.validateVideoFile(
          filename: 'resident_walk.mp4',
          byteLength: 1024 * 500,
        ),
        isNull,
      );
      expect(
        AiBehaviourAnalysisService.validateVideoFile(
          filename: 'CLIP.MOV',
          byteLength: 2048,
        ),
        isNull,
      );
      expect(
        AiBehaviourAnalysisService.validateVideoFile(
          filename: 'notes.pdf',
          byteLength: 1024,
        ),
        contains('Unsupported video format'),
      );
      expect(
        AiBehaviourAnalysisService.validateVideoFile(
          filename: 'notes.avi',
          byteLength: 1024,
          isSinhala: true,
        ),
        contains('MP4'),
      );
      expect(
        AiBehaviourAnalysisService.validateVideoFile(
          filename: 'empty.mp4',
          byteLength: 0,
        ),
        contains('empty'),
      );
      expect(
        AiBehaviourAnalysisService.validateVideoFile(
          filename: 'large.mp4',
          byteLength: AiBehaviourAnalysisService.maxVideoBytes + 1,
        ),
        contains('80 MB'),
      );
    });

    test('MockClient verifies role headers, consent guard, and history/delete endpoints', () async {
      final sampleJson = {
        'analysis_id': 'beh_vid_abc123',
        'resident_id': 7,
        'source_type': 'uploaded_video',
        'status': 'completed',
        'timestamp': '2026-12-05T11:00:00Z',
        'baseline_status': 'BASELINE_ESTABLISHING',
        'baseline_observations_count': 1,
        'methodology_disclosure': 'MediaPipe Pose & Hands geometric rules',
        'non_diagnostic_notice': 'Observational only',
        'quality_context': {
          'frames_processed': 4,
          'frames_with_pose': 4,
          'frames_with_hands': 2,
          'sampling_fps': 2.0,
          'recording_duration_sec': 2.0,
          'camera_angle_note': 'Frontal',
          'quality_adequate': true,
          'quality_note': 'Adequate',
          'raw_media_retained': false,
        },
        'indicators': [],
        'data_provenance': {},
      };

      String? capturedRole;
      final client = MockClient((request) async {
        capturedRole = request.headers['X-User-Role'];
        if (request.url.path.endsWith('/analyze-video')) {
          return http.Response(
            jsonEncode({'success': true, 'report': sampleJson}),
            200,
          );
        }
        if (request.url.path.endsWith('/resident/7/history')) {
          return http.Response(
            jsonEncode({
              'success': true,
              'resident_id': 7,
              'baseline_status': 'BASELINE_ESTABLISHING',
              'baseline_observations_count': 1,
              'analyses': [sampleJson],
            }),
            200,
          );
        }
        if (request.method == 'DELETE') {
          return http.Response(jsonEncode({'success': true, 'deleted': true}), 200);
        }
        return http.Response(jsonEncode({'detail': 'Not found'}), 404);
      });

      // Missing consent throws locally without sending
      expect(
        () => AiBehaviourAnalysisService.analyzeUploadedVideo(
          residentId: 7,
          filename: 'clip.mp4',
          videoBytes: Uint8List.fromList([1, 2, 3]),
          userRole: 'caregiver',
          consentGranted: false,
          client: client,
        ),
        throwsA(isA<AiBehaviourApiException>()),
      );

      final report = await AiBehaviourAnalysisService.analyzeUploadedVideo(
        residentId: 7,
        filename: 'clip.mp4',
        videoBytes: Uint8List.fromList([1, 2, 3, 4]),
        userRole: 'doctor',
        consentGranted: true,
        client: client,
      );
      expect(capturedRole, 'doctor');
      expect(report.analysisId, 'beh_vid_abc123');
      expect(report.qualityContext.rawMediaRetained, isFalse);

      final hist = await AiBehaviourAnalysisService.fetchResidentHistory(
        residentId: 7,
        userRole: 'caregiver',
        client: client,
      );
      expect(hist.analyses.length, 1);

      final deleted = await AiBehaviourAnalysisService.deleteAnalysis(
        analysisId: 'beh_vid_abc123',
        userRole: 'caregiver',
        client: client,
      );
      expect(deleted, isTrue);
    });
  });

  group('2. Role-Based Sidebar & Access Guard', () {
    testWidgets('Sidebar shows AI Behaviour Analysis to Caregiver/Doctor and hides from Elder',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      for (final role in ['caregiver', 'doctor']) {
        SharedPreferences.setMockInitialValues({
          'carevora_app_language': 'en',
          'carevora_auth': true,
          'carevora_role': role,
        });
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            child: const MaterialApp(
              home: Scaffold(
                body: DesktopSidebar(currentRoute: '/dashboard/ai-behaviour-analysis'),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.text('AI Behaviour Analysis'), findsOneWidget);
      }

      SharedPreferences.setMockInitialValues({
        'carevora_app_language': 'en',
        'carevora_auth': true,
        'carevora_role': 'elder',
      });
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          child: const MaterialApp(
            home: Scaffold(
              body: DesktopSidebar(currentRoute: '/dashboard/elder-home'),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('AI Behaviour Analysis'), findsNothing);
    });

    testWidgets('Elder and Admin accounts see Caregiver & Doctor Access Only block on AiBehaviourAnalysisPage',
        (WidgetTester tester) async {
      for (final role in ['elder', 'admin']) {
        SharedPreferences.setMockInitialValues({
          'carevora_app_language': 'en',
          'carevora_auth': true,
          'carevora_role': role,
        });
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            child: const MaterialApp(
              home: Scaffold(body: AiBehaviourAnalysisPage()),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.text('Caregiver & Doctor Access Only'), findsOneWidget);
        expect(find.text('Live Camera'), findsNothing);
      }
    });
  });

  group('3. Live Camera, Video Upload, Provenance & Responsive UI', () {
    testWidgets('Live Camera checks consent, surfaces permission error, then streams and finalizes cleanly',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({
        'carevora_app_language': 'en',
        'carevora_auth': true,
        'carevora_role': 'caregiver',
      });
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      // Case A: Camera permission denied
      final deniedAdapter = _FakeCameraAdapter(shouldFailInit: true);
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          child: MaterialApp(
            home: Scaffold(
              body: AiBehaviourAnalysisPage(
                cameraAdapterOverride: deniedAdapter,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify separated 4-source provenance labels are visible
      expect(find.text('1. Camera AI (Posture & Movement)'), findsOneWidget);
      expect(find.text('2. Existing Facial Emotion AI'), findsOneWidget);
      expect(find.text('3. Existing Social Audit'), findsOneWidget);
      expect(find.text('4. Caregiver / Doctor Manual Logs'), findsOneWidget);

      // Trying to start without consent shows error
      final startBtn = find.text('Start Live Camera Analysis');
      await tester.ensureVisible(startBtn);
      await tester.tap(startBtn);
      await tester.pump();
      expect(find.textContaining('consent'), findsWidgets);

      // Check consent & tap Start with denied camera
      final consentBox = find.byType(Checkbox).first;
      await tester.ensureVisible(consentBox);
      await tester.tap(consentBox);
      await tester.pump();
      await tester.tap(startBtn);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.textContaining('Camera permission denied'), findsOneWidget);

      // Case B: Working camera adapter streaming + finalize
      bool finalizedCalled = false;
      final liveAdapter = _FakeCameraAdapter(shouldFailInit: false);
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          child: MaterialApp(
            home: Scaffold(
              body: AiBehaviourAnalysisPage(
                cameraAdapterOverride: liveAdapter,
                liveFrameAnalyzerOverride: ({
                  required int residentId,
                  required String sessionId,
                  required Uint8List jpegBytes,
                  required double frameTimestampSec,
                  required String userRole,
                  required bool consentGranted,
                  bool finalize = false,
                  String? token,
                }) async {
                  if (finalize) finalizedCalled = true;
                  return _buildSampleReport(sourceType: 'live_camera');
                },
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      final consentBox2 = find.byType(Checkbox).first;
      await tester.ensureVisible(consentBox2);
      await tester.tap(consentBox2);
      await tester.pump();

      final startBtn2 = find.text('Start Live Camera Analysis');
      await tester.ensureVisible(startBtn2);
      await tester.tap(startBtn2);
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Stop & Finalize Analysis'), findsOneWidget);
      expect(find.text('Head-down posture'), findsOneWidget);
      expect(find.text('BASELINE_ESTABLISHING'), findsWidgets);

      final stopBtn = find.text('Stop & Finalize Analysis');
      await tester.ensureVisible(stopBtn);
      await tester.tap(stopBtn);
      await tester.pump(const Duration(milliseconds: 200));
      expect(finalizedCalled, isTrue);
      expect(liveAdapter.disposed, isTrue);
    });

    testWidgets('Video Upload validates bad file, analyzes valid MP4, and supports Mobile Sinhala layout without overflow',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({
        'carevora_app_language': 'en',
        'carevora_auth': true,
        'carevora_role': 'doctor',
      });
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      PickedVideoPayload? nextPick = PickedVideoPayload(
        filename: 'unsupported.avi',
        bytes: Uint8List.fromList([1, 2, 3]),
      );

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          child: MaterialApp(
            home: Scaffold(
              body: AiBehaviourAnalysisPage(
                videoPickerOverride: () async => nextPick,
                videoAnalyzerOverride: ({
                  required int residentId,
                  required String filename,
                  required Uint8List videoBytes,
                  required String userRole,
                  required bool consentGranted,
                  double sampleFps = 2.0,
                  bool retainRawVideo = false,
                  String? token,
                }) async {
                  return _buildSampleReport(sourceType: 'uploaded_video');
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to Upload Video tab
      final uploadTab = find.text('Upload Video');
      await tester.ensureVisible(uploadTab);
      await tester.tap(uploadTab);
      await tester.pump(const Duration(milliseconds: 200));

      // 1. Pick unsupported AVI -> validation message appears
      final pickBtn = find.text('Select Video File (MP4 / MOV / WEBM)');
      await tester.ensureVisible(pickBtn);
      await tester.tap(pickBtn);
      await tester.pump();
      expect(find.textContaining('Unsupported video format'), findsOneWidget);

      // 2. Pick valid MP4, grant consent, analyze
      nextPick = PickedVideoPayload(
        filename: 'hallway_observation.mp4',
        bytes: Uint8List(4096),
      );
      await tester.tap(pickBtn);
      await tester.pump();
      expect(find.text('hallway_observation.mp4'), findsOneWidget);

      final consentBox = find.byType(Checkbox).first;
      await tester.ensureVisible(consentBox);
      await tester.tap(consentBox);
      await tester.pump();

      final analyzeBtn = find.text('Analyze Video');
      await tester.ensureVisible(analyzeBtn);
      await tester.tap(analyzeBtn);
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Head-down posture'), findsOneWidget);
      expect(find.text('Repetitive hand movements'), findsOneWidget);

      // 3. Mobile Sinhala 390x844 layout check (zero RenderFlex overflow)
      tester.view.physicalSize = const Size(390, 844);
      SharedPreferences.setMockInitialValues({
        'carevora_app_language': 'si',
        'carevora_auth': true,
        'carevora_role': 'caregiver',
      });
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          child: const MaterialApp(
            home: Scaffold(body: AiBehaviourAnalysisPage()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
