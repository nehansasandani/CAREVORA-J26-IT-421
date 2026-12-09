import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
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
            const Icon(Icons.check_circle_rounded, color: Colors.white, size: 19),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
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
            const Icon(Icons.error_outline_rounded, color: Colors.white, size: 19),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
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

    return Stack(
      children: [
        const Positioned.fill(
          child: IgnorePointer(
            child: _SettingsAmbientBackdrop(),
          ),
        ),
        SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 22),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 920),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 1. Attractive Gradient Header Banner
                  _buildSettingsHeader(isSi, isElder),
                  const SizedBox(height: 18),

                  // 2. Real User / Resident Profile Card (Zero Dummy Data!)
                  _buildRealProfileCard(authState, isSi, isElder),
                  const SizedBox(height: 18),

                  // 2b. Face Recognition Login Setup / Update Card
                  _buildSectionHeading(
                    icon: LucideIcons.scanFace,
                    color: const Color(0xFF0D9488),
                    title: isSi
                        ? 'මුහුණ හඳුනාගැනීමේ පිවිසුම (Face Login)'
                        : 'Face Recognition Login',
                    subtitle: isSi
                        ? 'මුරපදයක් නොමැතිව පහසුවෙන් පිවිසීමට ඔබේ මුහුණ සකසන්න හෝ යාවත්කාලීන කරන්න'
                        : 'Set up or update your live face profile for passwordless sign-in',
                  ),
                  const SizedBox(height: 10),
                  _buildFaceLoginSettingsCard(authState, isSi),
                  const SizedBox(height: 20),

                  // 2c. Update Account Password Card (Elder & Caregiver)
                  if (authState.isElder || authState.isCaregiver) ...[
                    _buildSectionHeading(
                      icon: LucideIcons.keyRound,
                      color: const Color(0xFF4F46E5),
                      title: isSi ? 'ගිණුම් මුරපදය' : 'Account Password',
                      subtitle: isSi
                          ? 'ඔබේ ගිණුමේ ආරක්ෂාව සඳහා ඕනෑම වේලාවක මුරපදය යාවත්කාලීන කරන්න'
                          : 'Update your sign-in password anytime to keep your account secure',
                    ),
                    const SizedBox(height: 10),
                    _buildPasswordSettingsCard(isSi),
                    const SizedBox(height: 20),
                  ],

                  // 3. Language Preference (Live sync with languageProvider)
                  _buildSectionHeading(
                    icon: LucideIcons.languages,
                    color: const Color(0xFF2563EB),
                    title: isSi ? 'භාෂාව තෝරන්න' : 'App Language',
                    subtitle: isSi
                        ? 'මුළු යෙදුමේම භාෂාව සහ හඬ මඟපෙන්වීම වෙනස් කරන්න'
                        : 'Switch both screen labels and spoken voice guidance instantly',
                  ),
                  const SizedBox(height: 10),
                  _buildLanguageCard(lang, isSi),
                  const SizedBox(height: 22),

                  // 4. Live Display & Reading Comfort (Theme + Text Size + Warm Tint + Contrast)
                  _buildSectionHeading(
                    icon: LucideIcons.eye,
                    color: const Color(0xFF7C3AED),
                    title: isSi
                        ? 'කියවීමේ පහසුව සහ තිර සැකසුම්'
                        : 'Display & Reading Comfort',
                    subtitle: isSi
                        ? 'මෙහි වෙනස්කම් සැනෙකින් මුළු යෙදුම පුරාම ක්‍රියාත්මක වේ'
                        : 'Changes apply live across every screen in Carevora',
                  ),
                  const SizedBox(height: 10),
                  _buildDisplayComfortCard(settings, isSi),
                  const SizedBox(height: 22),

                  // 5. Role-Specific Real Controls (Elder vs Staff)
                  if (isElder) ...[
                    _buildSectionHeading(
                      icon: LucideIcons.bell,
                      color: const Color(0xFFDB2777),
                      title: isSi
                          ? 'මිතුරු ආරාධනා සහ සහාය'
                          : 'Game Invites & Care Support',
                      subtitle: isSi
                          ? 'මිතුරන්ගේ ක්‍රීඩා ආරාධනා සහ හදිසි උපකාර සැකසුම්'
                          : 'Manage live friend invitations and quick care station help',
                    ),
                    const SizedBox(height: 10),
                    _buildElderNotificationsCard(authState, settings, isSi),
                  ] else ...[
                    _buildSectionHeading(
                      icon: LucideIcons.stethoscope,
                      color: const Color(0xFF0284C7),
                      title: isSi ? 'සායනික මනාපයන්' : 'Clinical Workflow Preferences',
                      subtitle: isSi
                          ? 'ඉහළ අවදානම් දැනුම්දීම් සැකසුම්'
                          : 'High-risk resident alert preferences',
                    ),
                    const SizedBox(height: 10),
                    _buildStaffClinicalCard(settings, isSi),
                  ],

                  const SizedBox(height: 24),

                  // 6. Footer: Reset Defaults + Log Out
                  _buildFooterActions(settings, isSi),
                  const SizedBox(height: 28),
                ],
              ),
            ),
          ),
        ),
      ],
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

              final res = await ref.read(authProvider).changePassword(
                    currentPassword: cur,
                    newPassword: next,
                  );

              if (!ctx.mounted) return;
              if (res.success) {
                Navigator.of(ctx).pop(true);
              } else {
                setDialogState(() {
                  isSubmitting = false;
                  errorText = res.message ??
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
          color: const Color(0xFF4F46E5).withValues(alpha: 0.28),
          width: 1.3,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.04),
            blurRadius: 14,
            offset: const Offset(0, 6),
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
                    color: const Color(0xFFEEF2FF),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    LucideIcons.keyRound,
                    color: Color(0xFF4F46E5),
                    size: 24,
                  ),
                ),
                const SizedBox(width: 14),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isSi ? 'පිවිසුම් මුරපදය වෙනස් කරන්න' : 'Sign-In Password',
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
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF4F46E5),
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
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
              ? const Color(0xFF0D9488).withValues(alpha: 0.45)
              : AppColors.border,
          width: 1.3,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.04),
            blurRadius: 14,
            offset: const Offset(0, 6),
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
                        : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(14),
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
              backgroundColor: const Color(0xFF0D9488),
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSettingsHeader(bool isSi, bool isElder) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF312E81),
            Color(0xFF6D28D9),
            Color(0xFF0D9488),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6D28D9).withValues(alpha: 0.18),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.95),
              borderRadius: BorderRadius.circular(15),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.14),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Icon(
              isElder ? LucideIcons.heartHandshake : LucideIcons.slidersHorizontal,
              color: const Color(0xFF6D28D9),
              size: 26,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isElder
                      ? (isSi
                          ? 'පෞද්ගලික පහසුකම් සහ සැකසුම්'
                          : 'Personal Comfort & Settings')
                      : (isSi ? 'සත්කාරක සැකසුම්' : 'Care Specialist Settings'),
                  style: const TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  isSi
                      ? 'අකුරු ප්‍රමාණය, භාෂාව සහ තිරයේ පහසුකම් ඔබට කැමති ලෙස සකසා ගන්න.'
                      : 'Personalize text size, language, and display comfort.',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: Colors.white.withValues(alpha: 0.90),
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white.withValues(alpha: 0.40)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.cloud_done_rounded,
                  size: 15,
                  color: Color(0xFFA7F3D0),
                ),
                const SizedBox(width: 6),
                Text(
                  isSi ? 'ස්වයංක්‍රීයව සුරැකේ' : 'Auto-Saved',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRealProfileCard(AuthState auth, bool isSi, bool isElder) {
    final rawName =
        (auth.userName ?? '').trim().isNotEmpty
            ? auth.userName!.trim()
            : (isElder ? 'Senior Resident' : 'Care Specialist');
    final displayName = isSi
        ? SinhalaNameTransliterator.toSinhala(rawName, fallback: rawName)
        : rawName;
    final facility = (_realFacilityName != null && _realFacilityName!.isNotEmpty)
        ? _realFacilityName!
        : (auth.elderHomeName ?? '').trim();
    final email = (auth.email ?? '').trim();
    final avatarUrl = _realAvatarUrl ?? auth.avatarUrl;

    String roleLabel() {
      if (auth.isElder) return isSi ? 'ජ්‍යෙෂ්ඨ සාමාජික' : 'SENIOR RESIDENT';
      if (auth.isDoctor) return isSi ? 'වෛද්‍යවරයා' : 'DOCTOR';
      if (auth.isAdmin) return isSi ? 'පරිපාලක' : 'ADMIN';
      return isSi ? 'සත්කාරක නිලධාරී' : 'STAFF CAREGIVER';
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFFFFFFF), Color(0xFFFAF5FF), Color(0xFFF0FDFA)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0xFFDDD6FE),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6D28D9).withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, 6),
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
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    colors: [Color(0xFF7C3AED), Color(0xFF0D9488)],
                  ),
                ),
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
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
                    backgroundColor: AppColors.primarySoft,
                    foregroundColor: AppColors.primary,
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Column(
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
                          const Color(0xFF0F766E),
                          const Color(0xFFECFDF5),
                        ),
                      if (_realRoomNumber != null &&
                          _realRoomNumber!.isNotEmpty)
                        _buildInfoChip(
                          Icons.door_front_door_rounded,
                          isSi ? 'කාමරය $_realRoomNumber' : 'Room $_realRoomNumber',
                          const Color(0xFF4338CA),
                          const Color(0xFFEEF2FF),
                        ),
                      if (_realAge != null)
                        _buildInfoChip(
                          Icons.cake_rounded,
                          isSi ? 'වයස $_realAge' : 'Age $_realAge',
                          const Color(0xFF9D174D),
                          const Color(0xFFFDF2F8),
                        ),
                      if (email.isNotEmpty)
                        _buildInfoChip(
                          Icons.mail_outline_rounded,
                          email,
                          const Color(0xFF475569),
                          const Color(0xFFF1F5F9),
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
            ],
          ),
          if (isElder)
            Material(
              color: const Color(0xFFFFF1F2),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(13),
                side: const BorderSide(color: Color(0xFFFDA4AF), width: 1.4),
              ),
              child: InkWell(
                onTap: () => context.go('/dashboard/station-help'),
                borderRadius: BorderRadius.circular(13),
                hoverColor: const Color(0xFFFFE4E6),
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
                        size: 18,
                        color: Color(0xFFBE123C),
                      ),
                      const SizedBox(width: 7),
                      Text(
                        isSi ? 'සහාය ඇමතුම්' : 'Station Help',
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFFBE123C),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildInfoChip(
    IconData icon,
    String text,
    Color fg,
    Color bg,
  ) {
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
          Text(
            text,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: fg,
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
    return Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 18, color: color),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF1E1B4B),
                ),
              ),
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
      ],
    );
  }

  Widget _buildCardShell({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0), width: 1.4),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1E1B4B).withValues(alpha: 0.04),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _buildLanguageCard(LanguageNotifier lang, bool isSi) {
    return _buildCardShell(
      child: Row(
        children: [
          Expanded(
            child: _buildChoiceTile(
              selected: !isSi,
              accent: const Color(0xFF2563EB),
              title: '🇬🇧  English',
              subtitle: 'English interface & clear voice',
              onTap: () {
                lang.setLanguage(AppLanguage.english);
                _showSavedToast('Language switched to English');
              },
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: _buildChoiceTile(
              selected: isSi,
              accent: const Color(0xFF0D9488),
              title: '🇱🇰  සිංහල',
              subtitle: 'සිංහල අතුරුමුහුණත සහ සිංහල හඬ',
              onTap: () {
                lang.setLanguage(AppLanguage.sinhala);
                _showSavedToast('භාෂාව සිංහල වෙත මාරු කළා');
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDisplayComfortCard(AppSettingsController settings, bool isSi) {
    final scale = settings.textScaleFactor;
    final isNormal = scale < 1.06;
    final isLarge = scale >= 1.06 && scale < 1.17;
    final isXL = scale >= 1.17;

    return _buildCardShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            isSi ? 'තිර තේමාව (Light / Dark Theme)' : 'App Theme (Light / Dark)',
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: Color(0xFF1E1B4B),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _buildChoiceTile(
                  selected: !settings.isDarkMode,
                  accent: const Color(0xFFD97706),
                  title: isSi ? '☀️  දිවා තේමාව (Light)' : '☀️  Light Theme',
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
                child: _buildChoiceTile(
                  selected: settings.isDarkMode,
                  accent: const Color(0xFF4F46E5),
                  title: isSi ? '🌙  රාත්‍රී තේමාව (Dark)' : '🌙  Dark Theme',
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
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Divider(height: 1, color: Color(0xFFF1F5F9)),
          ),
          Text(
            isSi ? 'අකුරු ප්‍රමාණය (Live Text Size)' : 'Text Size (Applies Live)',
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: Color(0xFF1E1B4B),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _buildSegmentButton(
                  selected: isNormal,
                  accent: const Color(0xFF7C3AED),
                  label: isSi ? 'A  සාමාන්‍ය' : 'A  Normal',
                  onTap: () => settings.setTextScaleFactor(1.0),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildSegmentButton(
                  selected: isLarge,
                  accent: const Color(0xFF7C3AED),
                  label: isSi ? 'A+  ලොකු' : 'A+  Large',
                  onTap: () => settings.setTextScaleFactor(1.12),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildSegmentButton(
                  selected: isXL,
                  accent: const Color(0xFF7C3AED),
                  label: isSi ? 'A++  ඉතා ලොකු' : 'A++  Extra Large',
                  onTap: () => settings.setTextScaleFactor(1.22),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Live Preview Box so elders immediately feel the new text size
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: const Color(0xFFF5F3FF),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: const Color(0xFFDDD6FE)),
            ),
            child: Row(
              children: [
                const Icon(
                  LucideIcons.sparkles,
                  size: 17,
                  color: Color(0xFF6D28D9),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    isSi
                        ? 'පෙරදසුන: මෙම අකුරු ප්‍රමාණය ඔබට කියවීමට පහසුද?'
                        : 'Live Preview: Is this text size comfortable to read?',
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF312E81),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Divider(height: 1, color: Color(0xFFF1F5F9)),
          ),
          _buildSwitchRow(
            icon: LucideIcons.sunMedium,
            accent: const Color(0xFFD97706),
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
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Divider(height: 1, color: Color(0xFFF1F5F9)),
          ),
          _buildSwitchRow(
            icon: LucideIcons.contrast,
            accent: const Color(0xFF1E293B),
            title: isSi ? 'ඉහළ පැහැදිලි බව (High Contrast)' : 'High Contrast Reading',
            subtitle: isSi
                ? 'අකුරු තද කළු පැහැයෙන් වඩාත් පැහැදිලිව පෙන්වයි'
                : 'Makes letters darker and sharper across the app',
            value: settings.highContrastMode,
            onChanged: settings.setHighContrastMode,
          ),
        ],
      ),
    );
  }

  Widget _buildElderNotificationsCard(
    AuthState auth,
    AppSettingsController settings,
    bool isSi,
  ) {
    final facility = (_realFacilityName != null && _realFacilityName!.isNotEmpty)
        ? _realFacilityName!
        : (auth.elderHomeName ?? '').trim();

    return _buildCardShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildSwitchRow(
            icon: LucideIcons.users,
            accent: const Color(0xFFDB2777),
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
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Divider(height: 1, color: Color(0xFFF1F5F9)),
          ),
          _buildActionLinkRow(
            icon: Icons.support_agent_rounded,
            accent: const Color(0xFFE11D48),
            title: isSi
                ? 'සත්කාර මධ්‍යස්ථාන සහාය සහ ඇමතුම්'
                : 'Care Station Help & Caregiver Calls',
            subtitle: facility.isNotEmpty
                ? (isSi
                    ? '$facility හි සත්කාරක නිලධාරීන්ගෙන් ඕනෑම වේලාවක උපකාර ලබාගන්න'
                    : 'Reach caregivers or nurses at $facility whenever you need help')
                : (isSi
                    ? 'සත්කාරක නිලධාරීන්ගෙන් හෝ හෙදියන්ගෙන් ඕනෑම වේලාවක උපකාර ලබාගන්න'
                    : 'Reach caregivers or nurses whenever you need assistance'),
            buttonLabel: isSi ? 'සහාය ගන්න' : 'Open Help',
            onTap: () => context.go('/dashboard/station-help'),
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
            side: BorderSide(
              color: accent.withValues(alpha: 0.35),
              width: 1.3,
            ),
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
                  Icon(
                    Icons.arrow_forward_rounded,
                    size: 16,
                    color: accent,
                  ),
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

  Widget _buildFooterActions(AppSettingsController settings, bool isSi) {
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 12,
      children: [
        Material(
          color: const Color(0xFFF8FAFC),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(13),
            side: const BorderSide(color: Color(0xFFCBD5E1), width: 1.4),
          ),
          child: InkWell(
            onTap: () async {
              await settings.resetToRecommendedDefaults();
              _showSavedToast(
                isSi
                    ? 'නිර්දේශිත පහසු සැකසුම් වෙත යළි පිහිටුවා ඇත!'
                    : 'Reset to recommended comfort settings!',
              );
            },
            borderRadius: BorderRadius.circular(13),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    LucideIcons.rotateCcw,
                    size: 16,
                    color: Color(0xFF475569),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    isSi
                        ? 'මුල් සැකසුම් වෙත ගන්න'
                        : 'Reset to Recommended Defaults',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF334155),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Material(
          color: const Color(0xFFFEF2F2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(13),
            side: const BorderSide(color: Color(0xFFFCA5A5), width: 1.4),
          ),
          child: InkWell(
            onTap: () => _confirmLogout(isSi),
            borderRadius: BorderRadius.circular(13),
            hoverColor: const Color(0xFFFEE2E2),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.logout_rounded,
                    size: 17,
                    color: Color(0xFFDC2626),
                  ),
                  const SizedBox(width: 7),
                  Text(
                    isSi ? 'ගිණුමෙන් ඉවත් වන්න' : 'Log Out',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFFDC2626),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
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
      color: selected ? accent.withValues(alpha: 0.09) : const Color(0xFFF8FAFC),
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

/// Gentle, soothing ambient floating animation framing the outer margins
/// of the Settings page. Uses its own StatefulWidget & RepaintBoundary so it
/// is 100% Hot-Reload safe and keeps scrolling silky at 60fps.
class _SettingsAmbientBackdrop extends StatefulWidget {
  const _SettingsAmbientBackdrop();

  @override
  State<_SettingsAmbientBackdrop> createState() =>
      _SettingsAmbientBackdropState();
}

class _SettingsAmbientBackdropState extends State<_SettingsAmbientBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 18),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return CustomPaint(
            painter: _SettingsAmbientPainter(progress: _controller.value),
            size: Size.infinite,
          );
        },
      ),
    );
  }
}

class _SettingsAmbientPainter extends CustomPainter {
  final double progress;

  const _SettingsAmbientPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress * 2 * math.pi;

    // 1. Soft breathing silk-wave aurora curtains hugging the far left & right edges
    _drawSilkWave(
      canvas,
      size,
      isLeft: true,
      phase: t,
      width: 56,
      color: const Color(0xFF7C3AED).withValues(alpha: 0.055),
    );
    _drawSilkWave(
      canvas,
      size,
      isLeft: true,
      phase: t + 1.6,
      width: 34,
      color: const Color(0xFF38BDF8).withValues(alpha: 0.065),
    );
    _drawSilkWave(
      canvas,
      size,
      isLeft: false,
      phase: -t + 0.9,
      width: 56,
      color: const Color(0xFF0D9488).withValues(alpha: 0.055),
    );
    _drawSilkWave(
      canvas,
      size,
      isLeft: false,
      phase: -t + 2.4,
      width: 34,
      color: const Color(0xFFF472B6).withValues(alpha: 0.06),
    );

    // 2. Interlocking rotating pastel precision Settings Gears (Cogs)
    // Top-left meshing pair
    final tlMain = Offset(size.width * 0.048, size.height * 0.17);
    _drawSettingsGear(
      canvas,
      tlMain,
      outerRadius: 27,
      teeth: 8,
      angle: t * 0.5,
      color: const Color(0xFF7C3AED).withValues(alpha: 0.22),
      fillAlpha: 0.07,
    );
    _drawSettingsGear(
      canvas,
      tlMain + const Offset(31, 27),
      outerRadius: 17,
      teeth: 6,
      angle: -t * (0.5 * 8 / 6) + 0.35,
      color: const Color(0xFF3B82F6).withValues(alpha: 0.22),
      fillAlpha: 0.065,
    );

    // Bottom-right meshing pair
    final brMain = Offset(size.width * 0.952, size.height * 0.80);
    _drawSettingsGear(
      canvas,
      brMain,
      outerRadius: 29,
      teeth: 8,
      angle: -t * 0.5,
      color: const Color(0xFF0D9488).withValues(alpha: 0.22),
      fillAlpha: 0.07,
    );
    _drawSettingsGear(
      canvas,
      brMain + const Offset(-32, -28),
      outerRadius: 18,
      teeth: 6,
      angle: t * (0.5 * 8 / 6) + 0.25,
      color: const Color(0xFF8B5CF6).withValues(alpha: 0.22),
      fillAlpha: 0.065,
    );

    // Top-right solo accent gear
    _drawSettingsGear(
      canvas,
      Offset(size.width * 0.952, size.height * 0.20),
      outerRadius: 21,
      teeth: 7,
      angle: t * 0.45,
      color: const Color(0xFF0284C7).withValues(alpha: 0.20),
      fillAlpha: 0.06,
    );

    // Bottom-left solo accent gear
    _drawSettingsGear(
      canvas,
      Offset(size.width * 0.050, size.height * 0.82),
      outerRadius: 22,
      teeth: 7,
      angle: -t * 0.45,
      color: const Color(0xFFDB2777).withValues(alpha: 0.19),
      fillAlpha: 0.055,
    );

    // 3. Minimalist gliding Comfort-Slider & Toggle motifs along side margins
    _drawGlidingTogglePill(
      canvas,
      Offset(
        size.width * 0.048,
        size.height * 0.47 + math.sin(t) * 8,
      ),
      width: 44,
      height: 20,
      knobPos: 0.5 + 0.5 * math.sin(t * 2.0),
      color: const Color(0xFF7C3AED),
    );
    _drawGlidingSliderBar(
      canvas,
      Offset(
        size.width * 0.052,
        size.height * 0.61 + math.cos(t * 1.1) * 7,
      ),
      width: 48,
      knobPos: 0.5 + 0.42 * math.cos(t * 1.5 + 0.8),
      color: const Color(0xFF0D9488),
    );
    _drawGlidingTogglePill(
      canvas,
      Offset(
        size.width * 0.952,
        size.height * 0.44 + math.cos(t * 1.1) * 8,
      ),
      width: 44,
      height: 20,
      knobPos: 0.5 + 0.5 * math.cos(t * 2.0 + 1.2),
      color: const Color(0xFF0D9488),
    );
    _drawGlidingSliderBar(
      canvas,
      Offset(
        size.width * 0.948,
        size.height * 0.58 + math.sin(t * 1.2) * 7,
      ),
      width: 48,
      knobPos: 0.5 + 0.42 * math.sin(t * 1.5 + 2.1),
      color: const Color(0xFFDB2777),
    );
  }

  void _drawSilkWave(
    Canvas canvas,
    Size size, {
    required bool isLeft,
    required double phase,
    required double width,
    required Color color,
  }) {
    final path = Path();
    final edgeX = isLeft ? 0.0 : size.width;
    final dir = isLeft ? 1.0 : -1.0;
    path.moveTo(edgeX, 0);
    const steps = 32;
    for (int i = 0; i <= steps; i++) {
      final frac = i / steps;
      final y = size.height * frac;
      final swell = width * (0.55 + 0.45 * math.sin(frac * math.pi * 2.5 + phase)) +
          math.cos(frac * math.pi * 1.5 - phase * 0.8) * 10.0;
      path.lineTo(edgeX + swell * dir, y);
    }
    path.lineTo(edgeX, size.height);
    path.close();

    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.fill,
    );
  }

  void _drawSettingsGear(
    Canvas canvas,
    Offset center, {
    required double outerRadius,
    required int teeth,
    required double angle,
    required Color color,
    required double fillAlpha,
  }) {
    final innerR = outerRadius * 0.76;
    final hubR = outerRadius * 0.36;
    final step = (2 * math.pi) / teeth;

    final path = Path();
    for (int i = 0; i < teeth; i++) {
      final a0 = angle + i * step;
      final a1 = a0 + step * 0.22;
      final a2 = a0 + step * 0.48;
      final a3 = a0 + step * 0.70;

      final p0 = Offset(
        center.dx + math.cos(a0) * innerR,
        center.dy + math.sin(a0) * innerR,
      );
      final p1 = Offset(
        center.dx + math.cos(a1) * outerRadius,
        center.dy + math.sin(a1) * outerRadius,
      );
      final p2 = Offset(
        center.dx + math.cos(a2) * outerRadius,
        center.dy + math.sin(a2) * outerRadius,
      );
      final p3 = Offset(
        center.dx + math.cos(a3) * innerR,
        center.dy + math.sin(a3) * innerR,
      );

      if (i == 0) {
        path.moveTo(p0.dx, p0.dy);
      } else {
        path.lineTo(p0.dx, p0.dy);
      }
      path.lineTo(p1.dx, p1.dy);
      path.lineTo(p2.dx, p2.dy);
      path.lineTo(p3.dx, p3.dy);
    }
    path.close();

    // Cut out center circular hub using even-odd fill rule
    path.addOval(Rect.fromCircle(center: center, radius: hubR));
    path.fillType = PathFillType.evenOdd;

    canvas.drawPath(
      path,
      Paint()
        ..color = color.withValues(alpha: fillAlpha)
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeJoin = StrokeJoin.round,
    );
  }

  void _drawGlidingTogglePill(
    Canvas canvas,
    Offset center, {
    required double width,
    required double height,
    required double knobPos,
    required Color color,
  }) {
    final rect = Rect.fromCenter(center: center, width: width, height: height);
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(height / 2));

    canvas.drawRRect(
      rrect,
      Paint()
        ..color = color.withValues(alpha: 0.08 + 0.07 * knobPos)
        ..style = PaintingStyle.fill,
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = color.withValues(alpha: 0.24)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    final knobR = height * 0.34;
    final minX = rect.left + height * 0.5;
    final maxX = rect.right - height * 0.5;
    final kx = minX + (maxX - minX) * knobPos.clamp(0.0, 1.0);

    canvas.drawCircle(
      Offset(kx, center.dy),
      knobR,
      Paint()..color = color.withValues(alpha: 0.34),
    );
  }

  void _drawGlidingSliderBar(
    Canvas canvas,
    Offset center, {
    required double width,
    required double knobPos,
    required Color color,
  }) {
    final left = center.dx - width / 2;
    final right = center.dx + width / 2;
    final kx = left + width * knobPos.clamp(0.0, 1.0);

    // Base track
    canvas.drawLine(
      Offset(left, center.dy),
      Offset(right, center.dy),
      Paint()
        ..color = color.withValues(alpha: 0.16)
        ..strokeWidth = 3.0
        ..strokeCap = StrokeCap.round,
    );
    // Active filled segment
    canvas.drawLine(
      Offset(left, center.dy),
      Offset(kx, center.dy),
      Paint()
        ..color = color.withValues(alpha: 0.32)
        ..strokeWidth = 3.0
        ..strokeCap = StrokeCap.round,
    );
    // Slider thumb
    canvas.drawCircle(
      Offset(kx, center.dy),
      5.5,
      Paint()..color = Colors.white.withValues(alpha: 0.85),
    );
    canvas.drawCircle(
      Offset(kx, center.dy),
      5.5,
      Paint()
        ..color = color.withValues(alpha: 0.38)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );
  }

  @override
  bool shouldRepaint(covariant _SettingsAmbientPainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}
