import 'dart:async';
import 'dart:convert';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/services/tts_service.dart';
import '../../../../core/theme/app_colors.dart';

class FaceCaptureResult {
  final Uint8List bytes;
  final String base64DataUrl;

  const FaceCaptureResult({
    required this.bytes,
    required this.base64DataUrl,
  });
}

enum FaceCaptureMode {
  enroll,
  login,
}

typedef FaceVerifyCallback = Future<({bool success, String? message, String? userName})> Function(
  String base64DataUrl, {
  String? livenessFrameBase64,
});

/// Reusable Web + Android front-camera dialog for both Face Registration (enroll)
/// and passwordless elder Face Login.
class FaceCaptureDialog extends StatefulWidget {
  final FaceCaptureMode mode;
  final FaceVerifyCallback? onVerifyFace;

  const FaceCaptureDialog({
    super.key,
    required this.mode,
    this.onVerifyFace,
  });

  static Future<FaceCaptureResult?> openForEnrollment(BuildContext context) {
    return showDialog<FaceCaptureResult>(
      context: context,
      barrierDismissible: true,
      builder: (_) => const FaceCaptureDialog(mode: FaceCaptureMode.enroll),
    );
  }

  static Future<bool?> openForLogin(
    BuildContext context, {
    required FaceVerifyCallback onVerifyFace,
  }) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (_) => FaceCaptureDialog(
        mode: FaceCaptureMode.login,
        onVerifyFace: onVerifyFace,
      ),
    );
  }

  @override
  State<FaceCaptureDialog> createState() => _FaceCaptureDialogState();
}

class _FaceCaptureDialogState extends State<FaceCaptureDialog> {
  static const int _maxAutoAttempts = 3;

  CameraController? _controller;
  Timer? _autoScanTimer;
  bool _isDisposed = false;
  bool _isInitializing = true;
  bool _isCapturing = false;
  bool _isVerifying = false;
  bool _isMatched = false;
  bool _autoScanActive = false;
  bool _voiceEnabled = true;
  int _autoAttempts = 0;
  String? _cameraError;
  String? _statusError;
  String? _liveStatusHint;
  Uint8List? _capturedBytes;
  String? _capturedBase64;
  final ImagePicker _imagePicker = ImagePicker();

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  Future<void> _initCamera() async {
    setState(() {
      _isInitializing = true;
      _cameraError = null;
    });

    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        if (mounted) {
          setState(() {
            _isInitializing = false;
            _cameraError =
                'No camera found on this device. You can still take or select a photo below.';
          });
        }
        return;
      }

      final selected = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );

      final controller = CameraController(
        selected,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: kIsWeb ? null : ImageFormatGroup.jpeg,
      );

      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }

      setState(() {
        _controller = controller;
        _isInitializing = false;
        _cameraError = null;
      });

      if (widget.mode == FaceCaptureMode.login) {
        _speakGuidance('Please look at the camera to sign in.');
        _startAutoScan(initialDelay: const Duration(milliseconds: 1200));
      } else {
        _speakGuidance('Look at the camera and tap capture to save your face.');
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isInitializing = false;
          _cameraError =
              'Could not open live camera. Please allow camera permission or use the photo button below.';
        });
      }
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _autoScanTimer?.cancel();
    _autoScanTimer = null;
    try {
      TtsService.instance.stop();
    } catch (_) {}
    _disposeController();
    super.dispose();
  }

  void _speakGuidance(String text) {
    if (!_voiceEnabled || _isDisposed) return;
    try {
      TtsService.instance.speak(text, isSinhala: false, rate: 0.48);
    } catch (_) {}
  }

  void _toggleVoice() {
    setState(() => _voiceEnabled = !_voiceEnabled);
    if (!_voiceEnabled) {
      try {
        TtsService.instance.stop();
      } catch (_) {}
    }
  }

  void _startAutoScan({required Duration initialDelay}) {
    _autoScanTimer?.cancel();
    if (_isDisposed || !mounted || widget.mode != FaceCaptureMode.login) return;
    setState(() {
      _autoScanActive = true;
      _autoAttempts = 0;
      _statusError = null;
      _liveStatusHint = 'Hold still — scanning automatically...';
    });
    _scheduleNextAutoAttempt(initialDelay);
  }

  void _scheduleNextAutoAttempt(Duration delay) {
    _autoScanTimer?.cancel();
    if (_isDisposed || !mounted || !_autoScanActive || _isMatched) return;
    _autoScanTimer = Timer(delay, () {
      if (_isDisposed || !mounted || !_autoScanActive || _isMatched) return;
      _captureFromCamera(isAuto: true);
    });
  }

  Future<void> _disposeController() async {
    final ctrl = _controller;
    _controller = null;
    if (ctrl != null) {
      try {
        await ctrl.dispose();
      } catch (_) {}
    }
  }

  Future<void> _captureFromCamera({bool isAuto = false}) async {
    final ctrl = _controller;
    if (ctrl == null ||
        !ctrl.value.isInitialized ||
        _isCapturing ||
        _isVerifying ||
        _isMatched) {
      return;
    }

    if (!isAuto) {
      _autoScanTimer?.cancel();
      _autoAttempts = 0;
    }

    setState(() {
      _isCapturing = true;
      if (!isAuto) _statusError = null;
      if (widget.mode == FaceCaptureMode.login) {
        _liveStatusHint = 'Scanning your face...';
      }
    });

    try {
      final XFile photo1 = await ctrl.takePicture().timeout(
            const Duration(seconds: 4),
          );
      final bytes1 = await photo1.readAsBytes();

      String? livenessBase64;
      if (widget.mode == FaceCaptureMode.login && !_isDisposed && mounted) {
        await Future.delayed(const Duration(milliseconds: 350));
        if (!_isDisposed && mounted && _controller != null && _controller!.value.isInitialized) {
          try {
            final XFile photo2 = await _controller!.takePicture().timeout(
                  const Duration(seconds: 3),
                );
            final bytes2 = await photo2.readAsBytes();
            livenessBase64 = 'data:image/jpeg;base64,${base64Encode(bytes2)}';
          } catch (_) {}
        }
      }

      await _handleCapturedBytes(
        bytes1,
        isAuto: isAuto,
        livenessFrameBase64: livenessBase64,
      );
    } catch (e) {
      if (!mounted || _isDisposed) return;
      if (isAuto && _autoScanActive && _autoAttempts < _maxAutoAttempts) {
        setState(() {
          _isCapturing = false;
        });
        _scheduleNextAutoAttempt(const Duration(seconds: 2));
      } else {
        setState(() {
          _isCapturing = false;
          _autoScanActive = false;
          _statusError = 'Failed to capture photo. Please try again.';
        });
      }
    }
  }

  Future<void> _pickFallbackPhoto(ImageSource source) async {
    if (_isCapturing || _isVerifying) return;
    setState(() {
      _statusError = null;
    });
    try {
      final XFile? photo = await _imagePicker.pickImage(
        source: source,
        preferredCameraDevice: CameraDevice.front,
        maxWidth: 640,
        maxHeight: 640,
        imageQuality: 85,
      );
      if (photo == null) return;
      final bytes = await photo.readAsBytes();
      await _handleCapturedBytes(bytes);
    } catch (e) {
      if (mounted) {
        setState(() {
          _statusError = 'Could not capture photo. Please try again.';
        });
      }
    }
  }

  Future<void> _handleCapturedBytes(
    Uint8List bytes, {
    bool isAuto = false,
    String? livenessFrameBase64,
  }) async {
    final b64 = 'data:image/jpeg;base64,${base64Encode(bytes)}';

    if (widget.mode == FaceCaptureMode.enroll) {
      if (!mounted || _isDisposed) return;
      setState(() {
        _capturedBytes = bytes;
        _capturedBase64 = b64;
        _isCapturing = false;
      });
      return;
    }

    // Login mode: verify against backend (with optional 2nd live frame for liveness check)
    if (!mounted || _isDisposed) return;
    setState(() {
      if (!isAuto) {
        _capturedBytes = bytes;
        _capturedBase64 = b64;
      }
      _isCapturing = false;
      _isVerifying = true;
      if (!isAuto) _statusError = null;
      _liveStatusHint = 'Verifying face & liveness...';
    });

    if (widget.onVerifyFace != null) {
      ({bool success, String? message, String? userName}) result;
      try {
        result = await widget.onVerifyFace!(
          b64,
          livenessFrameBase64: livenessFrameBase64,
        );
      } catch (_) {
        result = (
          success: false,
          message: 'Verification timed out. Please try again.',
          userName: null,
        );
      }
      if (!mounted || _isDisposed) return;
      if (result.success) {
        _autoScanTimer?.cancel();
        final firstName = (result.userName ?? '').trim().split(' ').first;
        final greeting = firstName.isNotEmpty
            ? 'Welcome back, $firstName!'
            : 'Welcome back!';
        _speakGuidance(greeting);
        setState(() {
          _isVerifying = false;
          _isMatched = true;
          _autoScanActive = false;
          _statusError = null;
          _liveStatusHint = '$greeting Signing you in...';
        });
        await Future.delayed(const Duration(milliseconds: 550));
        if (mounted && !_isDisposed) {
          Navigator.of(context).pop(true);
        }
      } else {
        if (isAuto) {
          _autoAttempts++;
          final isUnreachable = (result.message ?? '')
              .toLowerCase()
              .contains('could not reach');
          if (!isUnreachable && _autoAttempts < _maxAutoAttempts && _autoScanActive) {
            setState(() {
              _isVerifying = false;
              _liveStatusHint =
                  '${result.message ?? "Retrying..."} (${_autoAttempts + 1}/$_maxAutoAttempts)';
            });
            _scheduleNextAutoAttempt(const Duration(milliseconds: 1400));
            return;
          }
          setState(() {
            _isVerifying = false;
            _autoScanActive = false;
            _capturedBytes = null;
            _capturedBase64 = null;
            _liveStatusHint = null;
            _statusError = result.message ??
                'Face not recognized. Please look directly at the camera and tap Scan Now.';
          });
        } else {
          setState(() {
            _isVerifying = false;
            _autoScanActive = false;
            _capturedBytes = null;
            _capturedBase64 = null;
            _liveStatusHint = null;
            _statusError = result.message ??
                'Face not recognized. Please look directly at the camera and try again.';
          });
        }
      }
    } else {
      Navigator.of(context).pop(false);
    }
  }

  void _retake() {
    setState(() {
      _capturedBytes = null;
      _capturedBase64 = null;
      _statusError = null;
    });
  }

  void _confirmEnrollment() {
    if (_capturedBytes == null || _capturedBase64 == null) return;
    Navigator.of(context).pop(
      FaceCaptureResult(
        bytes: _capturedBytes!,
        base64DataUrl: _capturedBase64!,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isLogin = widget.mode == FaceCaptureMode.login;
    final screenHeight = MediaQuery.of(context).size.height;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 460,
          maxHeight: (screenHeight * 0.90).clamp(420.0, 680.0),
        ),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(26),
            border: Border.all(
              color: AppColors.lilac.withValues(alpha: 0.9),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF1E1B4B).withValues(alpha: 0.25),
                blurRadius: 32,
                offset: const Offset(0, 14),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(26),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Header
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(22, 18, 16, 16),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Color(0xFF312E81),
                          Color(0xFF6D28D9),
                          Color(0xFF0D9488),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(13),
                          ),
                          child: const Icon(
                            LucideIcons.scanFace,
                            color: Colors.white,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isLogin ? 'Sign in with Face' : 'Register Your Face',
                                style: const TextStyle(
                                  fontFamily: 'Plus Jakarta Sans',
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                isLogin
                                    ? 'Look directly at the camera to sign in easily'
                                    : 'Look straight ahead in good light to save Face Login',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.white.withValues(alpha: 0.9),
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: _voiceEnabled ? 'Mute voice guide' : 'Enable voice guide',
                          onPressed: _toggleVoice,
                          icon: Icon(
                            _voiceEnabled
                                ? LucideIcons.volume2
                                : LucideIcons.volumeX,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                        IconButton(
                          onPressed: _isVerifying
                              ? null
                              : () => Navigator.of(context).pop(),
                          icon: const Icon(
                            Icons.close_rounded,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),

                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Camera Viewport / Captured Preview
                        _buildPreviewArea(),
                        const SizedBox(height: 14),

                        // Friendly tip
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primarySoft.withValues(alpha: 0.65),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                isLogin
                                    ? LucideIcons.shieldCheck
                                    : Icons.wb_sunny_outlined,
                                size: 16,
                                color: AppColors.primary,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  isLogin
                                      ? 'Look live at the camera — auto-scanning with anti-spoofing liveness check.'
                                      : 'Look at the camera in good lighting — anywhere in the frame works.',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.primaryDeep,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        // Error Banner
                        if (_statusError != null) ...[
                          const SizedBox(height: 12),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.riskHighBg,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: AppColors.riskHigh.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.error_outline_rounded,
                                  size: 18,
                                  color: AppColors.riskHigh,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _statusError!,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.riskHigh,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],

                        const SizedBox(height: 16),

                        // Action Buttons
                        _buildActions(isLogin),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPreviewArea() {
    return AspectRatio(
      aspectRatio: 4 / 3,
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF0F172A),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: _isMatched || _capturedBytes != null
                ? AppColors.riskLow
                : (_isVerifying || _autoScanActive
                    ? const Color(0xFF0D9488)
                    : AppColors.primary.withValues(alpha: 0.45)),
            width: _isMatched ? 3 : 2,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (_capturedBytes != null)
                Image.memory(
                  _capturedBytes!,
                  fit: BoxFit.cover,
                )
              else if (_isInitializing)
                const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(color: Colors.white),
                      SizedBox(height: 12),
                      Text(
                        'Starting camera...',
                        style: TextStyle(color: Colors.white70, fontSize: 13),
                      ),
                    ],
                  ),
                )
              else if (_controller != null && _controller!.value.isInitialized)
                FittedBox(
                  fit: BoxFit.cover,
                  child: SizedBox(
                    width: kIsWeb
                        ? (_controller!.value.previewSize?.width ?? 640)
                        : (_controller!.value.previewSize?.height ?? 480),
                    height: kIsWeb
                        ? (_controller!.value.previewSize?.height ?? 480)
                        : (_controller!.value.previewSize?.width ?? 640),
                    child: CameraPreview(_controller!),
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          LucideIcons.cameraOff,
                          size: 38,
                          color: Colors.white70,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _cameraError ?? 'Camera unavailable.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              // Smooth non-blocking live auto-scan status pill at bottom of preview
              if (widget.mode == FaceCaptureMode.login &&
                  _liveStatusHint != null &&
                  _capturedBytes == null)
                Positioned(
                  left: 14,
                  right: 14,
                  bottom: 12,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: _isMatched
                            ? AppColors.riskLow.withValues(alpha: 0.92)
                            : Colors.black.withValues(alpha: 0.68),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_isMatched)
                            const Icon(
                              Icons.check_circle_rounded,
                              color: Colors.white,
                              size: 16,
                            )
                          else
                            const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Color(0xFF2DD4BF),
                              ),
                            ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              _liveStatusHint!,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

              // Full verifying overlay only for manual photo capture
              if (_isVerifying && _capturedBytes != null)
                Container(
                  color: Colors.black.withValues(alpha: 0.55),
                  child: const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(color: Colors.white),
                        SizedBox(height: 12),
                        Text(
                          'Recognizing your face...',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActions(bool isLogin) {
    // Enrollment confirmation view (after photo is captured)
    if (!isLogin && _capturedBytes != null) {
      return Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _retake,
              icon: const Icon(LucideIcons.refreshCw, size: 16),
              label: const Text('Retake'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: ElevatedButton.icon(
              onPressed: _confirmEnrollment,
              icon: const Icon(LucideIcons.check, size: 18, color: Colors.white),
              label: const Text(
                'Use This Face',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                minimumSize: const Size(0, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ],
      );
    }

    final hasLiveCamera =
        _controller != null && _controller!.value.isInitialized;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasLiveCamera)
          ElevatedButton.icon(
            onPressed: (_isCapturing || _isVerifying || _isMatched)
                ? null
                : () => _captureFromCamera(isAuto: false),
            icon: (_isCapturing || _isVerifying)
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: Colors.white,
                    ),
                  )
                : Icon(
                    _isMatched
                        ? Icons.check_circle_rounded
                        : (isLogin ? LucideIcons.scanFace : LucideIcons.camera),
                    size: 20,
                    color: Colors.white,
                  ),
            label: Text(
              isLogin
                  ? (_isMatched
                      ? 'Signed In!'
                      : (_isVerifying
                          ? 'Scanning Automatically...'
                          : (_autoScanActive
                              ? 'Scan Now (Auto-Scanning...)'
                              : 'Scan & Sign In')))
                  : 'Capture Face Photo',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: _isMatched ? AppColors.riskLow : AppColors.primary,
              minimumSize: const Size(double.infinity, 52),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          )
        else ...[
          ElevatedButton.icon(
            onPressed: (_isCapturing || _isVerifying)
                ? null
                : () => _pickFallbackPhoto(
                      kIsWeb ? ImageSource.gallery : ImageSource.camera,
                    ),
            icon: const Icon(LucideIcons.camera, size: 18, color: Colors.white),
            label: Text(
              kIsWeb ? 'Choose Face Photo' : 'Open Device Camera',
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              minimumSize: const Size(double.infinity, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
          if (_cameraError != null) ...[
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: _isInitializing ? null : _initCamera,
              icon: const Icon(LucideIcons.refreshCw, size: 15),
              label: const Text('Retry Live Camera'),
            ),
          ],
        ],
      ],
    );
  }
}
