import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../../../core/theme/app_colors.dart';
import '../../../application/ai_behaviour_analysis_service.dart';
import '../../../domain/ai_behaviour_models.dart';
import 'ai_indicator_cards.dart';

class PickedVideoPayload {
  final String filename;
  final Uint8List bytes;

  const PickedVideoPayload({required this.filename, required this.bytes});
}

/// Uploaded Video Behaviour Analysis tab:
/// Validates MP4/MOV/WEBM file type & size -> Shows preview card -> Samples frames
/// on backend MediaPipe/OpenCV pipeline -> Displays full indicator report & cleans temp files.
class AiVideoUploadTab extends StatefulWidget {
  final int residentId;
  final String residentName;
  final String userRole;
  final String? authToken;
  final Future<PickedVideoPayload?> Function()? videoPickerOverride;
  final Future<AiBehaviourAnalysisReport> Function({
    required int residentId,
    required String filename,
    required Uint8List videoBytes,
    required String userRole,
    required bool consentGranted,
    double sampleFps,
    bool retainRawVideo,
    String? token,
  })? videoAnalyzer;
  final ValueChanged<AiBehaviourAnalysisReport>? onReportCompleted;
  final bool isSinhala;

  const AiVideoUploadTab({
    super.key,
    required this.residentId,
    required this.residentName,
    required this.userRole,
    this.authToken,
    this.videoPickerOverride,
    this.videoAnalyzer,
    this.onReportCompleted,
    required this.isSinhala,
  });

  @override
  State<AiVideoUploadTab> createState() => _AiVideoUploadTabState();
}

class _AiVideoUploadTabState extends State<AiVideoUploadTab> {
  final ImagePicker _picker = ImagePicker();
  bool _consentGranted = false;
  double _sampleFps = 2.0;
  bool _retainRawVideo = false;
  PickedVideoPayload? _selectedVideo;
  bool _isUploading = false;
  String? _errorMessage;
  AiBehaviourAnalysisReport? _completedReport;

  Future<void> _pickVideo() async {
    final si = widget.isSinhala;
    setState(() => _errorMessage = null);

    try {
      PickedVideoPayload? picked;
      if (widget.videoPickerOverride != null) {
        picked = await widget.videoPickerOverride!();
      } else {
        final XFile? file =
            await _picker.pickVideo(source: ImageSource.gallery);
        if (file != null) {
          final bytes = await file.readAsBytes();
          picked = PickedVideoPayload(filename: file.name, bytes: bytes);
        }
      }
      if (picked == null) return;

      final validationError = AiBehaviourAnalysisService.validateVideoFile(
        filename: picked.filename,
        byteLength: picked.bytes.length,
        isSinhala: si,
      );
      if (validationError != null) {
        setState(() {
          _selectedVideo = null;
          _errorMessage = validationError;
        });
        return;
      }

      setState(() {
        _selectedVideo = picked;
        _completedReport = null;
        _errorMessage = null;
      });
    } catch (e) {
      setState(() {
        _errorMessage = si
            ? 'වීඩියෝ ගොනුව කියවීමේදී දෝෂයක් ඇතිවිය: $e'
            : 'Unable to read video file: $e';
      });
    }
  }

  Future<void> _analyzeVideo() async {
    final si = widget.isSinhala;
    if (!_consentGranted) {
      setState(() {
        _errorMessage = si
            ? 'වීඩියෝ විශ්ලේෂණයට පෙර දැනුවත් අවසරය (Consent) ලබා දෙන්න.'
            : 'Please confirm informed consent before analyzing uploaded footage.';
      });
      return;
    }
    final payload = _selectedVideo;
    if (payload == null) return;

    setState(() {
      _isUploading = true;
      _errorMessage = null;
    });

    final analyzer = widget.videoAnalyzer ??
        ({
          required int residentId,
          required String filename,
          required Uint8List videoBytes,
          required String userRole,
          required bool consentGranted,
          double sampleFps = 2.0,
          bool retainRawVideo = false,
          String? token,
        }) =>
            AiBehaviourAnalysisService.analyzeUploadedVideo(
              residentId: residentId,
              filename: filename,
              videoBytes: videoBytes,
              userRole: userRole,
              consentGranted: consentGranted,
              sampleFps: sampleFps,
              retainRawVideo: retainRawVideo,
              token: token,
            );

    try {
      final report = await analyzer(
        residentId: widget.residentId,
        filename: payload.filename,
        videoBytes: payload.bytes,
        userRole: widget.userRole,
        consentGranted: _consentGranted,
        sampleFps: _sampleFps,
        retainRawVideo: _retainRawVideo,
        token: widget.authToken,
      );
      if (mounted) {
        setState(() {
          _isUploading = false;
          _completedReport = report;
        });
        widget.onReportCompleted?.call(report);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isUploading = false;
          _errorMessage = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final si = widget.isSinhala;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.border, width: 1.4),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Informed Consent Confirmation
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
                      onChanged: _isUploading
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
                              ? 'වීඩියෝ අවසරය: ${widget.residentName} ගේ වීඩියෝව විශ්ලේෂණය කිරීමට අවසර ඇත. සැකසීමෙන් පසු තාවකාලික වීඩියෝ ගොනුව ස්වයංක්‍රීයව මකා දැමේ.'
                              : 'Upload Consent: I confirm permission to process this clip for ${widget.residentName}. Temporary server video files are deleted immediately after landmark extraction unless retention is explicitly enabled.',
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

              // Upload Picker & Sampling Options
              Wrap(
                spacing: 12,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  ElevatedButton.icon(
                    onPressed: _isUploading ? null : _pickVideo,
                    icon: const Icon(LucideIcons.upload, size: 16),
                    label: Text(
                      si
                          ? 'MP4 / MOV වීඩියෝවක් තෝරන්න'
                          : 'Select Video File (MP4 / MOV / WEBM)',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.lavenderBg,
                      foregroundColor: AppColors.primaryDeep,
                      side: const BorderSide(color: AppColors.lilac),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      elevation: 0,
                    ),
                  ),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Text(
                        si ? 'Sampling අනුපාතය:' : 'Sample Rate:',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.navy,
                        ),
                      ),
                      DropdownButton<double>(
                        value: _sampleFps,
                        onChanged: _isUploading
                            ? null
                            : (v) {
                                if (v != null) setState(() => _sampleFps = v);
                              },
                        items: const [
                          DropdownMenuItem(value: 1.0, child: Text('1.0 FPS')),
                          DropdownMenuItem(value: 2.0, child: Text('2.0 FPS')),
                          DropdownMenuItem(value: 3.0, child: Text('3.0 FPS')),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),

              Material(
                type: MaterialType.transparency,
                child: SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  value: !_retainRawVideo,
                  onChanged: _isUploading
                      ? null
                      : (val) => setState(() => _retainRawVideo = !val),
                  title: Text(
                    si
                        ? 'විශ්ලේෂණයෙන් පසු තාවකාලික වීඩියෝ ගොනුව වහාම මකා දමන්න (Recommended)'
                        : 'Delete temporary raw video immediately after analysis (Privacy Safe)',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.navy,
                    ),
                  ),
                ),
              ),

              if (_selectedVideo != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceSecondary,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.primarySoft,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          LucideIcons.film,
                          size: 20,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _selectedVideo!.filename,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.navy,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              '${(_selectedVideo!.bytes.length / (1024 * 1024)).toStringAsFixed(2)} MB • Validated for ${widget.residentName}',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppColors.body,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton.icon(
                        onPressed: _isUploading ? null : _analyzeVideo,
                        icon: const Icon(LucideIcons.sparkles, size: 15),
                        label: Text(
                          _isUploading
                              ? (si ? 'සකසමින්...' : 'Analyzing...')
                              : (si ? 'විශ්ලේෂණය කරන්න' : 'Analyze Video'),
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 11,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              if (_isUploading) ...[
                const SizedBox(height: 12),
                const LinearProgressIndicator(color: AppColors.primary),
                const SizedBox(height: 6),
                Text(
                  si
                      ? 'වීඩියෝ රාමු ලබා ගෙන MediaPipe Pose & Hands විශ්ලේෂණය කරමින් පවතී...'
                      : 'Uploading & running temporal pose/hand extraction across sampled frames...',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primaryDeep,
                  ),
                ),
              ],

              if (_errorMessage != null) ...[
                const SizedBox(height: 12),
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
        if (_completedReport != null) ...[
          const SizedBox(height: 14),
          AiBehaviourReportView(report: _completedReport!, isSinhala: si),
        ],
      ],
    );
  }
}
