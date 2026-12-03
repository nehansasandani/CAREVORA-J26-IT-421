import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/config/app_config.dart';
import '../../../../core/theme/app_colors.dart';
import 'face_capture_dialog.dart';

class RegisterDialog extends StatefulWidget {
  const RegisterDialog({super.key});

  @override
  State<RegisterDialog> createState() => _RegisterDialogState();
}

class _RegisterDialogState extends State<RegisterDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _newFacilityNameController = TextEditingController();
  final _newFacilityAddressController = TextEditingController();
  final _roomNumberController = TextEditingController();
  final _ageController = TextEditingController();
  final _educationYearsController = TextEditingController();

  // Nullable fields for hot-reload safety on an already-mounted dialog
  TextEditingController? _homeContactEmailController;
  TextEditingController? _homeContactPhoneController;
  bool? _registerHomeTab;
  bool? _lastRegisteredHomeOnly;
  String? _lastRegisteredHomeCode;
  String? _lastRegisteredHomeName;
  String? _errorMessage;

  TextEditingController get _contactEmailCtrl =>
      _homeContactEmailController ??= TextEditingController();
  TextEditingController get _contactPhoneCtrl =>
      _homeContactPhoneController ??= TextEditingController();
  bool get _isHomeOnlyMode => _registerHomeTab ?? false;

  Uint8List? _avatarBytes;
  String? _avatarBase64;
  Uint8List? _faceBytes;
  String? _faceBase64;
  final ImagePicker _imagePicker = ImagePicker();

  String _selectedRole = 'CAREGIVER'; // CAREGIVER, ELDER, DOCTOR
  int? _selectedElderHomeId = 1;
  String? _selectedElderHomeName = 'Serene Valley Senior Living';

  List<Map<String, dynamic>> _elderHomes = [
    {'id': 1, 'name': 'Serene Valley Senior Living', 'code': 'SV-101'},
    {'id': 2, 'name': 'Golden Sunset Eldercare', 'code': 'GS-202'},
    {'id': 3, 'name': 'Lotus Care Senior Home', 'code': 'LOT-861'},
  ];

  bool _isLoading = false;
  bool _isSuccess = false;
  bool _hasSubmittedOnce = false;
  String? _successMessage;
  bool? _obscurePassword;

  bool get _isPasswordObscured => _obscurePassword ?? true;

  @override
  void initState() {
    super.initState();
    _fetchElderHomes();
  }

  Future<void> _fetchElderHomes({int? preferSelectId}) async {
    try {
      final res = await http
          .get(Uri.parse('${AppConfig.backendBaseUrl}/api/elder-homes'))
          .timeout(const Duration(seconds: 4));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        final list = decoded['data'] as List?;
        if (list != null && list.isNotEmpty) {
          if (mounted) {
            setState(() {
              _elderHomes = list
                  .map((e) => {
                        'id': e['id'] as int,
                        'name': e['name'] as String,
                        'code': e['facilityCode'] as String? ?? '',
                      })
                  .toList();
              if (preferSelectId != null &&
                  _elderHomes.any((h) => h['id'] == preferSelectId)) {
                final match =
                    _elderHomes.firstWhere((h) => h['id'] == preferSelectId);
                _selectedElderHomeId = match['id'] as int;
                _selectedElderHomeName = match['name'] as String;
              } else if (_elderHomes.isNotEmpty &&
                  !_elderHomes.any((h) => h['id'] == _selectedElderHomeId)) {
                _selectedElderHomeId = _elderHomes.first['id'] as int;
                _selectedElderHomeName = _elderHomes.first['name'] as String;
              }
            });
          }
        }
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _newFacilityNameController.dispose();
    _newFacilityAddressController.dispose();
    _roomNumberController.dispose();
    _ageController.dispose();
    _educationYearsController.dispose();
    _homeContactEmailController?.dispose();
    _homeContactPhoneController?.dispose();
    super.dispose();
  }

  Future<void> _pickAvatar([ImageSource source = ImageSource.gallery]) async {
    try {
      final XFile? image = await _imagePicker.pickImage(
        source: source,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 85,
      );
      if (image != null) {
        final bytes = await image.readAsBytes();
        setState(() {
          _avatarBytes = bytes;
          _avatarBase64 = 'data:image/jpeg;base64,${base64Encode(bytes)}';
        });
      }
    } catch (e) {
      debugPrint('Error picking avatar image: $e');
    }
  }

  void _clearAvatar() {
    setState(() {
      _avatarBytes = null;
      _avatarBase64 = null;
    });
  }

  Future<void> _captureFaceForLogin() async {
    final result = await FaceCaptureDialog.openForEnrollment(context);
    if (result != null && mounted) {
      setState(() {
        _faceBytes = result.bytes;
        _faceBase64 = result.base64DataUrl;
        _errorMessage = null;
      });
    }
  }

  void _clearFaceCapture() {
    setState(() {
      _faceBytes = null;
      _faceBase64 = null;
    });
  }

  void _showImageSourceModal() {
    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 18),
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const Text(
                'Upload Profile Picture',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Select a photo for your ${_selectedRole.toLowerCase()} profile',
                style: const TextStyle(fontSize: 12, color: AppColors.body),
              ),
              const SizedBox(height: 18),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.primarySoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    LucideIcons.image,
                    color: AppColors.primary,
                    size: 20,
                  ),
                ),
                title: const Text(
                  'Choose from Gallery / Files',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                subtitle: const Text(
                  'Select a JPG or PNG image',
                  style: TextStyle(fontSize: 11),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickAvatar(ImageSource.gallery);
                },
              ),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.primarySoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    LucideIcons.camera,
                    color: AppColors.primary,
                    size: 20,
                  ),
                ),
                title: const Text(
                  'Take Photo with Camera',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                subtitle: const Text(
                  'Capture live portrait',
                  style: TextStyle(fontSize: 11),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickAvatar(ImageSource.camera);
                },
              ),
              if (_avatarBytes != null) ...[
                const Divider(),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.riskHighBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      LucideIcons.trash2,
                      color: AppColors.riskHigh,
                      size: 20,
                    ),
                  ),
                  title: const Text(
                    'Remove Photo',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      color: AppColors.riskHigh,
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    _clearAvatar();
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _switchMode(bool homeOnly) {
    if (_isHomeOnlyMode == homeOnly) return;
    setState(() {
      _registerHomeTab = homeOnly;
      _hasSubmittedOnce = false;
      _errorMessage = null;
    });
  }

  /// Registers ONLY a new Elder Home facility via POST /api/elder-homes/register
  Future<void> _handleRegisterElderHomeOnly() async {
    setState(() {
      _hasSubmittedOnce = true;
      _errorMessage = null;
    });
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    final homeName = _newFacilityNameController.text.trim();
    final address = _newFacilityAddressController.text.trim();
    final contactEmail = _contactEmailCtrl.text.trim();
    final contactPhone = _contactPhoneCtrl.text.trim();

    int? createdId;
    String createdName = homeName;
    String? createdCode;

    try {
      final regHomeRes = await http
          .post(
            Uri.parse('${AppConfig.backendBaseUrl}/api/elder-homes/register'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'name': homeName,
              'address': address.isEmpty ? 'Colombo, Sri Lanka' : address,
              if (contactEmail.isNotEmpty) 'contactEmail': contactEmail,
              if (contactPhone.isNotEmpty) 'contactPhone': contactPhone,
            }),
          )
          .timeout(const Duration(seconds: 6));

      if (regHomeRes.statusCode == 200) {
        final decoded = jsonDecode(regHomeRes.body);
        final data = decoded['data'];
        if (data != null && data['id'] != null) {
          createdId = (data['id'] as num).toInt();
          createdName = (data['name'] as String?) ?? homeName;
          createdCode = data['facilityCode'] as String?;
        }
      } else {
        String msg = 'Could not register elder home (HTTP ${regHomeRes.statusCode}).';
        try {
          final decoded = jsonDecode(regHomeRes.body);
          if (decoded is Map && decoded['message'] != null) {
            msg = decoded['message'].toString();
          }
        } catch (_) {}
        if (mounted) {
          setState(() {
            _isLoading = false;
            _errorMessage = msg;
          });
        }
        return;
      }
    } catch (_) {}

    // Refresh homes list and pre-select the newly created home
    await _fetchElderHomes(preferSelectId: createdId);

    if (mounted) {
      setState(() {
        _isLoading = false;
        _isSuccess = true;
        _lastRegisteredHomeOnly = true;
        _lastRegisteredHomeName = createdName;
        _lastRegisteredHomeCode = createdCode;
        _successMessage =
            'Elder Home "$createdName" has been registered successfully. You can now assign Caregivers and Elders to this facility.';
      });
    }
  }

  /// Registers a User (Caregiver, Elder, or Doctor) via POST /api/auth/register
  Future<void> _handleRegisterUser() async {
    setState(() {
      _hasSubmittedOnce = true;
      _errorMessage = null;
    });
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    final int? elderHomeIdToAssign = _selectedElderHomeId;
    final String assignedHomeName = _selectedElderHomeName ?? 'Facility';

    try {
      final reqBody = <String, dynamic>{
        'fullName': _nameController.text.trim(),
        'email': _emailController.text.trim().toLowerCase(),
        'password': _passwordController.text.trim(),
        'role': _selectedRole,
      };

      if (_avatarBase64 != null && _avatarBase64!.isNotEmpty) {
        reqBody['avatarUrl'] = _avatarBase64;
      }
      if (_faceBase64 != null && _faceBase64!.isNotEmpty) {
        reqBody['faceImageBase64'] = _faceBase64;
      }

      if (_selectedRole == 'CAREGIVER' || _selectedRole == 'ELDER') {
        reqBody['elderHomeId'] = elderHomeIdToAssign;
      }
      if (_selectedRole == 'ELDER') {
        reqBody['roomNumber'] = _roomNumberController.text.trim().isEmpty
            ? '101'
            : _roomNumberController.text.trim();
        final ageVal = int.tryParse(_ageController.text.trim());
        reqBody['age'] = ageVal ?? 75;
        final eduVal = int.tryParse(_educationYearsController.text.trim());
        reqBody['educationYears'] = eduVal ?? 12;
      }

      final res = await http
          .post(
            Uri.parse('${AppConfig.backendBaseUrl}/api/auth/register'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(reqBody),
          )
          .timeout(Duration(seconds: _faceBase64 != null ? 14 : 6));

      if (res.statusCode != 200 && res.statusCode != 201) {
        String msg = 'Registration failed (HTTP ${res.statusCode}).';
        try {
          final decoded = jsonDecode(res.body);
          if (decoded is Map && decoded['message'] != null) {
            msg = decoded['message'].toString();
          }
        } catch (_) {}
        if (mounted) {
          setState(() {
            _isLoading = false;
            _errorMessage = msg;
          });
        }
        return;
      }
    } catch (_) {
      if (_faceBase64 != null && mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage =
              'Could not reach server to save your Face Login profile. Please ensure the backend is running.';
        });
        return;
      }
    }

    if (mounted) {
      final faceNote = _faceBase64 != null
          ? ' Face Login is enabled — you can now sign in with your face!'
          : '';
      setState(() {
        _isLoading = false;
        _isSuccess = true;
        _lastRegisteredHomeOnly = false;
        _successMessage = (_selectedRole == 'DOCTOR'
                ? 'Registered as Doctor with global clinical access across all elder homes.'
                : 'Registered as ${_selectedRole.toLowerCase()} assigned to $assignedHomeName.') +
            faceNote;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;
    final maxDialogHeight = (screenHeight * 0.90).clamp(440.0, 820.0);

    return Dialog(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: _isSuccess ? 490 : 700,
          maxHeight: maxDialogHeight,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xFFFCFBFF),
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF1E1B4B).withValues(alpha: 0.24),
                blurRadius: 36,
                offset: const Offset(0, 14),
              ),
            ],
          ),
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: const Color(0xFFDDD6FE).withValues(alpha: 0.9),
              width: 1.5,
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: _isSuccess ? _buildSuccessView() : _buildStructuredFormView(),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // CLEAN DUAL-TAB FORM: REGISTER USER  |  REGISTER ELDER HOME
  // ---------------------------------------------------------------------------
  Widget _buildStructuredFormView() {
    final bool homeOnly = _isHomeOnlyMode;

    return Form(
      key: _formKey,
      autovalidateMode: _hasSubmittedOnce
          ? AutovalidateMode.onUserInteraction
          : AutovalidateMode.disabled,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 1. Pinned Aurora Header + Clean Mode Switcher
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(24, 18, 18, 16),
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.28),
                        ),
                      ),
                      child: Icon(
                        homeOnly ? LucideIcons.building2 : LucideIcons.userPlus,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            homeOnly
                                ? 'Register Elder Home'
                                : 'Register User Account',
                            style: const TextStyle(
                              fontSize: 18.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            homeOnly
                                ? 'Add a new elder care facility to Carevora'
                                : 'Create a Caregiver, Elder, or Doctor account',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFFE9E5FF),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Material(
                      color: Colors.white.withValues(alpha: 0.16),
                      shape: const CircleBorder(),
                      child: IconButton(
                        icon: const Icon(
                          Icons.close_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                        tooltip: 'Close',
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Top Mode Tabs: Register User vs Register Elder Home
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.24),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _buildHeaderModeTab(
                          label: 'Register User',
                          icon: LucideIcons.userPlus,
                          active: !homeOnly,
                          onTap: () => _switchMode(false),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _buildHeaderModeTab(
                          label: 'Register Elder Home',
                          icon: LucideIcons.building2,
                          active: homeOnly,
                          onTap: () => _switchMode(true),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // 2. Scrollable Clean Body
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_errorMessage != null) ...[
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 14),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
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
                            LucideIcons.alertCircle,
                            size: 16,
                            color: AppColors.riskHigh,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.riskHigh,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  if (homeOnly)
                    _buildElderHomeOnlyFormBody()
                  else
                    _buildUserRegistrationFormBody(),
                ],
              ),
            ),
          ),

          // 3. Pinned Sticky Footer (Always visible & never clipped!)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(24, 14, 24, 16),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(
                top: BorderSide(color: Color(0xFFEDE9FE), width: 1.2),
              ),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isCompact = constraints.maxWidth < 460;

                final loginLink = Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Text(
                      'Already registered? ',
                      style: TextStyle(fontSize: 12.5, color: AppColors.body),
                    ),
                    InkWell(
                      onTap: () => Navigator.of(context).pop(),
                      borderRadius: BorderRadius.circular(6),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 2,
                          vertical: 2,
                        ),
                        child: Text(
                          'Return to Login',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF4F46E5),
                          ),
                        ),
                      ),
                    ),
                  ],
                );

                final submitBtn = Container(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [
                        Color(0xFF4F46E5),
                        Color(0xFF6D28D9),
                        Color(0xFF0D9488),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF4F46E5).withValues(alpha: 0.28),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: _isLoading
                          ? null
                          : (homeOnly
                              ? _handleRegisterElderHomeOnly
                              : _handleRegisterUser),
                      borderRadius: BorderRadius.circular(14),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 22,
                          vertical: 12.5,
                        ),
                        child: Row(
                          mainAxisSize: isCompact
                              ? MainAxisSize.max
                              : MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (_isLoading) ...[
                              const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(width: 9),
                              Text(
                                homeOnly
                                    ? 'Registering Home...'
                                    : 'Registering...',
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ] else ...[
                              Icon(
                                homeOnly
                                    ? LucideIcons.building2
                                    : LucideIcons.userCheck,
                                size: 16,
                                color: Colors.white,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                homeOnly
                                    ? 'Register Elder Home'
                                    : 'Complete Registration',
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                );

                if (isCompact) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      submitBtn,
                      const SizedBox(height: 10),
                      Center(child: loginLink),
                    ],
                  );
                }

                return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    loginLink,
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton(
                          onPressed: () => Navigator.of(context).pop(),
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.body,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                          ),
                          child: const Text(
                            'Cancel',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        submitBtn,
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // TAB 2 BODY: STANDALONE ELDER HOME REGISTRATION (NO ACCOUNT DETAILS!)
  // ---------------------------------------------------------------------------
  Widget _buildElderHomeOnlyFormBody() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionCard(
          stepNumber: '1',
          title: 'Elder Home Facility Details',
          subtitle:
              'Register the elder care home first — Caregivers and Elders can join it immediately after',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final isWide = constraints.maxWidth >= 480;
                  final nameField = _buildLabeledInput(
                    label: 'Elder Home Name',
                    required: true,
                    controller: _newFacilityNameController,
                    hintText: 'e.g. Blossom Elder Sanctuary',
                    icon: LucideIcons.building,
                    textInputAction: TextInputAction.next,
                    validator: (v) =>
                        (_isHomeOnlyMode && (v == null || v.trim().isEmpty))
                            ? 'Please enter the elder home name.'
                            : null,
                  );
                  final addressField = _buildLabeledInput(
                    label: 'Address / Location',
                    required: false,
                    controller: _newFacilityAddressController,
                    hintText: 'e.g. 50 Park Lane, Kandy',
                    icon: LucideIcons.mapPin,
                    textInputAction: TextInputAction.next,
                  );

                  if (isWide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: nameField),
                        const SizedBox(width: 14),
                        Expanded(child: addressField),
                      ],
                    );
                  }
                  return Column(
                    children: [
                      nameField,
                      const SizedBox(height: 12),
                      addressField,
                    ],
                  );
                },
              ),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, constraints) {
                  final isWide = constraints.maxWidth >= 480;
                  final contactEmailField = _buildLabeledInput(
                    label: 'Facility Contact Email (Optional)',
                    required: false,
                    controller: _contactEmailCtrl,
                    hintText: 'e.g. info@blossomcare.lk',
                    icon: LucideIcons.mail,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    validator: (v) {
                      if (_isHomeOnlyMode &&
                          v != null &&
                          v.trim().isNotEmpty) {
                        final regex = RegExp(
                          r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
                        );
                        if (!regex.hasMatch(v.trim())) {
                          return 'Enter a valid email address.';
                        }
                      }
                      return null;
                    },
                  );
                  final contactPhoneField = _buildLabeledInput(
                    label: 'Contact Phone (Optional)',
                    required: false,
                    controller: _contactPhoneCtrl,
                    hintText: 'e.g. +94 11 234 5678',
                    icon: LucideIcons.phone,
                    keyboardType: TextInputType.phone,
                    textInputAction: TextInputAction.done,
                  );

                  if (isWide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: contactEmailField),
                        const SizedBox(width: 14),
                        Expanded(child: contactPhoneField),
                      ],
                    );
                  }
                  return Column(
                    children: [
                      contactEmailField,
                      const SizedBox(height: 12),
                      contactPhoneField,
                    ],
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFF5F3FF),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFDDD6FE)),
          ),
          child: const Row(
            children: [
              Icon(
                LucideIcons.sparkles,
                size: 18,
                color: Color(0xFF4F46E5),
              ),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'A unique facility code is generated automatically. Once registered, this elder home will appear right away in the "Register User" dropdown.',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF312E81),
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // TAB 1 BODY: USER ACCOUNT REGISTRATION (CAREGIVER / ELDER / DOCTOR)
  // ---------------------------------------------------------------------------
  Widget _buildUserRegistrationFormBody() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // STEP 1: Role Selection
        _buildSectionCard(
          stepNumber: '1',
          title: 'Select Account Role',
          subtitle: 'Choose how this person will use Carevora',
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isNarrow = constraints.maxWidth < 460;
              final pills = [
                _buildRoleCard(
                  roleKey: 'CAREGIVER',
                  title: 'Caregiver',
                  caption: 'Manage residents & daily care',
                  icon: LucideIcons.heartHandshake,
                ),
                _buildRoleCard(
                  roleKey: 'ELDER',
                  title: 'Elder',
                  caption: 'Wellness & memory check-ins',
                  icon: LucideIcons.user,
                ),
                _buildRoleCard(
                  roleKey: 'DOCTOR',
                  title: 'Doctor',
                  caption: 'Clinical access to all homes',
                  icon: LucideIcons.stethoscope,
                ),
              ];
              if (isNarrow) {
                return Column(
                  children: [
                    pills[0],
                    const SizedBox(height: 8),
                    pills[1],
                    const SizedBox(height: 8),
                    pills[2],
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: pills[0]),
                  const SizedBox(width: 10),
                  Expanded(child: pills[1]),
                  const SizedBox(width: 10),
                  Expanded(child: pills[2]),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 14),

        // STEP 2: Elder Home Facility Selection (Caregiver / Elder) OR Doctor Note
        if (_selectedRole == 'CAREGIVER' || _selectedRole == 'ELDER') ...[
          _buildSectionCard(
            stepNumber: '2',
            title: 'Select Elder Home Facility',
            subtitle: _selectedRole == 'CAREGIVER'
                ? 'Caregiver will manage residents belonging to this elder home'
                : 'Elder will be registered under this facility for private tracking',
            trailing: OutlinedButton.icon(
              onPressed: () => _switchMode(true),
              icon: const Icon(LucideIcons.plus, size: 14),
              label: const Text(
                'Register New Home',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF4F46E5),
                side: const BorderSide(color: Color(0xFFC7D2FE)),
                backgroundColor: const Color(0xFFF5F3FF),
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 7,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            child: _buildExistingFacilityDropdown(),
          ),
          const SizedBox(height: 14),
        ] else ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFF0FDFA),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: const Color(0xFF99F6E4),
                width: 1.2,
              ),
            ),
            child: const Row(
              children: [
                Icon(
                  LucideIcons.shieldCheck,
                  size: 20,
                  color: Color(0xFF0D9488),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Doctor accounts automatically receive clinical oversight across all registered elder homes — no single facility assignment required.',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF115E59),
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],

        // STEP 3: Account & Profile Details
        _buildSectionCard(
          stepNumber: _selectedRole == 'DOCTOR' ? '2' : '3',
          title: 'Account & Profile Details',
          subtitle: 'Enter sign-in details and optional profile photo',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildCompactAvatarRow(),
              const SizedBox(height: 12),
              _buildFaceLoginSetupRow(),
              const SizedBox(height: 16),

              LayoutBuilder(
                builder: (context, constraints) {
                  final isWide = constraints.maxWidth >= 500;
                  final nameField = _buildLabeledInput(
                    label: 'Full Name',
                    required: true,
                    controller: _nameController,
                    hintText: _selectedRole == 'DOCTOR'
                        ? 'e.g. Dr. Nimal Fernando'
                        : 'e.g. Malini Bandara',
                    icon: LucideIcons.user,
                    textInputAction: TextInputAction.next,
                    validator: (v) =>
                        (!_isHomeOnlyMode && (v == null || v.trim().isEmpty))
                            ? 'Please enter full name.'
                            : null,
                  );

                  final emailField = _buildLabeledInput(
                    label: 'Email Address',
                    required: true,
                    controller: _emailController,
                    hintText: 'e.g. user@carevora.com',
                    icon: LucideIcons.mail,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    validator: (v) {
                      if (_isHomeOnlyMode) return null;
                      if (v == null || v.trim().isEmpty) {
                        return 'Please enter email address.';
                      }
                      final regex = RegExp(
                        r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
                      );
                      if (!regex.hasMatch(v.trim())) {
                        return 'Enter a valid email address.';
                      }
                      return null;
                    },
                  );

                  if (isWide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: nameField),
                        const SizedBox(width: 14),
                        Expanded(child: emailField),
                      ],
                    );
                  }
                  return Column(
                    children: [
                      nameField,
                      const SizedBox(height: 12),
                      emailField,
                    ],
                  );
                },
              ),
              const SizedBox(height: 14),

              _buildLabeledInput(
                label: 'Password',
                required: true,
                controller: _passwordController,
                hintText: 'Create a password (min. 6 characters)',
                icon: LucideIcons.lock,
                obscureText: _isPasswordObscured,
                textInputAction: _selectedRole == 'ELDER'
                    ? TextInputAction.next
                    : TextInputAction.done,
                suffixIcon: IconButton(
                  onPressed: () {
                    setState(() {
                      _obscurePassword = !_isPasswordObscured;
                    });
                  },
                  icon: Icon(
                    _isPasswordObscured ? LucideIcons.eye : LucideIcons.eyeOff,
                    size: 17,
                    color: AppColors.muted,
                  ),
                  tooltip:
                      _isPasswordObscured ? 'Show password' : 'Hide password',
                ),
                validator: (v) => (!_isHomeOnlyMode && (v == null || v.length < 6))
                    ? 'Password must be at least 6 characters.'
                    : null,
              ),

              if (_selectedRole == 'ELDER') ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF5F3FF),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFDDD6FE)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(
                            LucideIcons.bed,
                            size: 15,
                            color: Color(0xFF4F46E5),
                          ),
                          SizedBox(width: 6),
                          Text(
                            'Resident Profile Details',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF312E81),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final isWide = constraints.maxWidth >= 460;
                          final roomField = _buildLabeledInput(
                            label: 'Room No.',
                            required: false,
                            controller: _roomNumberController,
                            hintText: 'e.g. 104',
                            icon: LucideIcons.doorOpen,
                            textInputAction: TextInputAction.next,
                          );
                          final ageField = _buildLabeledInput(
                            label: 'Age (Years)',
                            required: true,
                            controller: _ageController,
                            hintText: 'e.g. 75',
                            icon: LucideIcons.calendar,
                            keyboardType: TextInputType.number,
                            textInputAction: TextInputAction.next,
                            validator: (v) {
                              if (!_isHomeOnlyMode &&
                                  _selectedRole == 'ELDER') {
                                if (v == null || v.trim().isEmpty) {
                                  return 'Enter age.';
                                }
                                final val = int.tryParse(v.trim());
                                if (val == null || val < 1 || val > 130) {
                                  return '1–130 yrs.';
                                }
                              }
                              return null;
                            },
                          );
                          final eduField = _buildLabeledInput(
                            label: 'Education (Yrs)',
                            required: true,
                            controller: _educationYearsController,
                            hintText: 'e.g. 12',
                            icon: LucideIcons.graduationCap,
                            keyboardType: TextInputType.number,
                            textInputAction: TextInputAction.done,
                            validator: (v) {
                              if (!_isHomeOnlyMode &&
                                  _selectedRole == 'ELDER') {
                                if (v == null || v.trim().isEmpty) {
                                  return 'Enter years.';
                                }
                                final val = int.tryParse(v.trim());
                                if (val == null || val < 0 || val > 40) {
                                  return '0–40 yrs.';
                                }
                              }
                              return null;
                            },
                          );

                          if (isWide) {
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: roomField),
                                const SizedBox(width: 10),
                                Expanded(child: ageField),
                                const SizedBox(width: 10),
                                Expanded(child: eduField),
                              ],
                            );
                          }
                          return Column(
                            children: [
                              roomField,
                              const SizedBox(height: 10),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: ageField),
                                  const SizedBox(width: 10),
                                  Expanded(child: eduField),
                                ],
                              ),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // CLEAN SECTION CARD & COMPONENT BUILDERS
  // ---------------------------------------------------------------------------
  Widget _buildHeaderModeTab({
    required String label,
    required IconData icon,
    required bool active,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 12),
        decoration: BoxDecoration(
          color: active ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.10),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 15,
              color: active ? const Color(0xFF4F46E5) : Colors.white,
            ),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: active ? const Color(0xFF1E1B4B) : Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionCard({
    required String stepNumber,
    required String title,
    required String subtitle,
    required Widget child,
    Widget? trailing,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE8E1FA), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF4F46E5).withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 26,
                    height: 26,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: const Color(0xFF4F46E5),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      stepNumber,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: AppColors.navy,
                          ),
                        ),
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
                ],
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }

  Widget _buildRoleCard({
    required String roleKey,
    required String title,
    required String caption,
    required IconData icon,
  }) {
    final isSelected = _selectedRole == roleKey;
    return InkWell(
      onTap: () => setState(() => _selectedRole = roleKey),
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          gradient: isSelected
              ? const LinearGradient(
                  colors: [Color(0xFF4F46E5), Color(0xFF6D28D9)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                )
              : null,
          color: isSelected ? null : const Color(0xFFFAF9FF),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color:
                isSelected ? const Color(0xFF4F46E5) : const Color(0xFFE2D9FA),
            width: isSelected ? 1.8 : 1.2,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: const Color(0xFF4F46E5).withValues(alpha: 0.24),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: isSelected
                    ? Colors.white.withValues(alpha: 0.20)
                    : const Color(0xFFEDE9FE),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                icon,
                size: 18,
                color: isSelected ? Colors.white : const Color(0xFF4F46E5),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: isSelected ? Colors.white : AppColors.navy,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    caption,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      color: isSelected
                          ? Colors.white.withValues(alpha: 0.88)
                          : AppColors.muted,
                      height: 1.25,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExistingFacilityDropdown() {
    final bool validSelected =
        _elderHomes.any((h) => h['id'] == _selectedElderHomeId);
    final int? effectiveValue = validSelected
        ? _selectedElderHomeId
        : (_elderHomes.isNotEmpty ? _elderHomes.first['id'] as int : null);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFFFAF9FF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFDCD3F8), width: 1.2),
      ),
      child: Row(
        children: [
          const Icon(
            LucideIcons.building2,
            size: 17,
            color: Color(0xFF4F46E5),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: DropdownButtonHideUnderline(
              child: DropdownButton<int>(
                value: effectiveValue,
                isExpanded: true,
                dropdownColor: Colors.white,
                icon: const Icon(
                  LucideIcons.chevronDown,
                  size: 18,
                  color: AppColors.navy,
                ),
                items: _elderHomes.map((home) {
                  final code = (home['code'] as String? ?? '').trim();
                  return DropdownMenuItem<int>(
                    value: home['id'] as int,
                    child: Text(
                      code.isNotEmpty
                          ? '${home['name']} ($code)'
                          : '${home['name']}',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.navy,
                      ),
                    ),
                  );
                }).toList(),
                onChanged: (val) {
                  if (val != null) {
                    setState(() {
                      _selectedElderHomeId = val;
                      final found = _elderHomes.firstWhere(
                        (h) => h['id'] == val,
                        orElse: () => {'name': ''},
                      );
                      _selectedElderHomeName = found['name'] as String;
                    });
                  }
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFaceLoginSetupRow() {
    final isElder = _selectedRole == 'ELDER';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: _faceBytes != null
            ? const Color(0xFFF0FDF4)
            : const Color(0xFFF0FDFA),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: _faceBytes != null
              ? AppColors.riskLow.withValues(alpha: 0.5)
              : const Color(0xFF99F6E4),
        ),
      ),
      child: Row(
        children: [
          InkWell(
            onTap: _captureFaceForLogin,
            borderRadius: BorderRadius.circular(30),
            child: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _faceBytes != null
                    ? AppColors.riskLowBg
                    : const Color(0xFFCCFBF1),
                border: Border.all(
                  color: _faceBytes != null
                      ? AppColors.riskLow
                      : const Color(0xFF0D9488),
                  width: 1.8,
                ),
              ),
              child: ClipOval(
                child: _faceBytes != null
                    ? Image.memory(
                        _faceBytes!,
                        width: 48,
                        height: 48,
                        fit: BoxFit.cover,
                      )
                    : const Icon(
                        LucideIcons.scanFace,
                        size: 22,
                        color: Color(0xFF0D9488),
                      ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    const Text(
                      'Face Recognition Login',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.navy,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: _faceBytes != null
                            ? AppColors.riskLowBg
                            : const Color(0xFFCCFBF1),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        _faceBytes != null
                            ? 'Face Ready'
                            : (isElder ? 'Recommended' : 'Optional'),
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: _faceBytes != null
                              ? AppColors.riskLow
                              : const Color(0xFF0F766E),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  _faceBytes != null
                      ? 'Captured! Will be saved automatically when you register.'
                      : 'Capture a live face photo for easy one-tap sign in.',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.body,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Wrap(
            spacing: 6,
            children: [
              InkWell(
                onTap: _captureFaceForLogin,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0D9488),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _faceBytes != null
                            ? LucideIcons.refreshCw
                            : LucideIcons.camera,
                        size: 12,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        _faceBytes != null ? 'Retake' : 'Capture Face',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_faceBytes != null)
                InkWell(
                  onTap: _clearFaceCapture,
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: AppColors.riskHighBg,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      LucideIcons.trash2,
                      size: 13,
                      color: AppColors.riskHigh,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCompactAvatarRow() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFAF9FF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: _avatarBytes != null
              ? const Color(0xFF4F46E5).withValues(alpha: 0.4)
              : const Color(0xFFE8E1FA),
        ),
      ),
      child: Row(
        children: [
          InkWell(
            onTap: _showImageSourceModal,
            borderRadius: BorderRadius.circular(30),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFFEDE9FE),
                    border: Border.all(
                      color: _avatarBytes != null
                          ? const Color(0xFF4F46E5)
                          : const Color(0xFFC4B5FD),
                      width: 1.8,
                    ),
                  ),
                  child: ClipOval(
                    child: _avatarBytes != null
                        ? Image.memory(
                            _avatarBytes!,
                            width: 48,
                            height: 48,
                            fit: BoxFit.cover,
                          )
                        : Icon(
                            _selectedRole == 'DOCTOR'
                                ? LucideIcons.stethoscope
                                : (_selectedRole == 'ELDER'
                                    ? LucideIcons.user
                                    : LucideIcons.heartHandshake),
                            size: 22,
                            color: const Color(0xFF4F46E5),
                          ),
                  ),
                ),
                Positioned(
                  bottom: -2,
                  right: -2,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: _avatarBytes != null
                          ? AppColors.riskLow
                          : const Color(0xFF4F46E5),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 1.5),
                    ),
                    child: Icon(
                      _avatarBytes != null
                          ? LucideIcons.check
                          : LucideIcons.camera,
                      size: 10,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text(
                      'Profile Picture',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.navy,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: _avatarBytes != null
                            ? AppColors.riskLowBg
                            : const Color(0xFFEEF2FF),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        _avatarBytes != null ? 'Ready' : 'Optional',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: _avatarBytes != null
                              ? AppColors.riskLow
                              : const Color(0xFF4F46E5),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  _avatarBytes != null
                      ? 'Photo attached and ready to save'
                      : 'Add a portrait photo for easy recognition',
                  style: const TextStyle(fontSize: 11, color: AppColors.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Wrap(
            spacing: 6,
            children: [
              OutlinedButton.icon(
                onPressed: _showImageSourceModal,
                icon: Icon(
                  _avatarBytes != null
                      ? LucideIcons.refreshCw
                      : LucideIcons.upload,
                  size: 13,
                ),
                label: Text(
                  _avatarBytes != null ? 'Change' : 'Upload',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF4F46E5),
                  side: const BorderSide(color: Color(0xFFC7D2FE)),
                  backgroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              if (_avatarBytes != null)
                IconButton(
                  onPressed: _clearAvatar,
                  tooltip: 'Remove Photo',
                  icon: const Icon(
                    LucideIcons.trash2,
                    size: 16,
                    color: AppColors.riskHigh,
                  ),
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.riskHighBg,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLabeledInput({
    required String label,
    required bool required,
    required TextEditingController controller,
    required String hintText,
    required IconData icon,
    bool obscureText = false,
    TextInputType? keyboardType,
    TextInputAction? textInputAction,
    Widget? suffixIcon,
    String? Function(String?)? validator,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.navy,
                ),
              ),
            ),
            if (required)
              const Text(
                ' *',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFFDC2626),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        TextFormField(
          controller: controller,
          obscureText: obscureText,
          enableSuggestions: !obscureText,
          autocorrect: !obscureText,
          autofillHints: null,
          keyboardType: keyboardType,
          textInputAction: textInputAction,
          validator: validator,
          style: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: AppColors.navy,
          ),
          decoration: InputDecoration(
            hintText: hintText,
            hintStyle: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w400,
              color: Color(0xFF94A3B8),
            ),
            prefixIcon: Icon(icon, size: 17, color: const Color(0xFF6366F1)),
            suffixIcon: suffixIcon,
            filled: true,
            fillColor: const Color(0xFFFAF9FF),
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 13,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFFDCD3F8)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFFDCD3F8)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(
                color: Color(0xFF4F46E5),
                width: 1.8,
              ),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.riskHigh),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(
                color: AppColors.riskHigh,
                width: 1.6,
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // CLEAN SUCCESS VIEW (ROLE-AWARE FOR USER VS ELDER HOME)
  // ---------------------------------------------------------------------------
  Widget _buildSuccessView() {
    final bool wasHomeOnly = _lastRegisteredHomeOnly ?? false;

    return Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.riskLowBg,
              shape: BoxShape.circle,
              border: Border.all(
                color: AppColors.riskLow.withValues(alpha: 0.4),
                width: 1.5,
              ),
            ),
            child: Icon(
              wasHomeOnly ? LucideIcons.building2 : LucideIcons.checkCircle2,
              size: 38,
              color: AppColors.riskLow,
            ),
          ),
          const SizedBox(height: 18),
          Text(
            wasHomeOnly
                ? 'Elder Home Registered!'
                : 'Registration Successful!',
            style: const TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _successMessage ?? 'Created successfully.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.body,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFF5F3FF),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFDDD6FE)),
            ),
            child: wasHomeOnly
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Facility: ${_lastRegisteredHomeName ?? _newFacilityNameController.text.trim()}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: AppColors.navy,
                        ),
                      ),
                      if (_lastRegisteredHomeCode != null &&
                          _lastRegisteredHomeCode!.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Facility Code: $_lastRegisteredHomeCode',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF4F46E5),
                          ),
                        ),
                      ],
                    ],
                  )
                : Row(
                    children: [
                      if (_avatarBytes != null) ...[
                        ClipRRect(
                          borderRadius: BorderRadius.circular(24),
                          child: Image.memory(
                            _avatarBytes!,
                            width: 44,
                            height: 44,
                            fit: BoxFit.cover,
                          ),
                        ),
                        const SizedBox(width: 12),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Email: ${_emailController.text.trim()}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                                color: AppColors.navy,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Role: $_selectedRole',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF4F46E5),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
          const SizedBox(height: 22),

          if (wasHomeOnly) ...[
            SizedBox(
              width: double.infinity,
              child: Container(
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [
                      Color(0xFF4F46E5),
                      Color(0xFF6D28D9),
                      Color(0xFF0D9488),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () {
                      setState(() {
                        _isSuccess = false;
                        _registerHomeTab = false;
                        _hasSubmittedOnce = false;
                        _newFacilityNameController.clear();
                        _newFacilityAddressController.clear();
                        _contactEmailCtrl.clear();
                        _contactPhoneCtrl.clear();
                      });
                    },
                    borderRadius: BorderRadius.circular(14),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 13.5),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            LucideIcons.userPlus,
                            size: 16,
                            color: Colors.white,
                          ),
                          SizedBox(width: 8),
                          Text(
                            'Register a User for This Home',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () => Navigator.of(context).pop(),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.navy,
                  side: const BorderSide(color: Color(0xFFDCD3F8)),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Text(
                  'Done & Return to Login',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ] else
            SizedBox(
              width: double.infinity,
              child: Container(
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [
                      Color(0xFF4F46E5),
                      Color(0xFF6D28D9),
                      Color(0xFF0D9488),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => Navigator.of(context).pop(),
                    borderRadius: BorderRadius.circular(14),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 14),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            LucideIcons.logIn,
                            size: 16,
                            color: Colors.white,
                          ),
                          SizedBox(width: 8),
                          Text(
                            'Return to Login & Sign In',
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
