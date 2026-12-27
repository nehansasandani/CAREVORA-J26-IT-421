import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/config/app_config.dart';
import '../../../core/localization/app_language.dart';
import '../../../core/localization/sinhala_name_transliterator.dart';
import '../../../core/services/app_settings_controller.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/carevora_avatar.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/presentation/widgets/face_capture_dialog.dart';
import 'widgets/settings/settings_premium_widgets.dart';

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  // Real resident details fetched from backend (nullable for Hot-Reload safety)
  String? _realRoomNumber;
  int? _realAge;
  String? _realFacilityName;
  String? _realAvatarUrl;
  bool _profileLoaded = false;
  bool _isUpdatingFace = false;
  bool? _isUpdatingAvatar;
  bool? _avatarUpdatedLocally;
  final ImagePicker _avatarPicker = ImagePicker();

  @override
  void initState() {
    super.initState();
    _fetchRealResidentProfile();
  }

  Future<void> _fetchRealResidentProfile() async {
    final auth = ref.read(authProvider).state;
    if (!auth.isElder || auth.token == null || auth.token!.isEmpty) {
      if (mounted) setState(() => _profileLoaded = true);
      return;
    }

    try {
      final res = await http
          .get(
            Uri.parse('${AppConfig.backendBaseUrl}/api/residents'),
            headers: {'Authorization': 'Bearer ${auth.token}'},
          )
          .timeout(const Duration(seconds: 4));

      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        final list = decoded['data'] as List?;
        if (list != null) {
          final myName = (auth.userName ?? '').trim().toLowerCase();
          final myFirst = myName.split(' ').first;
          Map<String, dynamic>? match;
          for (final item in list) {
            if (item is! Map<String, dynamic>) continue;
            final rId = (item['id'] as num?)?.toInt();
            final rName = (item['name']?.toString() ?? '').trim().toLowerCase();
            if ((auth.residentId != null && rId == auth.residentId) ||
                (myName.isNotEmpty && rName == myName) ||
                (myFirst.isNotEmpty && rName.startsWith(myFirst))) {
              match = item;
              break;
            }
          }
          if (match != null && mounted) {
            setState(() {
              _realRoomNumber = match!['roomNumber']?.toString().trim();
              _realAge = (match['age'] as num?)?.toInt();
              _realFacilityName = match['elderHomeName']?.toString().trim();
              final av = match['avatarUrl']?.toString().trim();
              if (av != null && av.isNotEmpty) _realAvatarUrl = av;
              _profileLoaded = true;
            });
            return;
          }
        }
      }
    } catch (_) {}

    if (mounted) setState(() => _profileLoaded = true);
  }

  void _showSavedToast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(
              Icons.check_circle_rounded,
              color: Colors.white,
              size: 19,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13.5,
                ),
              ),
            ),
          ],
        ),
        backgroundColor: const Color(0xFF0D9488),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
        margin: const EdgeInsets.all(18),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _showErrorToast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(
              Icons.error_outline_rounded,
              color: Colors.white,
              size: 19,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13.5,
                ),
              ),
            ),
          ],
        ),
        backgroundColor: const Color(0xFFDC2626),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
        margin: const EdgeInsets.all(18),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<void> _handleUpdateFaceLogin(bool isSi) async {
    if (_isUpdatingFace) return;
    final capture = await FaceCaptureDialog.openForEnrollment(context);
    if (capture == null || !mounted) return;

    setState(() => _isUpdatingFace = true);
    final res = await ref.read(authProvider).enrollFace(capture.base64DataUrl);
    if (!mounted) return;
    setState(() => _isUpdatingFace = false);

    if (res.success) {
      _showSavedToast(
        isSi
            ? 'මුහුණ හඳුනාගැනීමේ පිවිසුම සාර්ථකව සුරකින ලදී!'
            : 'Face Login profile saved successfully!',
      );
    } else {
      _showErrorToast(
        res.message ??
            (isSi
                ? 'මුහුණ සුරැකීමට නොහැකි විය. කරුණාකර නැවත උත්සාහ කරන්න.'
                : 'Could not save Face Login profile. Please try again.'),
      );
    }
  }

  Future<void> _handleUpdateProfilePhoto(bool isSi, bool hasCurrentPhoto) async {
    if (_isUpdatingAvatar == true) return;

    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: const Color(0xFFE5E0F3)),
              boxShadow: [
                BoxShadow(
                  color: AppColors.navy.withValues(alpha: 0.14),
                  blurRadius: 28,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(21),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.fromLTRB(20, 18, 14, 16),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [Color(0xFFF6F2FF), Color(0xFFFAF9FF)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: AppColors.lavenderBg,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFE4DCF9)),
                          ),
                          child: const Icon(
                            LucideIcons.camera,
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
                                isSi
                                    ? 'පැතිකඩ ඡායාරූපය වෙනස් කරන්න'
                                    : 'Update Profile Picture',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.navy,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                isSi
                                    ? 'උපාංගයෙන් තෝරන්න හෝ කැමරාවෙන් ගන්න'
                                    : 'Choose from device or capture a new photo',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.body,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(ctx).pop(),
                          icon: const Icon(
                            LucideIcons.x,
                            size: 18,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1, color: Color(0xFFEAE2FA)),
                  Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildPhotoOptionTile(
                          icon: LucideIcons.image,
                          title: isSi
                              ? 'උපාංගයෙන් ඡායාරූපයක් තෝරන්න'
                              : 'Upload Photo from Device',
                          subtitle: isSi
                              ? 'JPG / PNG ඡායාරූපයක් තෝරන්න'
                              : 'Pick an image from your gallery or files',
                          onTap: () => Navigator.of(ctx).pop('gallery'),
                        ),
                        const SizedBox(height: 10),
                        _buildPhotoOptionTile(
                          icon: LucideIcons.camera,
                          title: isSi
                              ? 'කැමරාවෙන් නව ඡායාරූපයක් ගන්න'
                              : 'Take a New Photo',
                          subtitle: isSi
                              ? 'සජීවී කැමරාවෙන් පැතිකඩ ඡායාරූපය ගන්න'
                              : 'Use your camera to capture a fresh photo',
                          onTap: () => Navigator.of(ctx).pop('camera'),
                        ),
                        if (hasCurrentPhoto) ...[
                          const SizedBox(height: 10),
                          _buildPhotoOptionTile(
                            icon: LucideIcons.trash2,
                            title: isSi
                                ? 'වත්මන් ඡායාරූපය ඉවත් කරන්න'
                                : 'Remove Current Photo',
                            subtitle: isSi
                                ? 'මුල් අකුරු පැතිකඩ වෙත ආපසු යන්න'
                                : 'Revert to initials avatar',
                            isDanger: true,
                            onTap: () => Navigator.of(ctx).pop('remove'),
                          ),
                        ],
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

    if (action == null || !mounted) return;

    String? newDataUrl;
    if (action == 'gallery') {
      try {
        final XFile? picked = await _avatarPicker.pickImage(
          source: ImageSource.gallery,
          maxWidth: 512,
          maxHeight: 512,
          imageQuality: 82,
        );
        if (picked == null || !mounted) return;
        final bytes = await picked.readAsBytes();
        if (bytes.isEmpty) return;
        final lowerName = picked.name.toLowerCase();
        final mime = lowerName.endsWith('.png') ? 'image/png' : 'image/jpeg';
        newDataUrl = 'data:$mime;base64,${base64Encode(bytes)}';
      } catch (_) {
        if (mounted) {
          _showErrorToast(
            isSi
                ? 'ඡායාරූපය තේරීමට නොහැකි විය. කරුණාකර නැවත උත්සාහ කරන්න.'
                : 'Could not pick photo. Please try again.',
          );
        }
        return;
      }
    } else if (action == 'camera') {
      final captured = await FaceCaptureDialog.openForProfilePhoto(context);
      if (captured == null || !mounted) return;
      newDataUrl = captured.base64DataUrl;
    } else if (action == 'remove') {
      newDataUrl = null;
    }

    setState(() => _isUpdatingAvatar = true);
    final res = await ref.read(authProvider).updateProfileAvatar(newDataUrl);
    if (!mounted) return;
    setState(() {
      _isUpdatingAvatar = false;
      if (res.success) {
        _avatarUpdatedLocally = true;
        _realAvatarUrl = newDataUrl;
      }
    });

    if (res.success) {
      _showSavedToast(
        newDataUrl == null
            ? (isSi
                  ? 'පැතිකඩ ඡායාරූපය ඉවත් කරන ලදී!'
                  : 'Profile picture removed!')
            : (isSi
                  ? 'පැතිකඩ ඡායාරූපය සාර්ථකව යාවත්කාලීන කළා!'
                  : 'Profile picture updated successfully!'),
      );
    } else {
      _showErrorToast(
        res.message ??
            (isSi
                ? 'ඡායාරූපය යාවත්කාලීන කිරීමට නොහැකි විය.'
                : 'Could not update profile picture.'),
      );
    }
  }

  Widget _buildPhotoOptionTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    bool isDanger = false,
  }) {
    final accent = isDanger ? const Color(0xFFDC2626) : AppColors.primary;
    final tileBg = isDanger ? const Color(0xFFFEF2F2) : AppColors.lavenderBg;
    final tileBorder = isDanger
        ? const Color(0xFFFECACA)
        : const Color(0xFFE4DCF9);

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isDanger
                  ? const Color(0xFFFECACA)
                  : const Color(0xFFE5E0F3),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: tileBg,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: tileBorder),
                ),
                child: Icon(icon, size: 18, color: accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: isDanger ? accent : AppColors.navy,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                LucideIcons.chevronRight,
                size: 16,
                color: isDanger ? accent : AppColors.muted,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmLogout(bool isSi) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          isSi ? 'ගිණුමෙන් ඉවත් වන්නද?' : 'Log Out of Carevora?',
          style: const TextStyle(fontWeight: FontWeight.w900),
        ),
        content: Text(
          isSi
              ? 'ඔබට නැවත පිවිසීමට ඔබේ විද්‍යුත් තැපෑල සහ මුරපදය භාවිතා කළ හැකිය.'
              : 'You can sign back in anytime using your email and password.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(isSi ? 'නැත' : 'Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(isSi ? 'ඉවත් වන්න' : 'Log Out'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await ref.read(authProvider).logout();
      if (mounted) {
        context.go('/login');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider).state;
    final lang = ref.watch(languageProvider);
    final isSi = lang.isSinhala;
    final settings = ref.watch(appSettingsProvider);
    final isElder = authState.isElder;

    return ColoredBox(
      color: SettingsEditorialPalette.warmOffWhite,
      child: SingleChildScrollView(
        padding: isElder
            ? const EdgeInsets.fromLTRB(16, 12, 16, 28)
            : const EdgeInsets.fromLTRB(24, 22, 24, 36),
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: isElder ? 1520 : 1240),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. Premium Editorial Hero Banner
                SettingsHeroBanner(
                  isSi: isSi,
                  isElder: isElder,
                  preferencesSavedConfirmed: settings.isLoaded,
                ),
                const SizedBox(height: 22),

                // 2. Real User / Resident Profile Panel (Zero Dummy Data!)
                _buildRealProfileCard(authState, isSi, isElder),
                const SizedBox(height: 24),

                // 3. Account Security Section (Face Login + Password side-by-side on desktop)
                _buildSectionHeading(
                  icon: LucideIcons.shieldCheck,
                  color: SettingsEditorialPalette.teal,
                  title: isSi ? 'ගිණුම් ආරක්ෂාව' : 'Account Security',
                  subtitle: isSi
                      ? 'මුහුණ හඳුනාගැනීමේ පිවිසුම සහ මුරපද ආරක්ෂාව කළමනාකරණය කරන්න'
                      : 'Manage passwordless Face Login and account password security',
                ),
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final showPassword =
                        authState.isElder || authState.isCaregiver;
                    if (showPassword && constraints.maxWidth >= 920) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _buildFaceLoginSettingsCard(authState, isSi),
                          ),
                          const SizedBox(width: 16),
                          Expanded(child: _buildPasswordSettingsCard(isSi)),
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildFaceLoginSettingsCard(authState, isSi),
                        if (showPassword) ...[
                          const SizedBox(height: 14),
                          _buildPasswordSettingsCard(isSi),
                        ],
                      ],
                    );
                  },
                ),
                const SizedBox(height: 24),

                // 4. Language Preference (Live sync with languageProvider)
                _buildSectionHeading(
                  icon: LucideIcons.languages,
                  color: SettingsEditorialPalette.softBlueDark,
                  title: isSi ? 'භාෂාව තෝරන්න' : 'Language Preferences',
                  subtitle: isSi
                      ? 'මුළු යෙදුමේම භාෂාව සහ හඬ මඟපෙන්වීම වෙනස් කරන්න'
                      : 'Switch screen labels and spoken voice guidance instantly',
                ),
                const SizedBox(height: 12),
                _buildLanguageCard(lang, isSi),
                const SizedBox(height: 24),

                // 5. Display & Accessibility Centre (Hero Accessibility Feature)
                _buildSectionHeading(
                  icon: LucideIcons.eye,
                  color: SettingsEditorialPalette.primary,
                  title: isSi
                      ? 'කියවීමේ පහසුව සහ තිර සැකසුම්'
                      : 'Display & Accessibility Centre',
                  subtitle: isSi
                      ? 'මෙහි වෙනස්කම් සැනෙකින් මුළු යෙදුම පුරාම ක්‍රියාත්මක වේ'
                      : 'Theme, text size, eye comfort, and contrast — applied live across Carevora',
                ),
                const SizedBox(height: 12),
                _buildDisplayComfortCard(settings, isSi),
                const SizedBox(height: 24),

                // 6. Role-Specific Real Controls (Elder vs Staff)
                if (isElder) ...[
                  _buildSectionHeading(
                    icon: LucideIcons.heartHandshake,
                    color: SettingsEditorialPalette.teal,
                    title: isSi
                        ? 'මිතුරු ආරාධනා සහ සත්කාර සහාය'
                        : 'Resident Preferences & Care Support',
                    subtitle: isSi
                        ? 'මිතුරන්ගේ ක්‍රීඩා ආරාධනා සහ හදිසි උපකාර සැකසුම්'
                        : 'Manage friend invitations and quick care station assistance',
                  ),
                  const SizedBox(height: 12),
                  _buildElderNotificationsCard(authState, settings, isSi),
                ] else ...[
                  _buildSectionHeading(
                    icon: LucideIcons.stethoscope,
                    color: SettingsEditorialPalette.softBlueDark,
                    title: isSi
                        ? 'සායනික මනාපයන්'
                        : 'Clinical Workflow Preferences',
                    subtitle: isSi
                        ? 'ඉහළ අවදානම් දැනුම්දීම් සැකසුම්'
                        : 'High-risk resident alert preferences',
                  ),
                  const SizedBox(height: 12),
                  _buildStaffClinicalCard(settings, isSi),
                ],

                const SizedBox(height: 26),

                // 7. Footer: Reset Defaults (with confirmation) + Log Out
                _buildFooterActions(settings, isSi),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openChangePasswordDialog(bool isSi) async {
    final currentCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();

    bool obscureCurrent = true;
    bool obscureNew = true;
    bool obscureConfirm = true;
    bool isSubmitting = false;
    String? errorText;

    final updated = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            Future<void> submit() async {
              final cur = currentCtrl.text;
              final next = newCtrl.text.trim();
              final conf = confirmCtrl.text.trim();

              if (cur.isEmpty) {
                setDialogState(() {
                  errorText = isSi
                      ? 'කරුණාකර ඔබේ වත්මන් මුරපදය ඇතුළත් කරන්න.'
                      : 'Please enter your current password.';
                });
                return;
              }
              if (next.length < 6) {
                setDialogState(() {
                  errorText = isSi
                      ? 'නව මුරපදය අවම වශයෙන් අකුරු 6ක් විය යුතුය.'
                      : 'New password must be at least 6 characters.';
                });
                return;
              }
              if (next != conf) {
                setDialogState(() {
                  errorText = isSi
                      ? 'නව මුරපද දෙක නොගැලපේ. කරුණාකර නැවත පරීක්ෂා කරන්න.'
                      : 'New password and confirmation do not match.';
                });
                return;
              }
              if (next == cur) {
                setDialogState(() {
                  errorText = isSi
                      ? 'නව මුරපදය වත්මන් මුරපදයට වඩා වෙනස් විය යුතුය.'
                      : 'New password must be different from your current password.';
                });
                return;
              }

              setDialogState(() {
                isSubmitting = true;
                errorText = null;
              });

              final res = await ref
                  .read(authProvider)
                  .changePassword(currentPassword: cur, newPassword: next);

              if (!ctx.mounted) return;
              if (res.success) {
                Navigator.of(ctx).pop(true);
              } else {
                setDialogState(() {
                  isSubmitting = false;
                  errorText =
                      res.message ??
                      (isSi
                          ? 'මුරපදය යාවත්කාලීන කිරීමට නොහැකි විය.'
                          : 'Could not update password.');
                });
              }
            }

            InputDecoration fieldDeco({
              required String label,
              required String hint,
              required bool obscure,
              required VoidCallback onToggle,
            }) {
              return InputDecoration(
                labelText: label,
                hintText: hint,
                filled: true,
                fillColor: const Color(0xFFF8FAFC),
                prefixIcon: const Icon(
                  LucideIcons.lock,
                  size: 17,
                  color: Color(0xFF4F46E5),
                ),
                suffixIcon: IconButton(
                  onPressed: onToggle,
                  icon: Icon(
                    obscure ? LucideIcons.eyeOff : LucideIcons.eye,
                    size: 17,
                    color: const Color(0xFF64748B),
                  ),
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(13),
                  borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(13),
                  borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(13),
                  borderSide: const BorderSide(
                    color: Color(0xFF4F46E5),
                    width: 1.5,
                  ),
                ),
              );
            }

            return Dialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
              ),
              backgroundColor: Colors.white,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: const Color(0xFFEEF2FF),
                                borderRadius: BorderRadius.circular(13),
                              ),
                              child: const Icon(
                                LucideIcons.keyRound,
                                size: 22,
                                color: Color(0xFF4F46E5),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    isSi
                                        ? 'මුරපදය යාවත්කාලීන කරන්න'
                                        : 'Update Password',
                                    style: const TextStyle(
                                      fontSize: 17.5,
                                      fontWeight: FontWeight.w900,
                                      color: AppColors.navy,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    isSi
                                        ? 'අවම වශයෙන් අකුරු 6ක නව මුරපදයක් යොදන්න'
                                        : 'Choose a new password with at least 6 characters',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.body,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              onPressed: isSubmitting
                                  ? null
                                  : () => Navigator.of(ctx).pop(false),
                              icon: const Icon(
                                LucideIcons.x,
                                size: 18,
                                color: Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        if (errorText != null) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF2F2),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: const Color(0xFFFECACA),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.error_outline_rounded,
                                  size: 17,
                                  color: Color(0xFFDC2626),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    errorText!,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFFB91C1C),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                        ],
                        TextField(
                          controller: currentCtrl,
                          obscureText: obscureCurrent,
                          enabled: !isSubmitting,
                          autofillHints: const [],
                          decoration: fieldDeco(
                            label: isSi ? 'වත්මන් මුරපදය' : 'Current Password',
                            hint: isSi
                                ? 'ඔබේ දැනට භාවිතා කරන මුරපදය'
                                : 'Enter current password',
                            obscure: obscureCurrent,
                            onToggle: () => setDialogState(
                              () => obscureCurrent = !obscureCurrent,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: newCtrl,
                          obscureText: obscureNew,
                          enabled: !isSubmitting,
                          autofillHints: const [],
                          decoration: fieldDeco(
                            label: isSi ? 'නව මුරපදය' : 'New Password',
                            hint: isSi
                                ? 'අවම වශයෙන් අකුරු 6ක්'
                                : 'At least 6 characters',
                            obscure: obscureNew,
                            onToggle: () =>
                                setDialogState(() => obscureNew = !obscureNew),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: confirmCtrl,
                          obscureText: obscureConfirm,
                          enabled: !isSubmitting,
                          autofillHints: const [],
                          onSubmitted: (_) => isSubmitting ? null : submit(),
                          decoration: fieldDeco(
                            label: isSi
                                ? 'නව මුරපදය තහවුරු කරන්න'
                                : 'Confirm New Password',
                            hint: isSi
                                ? 'නව මුරපදය නැවත ඇතුළත් කරන්න'
                                : 'Re-enter new password',
                            obscure: obscureConfirm,
                            onToggle: () => setDialogState(
                              () => obscureConfirm = !obscureConfirm,
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TextButton(
                              onPressed: isSubmitting
                                  ? null
                                  : () => Navigator.of(ctx).pop(false),
                              child: Text(
                                isSi ? 'අවලංගු කරන්න' : 'Cancel',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            ElevatedButton.icon(
                              onPressed: isSubmitting ? null : submit,
                              icon: isSubmitting
                                  ? const SizedBox(
                                      width: 15,
                                      height: 15,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(
                                      LucideIcons.check,
                                      size: 16,
                                      color: Colors.white,
                                    ),
                              label: Text(
                                isSubmitting
                                    ? (isSi ? 'සුරකිමින්...' : 'Updating...')
                                    : (isSi
                                          ? 'මුරපදය සුරකින්න'
                                          : 'Save Password'),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF4F46E5),
                                foregroundColor: Colors.white,
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 18,
                                  vertical: 12,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    currentCtrl.dispose();
    newCtrl.dispose();
    confirmCtrl.dispose();

    if (updated == true && mounted) {
      _showSavedToast(
        isSi
            ? 'මුරපදය සාර්ථකව යාවත්කාලීන කරන ලදී!'
            : 'Password updated successfully!',
      );
    }
  }

  Widget _buildPasswordSettingsCard(bool isSi) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: const Color(0xFFE5E0F3),
          width: 1.1,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.04),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 16,
        runSpacing: 14,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: AppColors.lavenderBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE9E1FF)),
                  ),
                  child: const Icon(
                    LucideIcons.keyRound,
                    color: AppColors.primary,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 14),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isSi
                            ? 'පිවිසුම් මුරපදය වෙනස් කරන්න'
                            : 'Sign-In Password',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.navy,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        isSi
                            ? 'ඔබේ වත්මන් මුරපදය තහවුරු කර නව මුරපදයක් සකසා ගන්න.'
                            : 'Verify your current password and choose a new password for your account.',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.body,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          ElevatedButton.icon(
            onPressed: () => _openChangePasswordDialog(isSi),
            icon: const Icon(
              LucideIcons.lockKeyhole,
              size: 16,
              color: Colors.white,
            ),
            label: Text(
              isSi ? 'මුරපදය යාවත්කාලීන කරන්න' : 'Update Password',
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFaceLoginSettingsCard(AuthState authState, bool isSi) {
    final enabled = authState.faceLoginEnabled;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: enabled
              ? AppColors.primary.withValues(alpha: 0.35)
              : const Color(0xFFE5E0F3),
          width: 1.1,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.04),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 16,
        runSpacing: 14,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: enabled
                        ? const Color(0xFFCCFBF1)
                        : AppColors.lavenderBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: enabled
                          ? const Color(0xFF99F6E4)
                          : const Color(0xFFE9E1FF),
                    ),
                  ),
                  child: Icon(
                    LucideIcons.scanFace,
                    color: enabled
                        ? const Color(0xFF0D9488)
                        : AppColors.primary,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 14),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            isSi
                                ? 'ස්වයංක්‍රීය මුහුණු පිවිසුම'
                                : 'Hands-Free Face Login',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: AppColors.navy,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: enabled
                                  ? AppColors.riskLowBg
                                  : AppColors.primarySoft,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              enabled
                                  ? (isSi ? 'සක්‍රියයි' : 'Enabled')
                                  : (isSi ? 'සකසා නැත' : 'Not Set Up'),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: enabled
                                    ? AppColors.riskLow
                                    : AppColors.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        isSi
                            ? 'කණ්නාඩි හෝ පෙනුම වෙනස් වුවහොත් මෙතැනින් ඔබේ මුහුණ නැවත යාවත්කාලීන කළ හැකිය.'
                            : 'Protected with live motion liveness verification. Update anytime if your glasses or appearance change.',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.body,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          ElevatedButton.icon(
            onPressed: _isUpdatingFace
                ? null
                : () => _handleUpdateFaceLogin(isSi),
            icon: _isUpdatingFace
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Icon(
                    enabled ? LucideIcons.refreshCw : LucideIcons.camera,
                    size: 16,
                    color: Colors.white,
                  ),
            label: Text(
              _isUpdatingFace
                  ? (isSi ? 'සුරකිමින්...' : 'Saving...')
                  : (enabled
                        ? (isSi ? 'මුහුණ යාවත්කාලීන කරන්න' : 'Update Face')
                        : (isSi ? 'මුහුණ සකසන්න' : 'Setup Face Login')),
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSettingsHeader(bool isSi, bool isElder) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0), width: 1.0),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(15),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isCompact = constraints.maxWidth < 720;

            return Stack(
              children: [
                // Full-bleed live editorial photograph matching Elder Home
                Positioned.fill(
                  child: Image.asset(
                    'assets/images/elder_hero_banner_bg.jpg',
                    fit: BoxFit.cover,
                    alignment: Alignment.centerRight,
                    errorBuilder: (_, _, _) =>
                        const ColoredBox(color: AppColors.lavenderBg),
                  ),
                ),

                // Airy left-to-transparent readability veil (identical to Elder Home)
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                          stops: isCompact
                              ? const [0.0, 0.72, 1.0]
                              : const [0.0, 0.42, 0.68, 1.0],
                          colors: isCompact
                              ? [
                                  Colors.white.withValues(alpha: 0.95),
                                  Colors.white.withValues(alpha: 0.88),
                                  Colors.white.withValues(alpha: 0.70),
                                ]
                              : [
                                  Colors.white.withValues(alpha: 0.95),
                                  Colors.white.withValues(alpha: 0.84),
                                  Colors.white.withValues(alpha: 0.28),
                                  Colors.transparent,
                                ],
                        ),
                      ),
                    ),
                  ),
                ),

                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: isCompact ? 18 : 28,
                    vertical: isCompact ? 18 : 24,
                  ),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 16,
                    runSpacing: 12,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.94),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: const Color(0xFFE9E1FF),
                                width: 1.2,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.primary.withValues(
                                    alpha: 0.08,
                                  ),
                                  blurRadius: 10,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: Icon(
                              isElder
                                  ? LucideIcons.heartHandshake
                                  : LucideIcons.slidersHorizontal,
                              color: AppColors.primary,
                              size: 23,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Flexible(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.lavenderBg,
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: const Color(0xFFE9E1FF),
                                    ),
                                  ),
                                  child: Text(
                                    isSi
                                        ? 'සැකසුම් සහ පහසුකම්'
                                        : 'PREFERENCES & COMFORT',
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.primary,
                                      letterSpacing: 0.6,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  isElder
                                      ? (isSi
                                            ? 'පෞද්ගලික පහසුකම් සහ සැකසුම්'
                                            : 'Personal Comfort & Settings')
                                      : (isSi
                                            ? 'සත්කාරක සැකසුම්'
                                            : 'Care Specialist Settings'),
                                  style: const TextStyle(
                                    fontSize: 23,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.navy,
                                    letterSpacing: -0.35,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  isSi
                                      ? 'අකුරු ප්‍රමාණය, භාෂාව සහ තිරයේ පහසුකම් ඔබට කැමති ලෙස සකසා ගන්න.'
                                      : 'Personalize text size, language, and display comfort.',
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w400,
                                    color: AppColors.body,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.94),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: const Color(0xFFBBF7D0)),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.06),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.cloud_done_rounded,
                              size: 15,
                              color: Color(0xFF15803D),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              isSi ? 'ස්වයංක්‍රීයව සුරැකේ' : 'Auto-Saved',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF15803D),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildRealProfileCard(AuthState auth, bool isSi, bool isElder) {
    final rawName = (auth.userName ?? '').trim().isNotEmpty
        ? auth.userName!.trim()
        : (isElder ? 'Senior Resident' : 'Care Specialist');
    final displayName = isSi
        ? SinhalaNameTransliterator.toSinhala(rawName, fallback: rawName)
        : rawName;
    final facility =
        (_realFacilityName != null && _realFacilityName!.isNotEmpty)
        ? _realFacilityName!
        : (auth.elderHomeName ?? '').trim();
    final email = (auth.email ?? '').trim();
    final avatarUrl = _avatarUpdatedLocally == true
        ? auth.avatarUrl
        : (_realAvatarUrl ?? auth.avatarUrl);
    final hasPhoto = avatarUrl != null && avatarUrl.trim().isNotEmpty;
    final updatingAvatar = _isUpdatingAvatar == true;

    String roleLabel() {
      if (auth.isElder) return isSi ? 'ජ්‍යෙෂ්ඨ සාමාජික' : 'SENIOR RESIDENT';
      if (auth.isDoctor) return isSi ? 'වෛද්‍යවරයා' : 'DOCTOR';
      if (auth.isAdmin) return isSi ? 'පරිපාලක' : 'ADMIN';
      return isSi ? 'සත්කාරක නිලධාරී' : 'STAFF CAREGIVER';
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE5E0F3), width: 1.1),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.04),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 16,
        runSpacing: 14,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Tooltip(
                message: isSi
                    ? 'පැතිකඩ ඡායාරූපය වෙනස් කරන්න'
                    : 'Update profile picture',
                child: InkWell(
                  onTap: updatingAvatar
                      ? null
                      : () => _handleUpdateProfilePhoto(isSi, hasPhoto),
                  borderRadius: BorderRadius.circular(999),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white,
                          border: Border.all(
                            color: const Color(0xFFE9E1FF),
                            width: 1.5,
                          ),
                        ),
                        child: CarevoraAvatar(
                          avatarUrl: avatarUrl,
                          radius: 30,
                          initials: rawName
                              .split(RegExp(r'\s+'))
                              .where((p) => p.isNotEmpty)
                              .take(2)
                              .map((p) => p[0])
                              .join()
                              .toUpperCase(),
                          backgroundColor: AppColors.lavenderBg,
                          foregroundColor: AppColors.primary,
                        ),
                      ),
                      Positioned(
                        right: -2,
                        bottom: -2,
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                          child: updatingAvatar
                              ? const Padding(
                                  padding: EdgeInsets.all(4),
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(
                                  LucideIcons.camera,
                                  size: 12,
                                  color: Colors.white,
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Text(
                        displayName,
                        style: AppTextStyles.h3.copyWith(
                          fontSize: 19,
                          fontWeight: FontWeight.w900,
                          color: const Color(0xFF1E1B4B),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: isElder
                              ? const Color(0xFFEDE9FE)
                              : const Color(0xFFDCFCE7),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          roleLabel(),
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w900,
                            color: isElder
                                ? const Color(0xFF6D28D9)
                                : const Color(0xFF047857),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (facility.isNotEmpty)
                        _buildInfoChip(
                          Icons.home_work_rounded,
                          facility,
                          AppColors.primary,
                          AppColors.lavenderBg,
                        ),
                      if (_realRoomNumber != null &&
                          _realRoomNumber!.isNotEmpty)
                        _buildInfoChip(
                          Icons.door_front_door_rounded,
                          isSi
                              ? 'කාමරය $_realRoomNumber'
                              : 'Room $_realRoomNumber',
                          AppColors.primary,
                          AppColors.lavenderBg,
                        ),
                      if (_realAge != null)
                        _buildInfoChip(
                          Icons.cake_rounded,
                          isSi ? 'වයස $_realAge' : 'Age $_realAge',
                          AppColors.primary,
                          AppColors.lavenderBg,
                        ),
                      if (email.isNotEmpty)
                        _buildInfoChip(
                          Icons.mail_outline_rounded,
                          email,
                          AppColors.body,
                          const Color(0xFFF8F9FB),
                        ),
                      if (!_profileLoaded && isElder)
                        _buildInfoChip(
                          Icons.sync_rounded,
                          isSi ? 'විස්තර ලබාගනිමින්...' : 'Loading details...',
                          const Color(0xFF64748B),
                          const Color(0xFFF8FAFC),
                        ),
                    ],
                  ),
                ],
              ),
              ),
            ],
          ),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: updatingAvatar
                    ? null
                    : () => _handleUpdateProfilePhoto(isSi, hasPhoto),
                icon: updatingAvatar
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.primary,
                        ),
                      )
                    : const Icon(LucideIcons.camera, size: 15),
                label: Text(
                  isSi ? 'ඡායාරූපය වෙනස් කරන්න' : 'Update Photo',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  backgroundColor: AppColors.lavenderBg,
                  side: const BorderSide(color: Color(0xFFE4DCF9)),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 15,
                    vertical: 11,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              if (isElder)
                Material(
                  color: AppColors.lavenderBg,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: const BorderSide(
                      color: Color(0xFFE4DCF9),
                      width: 1.0,
                    ),
                  ),
                  child: InkWell(
                    onTap: () => context.go('/dashboard/station-help'),
                    borderRadius: BorderRadius.circular(12),
                    hoverColor: AppColors.primarySoft,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 15,
                        vertical: 10,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.support_agent_rounded,
                            size: 17,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 7),
                          Text(
                            isSi ? 'සහාය ඇමතුම්' : 'Station Help',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInfoChip(IconData icon, String text, Color fg, Color bg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13.5, color: fg),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeading({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AppColors.lavenderBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFE9E1FF)),
              ),
              child: Icon(icon, size: 18, color: AppColors.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.navy,
                      letterSpacing: -0.2,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w400,
                      color: AppColors.body,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        const Divider(height: 1, thickness: 1, color: Color(0xFFE5E0F3)),
      ],
    );
  }

  Widget _buildCardShell({required Widget child}) {
    return SettingsInteractiveCard(
      padding: const EdgeInsets.all(22),
      child: child,
    );
  }

  Widget _buildLanguageCard(LanguageNotifier lang, bool isSi) {
    return _buildCardShell(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isCompact = constraints.maxWidth < 580;
          final enCard = SettingsChoiceCard(
            selected: !isSi,
            icon: LucideIcons.globe,
            accent: SettingsEditorialPalette.primary,
            title: 'English',
            subtitle: 'English interface & clear voice guidance',
            onTap: () {
              lang.setLanguage(AppLanguage.english);
              _showSavedToast('Language switched to English');
            },
          );
          final siCard = SettingsChoiceCard(
            selected: isSi,
            icon: LucideIcons.languages,
            accent: SettingsEditorialPalette.teal,
            title: 'සිංහල',
            subtitle: 'සිංහල අතුරුමුහුණත සහ සිංහල හඬ මඟපෙන්වීම',
            onTap: () {
              lang.setLanguage(AppLanguage.sinhala);
              _showSavedToast('භාෂාව සිංහල වෙත මාරු කළා');
            },
          );

          if (isCompact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [enCard, const SizedBox(height: 12), siCard],
            );
          }
          return Row(
            children: [
              Expanded(child: enCard),
              const SizedBox(width: 14),
              Expanded(child: siCard),
            ],
          );
        },
      ),
    );
  }

  Widget _buildDisplayComfortCard(AppSettingsController settings, bool isSi) {
    final scale = settings.textScaleFactor;
    final isNormal = scale < 1.06;
    final isLarge = scale >= 1.06 && scale < 1.17;
    final isXL = scale >= 1.17;

    return _buildCardShell(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 900;
          final isCompact = constraints.maxWidth < 580;

          final controlsColumn = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                isSi ? 'තිර තේමාව (Light / Dark)' : 'App Theme',
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: SettingsEditorialPalette.navy,
                ),
              ),
              const SizedBox(height: 10),
              if (isCompact) ...[
                SettingsChoiceCard(
                  selected: !settings.isDarkMode,
                  icon: LucideIcons.sun,
                  accent: SettingsEditorialPalette.peachDark,
                  title: isSi ? 'දිවා තේමාව (Light)' : 'Light Theme',
                  subtitle: isSi
                      ? 'දීප්තිමත් හා පැහැදිලි දිවා පෙනුම'
                      : 'Bright, clean & gentle daylight look',
                  onTap: () {
                    settings.setDarkMode(false);
                    _showSavedToast(
                      isSi
                          ? 'දිවා තේමාව (Light Theme) ක්‍රියාත්මක කළා'
                          : 'Switched to Light Theme',
                    );
                  },
                ),
                const SizedBox(height: 10),
                SettingsChoiceCard(
                  selected: settings.isDarkMode,
                  icon: LucideIcons.moon,
                  accent: SettingsEditorialPalette.primary,
                  title: isSi ? 'රාත්‍රී තේමාව (Dark)' : 'Dark Theme',
                  subtitle: isSi
                      ? 'රාත්‍රී කාලයේ ඇස්වලට සුවපහසු අඳුරු පෙනුම'
                      : 'Calm night look for low-light eye comfort',
                  onTap: () {
                    settings.setDarkMode(true);
                    _showSavedToast(
                      isSi
                          ? 'රාත්‍රී තේමාව (Dark Theme) ක්‍රියාත්මක කළා'
                          : 'Switched to Dark Theme',
                    );
                  },
                ),
              ] else
                Row(
                  children: [
                    Expanded(
                      child: SettingsChoiceCard(
                        selected: !settings.isDarkMode,
                        icon: LucideIcons.sun,
                        accent: SettingsEditorialPalette.peachDark,
                        title: isSi ? 'දිවා තේමාව (Light)' : 'Light Theme',
                        subtitle: isSi
                            ? 'දීප්තිමත් හා පැහැදිලි දිවා පෙනුම'
                            : 'Bright, clean & gentle daylight look',
                        onTap: () {
                          settings.setDarkMode(false);
                          _showSavedToast(
                            isSi
                                ? 'දිවා තේමාව (Light Theme) ක්‍රියාත්මක කළා'
                                : 'Switched to Light Theme',
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: SettingsChoiceCard(
                        selected: settings.isDarkMode,
                        icon: LucideIcons.moon,
                        accent: SettingsEditorialPalette.primary,
                        title: isSi ? 'රාත්‍රී තේමාව (Dark)' : 'Dark Theme',
                        subtitle: isSi
                            ? 'රාත්‍රී කාලයේ ඇස්වලට සුවපහසු අඳුරු පෙනුම'
                            : 'Calm night look for low-light eye comfort',
                        onTap: () {
                          settings.setDarkMode(true);
                          _showSavedToast(
                            isSi
                                ? 'රාත්‍රී තේමාව (Dark Theme) ක්‍රියාත්මක කළා'
                                : 'Switched to Dark Theme',
                          );
                        },
                      ),
                    ),
                  ],
                ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Divider(
                  height: 1,
                  color: SettingsEditorialPalette.hairline,
                ),
              ),
              Text(
                isSi ? 'අකුරු ප්‍රමාණය' : 'Reading Text Size',
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: SettingsEditorialPalette.navy,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _buildSegmentButton(
                      selected: isNormal,
                      accent: SettingsEditorialPalette.primary,
                      label: isSi ? 'A  සාමාන්‍ය' : 'A  Normal',
                      onTap: () => settings.setTextScaleFactor(1.0),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _buildSegmentButton(
                      selected: isLarge,
                      accent: SettingsEditorialPalette.primary,
                      label: isSi ? 'A+  ලොකු' : 'A+  Large',
                      onTap: () => settings.setTextScaleFactor(1.12),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _buildSegmentButton(
                      selected: isXL,
                      accent: SettingsEditorialPalette.primary,
                      label: isSi ? 'A++  ඉතා ලොකු' : 'A++  Extra Large',
                      onTap: () => settings.setTextScaleFactor(1.22),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // Live Scaled Preview Box
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 13,
                ),
                decoration: BoxDecoration(
                  color: SettingsEditorialPalette.softLavender,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: SettingsEditorialPalette.lavenderBorder,
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      LucideIcons.type,
                      size: 18,
                      color: SettingsEditorialPalette.primaryDeep,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: AnimatedDefaultTextStyle(
                        duration: SettingsEditorialPalette.reduceMotion(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 180),
                        style: TextStyle(
                          fontSize: 14.5 * scale,
                          fontWeight: FontWeight.w600,
                          color: SettingsEditorialPalette.navy,
                          height: 1.45,
                          fontFamilyFallback:
                              SettingsEditorialPalette.fontFallback,
                        ),
                        child: Text(
                          isSi
                              ? 'පෙරදසුන: මෙම අකුරු ප්‍රමාණය ඔබට කියවීමට පහසුද?'
                              : 'Live Preview: Is this text size comfortable to read?',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Divider(
                  height: 1,
                  color: SettingsEditorialPalette.hairline,
                ),
              ),
              _buildSwitchRow(
                icon: LucideIcons.sunMedium,
                accent: SettingsEditorialPalette.peachDark,
                title: isSi
                    ? 'ඇස් සඳහා උණුසුම් ආලෝක පෙරහන'
                    : 'Warm Eye-Comfort Tint',
                subtitle: isSi
                    ? 'තිරයේ දීප්තිය අඩු කර ඇස්වලට සුවපහසු උණුසුම් පැහැයක් දෙයි'
                    : 'Adds a gentle warm amber tint to reduce eye strain',
                value: settings.eyeComfortWarmTint,
                onChanged: settings.setEyeComfortWarmTint,
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 14),
                child: Divider(
                  height: 1,
                  color: SettingsEditorialPalette.hairline,
                ),
              ),
              _buildSwitchRow(
                icon: LucideIcons.contrast,
                accent: SettingsEditorialPalette.navy,
                title: isSi
                    ? 'ඉහළ පැහැදිලි බව (High Contrast)'
                    : 'High Contrast Reading',
                subtitle: isSi
                    ? 'අකුරු තද කළු පැහැයෙන් වඩාත් පැහැදිලිව පෙන්වයි'
                    : 'Makes letters darker and sharper across the app',
                value: settings.highContrastMode,
                onChanged: settings.setHighContrastMode,
              ),
            ],
          );

          if (!isWide) return controlsColumn;

          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 7, child: controlsColumn),
              const SizedBox(width: 24),
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: AspectRatio(
                        aspectRatio: 4 / 3,
                        child: Image.asset(
                          SettingsEditorialPalette.accessibilityAsset,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const ColoredBox(
                            color: SettingsEditorialPalette.softLavender,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: SettingsEditorialPalette.warmOffWhite,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: SettingsEditorialPalette.hairline,
                        ),
                      ),
                      child: Text(
                        isSi
                            ? 'ඔබේ ඇස්වලට වඩාත් පහසු අකුරු ප්‍රමාණය හා තේමාව ඕනෑම වේලාවක වෙනස් කළ හැකිය.'
                            : 'Adjust text scale, contrast, and warm tint anytime for effortless reading comfort.',
                        style: const TextStyle(
                          fontSize: 13,
                          color: SettingsEditorialPalette.mutedText,
                          height: 1.5,
                          fontFamilyFallback:
                              SettingsEditorialPalette.fontFallback,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildElderNotificationsCard(
    AuthState auth,
    AppSettingsController settings,
    bool isSi,
  ) {
    final facility =
        (_realFacilityName != null && _realFacilityName!.isNotEmpty)
        ? _realFacilityName!
        : (auth.elderHomeName ?? '').trim();

    return _buildCardShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildSwitchRow(
            icon: LucideIcons.users,
            accent: SettingsEditorialPalette.primary,
            title: isSi
                ? 'මිතුරු ක්‍රීඩා ආරාධනා පණිවිඩ'
                : 'Friend Game Invite Popups',
            subtitle: isSi
                ? 'මිතුරෙකු විනෝද චාරිකා ක්‍රීඩාවට ආරාධනා කළ විට තිරයේ පෙන්වයි'
                : 'Show live popup cards when a friend invites you to play Shared Picnic',
            value: settings.gameInvitePopupsEnabled,
            onChanged: settings.setGameInvitePopupsEnabled,
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Divider(height: 1, color: SettingsEditorialPalette.hairline),
          ),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: SettingsEditorialPalette.tealTint,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: SettingsEditorialPalette.teal.withValues(alpha: 0.25),
              ),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 680;
                final photo = ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    width: isWide ? 180 : double.infinity,
                    height: isWide ? 115 : 150,
                    child: Image.asset(
                      SettingsEditorialPalette.careSupportAsset,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const ColoredBox(
                        color: SettingsEditorialPalette.mintTint,
                      ),
                    ),
                  ),
                );
                final info = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isSi
                          ? 'සත්කාර මධ්‍යස්ථාන සහාය සහ ඇමතුම්'
                          : 'Care Station Help & Caregiver Calls',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: SettingsEditorialPalette.navy,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      facility.isNotEmpty
                          ? (isSi
                                ? '$facility හි සත්කාරක නිලධාරීන්ගෙන් ඕනෑම වේලාවක උපකාර ලබාගන්න.'
                                : 'Reach caregivers or nurses at $facility whenever you need friendly assistance.')
                          : (isSi
                                ? 'සත්කාරක නිලධාරීන්ගෙන් හෝ හෙදියන්ගෙන් ඕනෑම වේලාවක උපකාර ලබාගන්න.'
                                : 'Reach caregivers or nurses whenever you need friendly assistance.'),
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: SettingsEditorialPalette.bodyText,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 12),
                    SettingsActionPill(
                      icon: Icons.support_agent_rounded,
                      label: isSi ? 'සහාය මධ්‍යස්ථානයට යන්න' : 'Open Care Help',
                      customColor: SettingsEditorialPalette.teal,
                      onTap: () => context.go('/dashboard/station-help'),
                    ),
                  ],
                );

                if (isWide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      photo,
                      const SizedBox(width: 18),
                      Expanded(child: info),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [photo, const SizedBox(height: 14), info],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionLinkRow({
    required IconData icon,
    required Color accent,
    required String title,
    required String subtitle,
    required String buttonLabel,
    required VoidCallback onTap,
  }) {
    return Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.11),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, size: 20, color: accent),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF1E1B4B),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF64748B),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Material(
          color: accent.withValues(alpha: 0.10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: accent.withValues(alpha: 0.35), width: 1.3),
          ),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(12),
            hoverColor: accent.withValues(alpha: 0.16),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    buttonLabel,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: accent,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Icon(Icons.arrow_forward_rounded, size: 16, color: accent),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStaffClinicalCard(AppSettingsController settings, bool isSi) {
    return _buildCardShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildSwitchRow(
            icon: LucideIcons.alertTriangle,
            accent: const Color(0xFFDC2626),
            title: isSi
                ? 'ඉහළ අවදානම් දැනුම්දීම්'
                : 'High-Risk Resident Alerts',
            subtitle: isSi
                ? 'මතක හෝ මානසික අවදානම වැඩි වූ විට ප්‍රමුඛතාව දක්වයි'
                : 'Highlight urgent cognitive & emotional alerts in dashboard views',
            value: settings.clinicalHighRiskAlerts,
            onChanged: settings.setClinicalHighRiskAlerts,
          ),
        ],
      ),
    );
  }

  Future<void> _confirmResetDefaults(
    AppSettingsController settings,
    bool isSi,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          isSi ? 'මුල් සැකසුම් වෙත යළි පිහිටුවන්නද?' : 'Reset to Defaults?',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        content: Text(
          isSi
              ? 'තේමාව, අකුරු ප්‍රමාණය සහ දැනුම්දීම් නිර්දේශිත පහසු සැකසුම් වෙත යළි පිහිටුවනු ඇත.'
              : 'Theme, text size, eye comfort, and notifications will be restored to recommended defaults.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(isSi ? 'නැත' : 'Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: SettingsEditorialPalette.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(isSi ? 'යළි පිහිටුවන්න' : 'Reset Defaults'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await settings.resetToRecommendedDefaults();
      _showSavedToast(
        isSi
            ? 'නිර්දේශිත පහසු සැකසුම් වෙත යළි පිහිටුවා ඇත!'
            : 'Reset to recommended comfort settings!',
      );
    }
  }

  Widget _buildFooterActions(AppSettingsController settings, bool isSi) {
    return Container(
      padding: const EdgeInsets.only(top: 18),
      decoration: const BoxDecoration(
        border: Border(
          top: BorderSide(color: SettingsEditorialPalette.hairline, width: 1),
        ),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 12,
        children: [
          SettingsActionPill(
            icon: LucideIcons.rotateCcw,
            label: isSi
                ? 'මුල් සැකසුම් වෙත ගන්න'
                : 'Reset to Recommended Defaults',
            isOutlined: true,
            onTap: () => _confirmResetDefaults(settings, isSi),
          ),
          SettingsActionPill(
            icon: Icons.logout_rounded,
            label: isSi ? 'ගිණුමෙන් ඉවත් වන්න' : 'Log Out',
            isDanger: true,
            onTap: () => _confirmLogout(isSi),
          ),
        ],
      ),
    );
  }

  Widget _buildChoiceTile({
    required bool selected,
    required Color accent,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Material(
      color: selected
          ? accent.withValues(alpha: 0.09)
          : const Color(0xFFF8FAFC),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(15),
        side: BorderSide(
          color: selected ? accent : const Color(0xFFE2E8F0),
          width: selected ? 2.0 : 1.3,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(15),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w900,
                        color: selected ? accent : const Color(0xFF1E293B),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                size: 22,
                color: selected ? accent : const Color(0xFFCBD5E1),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSegmentButton({
    required bool selected,
    required Color accent,
    required String label,
    required VoidCallback onTap,
  }) {
    return Material(
      color: selected ? accent : const Color(0xFFF8FAFC),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(13),
        side: BorderSide(
          color: selected ? accent : const Color(0xFFCBD5E1),
          width: 1.4,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(13),
        child: SizedBox(
          height: 44,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: selected ? Colors.white : const Color(0xFF334155),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSwitchRow({
    required IconData icon,
    required Color accent,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.11),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, size: 20, color: accent),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF1E1B4B),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF64748B),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Switch(
          value: value,
          onChanged: onChanged,
          activeThumbColor: Colors.white,
          activeTrackColor: accent,
        ),
      ],
    );
  }
}
