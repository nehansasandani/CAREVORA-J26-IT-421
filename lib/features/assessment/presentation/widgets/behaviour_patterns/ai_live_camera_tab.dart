import 'dart:async';
import 'dart:typed_data';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../../../core/theme/app_colors.dart';
import '../../../application/ai_behaviour_analysis_service.dart';
import '../../../application/automatic_facial_capture_service.dart';
import '../../../domain/ai_behaviour_models.dart';
import 'ai_indicator_cards.dart';

/// Live Camera Behaviour Analysis tab:
/// Explicit consent -> Camera permission -> Periodic frame landmark inference -> Stop & Finalize.
class AiLiveCameraTab extends StatefulWidget {
  final int residentId;
  final String residentName;
  final String userRole;
  final String? authToken;
  final FacialCameraAdapter? cameraAdapter;
  final Future<AiBehaviourAnalysisReport> Function({
    required int residentId,
    required String sessionId,
    required Uint8List jpegBytes,
    required double frameTimestampSec,
    required String userRole,
    required bool consentGranted,
    bool finalize,
    String? token,
  })? frameAnalyzer;
  final ValueChanged<AiBehaviourAnalysisReport>? onReportCompleted;
  final bool isSinhala;

  const AiLiveCameraTab({
    super.key,
    required this.residentId,
    required this.residentName,
    required this.userRole,
    this.authToken,
    this.cameraAdapter,
    this.frameAnalyzer,
    this.onReportCompleted,
    required this.isSinhala,
  });

  @override
  State<AiLiveCameraTab> createState() => _AiLiveCameraTabState();
}

class _AiLiveCameraTabState extends State<AiLiveCameraTab> {
  late final FacialCameraAdapter _camera;
  bool _consentGranted = false;
  bool _isStarting = false;
  bool _isActive = false;
  bool _isProcessingFrame = false;
  double _intervalSec = 1.5;
  int _elapsedSec = 0;
  int _framesSent = 0;
  String _sessionId = '';
  String? _statusMessage;
  String? _errorMessage;
  AiBehaviourAnalysisReport? _liveReport;

  Timer? _frameTimer;
  Timer? _clockTimer;
  Uint8List? _lastCapturedBytes;

  @override
  void initState() {
    super.initState();
    _camera = widget.cameraAdapter ?? DefaultFacialCameraAdapter();
  }

  @override
  void dispose() {
    _frameTimer?.cancel();
    _clockTimer?.cancel();
    _camera.dispose();
    super.dispose();
  }

  Future<void> _startLiveAnalysis() async {
    final si = widget.isSinhala;
    if (!_consentGranted) {
      setState(() {
        _errorMessage = si
            ? 'කැමරා විශ්ලේෂණයට පෙර දැනුවත් අවසරය (Consent) ලබා දිය යුතුය.'
            : 'Explicit informed consent must be confirmed before starting live camera analysis.';
      });
      return;
    }

    setState(() {
      _isStarting = true;
      _errorMessage = null;
      _statusMessage = si
          ? 'කැමරා අවසරය පරීක්ෂා කරමින් පවතී...'
          : 'Requesting camera permission & initializing preview...';
    });

    final ok = await _camera.initialize();
    if (!mounted) return;
    if (!ok) {
      final rawErr = _camera.lastError ?? 'Camera unavailable or permission denied.';
      final denied = rawErr.toLowerCase().contains('denied') ||
          rawErr.toLowerCase().contains('permission');
      setState(() {
        _isStarting = false;
        _isActive = false;
        _statusMessage = null;
        _errorMessage = denied
            ? (si
                ? 'කැමරා අවසරය ප්‍රතික්ෂේප විය ($rawErr). කරුණාකර browser/device අවසරය ලබා දෙන්න.'
                : 'Camera permission denied ($rawErr). Please allow camera access in browser/system settings.')
            : (si
                ? 'කැමරාව ආරම්භ කළ නොහැකි විය: $rawErr'
                : 'Unable to open camera device: $rawErr');
      });
      return;
    }

    _sessionId = 'cam-${widget.residentId}-${DateTime.now().millisecondsSinceEpoch}';
    setState(() {
      _isStarting = false;
      _isActive = true;
      _elapsedSec = 0;
      _framesSent = 0;
      _liveReport = null;
      _lastCapturedBytes = null;
      _statusMessage = si
          ? 'සජීවී විශ්ලේෂණය ක්‍රියාත්මකයි (Raw රූප ගබඩා නොවේ)...'
          : 'Live posture & hand analysis active (raw frames discarded after landmark extraction)...';
    });

    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _isActive) {
        setState(() => _elapsedSec++);
      }
    });

    _captureAndSendFrame(finalize: false);
    _frameTimer = Timer.periodic(
      Duration(milliseconds: (_intervalSec * 1000).round()),
      (_) => _captureAndSendFrame(finalize: false),
    );
  }

  Future<void> _captureAndSendFrame({required bool finalize}) async {
    if (!_isActive || _isProcessingFrame) return;
    _isProcessingFrame = true;
    try {
      final bytes = await _camera.captureFrame();
      if (bytes == null || bytes.isEmpty) {
        if (finalize && _lastCapturedBytes != null) {
          await _dispatchToAi(_lastCapturedBytes!, finalize: true);
        }
        return;
      }
      _lastCapturedBytes = bytes;
      await _dispatchToAi(bytes, finalize: finalize);
    } finally {
      _isProcessingFrame = false;
    }
  }

  Future<void> _dispatchToAi(Uint8List bytes, {required bool finalize}) async {
    final analyzer = widget.frameAnalyzer ??
        ({
          required int residentId,
          required String sessionId,
          required Uint8List jpegBytes,
          required double frameTimestampSec,
          required String userRole,
          required bool consentGranted,
          bool finalize = false,
          String? token,
        }) =>
            AiBehaviourAnalysisService.analyzeLiveFrame(
              residentId: residentId,
              sessionId: sessionId,
              jpegBytes: jpegBytes,
              frameTimestampSec: frameTimestampSec,
              userRole: userRole,
              consentGranted: consentGranted,
              finalize: finalize,
              token: token,
            );

    try {
      final rep = await analyzer(
        residentId: widget.residentId,
        sessionId: _sessionId,
        jpegBytes: bytes,
        frameTimestampSec: _elapsedSec.toDouble(),
        userRole: widget.userRole,
        consentGranted: _consentGranted,
        finalize: finalize,
        token: widget.authToken,
      );
      if (mounted) {
        setState(() {
          _framesSent++;
          _liveReport = rep;
          _errorMessage = null;
        });
        if (finalize) {
          widget.onReportCompleted?.call(rep);
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
        });
      }
    }
  }

  Future<void> _stopLiveAnalysis() async {
    _frameTimer?.cancel();
    _clockTimer?.cancel();
    if (_lastCapturedBytes != null && _sessionId.isNotEmpty && _consentGranted) {
      await _dispatchToAi(_lastCapturedBytes!, finalize: true);
    }
    await _camera.dispose();
    if (mounted) {
      setState(() {
        _isActive = false;
        _isStarting = false;
        _statusMessage = widget.isSinhala
            ? 'සජීවී සැසිය අවසන් කළා (Raw වීඩියෝ ගබඩා නොවේ).'
            : 'Live analysis stopped and session finalized (no raw video stored).';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final si = widget.isSinhala;
    final controller = _camera.controller;
    final hasPreview =
        _isActive && controller != null && controller.value.isInitialized;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Consent & Live Settings Card
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: _isActive
                  ? AppColors.primary.withValues(alpha: 0.45)
                  : AppColors.border,
              width: 1.5,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Informed Consent Notice
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _consentGranted
                      ? const Color(0xFFECFDF5)
                      : AppColors.lavenderBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _consentGranted
                        ? const Color(0xFFA7F3D0)
                        : AppColors.lilac,
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Checkbox(
                      value: _consentGranted,
                      activeColor: const Color(0xFF059669),
                      onChanged: _isActive
                          ? null
                          : (val) =>
                              setState(() => _consentGranted = val ?? false),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          si
                              ? 'දැනුවත් අවසරය (Informed Consent): ${widget.residentName} සඳහා සජීවී කැමරා ඉරියව් සහ චලන විශ්ලේෂණය කිරීමට අවසර ඇති බව තහවුරු කරමි. Raw කැමරා වීඩියෝ දිගටම ගබඩා නොකරන අතර රෝග විනිශ්චයක් නොවේ.'
                              : 'Informed Consent: I confirm authorized caregiver/resident consent for live camera posture & gesture observation of ${widget.residentName}. Raw footage is discarded immediately after landmark extraction and signals are non-diagnostic.',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.navy,
                            height: 1.38,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Controls Bar
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 10,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      const Icon(LucideIcons.slidersHorizontal,
                          size: 15, color: AppColors.primary),
                      Text(
                        si ? 'රාමු වේගය:' : 'Frame Rate:',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.navy,
                        ),
                      ),
                      DropdownButton<double>(
                        value: _intervalSec,
                        onChanged: _isActive
                            ? null
                            : (v) {
                                if (v != null) setState(() => _intervalSec = v);
                              },
                        items: const [
                          DropdownMenuItem(value: 1.0, child: Text('1 frame / 1.0s')),
                          DropdownMenuItem(value: 1.5, child: Text('1 frame / 1.5s')),
                          DropdownMenuItem(value: 2.5, child: Text('1 frame / 2.5s')),
                        ],
                      ),
                    ],
                  ),
                  ElevatedButton.icon(
                    onPressed: _isStarting
                        ? null
                        : (_isActive ? _stopLiveAnalysis : _startLiveAnalysis),
                    icon: Icon(
                      _isActive ? LucideIcons.square : LucideIcons.video,
                      size: 16,
                    ),
                    label: Text(
                      _isActive
                          ? (si
                              ? 'විශ්ලේෂණය නවතා අවසන් කරන්න'
                              : 'Stop & Finalize Analysis')
                          : (si
                              ? 'කැමරා අවසරය ගෙන විශ්ලේෂණය අරඹන්න'
                              : 'Start Live Camera Analysis'),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _isActive
                          ? const Color(0xFFDC2626)
                          : AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Camera Preview Container + Live Landmark Skeleton Overlay
              ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: Container(
                  height: 310,
                  width: double.infinity,
                  color: const Color(0xFF0F172A),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (hasPreview)
                        CameraPreview(controller)
                      else
                        Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _isActive
                                    ? LucideIcons.activity
                                    : LucideIcons.videoOff,
                                size: 38,
                                color: Colors.white54,
                              ),
                              const SizedBox(height: 10),
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 20),
                                child: Text(
                                  _isActive
                                      ? (si
                                          ? 'සජීවී රූප රාමු ලබා ගනිමින් පවතී...'
                                          : 'Live adapter active—extracting landmarks...')
                                      : (si
                                          ? 'අවසරය තහවුරු කර "Start Live Camera Analysis" ඔබන්න'
                                          : 'Confirm consent above and press Start to open camera preview'),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (_liveReport?.latestLandmarks != null)
                        CustomPaint(
                          painter: AiLandmarkSkeletonPainter(
                            _liveReport!.latestLandmarks!,
                          ),
                        ),
                      Positioned(
                        top: 10,
                        left: 10,
                        right: 10,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: _isActive
                                    ? const Color(0xFFDC2626).withValues(alpha: 0.88)
                                    : Colors.black.withValues(alpha: 0.65),
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Text(
                                _isActive
                                    ? 'LIVE ${_elapsedSec}s • Frames: $_framesSent'
                                    : (si ? 'කැමරාව සූදානම්' : 'Camera Standby'),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            if (_liveReport?.latestLandmarks != null)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.68),
                                  borderRadius: BorderRadius.circular(99),
                                ),
                                child: Text(
                                  'Pose: ${_liveReport!.latestLandmarks!.poseLandmarkCount} pts • '
                                  'Hands: ${(_liveReport!.latestLandmarks!.leftHandDetected ? 1 : 0) + (_liveReport!.latestLandmarks!.rightHandDetected ? 1 : 0)}',
                                  style: const TextStyle(
                                    color: Color(0xFF5EEAD4),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              if (_statusMessage != null) ...[
                const SizedBox(height: 10),
                Text(
                  _statusMessage!,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primaryDeep,
                  ),
                ),
              ],
              if (_errorMessage != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFFCA5A5)),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        LucideIcons.alertCircle,
                        size: 16,
                        color: Color(0xFFDC2626),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF991B1B),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        if (_liveReport != null) ...[
          const SizedBox(height: 14),
          AiBehaviourReportView(report: _liveReport!, isSinhala: si),
        ],
      ],
    );
  }
}
