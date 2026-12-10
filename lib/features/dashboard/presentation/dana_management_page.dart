import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/config/app_config.dart';
import '../../../core/localization/app_language.dart';
import '../../../core/services/url_launcher_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../auth/application/auth_controller.dart';

enum _DanaMealType {
  breakfast,
  lunch,
  eveningTea,
  dinner,
  supplies,
}

class _DanaItem {
  final String name;
  final bool checked;

  const _DanaItem({required this.name, this.checked = false});

  _DanaItem copyWith({String? name, bool? checked}) => _DanaItem(
        name: name ?? this.name,
        checked: checked ?? this.checked,
      );

  Map<String, dynamic> toJson() => {'name': name, 'checked': checked};

  factory _DanaItem.fromJson(Map<String, dynamic> json) => _DanaItem(
        name: (json['name'] ?? '').toString(),
        checked: json['checked'] == true,
      );
}

class _DanaBooking {
  final String id;
  final String donorName;
  final String phone;
  final String occasionOrGroup;
  final DateTime date;
  final _DanaMealType mealType;
  final int residentCount;
  final List<_DanaItem> items;
  final String dietaryNote;
  final bool reminderSent;
  final String? reminderCallTime;
  final bool isCompleted;

  const _DanaBooking({
    required this.id,
    required this.donorName,
    required this.phone,
    required this.occasionOrGroup,
    required this.date,
    required this.mealType,
    required this.residentCount,
    required this.items,
    required this.dietaryNote,
    this.reminderSent = false,
    this.reminderCallTime,
    this.isCompleted = false,
  });

  _DanaBooking copyWith({
    String? id,
    String? donorName,
    String? phone,
    String? occasionOrGroup,
    DateTime? date,
    _DanaMealType? mealType,
    int? residentCount,
    List<_DanaItem>? items,
    String? dietaryNote,
    bool? reminderSent,
    String? reminderCallTime,
    bool? isCompleted,
  }) {
    return _DanaBooking(
      id: id ?? this.id,
      donorName: donorName ?? this.donorName,
      phone: phone ?? this.phone,
      occasionOrGroup: occasionOrGroup ?? this.occasionOrGroup,
      date: date ?? this.date,
      mealType: mealType ?? this.mealType,
      residentCount: residentCount ?? this.residentCount,
      items: items ?? this.items,
      dietaryNote: dietaryNote ?? this.dietaryNote,
      reminderSent: reminderSent ?? this.reminderSent,
      reminderCallTime: reminderCallTime ?? this.reminderCallTime,
      isCompleted: isCompleted ?? this.isCompleted,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'donorName': donorName,
        'phone': phone,
        'occasionOrGroup': occasionOrGroup,
        'dateIso':
            '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
        'mealType': mealType.name,
        'residentCount': residentCount,
        'items': items.map((e) => e.toJson()).toList(),
        'dietaryNote': dietaryNote,
        'reminderSent': reminderSent,
        'reminderCallTime': reminderCallTime,
        'isCompleted': isCompleted,
      };

  factory _DanaBooking.fromJson(Map<String, dynamic> json) {
    final parsedDate = DateTime.tryParse((json['dateIso'] ?? '').toString()) ??
        DateTime.now();
    final mealStr = (json['mealType'] ?? 'lunch').toString();
    final meal = _DanaMealType.values.firstWhere(
      (m) => m.name == mealStr,
      orElse: () => _DanaMealType.lunch,
    );
    final rawItems = (json['items'] as List<dynamic>? ?? []);
    return _DanaBooking(
      id: (json['id'] ?? '').toString(),
      donorName: (json['donorName'] ?? '').toString(),
      phone: (json['phone'] ?? '').toString(),
      occasionOrGroup: (json['occasionOrGroup'] ?? '').toString(),
      date: DateTime(parsedDate.year, parsedDate.month, parsedDate.day),
      mealType: meal,
      residentCount: (json['residentCount'] as num?)?.toInt() ?? 1,
      items: rawItems
          .map((e) => _DanaItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      dietaryNote: (json['dietaryNote'] ?? '').toString(),
      reminderSent: json['reminderSent'] == true,
      reminderCallTime: json['reminderCallTime'] as String?,
      isCompleted: json['isCompleted'] == true,
    );
  }
}

enum _DanaFilterTab { dueSoon, upcoming, completed, all }

class DanaManagementPage extends ConsumerStatefulWidget {
  const DanaManagementPage({super.key});

  @override
  ConsumerState<DanaManagementPage> createState() => _DanaManagementPageState();
}

class _DanaManagementPageState extends ConsumerState<DanaManagementPage> {
  static const String _prefsHeadcountPrefix = 'carevora_dana_headcount_home_';

  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  _DanaFilterTab _activeTab = _DanaFilterTab.upcoming;
  _DanaMealType? _mealFilter;

  int _defaultResidentCount = 10;
  List<_DanaBooking> _bookings = [];
  bool _isLoading = true;
  bool? _isSaving;
  bool? _isDbSynced;
  String? _syncError;

  // Dedicated Full-Page Add / Edit Form State (replaces popup dialog)
  bool _isFormPageOpen = false;
  _DanaBooking? _editingBooking;
  final TextEditingController _donorCtrl = TextEditingController();
  final TextEditingController _phoneCtrl = TextEditingController();
  final TextEditingController _occasionCtrl = TextEditingController();
  final TextEditingController _dietaryCtrl = TextEditingController();
  final TextEditingController _customItemCtrl = TextEditingController();
  DateTime? _formDate;
  _DanaMealType? _formMeal;
  int _formHeadcount = 10;
  List<_DanaItem> _formItems = [];

  @override
  void initState() {
    super.initState();
    _loadDanaBookings();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _searchController.dispose();
    _donorCtrl.dispose();
    _phoneCtrl.dispose();
    _occasionCtrl.dispose();
    _dietaryCtrl.dispose();
    _customItemCtrl.dispose();
    super.dispose();
  }

  DateTime _todayDateOnly() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  int _daysUntil(_DanaBooking b) {
    final today = _todayDateOnly();
    final target = DateTime(b.date.year, b.date.month, b.date.day);
    return target.difference(today).inDays;
  }

  bool _needsTwoDayReminder(_DanaBooking b) {
    if (b.isCompleted || b.reminderSent) return false;
    final days = _daysUntil(b);
    return days >= 0 && days <= 2;
  }

  Future<String?> _resolveAuthToken() async {
    final authToken = ref.read(authProvider).state.token;
    if (authToken != null && authToken.isNotEmpty) return authToken;
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString('carevora_token');
    } catch (_) {
      return null;
    }
  }

  String _headcountPrefsKey() {
    final homeId = ref.read(authProvider).state.elderHomeId ?? 0;
    return '$_prefsHeadcountPrefix$homeId';
  }

  Future<void> _loadDanaBookings() async {
    if (mounted) {
      setState(() {
        _isLoading = true;
        _syncError = null;
      });
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final savedOverride = prefs.getInt(_headcountPrefsKey());
      final token = await _resolveAuthToken();

      if (token == null || token.isEmpty) {
        if (mounted) {
          setState(() {
            _bookings = [];
            _defaultResidentCount = savedOverride ?? 10;
            _isDbSynced = false;
            _syncError = 'Sign in with a live account to sync meal & donation bookings.';
            _isLoading = false;
          });
        }
        return;
      }

      final uri = Uri.parse('${AppConfig.backendBaseUrl}/api/dana-bookings');
      final res = await http
          .get(uri, headers: {'Authorization': 'Bearer $token'})
          .timeout(const Duration(seconds: 12));

      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body) as Map<String, dynamic>;
        final data = decoded['data'] as Map<String, dynamic>?;
        final rawBookings = (data?['bookings'] as List<dynamic>?) ?? const [];
        final facilityCount =
            (data?['facilityResidentCount'] as num?)?.toInt() ?? 0;

        final loaded = rawBookings
            .map((e) => _DanaBooking.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList()
          ..sort((a, b) => a.date.compareTo(b.date));

        final effectiveHeadcount = savedOverride ??
            (facilityCount > 0 ? facilityCount : 10);

        if (mounted) {
          setState(() {
            _bookings = loaded;
            _defaultResidentCount = effectiveHeadcount;
            _isDbSynced = true;
            _syncError = null;
            _isLoading = false;
          });
        }
        return;
      }

      throw Exception('HTTP ${res.statusCode}');
    } catch (_) {
      if (mounted) {
        setState(() {
          _isDbSynced = false;
          _syncError =
              'Could not load meal & donation bookings from server. Please restart backend and tap Refresh.';
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _saveHeadcountPreference(int count) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_headcountPrefsKey(), count);
    } catch (_) {}
  }

  Future<_DanaBooking?> _syncUpdateBookingToBackend(_DanaBooking updated) async {
    final token = await _resolveAuthToken();
    if (token == null || token.isEmpty) return null;
    try {
      final uri = Uri.parse(
        '${AppConfig.backendBaseUrl}/api/dana-bookings/${updated.id}',
      );
      final res = await http
          .put(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode(updated.toJson()),
          )
          .timeout(const Duration(seconds: 10));

      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body) as Map<String, dynamic>;
        final data = decoded['data'];
        if (data is Map) {
          return _DanaBooking.fromJson(Map<String, dynamic>.from(data));
        }
      }
    } catch (_) {}
    return null;
  }

  Future<_DanaBooking?> _syncCreateBookingToBackend(_DanaBooking entry) async {
    final token = await _resolveAuthToken();
    if (token == null || token.isEmpty) return null;
    try {
      final uri = Uri.parse('${AppConfig.backendBaseUrl}/api/dana-bookings');
      final res = await http
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode(entry.toJson()),
          )
          .timeout(const Duration(seconds: 10));

      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body) as Map<String, dynamic>;
        final data = decoded['data'];
        if (data is Map) {
          return _DanaBooking.fromJson(Map<String, dynamic>.from(data));
        }
      }
    } catch (_) {}
    return null;
  }

  Future<bool> _syncDeleteBookingFromBackend(String id) async {
    final token = await _resolveAuthToken();
    if (token == null || token.isEmpty) return false;
    try {
      final uri =
          Uri.parse('${AppConfig.backendBaseUrl}/api/dana-bookings/$id');
      final res = await http
          .delete(uri, headers: {'Authorization': 'Bearer $token'})
          .timeout(const Duration(seconds: 10));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  String _mealLabel(_DanaMealType type, bool isSi) {
    switch (type) {
      case _DanaMealType.breakfast:
        return isSi ? 'උදෑසන දානය' : 'Breakfast';
      case _DanaMealType.lunch:
        return isSi ? 'දවල් දානය' : 'Lunch';
      case _DanaMealType.eveningTea:
        return isSi ? 'සවස තේ / ගිලන්පස' : 'Evening Tea';
      case _DanaMealType.dinner:
        return isSi ? 'රාත්‍රී දානය' : 'Dinner';
      case _DanaMealType.supplies:
        return isSi ? 'වියළි ආහාර / පරිත්‍යාග' : 'Supplies & Donations';
    }
  }

  String _mealTimeHint(_DanaMealType type, bool isSi) {
    switch (type) {
      case _DanaMealType.breakfast:
        return isSi ? 'පෙ.ව. 7:30' : '7:30 AM';
      case _DanaMealType.lunch:
        return isSi ? 'පෙ.ව. 11:30' : '11:30 AM';
      case _DanaMealType.eveningTea:
        return isSi ? 'ප.ව. 3:30' : '3:30 PM';
      case _DanaMealType.dinner:
        return isSi ? 'ප.ව. 7:00' : '7:00 PM';
      case _DanaMealType.supplies:
        return isSi ? 'දිවා කාලයේ' : 'Daytime';
    }
  }

  String _mealEmoji(_DanaMealType type) {
    switch (type) {
      case _DanaMealType.breakfast:
        return '🌅';
      case _DanaMealType.lunch:
        return '🍛';
      case _DanaMealType.eveningTea:
        return '☕';
      case _DanaMealType.dinner:
        return '🌙';
      case _DanaMealType.supplies:
        return '📦';
    }
  }

  Color _mealColor(_DanaMealType type) {
    switch (type) {
      case _DanaMealType.breakfast:
        return const Color(0xFFD97706);
      case _DanaMealType.lunch:
        return const Color(0xFF059669);
      case _DanaMealType.eveningTea:
        return const Color(0xFF7C3AED);
      case _DanaMealType.dinner:
        return const Color(0xFF2563EB);
      case _DanaMealType.supplies:
        return const Color(0xFFDB2777);
    }
  }

  String _formatDateLabel(DateTime date, bool isSi) {
    const siMonths = [
      'ජන',
      'පෙබ',
      'මාර්',
      'අප්‍රේ',
      'මැයි',
      'ජූනි',
      'ජූලි',
      'අගෝ',
      'සැප්',
      'ඔක්',
      'නොවැ',
      'දෙසැ',
    ];
    const enMonths = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final m = isSi ? siMonths[date.month - 1] : enMonths[date.month - 1];
    return '${date.year} $m ${date.day.toString().padLeft(2, '0')}';
  }

  String _relativeDayChip(_DanaBooking b, bool isSi) {
    if (b.isCompleted) return isSi ? 'සම්පූර්ණයි ✓' : 'Completed ✓';
    final d = _daysUntil(b);
    if (d < 0) return isSi ? 'දින ${d.abs()}කට පෙර' : '${d.abs()}d ago';
    if (d == 0) return isSi ? 'අද දිනය!' : 'Today!';
    if (d == 1) return isSi ? 'හෙට (දින 1යි!)' : 'Tomorrow (1d left)';
    if (d == 2) return isSi ? 'දින 2කින් (මතක් කරන්න!)' : 'In 2 days (Remind!)';
    return isSi ? 'තව දින $d කින්' : 'In $d days';
  }

  List<_DanaBooking> _filteredBookings() {
    final q = _searchQuery.trim().toLowerCase();
    return _bookings.where((b) {
      if (_activeTab == _DanaFilterTab.dueSoon && !_needsTwoDayReminder(b)) {
        return false;
      }
      if (_activeTab == _DanaFilterTab.upcoming && b.isCompleted) {
        return false;
      }
      if (_activeTab == _DanaFilterTab.completed && !b.isCompleted) {
        return false;
      }
      if (_mealFilter != null && b.mealType != _mealFilter) {
        return false;
      }
      if (q.isNotEmpty) {
        final matchDonor = b.donorName.toLowerCase().contains(q) ||
            b.phone.toLowerCase().contains(q) ||
            b.occasionOrGroup.toLowerCase().contains(q) ||
            b.items.any((it) => it.name.toLowerCase().contains(q));
        if (!matchDonor) return false;
      }
      return true;
    }).toList();
  }

  Future<void> _toggleReminderSent(_DanaBooking booking, bool isSi) async {
    final now = TimeOfDay.now();
    final period = now.hour < 12 ? (isSi ? 'පෙ.ව.' : 'AM') : (isSi ? 'ප.ව.' : 'PM');
    final h = now.hourOfPeriod == 0 ? 12 : now.hourOfPeriod;
    final m = now.minute.toString().padLeft(2, '0');
    final stamp = '$period $h:$m';

    final next = !booking.reminderSent;
    final updated = booking.copyWith(
      reminderSent: next,
      reminderCallTime: next ? stamp : null,
    );

    setState(() {
      _bookings =
          _bookings.map((b) => b.id == booking.id ? updated : b).toList();
    });
    await _syncUpdateBookingToBackend(updated);
  }

  Future<void> _toggleCompleted(_DanaBooking booking) async {
    final updated = booking.copyWith(isCompleted: !booking.isCompleted);
    setState(() {
      _bookings =
          _bookings.map((b) => b.id == booking.id ? updated : b).toList();
    });
    await _syncUpdateBookingToBackend(updated);
  }

  Future<void> _toggleBookingItem(_DanaBooking booking, int itemIndex) async {
    final nextItems = List<_DanaItem>.from(booking.items);
    nextItems[itemIndex] =
        nextItems[itemIndex].copyWith(checked: !nextItems[itemIndex].checked);
    final updated = booking.copyWith(items: nextItems);
    setState(() {
      _bookings =
          _bookings.map((b) => b.id == booking.id ? updated : b).toList();
    });
    await _syncUpdateBookingToBackend(updated);
  }

  Future<void> _confirmAndDeleteBooking(_DanaBooking b, bool isSi) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          isSi ? 'දාන සටහන මකන්නද?' : 'Delete Booking?',
          style: const TextStyle(fontWeight: FontWeight.w900),
        ),
        content: Text(
          isSi
              ? '${b.donorName} (${_formatDateLabel(b.date, true)}) සඳහා වෙන්කළ දාන සටහන ස්ථිරවම මකා දමන්නද?'
              : 'Permanently delete the booking for ${b.donorName} on ${_formatDateLabel(b.date, false)}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(isSi ? 'නැත' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
            ),
            child: Text(isSi ? 'මකන්න' : 'Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final ok = await _syncDeleteBookingFromBackend(b.id);
    if (!mounted) return;
    if (ok) {
      setState(() {
        _bookings.removeWhere((item) => item.id == b.id);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF0F766E),
          content: Text(
            isSi ? 'දාන සටහන මකා දැමුවා ✓' : 'Booking deleted ✓',
          ),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFFDC2626),
          content: Text(
            isSi
                ? 'සටහන මකා දැමීමට නොහැකි විය. කරුණාකර නැවත උත්සාහ කරන්න.'
                : 'Could not delete booking from server. Please try again.',
          ),
        ),
      );
    }
  }

  void _openCallReminderSheet(_DanaBooking b, bool isSi) {
    final itemsText = b.items.map((e) => '• ${e.name}').join('\n');
    final waMessage = isSi
        ? 'ආයුබෝවන් ${b.donorName},\n${_formatDateLabel(b.date, true)} (${_mealLabel(b.mealType, true)} - ${_mealTimeHint(b.mealType, true)}) අපගේ වැඩිහිටි නිවාසයේ වැඩිහිටියන් ${b.residentCount} දෙනෙකු වෙනුවෙන් ඔබ භාරගත් දානය පිළිබඳව මතක් කිරීමකි.\n\nභාරගත් දේවල්:\n$itemsText\n\nවිශේෂ සටහන: ${b.dietaryNote.isEmpty ? "සාමාන්‍ය පරිදි" : b.dietaryNote}\nස්තූතියි!'
        : 'Hello ${b.donorName}, gentle 2-day reminder for your ${ _mealLabel(b.mealType, false) } booking on ${_formatDateLabel(b.date, false)} for ${b.residentCount} elders.\nItems:\n$itemsText';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFDCFCE7),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(
                LucideIcons.phoneCall,
                color: Color(0xFF15803D),
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isSi
                        ? 'දින 2කට පෙර ඇමතුම් මතක් කිරීම'
                        : '2-Day Advance Call Reminder',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: AppColors.navy,
                    ),
                  ),
                  Text(
                    b.donorName,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 460,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '📞 ${b.phone}',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF1D4ED8),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: b.phone));
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  isSi
                                      ? 'දුරකථන අංකය copy කළා!'
                                      : 'Phone number copied!',
                                ),
                              ),
                            );
                          },
                          icon: const Icon(LucideIcons.copy, size: 15),
                          label: Text(isSi ? 'පිටපත්' : 'Copy'),
                        ),
                      ],
                    ),
                    const Divider(height: 16),
                    Text(
                      isSi
                          ? 'ඇමතුමේදී තහවුරු කරගත යුතු කරුණු:'
                          : 'Checklist to confirm during your call:',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.navy,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '• ${isSi ? "දිනය හා වේල:" : "Date & Meal:"} ${_formatDateLabel(b.date, isSi)} — ${_mealLabel(b.mealType, isSi)} (${_mealTimeHint(b.mealType, isSi)})',
                      style: const TextStyle(fontSize: 13.5, height: 1.5),
                    ),
                    Text(
                      '• ${isSi ? "වැඩිහිටි සංඛ්‍යාව:" : "Resident Headcount:"} ${b.residentCount} ${isSi ? "දෙනෙකුට" : "elders"}',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF047857),
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '• ${isSi ? "භාරගත් දේවල්:" : "Committed Items:"}\n$itemsText',
                      style: const TextStyle(fontSize: 13, height: 1.45),
                    ),
                    if (b.dietaryNote.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        '• ${isSi ? "සෞඛ්‍ය සටහන:" : "Dietary Note:"} ${b.dietaryNote}',
                        style: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFFB45309),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  FilledButton.icon(
                    onPressed: () {
                      UrlLauncherService.launchTel(b.phone);
                    },
                    icon: const Icon(LucideIcons.phoneOutgoing, size: 17),
                    label: Text(
                      isSi ? '📞 දැන් Call කරන්න' : '📞 Dial Phone Now',
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF059669),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () {
                      UrlLauncherService.launchWhatsApp(b.phone, waMessage);
                    },
                    icon: const Icon(LucideIcons.messageCircle, size: 17),
                    label: Text(
                      isSi ? '💬 WhatsApp පණිවිඩයක්' : '💬 WhatsApp Reminder',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(isSi ? 'වසන්න' : 'Close'),
          ),
          FilledButton.icon(
            onPressed: () {
              if (!b.reminderSent) {
                _toggleReminderSent(b, isSi);
              }
              Navigator.pop(ctx);
            },
            icon: const Icon(LucideIcons.checkCircle2, size: 17),
            label: Text(
              isSi
                  ? 'මතක් කිරීම සම්පූර්ණයි ✓'
                  : 'Mark Reminder Confirmed ✓',
            ),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
            ),
          ),
        ],
      ),
    );
  }

  void _openBookingFormPage({
    required bool isSinhala,
    _DanaBooking? existing,
  }) {
    _donorCtrl.text = existing?.donorName ?? '';
    _phoneCtrl.text = existing?.phone ?? '';
    _occasionCtrl.text = existing?.occasionOrGroup ?? '';
    _dietaryCtrl.text = existing?.dietaryNote ?? '';
    _customItemCtrl.clear();

    setState(() {
      _editingBooking = existing;
      _formDate = existing?.date;
      _formMeal = existing?.mealType;
      _formHeadcount = existing?.residentCount ?? _defaultResidentCount;
      _formItems = existing != null
          ? List<_DanaItem>.from(existing.items)
          : <_DanaItem>[];
      _isFormPageOpen = true;
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
    });
  }

  void _closeBookingFormPage() {
    setState(() {
      _isFormPageOpen = false;
      _editingBooking = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
    });
  }

  Future<void> _saveBookingForm(bool isSinhala) async {
    if (_isSaving == true) return;
    final name = _donorCtrl.text.trim();
    final phone = _phoneCtrl.text.trim();
    if (name.isEmpty || phone.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isSinhala
                ? 'කරුණාකර නම සහ දුරකථන අංකය ඇතුළත් කරන්න.'
                : 'Please enter donor name and phone number.',
          ),
        ),
      );
      return;
    }

    final selectedDate = _formDate;
    if (selectedDate == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isSinhala
                ? 'කරුණාකර දාන දිනය තෝරන්න.'
                : 'Please select a booking date.',
          ),
        ),
      );
      return;
    }

    final selectedMeal = _formMeal;
    if (selectedMeal == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isSinhala
                ? 'කරුණාකර දාන වේල හෝ පරිත්‍යාග වර්ගය තෝරන්න.'
                : 'Please select a meal or donation slot.',
          ),
        ),
      );
      return;
    }

    setState(() => _isSaving = true);

    final existing = _editingBooking;
    final payload = _DanaBooking(
      id: existing?.id ?? '',
      donorName: name,
      phone: phone,
      occasionOrGroup: _occasionCtrl.text.trim(),
      date: selectedDate,
      mealType: selectedMeal,
      residentCount: _formHeadcount,
      items: _formItems.isEmpty
          ? [_DanaItem(name: _mealLabel(selectedMeal, isSinhala))]
          : List<_DanaItem>.from(_formItems),
      dietaryNote: _dietaryCtrl.text.trim(),
      reminderSent: existing?.reminderSent ?? false,
      reminderCallTime: existing?.reminderCallTime,
      isCompleted: existing?.isCompleted ?? false,
    );

    final saved = existing != null
        ? await _syncUpdateBookingToBackend(payload)
        : await _syncCreateBookingToBackend(payload);

    if (!mounted) return;
    setState(() => _isSaving = false);

    if (saved == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFFDC2626),
          content: Text(
            isSinhala
                ? 'දත්ත සුරැකීමට නොහැකි විය. Backend server එක run වේදැයි පරීක්ෂා කරන්න.'
                : 'Could not save booking to database. Please ensure the backend server is running.',
          ),
        ),
      );
      return;
    }

    setState(() {
      if (existing != null) {
        _bookings =
            _bookings.map((b) => b.id == existing.id ? saved : b).toList();
      } else {
        _bookings = [..._bookings, saved];
      }
      _bookings.sort((a, b) => a.date.compareTo(b.date));
      _isDbSynced = true;
      _syncError = null;
      _isFormPageOpen = false;
      _editingBooking = null;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: const Color(0xFF059669),
        content: Text(
          existing != null
              ? (isSinhala
                  ? 'දාන සටහන database එකේ සාර්ථකව යාවත්කාලීන කළා ✓'
                  : 'Booking updated in database ✓')
              : (isSinhala
                  ? 'නව දානය database එකේ සාර්ථකව සුරකින ලදී ✓'
                  : 'New booking saved to database ✓'),
        ),
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
    });
  }

  Widget _buildBookingFormPage(String homeName, bool isSinhala) {
    final existing = _editingBooking;
    final remindDate = _formDate?.subtract(const Duration(days: 2));

    final quickItems = _formMeal == _DanaMealType.supplies
        ? (isSinhala
            ? const [
                'වියළි ආහාර (සහල්, පරිප්පු, සීනි)',
                'කිරිපිටි සහ තේ කොළ පැකට්',
                'වැඩිහිටි ඩයපර් හා සනීපාරක්ෂක ද්‍රව්‍ය',
                'ඖෂධ සහ ප්‍රථමාධාර ද්‍රව්‍ය',
                'ඇඳ ඇතිරිලි, තුවා සහ ඇඳුම්',
                'සබන්, දත් බෙහෙත් සහ පිරිසිදුකාරක',
              ]
            : const [
                'Dry Rations (Rice, Dhal & Sugar)',
                'Milk Powder & Tea Packets',
                'Adult Diapers & Hygiene Kit',
                'Medicines & First Aid',
                'Bed Sheets, Towels & Clothes',
                'Soap, Toothpaste & Toiletries',
              ])
        : (isSinhala
            ? const [
                'සුදු/රතු බත් සහ ව්‍යංජන',
                'පරිප්පු, මාළු හා මැල්ලුම්',
                'කිරිබත් සහ ලුණු මිරිස්',
                'කිරි තේ සහ බිස්කට්',
                'පලතුරු සහ යෝගට්',
                'වියළි ආහාර මලු',
              ]
            : const [
                'Rice & Curries',
                'Dhal, Fish & Mallum',
                'Milk Rice & Lunu Miris',
                'Milk Tea & Biscuits',
                'Fresh Fruits & Yogurt',
                'Dry Rations Pack',
              ]);

    final quickDietary = isSinhala
        ? const [
            'සීනි රහිත (දියවැඩියා)',
            'ලුණු අඩු ආහාර',
            'මෘදු / දිරවීමට පහසු',
          ]
        : const [
            'Sugar-free (Diabetic)',
            'Low-salt',
            'Soft & easy-to-digest',
          ];

    InputDecoration cleanInput({
      required String label,
      String? hint,
      required IconData icon,
    }) {
      return InputDecoration(
        labelText: label,
        hintText: hint,
        isDense: true,
        prefixIcon: Icon(icon, size: 17, color: const Color(0xFF4F46E5)),
        filled: true,
        fillColor: const Color(0xFFFAF9FF),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(color: Color(0xFFE5DEFF)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(color: Color(0xFF4F46E5), width: 1.6),
        ),
      );
    }

    // LEFT CARD: Clean Donor Info + Side-by-Side Date & Headcount + Dietary Note
    final donorAndScheduleCard = Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFE4DDFB), width: 1.25),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF4F46E5).withValues(alpha: 0.06),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(21),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 4,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF4F46E5), Color(0xFF7C3AED)],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEEF2FF),
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: const Icon(
                          LucideIcons.userCheck,
                          size: 18,
                          color: Color(0xFF4F46E5),
                        ),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isSinhala
                                  ? '1. දානපති විස්තර සහ දිනය'
                                  : '1. Donor & Schedule',
                              style: const TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w900,
                                color: AppColors.navy,
                              ),
                            ),
                            Text(
                              isSinhala
                                  ? 'දායකයාගේ තොරතුරු, දිනය සහ වැඩිහිටි ගණන'
                                  : 'Contact info, booked date & elders served',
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
                  const SizedBox(height: 16),
                  TextField(
                    controller: _donorCtrl,
                    onChanged: (_) => setState(() {}),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.navy,
                    ),
                    decoration: cleanInput(
                      label: isSinhala
                          ? 'දානය භාරගත් පුද්ගලයා / පවුල *'
                          : 'Donor / Family / Group Name *',
                      hint: isSinhala
                          ? 'උදා: කමල් පෙරේරා මහතා සහ පවුල'
                          : 'e.g. Mr. Kamal Perera & Family',
                      icon: LucideIcons.user,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _phoneCtrl,
                          onChanged: (_) => setState(() {}),
                          keyboardType: TextInputType.phone,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.navy,
                          ),
                          decoration: cleanInput(
                            label: isSinhala
                                ? 'දුරකථන අංකය *'
                                : 'Phone Number *',
                            hint: '077 123 4567',
                            icon: LucideIcons.phone,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _occasionCtrl,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.navy,
                          ),
                          decoration: cleanInput(
                            label: isSinhala
                                ? 'අරමුණ / ප්‍රදේශය'
                                : 'Occasion / Area',
                            hint: isSinhala ? 'විකල්පයි' : 'Optional',
                            icon: LucideIcons.sparkles,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  // Compact Side-by-Side Date + Headcount Row
                  Row(
                    children: [
                      Expanded(
                        flex: 6,
                        child: InkWell(
                          onTap: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: _formDate ?? _todayDateOnly(),
                              firstDate: DateTime.now().subtract(
                                const Duration(days: 30),
                              ),
                              lastDate: DateTime.now().add(
                                const Duration(days: 365),
                              ),
                              builder: (ctx, child) => Theme(
                                data: Theme.of(ctx).copyWith(
                                  colorScheme:
                                      Theme.of(ctx).colorScheme.copyWith(
                                        primary: const Color(0xFF4F46E5),
                                        onPrimary: Colors.white,
                                      ),
                                ),
                                child: child!,
                              ),
                            );
                            if (picked != null) {
                              setState(() {
                                _formDate = DateTime(
                                  picked.year,
                                  picked.month,
                                  picked.day,
                                );
                              });
                            }
                          },
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 13,
                              vertical: 11,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF5F3FF),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: const Color(0xFFDDD6FE),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  LucideIcons.calendar,
                                  size: 17,
                                  color: Color(0xFF4F46E5),
                                ),
                                const SizedBox(width: 9),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        isSinhala
                                            ? 'දාන දිනය *'
                                            : 'Booking Date *',
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.muted,
                                        ),
                                      ),
                                      Text(
                                        _formDate != null
                                            ? _formatDateLabel(
                                                _formDate!,
                                                isSinhala,
                                              )
                                            : (isSinhala
                                                ? 'දිනය තෝරන්න'
                                                : 'Select date'),
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: _formDate != null
                                              ? FontWeight.w900
                                              : FontWeight.w700,
                                          color: _formDate != null
                                              ? AppColors.navy
                                              : AppColors.muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const Icon(
                                  LucideIcons.chevronDown,
                                  size: 15,
                                  color: Color(0xFF4F46E5),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 5,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF0FDFA),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFF99F6E4)),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    isSinhala ? 'වැඩිහිටි' : 'Elders',
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF0F766E),
                                    ),
                                  ),
                                  Text(
                                    '$_formHeadcount',
                                    style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w900,
                                      color: AppColors.navy,
                                    ),
                                  ),
                                ],
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  InkWell(
                                    onTap: _formHeadcount > 1
                                        ? () =>
                                            setState(() => _formHeadcount--)
                                        : null,
                                    borderRadius: BorderRadius.circular(99),
                                    child: Container(
                                      width: 28,
                                      height: 28,
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: const Color(0xFF99F6E4),
                                        ),
                                      ),
                                      child: const Icon(
                                        LucideIcons.minus,
                                        size: 14,
                                        color: Color(0xFF0F766E),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  InkWell(
                                    onTap: () =>
                                        setState(() => _formHeadcount++),
                                    borderRadius: BorderRadius.circular(99),
                                    child: Container(
                                      width: 28,
                                      height: 28,
                                      decoration: const BoxDecoration(
                                        color: Color(0xFF0D9488),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        LucideIcons.plus,
                                        size: 14,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // Subtle 2-day auto reminder hint
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFBEB),
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(color: const Color(0xFFFDE68A)),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          LucideIcons.bellRing,
                          size: 14,
                          color: Color(0xFFD97706),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            remindDate != null
                                ? (isSinhala
                                    ? 'දින 2 ඇමතුම් මතක් කිරීම: ${_formatDateLabel(remindDate, true)}'
                                    : 'Auto 2-day call reminder on: ${_formatDateLabel(remindDate, false)}')
                                : (isSinhala
                                    ? 'දින 2 ඇමතුම් මතක් කිරීම සැකසීමට දිනය තෝරන්න'
                                    : 'Select a booking date to schedule the 2-day call reminder'),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF92400E),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    isSinhala
                        ? 'විශේෂ ආහාර / සෞඛ්‍ය සටහන් (විකල්ප)'
                        : 'Dietary / Special Notes (Optional)',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.navy,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: quickDietary.map((tip) {
                      final active = _dietaryCtrl.text
                          .toLowerCase()
                          .contains(tip.toLowerCase());
                      return Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: () {
                            final parts = _dietaryCtrl.text
                                .split('•')
                                .map((e) => e.trim())
                                .where((e) => e.isNotEmpty)
                                .toList();
                            setState(() {
                              if (active) {
                                parts.removeWhere(
                                  (p) => p.toLowerCase() == tip.toLowerCase(),
                                );
                              } else {
                                parts.add(tip);
                              }
                              _dietaryCtrl.text = parts.join(' • ');
                            });
                          },
                          borderRadius: BorderRadius.circular(99),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4.5,
                            ),
                            decoration: BoxDecoration(
                              color: active
                                  ? const Color(0xFFEEF2FF)
                                  : const Color(0xFFF5F3FF),
                              borderRadius: BorderRadius.circular(99),
                              border: Border.all(
                                color: active
                                    ? const Color(0xFF4F46E5)
                                    : const Color(0xFFDDD6FE),
                              ),
                            ),
                            child: Text(
                              active ? '✓ $tip' : '+ $tip',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF4F46E5),
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _dietaryCtrl,
                    onChanged: (_) => setState(() {}),
                    maxLines: 2,
                    style: const TextStyle(fontSize: 13),
                    decoration: InputDecoration(
                      hintText: isSinhala
                          ? 'උදා: සීනි අඩු තේ / ලුණු අඩු ආහාර...'
                          : 'e.g. Low-sugar tea or soft meals...',
                      filled: true,
                      fillColor: const Color(0xFFFAF9FF),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 10,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFFE5DEFF)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(
                          color: Color(0xFF4F46E5),
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    // RIGHT CARD: Clean Meal Slot Picker + Committed Items
    final mealAndItemsCard = Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFE4DDFB), width: 1.25),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0D9488).withValues(alpha: 0.06),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(21),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 4,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF0D9488), Color(0xFF4F46E5)],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          color: const Color(0xFFCCFBF1),
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: const Icon(
                          LucideIcons.utensils,
                          size: 18,
                          color: Color(0xFF0F766E),
                        ),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isSinhala
                                  ? '2. දාන වේල සහ භාරගත් ද්‍රව්‍ය'
                                  : '2. Meal Slot & Committed Items',
                              style: const TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w900,
                                color: AppColors.navy,
                              ),
                            ),
                            Text(
                              isSinhala
                                  ? 'වේල තෝරා ගේන ආහාර හෝ පරිත්‍යාග සටහන් කරන්න'
                                  : 'Select meal slot and list items promised by donor',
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
                  const SizedBox(height: 15),
                  Text(
                    isSinhala ? 'දාන වේල තෝරන්න *' : 'Meal / Donation Slot *',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.navy,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _DanaMealType.values.map((m) {
                      final active = _formMeal == m;
                      final clr = _mealColor(m);
                      return InkWell(
                        onTap: () => setState(() => _formMeal = m),
                        borderRadius: BorderRadius.circular(12),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8.5,
                          ),
                          decoration: BoxDecoration(
                            color: active
                                ? clr.withValues(alpha: 0.13)
                                : const Color(0xFFFAF9FF),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: active ? clr : const Color(0xFFE5DEFF),
                              width: active ? 1.6 : 1.0,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _mealEmoji(m),
                                style: const TextStyle(fontSize: 14),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                _mealLabel(m, isSinhala),
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: active ? clr : AppColors.navy,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                  // Selected Items Area
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        isSinhala ? 'තෝරාගත් ද්‍රව්‍ය' : 'Selected Items',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.navy,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEEF2FF),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          '${_formItems.length}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF4F46E5),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFAF9FF),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFE5DEFF)),
                    ),
                    child: _formItems.isEmpty
                        ? Text(
                            isSinhala
                                ? 'පහත යෝජනා වලින් තෝරන්න හෝ අලුතින් එක් කරන්න.'
                                : 'Tap suggestions below or type a custom item.',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.muted,
                            ),
                          )
                        : Wrap(
                            spacing: 7,
                            runSpacing: 7,
                            children: _formItems
                                .map(
                                  (it) => Chip(
                                    materialTapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    visualDensity: VisualDensity.compact,
                                    backgroundColor: Colors.white,
                                    side: const BorderSide(
                                      color: Color(0xFFC7D2FE),
                                    ),
                                    deleteIconColor: const Color(0xFF4F46E5),
                                    label: Text(
                                      it.name,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.navy,
                                      ),
                                    ),
                                    onDeleted: () => setState(() {
                                      _formItems = List<_DanaItem>.from(
                                        _formItems,
                                      )..remove(it);
                                    }),
                                  ),
                                )
                                .toList(),
                          ),
                  ),
                  const SizedBox(height: 11),
                  // Custom item input
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _customItemCtrl,
                          style: const TextStyle(fontSize: 13.5),
                          onSubmitted: (_) {
                            final txt = _customItemCtrl.text.trim();
                            if (txt.isEmpty) return;
                            final already = _formItems.any(
                              (it) =>
                                  it.name.toLowerCase() == txt.toLowerCase(),
                            );
                            setState(() {
                              if (!already) {
                                _formItems = [
                                  ..._formItems,
                                  _DanaItem(name: txt),
                                ];
                              }
                              _customItemCtrl.clear();
                            });
                          },
                          decoration: InputDecoration(
                            hintText: isSinhala
                                ? 'වෙනත් ද්‍රව්‍යයක් (උදා: කිරිපැකට් 10)'
                                : 'Add custom item (e.g. Milk packs 10)',
                            isDense: true,
                            filled: true,
                            fillColor: Colors.white,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 13,
                              vertical: 11,
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                color: Color(0xFFE2E8F0),
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                color: Color(0xFF4F46E5),
                                width: 1.5,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed: () {
                          final txt = _customItemCtrl.text.trim();
                          if (txt.isEmpty) return;
                          final already = _formItems.any(
                            (it) => it.name.toLowerCase() == txt.toLowerCase(),
                          );
                          setState(() {
                            if (!already) {
                              _formItems = [
                                ..._formItems,
                                _DanaItem(name: txt),
                              ];
                            }
                            _customItemCtrl.clear();
                          });
                        },
                        icon: const Icon(LucideIcons.plus, size: 15),
                        label: Text(isSinhala ? 'එක් කරන්න' : 'Add'),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF4F46E5),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 11,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 13),
                  Text(
                    isSinhala ? 'ඉක්මන් යෝජනා' : 'Quick Suggestions',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.muted,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    children: quickItems.map((label) {
                      final exists = _formItems.any(
                        (it) => it.name.toLowerCase() == label.toLowerCase(),
                      );
                      return Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: () {
                            setState(() {
                              final next = List<_DanaItem>.from(_formItems);
                              if (!exists) {
                                next.add(_DanaItem(name: label));
                              } else {
                                next.removeWhere(
                                  (it) =>
                                      it.name.toLowerCase() ==
                                      label.toLowerCase(),
                                );
                              }
                              _formItems = next;
                            });
                          },
                          borderRadius: BorderRadius.circular(99),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: exists
                                  ? const Color(0xFFEEF2FF)
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(99),
                              border: Border.all(
                                color: exists
                                    ? const Color(0xFF4F46E5)
                                    : const Color(0xFFE2E8F0),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  exists ? LucideIcons.check : LucideIcons.plus,
                                  size: 12,
                                  color: exists
                                      ? const Color(0xFF4F46E5)
                                      : AppColors.muted,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  label,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: exists
                                        ? const Color(0xFF4F46E5)
                                        : AppColors.body,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1160),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Refined Carevora Form Hero Header (Matches Meals & Donations Header)
            ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Container(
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
                    ),
                  ),
                  Positioned(
                    right: -40,
                    top: -55,
                    child: IgnorePointer(
                      child: Container(
                        width: 220,
                        height: 220,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              const Color(0xFF5EEAD4).withValues(alpha: 0.22),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 160,
                    bottom: -80,
                    child: IgnorePointer(
                      child: Container(
                        width: 210,
                        height: 210,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              const Color(0xFFA78BFA).withValues(alpha: 0.20),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 20,
                    ),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final isCompact = constraints.maxWidth < 720;

                        final leftContent = Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(99),
                                    border: Border.all(
                                      color:
                                          Colors.white.withValues(alpha: 0.24),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        LucideIcons.utensilsCrossed,
                                        size: 12,
                                        color: Color(0xFF5EEAD4),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        isSinhala
                                            ? 'දාන සහ පරිත්‍යාග • $homeName'
                                            : 'MEALS & DONATIONS • $homeName',
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w800,
                                          color: Colors.white,
                                          letterSpacing: 0.3,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 6.5,
                                        height: 6.5,
                                        decoration: BoxDecoration(
                                          color: existing != null
                                              ? const Color(0xFFFCD34D)
                                              : const Color(0xFF6EE7B7),
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        existing != null
                                            ? (isSinhala
                                                ? 'සංස්කරණ ප්‍රකාරය'
                                                : 'Edit Mode')
                                            : (isSinhala
                                                ? 'නව වෙන්කිරීමක්'
                                                : 'New Entry'),
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Container(
                                  width: 48,
                                  height: 48,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        Colors.white.withValues(alpha: 0.24),
                                        Colors.white.withValues(alpha: 0.10),
                                      ],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color:
                                          Colors.white.withValues(alpha: 0.30),
                                    ),
                                  ),
                                  child: Icon(
                                    existing != null
                                        ? LucideIcons.pencilLine
                                        : LucideIcons.calendarPlus,
                                    size: 23,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Flexible(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        existing != null
                                            ? (isSinhala
                                                ? 'දාන සටහන සංස්කරණය කරන්න'
                                                : 'Edit Meal / Donation Booking')
                                            : (isSinhala
                                                ? 'නව දානයක් සටහන් කරන්න'
                                                : 'Add Meal / Donation Booking'),
                                        style: const TextStyle(
                                          fontSize: 21,
                                          fontWeight: FontWeight.w900,
                                          color: Colors.white,
                                          letterSpacing: -0.3,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        isSinhala
                                            ? 'සරල පියවර 2කින් දාන සටහන පුරවා database එකේ සුරකින්න.'
                                            : 'Fill 2 quick sections and save directly to the database.',
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: Colors.white
                                              .withValues(alpha: 0.88),
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        );

                        final backAction = Material(
                          color: Colors.white.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(13),
                          child: InkWell(
                            onTap: _closeBookingFormPage,
                            borderRadius: BorderRadius.circular(13),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 15,
                                vertical: 10.5,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(13),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.28),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    LucideIcons.arrowLeft,
                                    color: Colors.white,
                                    size: 15,
                                  ),
                                  const SizedBox(width: 7),
                                  Text(
                                    isSinhala
                                        ? 'ලැයිස්තුවට ආපසු'
                                        : 'Back to Bookings',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );

                        if (isCompact) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              leftContent,
                              const SizedBox(height: 14),
                              backAction,
                            ],
                          );
                        }
                        return Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(child: leftContent),
                            const SizedBox(width: 16),
                            backAction,
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // Airy 2-Column Side-by-Side Form Layout (Stacks cleanly on narrow screens)
            LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth >= 860) {
                  return IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(flex: 6, child: donorAndScheduleCard),
                        const SizedBox(width: 16),
                        Expanded(flex: 6, child: mealAndItemsCard),
                      ],
                    ),
                  );
                }
                return Column(
                  children: [
                    donorAndScheduleCard,
                    const SizedBox(height: 16),
                    mealAndItemsCard,
                  ],
                );
              },
            ),
            const SizedBox(height: 16),

            // Unified Live Preview & Action Footer Bar
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.96),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFFE4DDFB), width: 1.25),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF4F46E5).withValues(alpha: 0.06),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 12,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _buildMiniSummaryBadge(
                        _formMeal != null
                            ? '${_mealEmoji(_formMeal!)} ${_mealLabel(_formMeal!, isSinhala)}'
                            : (isSinhala ? '🍽️ වේල තෝරන්න' : '🍽️ Select slot'),
                        _formMeal != null
                            ? _mealColor(_formMeal!)
                            : AppColors.muted,
                      ),
                      _buildMiniSummaryBadge(
                        _formDate != null
                            ? '📅 ${_formatDateLabel(_formDate!, isSinhala)}'
                            : (isSinhala ? '📅 දිනය තෝරන්න' : '📅 Select date'),
                        const Color(0xFF4F46E5),
                      ),
                      _buildMiniSummaryBadge(
                        '👥 $_formHeadcount ${isSinhala ? "දෙනෙකුට" : "Elders"}',
                        const Color(0xFF0D9488),
                      ),
                      _buildMiniSummaryBadge(
                        '🍱 ${_formItems.length} ${isSinhala ? "ද්‍රව්‍ය" : "Items"}',
                        const Color(0xFF7C3AED),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _closeBookingFormPage,
                        icon: const Icon(LucideIcons.x, size: 16),
                        label: Text(isSinhala ? 'අවලංගු කරන්න' : 'Cancel'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.body,
                          side: const BorderSide(color: AppColors.border),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 13,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(13),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      FilledButton.icon(
                        onPressed: _isSaving == true
                            ? null
                            : () => _saveBookingForm(isSinhala),
                        icon: _isSaving == true
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(LucideIcons.checkCircle2, size: 17),
                        label: Text(
                          _isSaving == true
                              ? (isSinhala ? 'සුරකිමින්...' : 'Saving...')
                              : (existing != null
                                  ? (isSinhala
                                      ? 'වෙනස්කම් සුරකින්න'
                                      : 'Save Changes')
                                  : (isSinhala
                                      ? 'දානය සුරකින්න'
                                      : 'Save Booking')),
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF4F46E5),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 22,
                            vertical: 14,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isSinhala = ref.watch(languageProvider).isSinhala;
    final authState = ref.watch(authProvider).state;
    final homeName =
        (authState.elderHomeName != null && authState.elderHomeName!.isNotEmpty)
            ? authState.elderHomeName!
            : (isSinhala ? 'වැඩිහිටි නිවාසය' : 'Serene Valley Senior Living');

    final dueSoonList = _bookings.where(_needsTwoDayReminder).toList();
    final upcomingCount = _bookings.where((b) => !b.isCompleted).length;
    final completedCount = _bookings.where((b) => b.isCompleted).length;
    final filtered = _filteredBookings();

    return Scaffold(
      backgroundColor: AppColors.page,
      body: Stack(
        children: [
          const Positioned.fill(
            child: IgnorePointer(
              child: _DanaLotusAuroraBackdrop(),
            ),
          ),
          _isLoading
              ? const Center(child: CircularProgressIndicator())
              : SingleChildScrollView(
                  controller: _scrollController,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 20,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1200),
                      child: _isFormPageOpen
                          ? _buildBookingFormPage(homeName, isSinhala)
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                            _buildHeroHeader(homeName, isSinhala),
                            if (_syncError != null) ...[
                              const SizedBox(height: 12),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 11,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFEF2F2),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: const Color(0xFFFECACA),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      LucideIcons.cloudOff,
                                      size: 17,
                                      color: Color(0xFFDC2626),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        isSinhala
                                            ? 'Server එකෙන් දාන දත්ත ලබාගැනීමට නොහැකි විය. Backend එක restart කර Refresh ඔබන්න.'
                                            : _syncError!,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFF991B1B),
                                        ),
                                      ),
                                    ),
                                    TextButton.icon(
                                      onPressed: _loadDanaBookings,
                                      icon: const Icon(
                                        LucideIcons.refreshCw,
                                        size: 14,
                                      ),
                                      label: Text(
                                        isSinhala ? 'නැවත' : 'Retry',
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: 18),
                            _buildKpiRow(
                              dueSoonCount: dueSoonList.length,
                              upcomingCount: upcomingCount,
                              completedCount: completedCount,
                              isSinhala: isSinhala,
                            ),
                            if (dueSoonList.isNotEmpty) ...[
                              const SizedBox(height: 18),
                              _buildTwoDayAlertSpotlight(dueSoonList, isSinhala),
                            ],
                            const SizedBox(height: 20),
                            _buildFilterToolbar(
                              dueSoonCount: dueSoonList.length,
                              upcomingCount: upcomingCount,
                              completedCount: completedCount,
                              isSinhala: isSinhala,
                            ),
                            const SizedBox(height: 18),
                            if (filtered.isEmpty)
                              _buildEmptyState(isSinhala)
                            else
                              LayoutBuilder(
                                builder: (context, constraints) {
                                  final cols =
                                      constraints.maxWidth >= 980 ? 2 : 1;
                                  final spacing = 16.0;
                                  final cardW = (constraints.maxWidth -
                                          (cols - 1) * spacing) /
                                      cols;
                                  return Wrap(
                                    spacing: spacing,
                                    runSpacing: spacing,
                                    children: filtered
                                        .map(
                                          (b) => SizedBox(
                                            width: cardW,
                                            child:
                                                _buildBookingCard(b, isSinhala),
                                          ),
                                        )
                                        .toList(),
                                  );
                                },
                              ),
                            const SizedBox(height: 28),
                          ],
                        ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ===========================================================================
  // HERO HEADER
  // ===========================================================================
  Widget _buildMiniSummaryBadge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }

  IconData _mealIcon(_DanaMealType type) {
    switch (type) {
      case _DanaMealType.breakfast:
        return LucideIcons.sunrise;
      case _DanaMealType.lunch:
        return LucideIcons.utensils;
      case _DanaMealType.eveningTea:
        return LucideIcons.coffee;
      case _DanaMealType.dinner:
        return LucideIcons.moonStar;
      case _DanaMealType.supplies:
        return LucideIcons.package;
    }
  }

  Widget _buildHeroHeader(String homeName, bool isSinhala) {
    final synced = _isDbSynced == true;
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Stack(
        children: [
          Positioned.fill(
            child: Container(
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
            ),
          ),
          Positioned(
            right: -40,
            top: -55,
            child: IgnorePointer(
              child: Container(
                width: 220,
                height: 220,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      const Color(0xFF5EEAD4).withValues(alpha: 0.22),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 160,
            bottom: -80,
            child: IgnorePointer(
              child: Container(
                width: 210,
                height: 210,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      const Color(0xFFA78BFA).withValues(alpha: 0.20),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isCompact = constraints.maxWidth < 760;

                final leftContent = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Eyebrow pills matching Analytics Dashboard & Weekly Cognitive Wellness
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(99),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.24),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                LucideIcons.utensilsCrossed,
                                size: 12,
                                color: Color(0xFF5EEAD4),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                isSinhala
                                    ? 'දාන සහ පරිත්‍යාග • $homeName'
                                    : 'MEALS & DONATIONS • $homeName',
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                  letterSpacing: 0.3,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 6.5,
                                height: 6.5,
                                decoration: BoxDecoration(
                                  color: synced
                                      ? const Color(0xFF6EE7B7)
                                      : const Color(0xFFFCD34D),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                synced
                                    ? (isSinhala
                                        ? 'සජීවී දත්ත සුරක්ෂිතයි'
                                        : 'Live DB Synced')
                                    : (isSinhala ? 'සම්බන්ධ නැත' : 'Offline'),
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Colors.white.withValues(alpha: 0.24),
                                Colors.white.withValues(alpha: 0.10),
                              ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.30),
                            ),
                          ),
                          child: const Icon(
                            LucideIcons.heartHandshake,
                            size: 24,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isSinhala
                                    ? 'දාන සහ පරිත්‍යාග කළමනාකරණය'
                                    : 'Meals & Donations Manager',
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                  letterSpacing: -0.3,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                isSinhala
                                    ? 'වෙන්කරගත් දාන, වැඩිහිටි ගණන, භාරගත් ද්‍රව්‍ය සහ දින 2 ඇමතුම් මතක් කිරීම් පහසුවෙන් කළමනාකරණය කරන්න.'
                                    : 'Track meal sponsorships, elder headcount, committed items & 2-day call reminders.',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: Colors.white.withValues(alpha: 0.88),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                );

                final rightActions = Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ElevatedButton.icon(
                      onPressed: () =>
                          _openBookingFormPage(isSinhala: isSinhala),
                      icon: const Icon(LucideIcons.plus, size: 16),
                      label: Text(
                        isSinhala ? 'නව දානයක්' : 'Add Booking',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: const Color(0xFF312E81),
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                    ),
                    Material(
                      color: Colors.white.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(13),
                      child: InkWell(
                        onTap: _loadDanaBookings,
                        borderRadius: BorderRadius.circular(13),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10.5,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(13),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.28),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                LucideIcons.refreshCw,
                                size: 15,
                                color: Colors.white,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                isSinhala ? 'නැවුම්' : 'Refresh',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                );

                if (isCompact) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      leftContent,
                      const SizedBox(height: 14),
                      rightActions,
                    ],
                  );
                }
                return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(child: leftContent),
                    const SizedBox(width: 16),
                    rightActions,
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // KPI ROW (Unified Carevora Soft-Border Metric Cards)
  // ===========================================================================
  Widget _buildKpiRow({
    required int dueSoonCount,
    required int upcomingCount,
    required int completedCount,
    required bool isSinhala,
  }) {
    final cards = [
      (
        LucideIcons.bellRing,
        isSinhala ? 'දින 2 ඇතුළත මතක් කළ යුතු' : 'Call Reminders',
        '$dueSoonCount',
        isSinhala ? 'අමතා තහවුරු කරන්න' : 'Pending call confirmation',
        dueSoonCount > 0 ? const Color(0xFFDC2626) : const Color(0xFF0D9488),
        dueSoonCount > 0 ? const Color(0xFFFEF2F2) : const Color(0xFFCCFBF1),
        _activeTab == _DanaFilterTab.dueSoon,
      ),
      (
        LucideIcons.calendarCheck2,
        isSinhala ? 'ඉදිරි දාන වෙන්කිරීම්' : 'Upcoming Bookings',
        '$upcomingCount',
        isSinhala ? 'සැලසුම් කළ දාන' : 'Scheduled meals & donations',
        const Color(0xFF4F46E5),
        const Color(0xFFEEF2FF),
        _activeTab == _DanaFilterTab.upcoming,
      ),
      (
        LucideIcons.users,
        isSinhala ? 'නේවාසික වැඩිහිටි ගණන' : 'Default Elder Headcount',
        '$_defaultResidentCount',
        isSinhala ? 'සෑම දානයකටම සාමාන්‍ය' : 'Elders at the home',
        const Color(0xFF0284C7),
        const Color(0xFFE0F2FE),
        false,
      ),
      (
        LucideIcons.checkCircle2,
        isSinhala ? 'සම්පූර්ණ වූ දාන' : 'Completed Donations',
        '$completedCount',
        isSinhala ? 'සාර්ථකව ලැබුණු දාන' : 'Fulfilled donations',
        const Color(0xFF059669),
        const Color(0xFFDCFCE7),
        _activeTab == _DanaFilterTab.completed,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 920
            ? 4
            : (constraints.maxWidth >= 540 ? 2 : 1);
        final spacing = 14.0;
        final w = (constraints.maxWidth - (cols - 1) * spacing) / cols;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: List.generate(cards.length, (i) {
            final (icon, title, value, sub, color, softBg, isActive) = cards[i];
            return SizedBox(
              width: w,
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: i == 0
                      ? () =>
                          setState(() => _activeTab = _DanaFilterTab.dueSoon)
                      : (i == 1
                          ? () => setState(
                              () => _activeTab = _DanaFilterTab.upcoming,
                            )
                          : (i == 3
                              ? () => setState(
                                  () => _activeTab = _DanaFilterTab.completed,
                                )
                              : () => _editDefaultHeadcount(isSinhala))),
                  borderRadius: BorderRadius.circular(18),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.96),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: isActive
                            ? color.withValues(alpha: 0.70)
                            : const Color(0xFFE5DEFF),
                        width: isActive ? 1.6 : 1.15,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: (isActive ? color : const Color(0xFF4F46E5))
                              .withValues(alpha: isActive ? 0.11 : 0.04),
                          blurRadius: isActive ? 16 : 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: softBg,
                            borderRadius: BorderRadius.circular(13),
                          ),
                          child: Icon(icon, color: color, size: 20),
                        ),
                        const SizedBox(width: 13),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.muted,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Row(
                                children: [
                                  Text(
                                    value,
                                    style: TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w900,
                                      color: isActive ? color : AppColors.navy,
                                      height: 1.1,
                                    ),
                                  ),
                                  if (i == 2) ...[
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.all(4),
                                      decoration: BoxDecoration(
                                        color: softBg,
                                        borderRadius: BorderRadius.circular(7),
                                      ),
                                      child: Icon(
                                        LucideIcons.pencil,
                                        size: 11.5,
                                        color: color,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                sub,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppColors.body,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
        );
      },
    );
  }

  Future<void> _editDefaultHeadcount(bool isSi) async {
    int temp = _defaultResidentCount;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setD) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            isSi
                ? 'නේවාසික වැඩිහිටි සංඛ්‍යාව වෙනස් කරන්න'
                : 'Update Default Elder Headcount',
          ),
          content: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                onPressed: temp > 1 ? () => setD(() => temp--) : null,
                icon: const Icon(LucideIcons.minusCircle, size: 28),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  '$temp',
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w900,
                    color: AppColors.navy,
                  ),
                ),
              ),
              IconButton(
                onPressed: () => setD(() => temp++),
                icon: const Icon(LucideIcons.plusCircle, size: 28),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(isSi ? 'වසන්න' : 'Cancel'),
            ),
            FilledButton(
              onPressed: () {
                setState(() => _defaultResidentCount = temp);
                _saveHeadcountPreference(temp);
                Navigator.pop(ctx);
              },
              child: Text(isSi ? 'සුරකින්න' : 'Save'),
            ),
          ],
        ),
      ),
    );
  }

  // ===========================================================================
  // 2-DAY ADVANCE REMINDER SPOTLIGHT ALERT
  // ===========================================================================
  Widget _buildTwoDayAlertSpotlight(
    List<_DanaBooking> dueSoon,
    bool isSinhala,
  ) {
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFFFFF), Color(0xFFFFF8F5)],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFFECACA), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFEF4444).withValues(alpha: 0.06),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(19),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 3.5,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Color(0xFFF97316),
                    Color(0xFFEF4444),
                    Color(0xFFEC4899),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 15, 18, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFFF97316), Color(0xFFEF4444)],
                          ),
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFFEF4444)
                                  .withValues(alpha: 0.24),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: const Icon(
                          LucideIcons.bellRing,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  isSinhala
                                      ? 'දින 2 ඇමතුම් මතක් කිරීම්'
                                      : 'Call Reminders Needed',
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.navy,
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFEF2F2),
                                    borderRadius: BorderRadius.circular(99),
                                    border: Border.all(
                                      color: const Color(0xFFFECACA),
                                    ),
                                  ),
                                  child: Text(
                                    isSinhala
                                        ? '${dueSoon.length}ක් පොරොත්තුයි'
                                        : '${dueSoon.length} pending',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFFDC2626),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              isSinhala
                                  ? 'දානයට දින 2කට පෙර අමතා ආහාර විස්තර සහ වැඩිහිටියන් සංඛ්‍යාව තහවුරු කරන්න'
                                  : 'Call donors 2 days ahead to confirm meal details & headcount',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Column(
                    children: [
                      for (int i = 0; i < dueSoon.length; i++) ...[
                        if (i > 0) const SizedBox(height: 10),
                        _buildTwoDayReminderRow(dueSoon[i], isSinhala),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTwoDayReminderRow(_DanaBooking b, bool isSinhala) {
    final mealClr = _mealColor(b.mealType);
    final nameParts = b.donorName
        .replaceAll(
          RegExp(r'^(Mr\.?|Mrs\.?|Ms\.?|Dr\.?)\s*', caseSensitive: false),
          '',
        )
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    final initials = nameParts.isEmpty
        ? 'DN'
        : nameParts.take(2).map((p) => p[0]).join().toUpperCase();
    final itemCount = b.items.length;
    final itemsText = isSinhala
        ? 'ද්‍රව්‍ය $itemCountක්'
        : (itemCount == 1 ? '1 item' : '$itemCount items');
    final eldersText = isSinhala
        ? 'වැඩිහිටියන් ${b.residentCount}'
        : (b.residentCount == 1
            ? '1 elder'
            : '${b.residentCount} elders');

    final infoSection = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 42,
          height: 42,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: mealClr.withValues(alpha: 0.11),
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: mealClr.withValues(alpha: 0.28)),
          ),
          child: Text(
            initials,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w900,
              color: mealClr,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    b.donorName,
                    style: const TextStyle(
                      fontSize: 14.5,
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
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(color: const Color(0xFFFECACA)),
                    ),
                    child: Text(
                      _relativeDayChip(b, isSinhala),
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFFDC2626),
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: mealClr.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(
                        color: mealClr.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _mealIcon(b.mealType),
                          size: 12,
                          color: mealClr,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${_mealLabel(b.mealType, isSinhala)} • ${_mealTimeHint(b.mealType, isSinhala)}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: mealClr,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 10,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        LucideIcons.phone,
                        size: 12.5,
                        color: Color(0xFF4F46E5),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        b.phone,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF312E81),
                        ),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        LucideIcons.calendar,
                        size: 12.5,
                        color: Color(0xFF64748B),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _formatDateLabel(b.date, isSinhala),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF475569),
                        ),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        LucideIcons.users,
                        size: 12.5,
                        color: Color(0xFF0D9488),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '$eldersText • $itemsText',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF0F766E),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );

    final actionsSection = Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        FilledButton.icon(
          onPressed: () => _openCallReminderSheet(b, isSinhala),
          icon: const Icon(LucideIcons.phoneCall, size: 14),
          label: Text(
            isSinhala ? 'අමතන්න' : 'Call Now',
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFF059669),
            foregroundColor: Colors.white,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(11),
            ),
          ),
        ),
        OutlinedButton.icon(
          onPressed: () => _toggleReminderSent(b, isSinhala),
          icon: const Icon(LucideIcons.checkCircle2, size: 14),
          label: Text(
            isSinhala ? 'තහවුරු කළා' : 'Mark Done',
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          style: OutlinedButton.styleFrom(
            foregroundColor: const Color(0xFF4F46E5),
            backgroundColor: const Color(0xFFFAF9FF),
            side: const BorderSide(color: Color(0xFFD8CCFF)),
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(11),
            ),
          ),
        ),
      ],
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: const Color(0xFFF3E8FF)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1E1B4B).withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= 680) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: infoSection),
                const SizedBox(width: 14),
                actionsSection,
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              infoSection,
              const SizedBox(height: 12),
              actionsSection,
            ],
          );
        },
      ),
    );
  }

  // ===========================================================================
  // FILTER TOOLBAR & SEARCH (Full-Width Segmented Tabs + Balanced Slot/Search Row)
  // ===========================================================================
  Widget _buildFilterToolbar({
    required int dueSoonCount,
    required int upcomingCount,
    required int completedCount,
    required bool isSinhala,
  }) {
    final tabs = [
      (
        _DanaFilterTab.dueSoon,
        LucideIcons.bellRing,
        isSinhala ? 'දින 2 මතක් කිරීම්' : 'Call Reminders',
        dueSoonCount,
      ),
      (
        _DanaFilterTab.upcoming,
        LucideIcons.calendar,
        isSinhala ? 'ඉදිරි දාන' : 'Upcoming',
        upcomingCount,
      ),
      (
        _DanaFilterTab.completed,
        LucideIcons.checkCircle2,
        isSinhala ? 'සම්පූර්ණ වූ' : 'Completed',
        completedCount,
      ),
      (
        _DanaFilterTab.all,
        LucideIcons.layoutList,
        isSinhala ? 'සියල්ල' : 'All Bookings',
        _bookings.length,
      ),
    ];

    Widget buildTabButton(
      (_DanaFilterTab, IconData, String, int) t, {
      required bool expand,
    }) {
      final active = _activeTab == t.$1;
      final child = Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => setState(() => _activeTab = t.$1),
          borderRadius: BorderRadius.circular(13),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 170),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10.5),
            decoration: BoxDecoration(
              gradient: active
                  ? const LinearGradient(
                      colors: [Color(0xFF4F46E5), Color(0xFF7C3AED)],
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                    )
                  : null,
              borderRadius: BorderRadius.circular(13),
              boxShadow: active
                  ? [
                      BoxShadow(
                        color: const Color(0xFF4F46E5).withValues(alpha: 0.25),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
              children: [
                Icon(
                  t.$2,
                  size: 14.5,
                  color: active ? Colors.white : const Color(0xFF4F46E5),
                ),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    t.$3,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: active ? Colors.white : AppColors.navy,
                    ),
                  ),
                ),
                const SizedBox(width: 7),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: active
                        ? Colors.white.withValues(alpha: 0.22)
                        : const Color(0xFFEEF2FF),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    '${t.$4}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      color: active ? Colors.white : const Color(0xFF4F46E5),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      return expand ? Expanded(child: child) : child;
    }

    final hasActiveFilters = _mealFilter != null || _searchQuery.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Row 1: Full-Width Analytics-Style Segmented Status Bar (Zero dead space!)
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.96),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE5DEFF), width: 1.2),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF4F46E5).withValues(alpha: 0.05),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >= 640) {
                return Row(
                  children: [
                    for (int i = 0; i < tabs.length; i++) ...[
                      buildTabButton(tabs[i], expand: true),
                      if (i < tabs.length - 1) const SizedBox(width: 6),
                    ],
                  ],
                );
              }
              return Wrap(
                spacing: 6,
                runSpacing: 6,
                children: tabs
                    .map((t) => buildTabButton(t, expand: false))
                    .toList(),
              );
            },
          ),
        ),
        const SizedBox(height: 12),

        // Row 2: Balanced Slot Filter Pills (Left) + Sleek Search Bar (Right)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.96),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE5DEFF), width: 1.15),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF4F46E5).withValues(alpha: 0.035),
                blurRadius: 12,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isWide =
                  constraints.maxWidth >= (isSinhala ? 1140 : 980);

              final slotPills = Wrap(
                spacing: 7,
                runSpacing: 7,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _buildSlotFilterPill(
                    icon: LucideIcons.layers,
                    label: isSinhala ? 'සියලු වේලාවන්' : 'All Slots',
                    color: const Color(0xFF4F46E5),
                    selected: _mealFilter == null,
                    onTap: () => setState(() => _mealFilter = null),
                  ),
                  ..._DanaMealType.values.map(
                    (m) => _buildSlotFilterPill(
                      icon: _mealIcon(m),
                      label: _mealLabel(m, isSinhala),
                      color: _mealColor(m),
                      selected: _mealFilter == m,
                      onTap: () => setState(
                        () => _mealFilter = _mealFilter == m ? null : m,
                      ),
                    ),
                  ),
                  if (hasActiveFilters)
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () {
                          _searchController.clear();
                          setState(() {
                            _mealFilter = null;
                            _searchQuery = '';
                          });
                        },
                        borderRadius: BorderRadius.circular(99),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 5,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                LucideIcons.rotateCcw,
                                size: 12.5,
                                color: Color(0xFF64748B),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                isSinhala ? 'මකන්න' : 'Reset',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              );

              final searchBox = TextField(
                controller: _searchController,
                onChanged: (v) => setState(() => _searchQuery = v),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.navy,
                ),
                decoration: InputDecoration(
                  hintText: isSinhala
                      ? 'නම, අංකය හෝ ආහාර සොයන්න...'
                      : 'Search donor, phone or item...',
                  hintStyle: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.muted,
                  ),
                  prefixIcon: const Icon(
                    LucideIcons.search,
                    size: 16,
                    color: Color(0xFF4F46E5),
                  ),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                          icon: const Icon(
                            LucideIcons.x,
                            size: 15,
                            color: AppColors.muted,
                          ),
                        )
                      : null,
                  isDense: true,
                  filled: true,
                  fillColor: const Color(0xFFFAF9FF),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10.5,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(99),
                    borderSide: const BorderSide(color: Color(0xFFE5DEFF)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(99),
                    borderSide: const BorderSide(
                      color: Color(0xFF4F46E5),
                      width: 1.5,
                    ),
                  ),
                ),
              );

              if (isWide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    slotPills,
                    const SizedBox(width: 16),
                    Expanded(child: searchBox),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  searchBox,
                  const SizedBox(height: 10),
                  slotPills,
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildSlotFilterPill({
    required IconData icon,
    required String label,
    required Color color,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(99),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: selected
                ? color.withValues(alpha: 0.13)
                : const Color(0xFFFAF9FF),
            borderRadius: BorderRadius.circular(99),
            border: Border.all(
              color: selected ? color : const Color(0xFFE5DEFF),
              width: selected ? 1.4 : 1.0,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: selected ? color : color.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  size: 11.5,
                  color: selected ? Colors.white : color,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: selected ? color : AppColors.navy,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  // MEAL / DONATION BOOKING CARD (Refined Carevora Card Design)
  // ===========================================================================
  Widget _buildBookingCard(_DanaBooking b, bool isSinhala) {
    final mealClr = _mealColor(b.mealType);
    final urgent = _needsTwoDayReminder(b);
    final days = _daysUntil(b);
    final checkedCount = b.items.where((i) => i.checked).length;
    final totalItems = b.items.length;
    final double verifyRatio =
        totalItems == 0 ? 0.0 : (checkedCount / totalItems).clamp(0.0, 1.0);

    final nameParts = b.donorName
        .replaceAll(RegExp(r'^(Mr\.?|Mrs\.?|Ms\.?|Dr\.?)\s*', caseSensitive: false), '')
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    final initials = nameParts.isEmpty
        ? 'DN'
        : nameParts
            .take(2)
            .map((p) => p[0])
            .join()
            .toUpperCase();

    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.97),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: urgent
              ? const Color(0xFFF87171)
              : (b.isCompleted
                  ? const Color(0xFF86EFAC)
                  : const Color(0xFFE5DEFF)),
          width: urgent ? 1.6 : 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: (urgent ? const Color(0xFFEF4444) : const Color(0xFF4F46E5))
                .withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(19),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 3.5,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: urgent
                      ? const [Color(0xFFEF4444), Color(0xFFF97316)]
                      : (b.isCompleted
                          ? const [Color(0xFF059669), Color(0xFF14B8A6)]
                          : [mealClr, const Color(0xFF4F46E5)]),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Top Meal Badge + Relative Countdown Pill
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: mealClr.withValues(alpha: 0.11),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _mealIcon(b.mealType),
                              size: 13.5,
                              color: mealClr,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '${_mealLabel(b.mealType, isSinhala)} • ${_mealTimeHint(b.mealType, isSinhala)}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: mealClr,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4.5,
                        ),
                        decoration: BoxDecoration(
                          color: b.isCompleted
                              ? const Color(0xFFDCFCE7)
                              : (urgent
                                  ? const Color(0xFFFEE2E2)
                                  : (days <= 5
                                      ? const Color(0xFFFEF3C7)
                                      : const Color(0xFFF1F5F9))),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          _relativeDayChip(b, isSinhala),
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: b.isCompleted
                                ? const Color(0xFF15803D)
                                : (urgent
                                    ? const Color(0xFFB91C1C)
                                    : const Color(0xFF334155)),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Donor Avatar + Name + Headcount Badge
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              mealClr.withValues(alpha: 0.18),
                              const Color(0xFFEEF2FF),
                            ],
                          ),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: mealClr.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Text(
                          initials,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w900,
                            color: mealClr,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              b.donorName,
                              style: const TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w900,
                                color: AppColors.navy,
                              ),
                            ),
                            if (b.occasionOrGroup.isNotEmpty) ...[
                              const SizedBox(height: 1),
                              Text(
                                b.occasionOrGroup,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.muted,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF5F3FF),
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(color: const Color(0xFFDDD6FE)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              LucideIcons.users,
                              size: 13.5,
                              color: Color(0xFF4F46E5),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              isSinhala
                                  ? 'වැඩිහිටියන් ${b.residentCount}'
                                  : '${b.residentCount} Elders',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF4F46E5),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Date, Phone & Reminder Status Chips
                  Wrap(
                    spacing: 8,
                    runSpacing: 7,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFAF9FF),
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(color: const Color(0xFFE5DEFF)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              LucideIcons.calendar,
                              size: 13,
                              color: Color(0xFF4F46E5),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              _formatDateLabel(b.date, isSinhala),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppColors.navy,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: () => _openCallReminderSheet(b, isSinhala),
                          borderRadius: BorderRadius.circular(99),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEFF6FF),
                              borderRadius: BorderRadius.circular(99),
                              border:
                                  Border.all(color: const Color(0xFFBFDBFE)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  LucideIcons.phone,
                                  size: 13,
                                  color: Color(0xFF1D4ED8),
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  b.phone,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF1D4ED8),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: b.reminderSent
                              ? const Color(0xFFDCFCE7)
                              : const Color(0xFFFFFBEB),
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(
                            color: b.reminderSent
                                ? const Color(0xFF86EFAC)
                                : const Color(0xFFFDE68A),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              b.reminderSent
                                  ? LucideIcons.bellCheck
                                  : LucideIcons.clock,
                              size: 12.5,
                              color: b.reminderSent
                                  ? const Color(0xFF15803D)
                                  : const Color(0xFFB45309),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              b.reminderSent
                                  ? (isSinhala
                                      ? 'මතක් කළා (${b.reminderCallTime ?? "✓"})'
                                      : 'Reminded (${b.reminderCallTime ?? "✓"})')
                                  : (isSinhala
                                      ? 'දින 2 මතක් කිරීම බලාපොරොත්තු'
                                      : 'Awaiting 2-day call'),
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: b.reminderSent
                                    ? const Color(0xFF15803D)
                                    : const Color(0xFFB45309),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 13),

                  // Committed Items Interactive Checklist with Progress Bar
                  Container(
                    padding: const EdgeInsets.all(13),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFAF9FF),
                      borderRadius: BorderRadius.circular(15),
                      border: Border.all(color: const Color(0xFFEAE4FB)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              isSinhala ? 'භාරගත් ද්‍රව්‍ය' : 'Committed Items',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: AppColors.navy,
                              ),
                            ),
                            Text(
                              isSinhala
                                  ? '$checkedCount / $totalItems තහවුරුයි'
                                  : '$checkedCount / $totalItems verified',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: checkedCount == totalItems &&
                                        totalItems > 0
                                    ? const Color(0xFF0D9488)
                                    : const Color(0xFF4F46E5),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: LinearProgressIndicator(
                            value: verifyRatio,
                            minHeight: 4.5,
                            backgroundColor: const Color(0xFFEDE9FE),
                            color: checkedCount == totalItems && totalItems > 0
                                ? const Color(0xFF0D9488)
                                : const Color(0xFF4F46E5),
                          ),
                        ),
                        const SizedBox(height: 9),
                        Wrap(
                          spacing: 7,
                          runSpacing: 6,
                          children: List.generate(b.items.length, (idx) {
                            final item = b.items[idx];
                            return Material(
                              color: Colors.transparent,
                              child: InkWell(
                                onTap: () => _toggleBookingItem(b, idx),
                                borderRadius: BorderRadius.circular(99),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: item.checked
                                        ? const Color(0xFFDCFCE7)
                                        : Colors.white,
                                    borderRadius: BorderRadius.circular(99),
                                    border: Border.all(
                                      color: item.checked
                                          ? const Color(0xFF4ADE80)
                                          : const Color(0xFFD8D0F5),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        item.checked
                                            ? LucideIcons.checkCircle2
                                            : LucideIcons.circle,
                                        size: 13.5,
                                        color: item.checked
                                            ? const Color(0xFF15803D)
                                            : AppColors.muted,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        item.name,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: item.checked
                                              ? const Color(0xFF065F46)
                                              : AppColors.navy,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          }),
                        ),
                        if (b.dietaryNote.isNotEmpty) ...[
                          const SizedBox(height: 9),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6.5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFFBEB),
                              borderRadius: BorderRadius.circular(10),
                              border:
                                  Border.all(color: const Color(0xFFFDE68A)),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(
                                  LucideIcons.heartPulse,
                                  size: 13.5,
                                  color: Color(0xFFD97706),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    b.dietaryNote,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF92400E),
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
                  const SizedBox(height: 14),

                  // Card Action Buttons Row
                  Row(
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            FilledButton.icon(
                              onPressed: () =>
                                  _openCallReminderSheet(b, isSinhala),
                              icon: const Icon(LucideIcons.phoneCall, size: 14),
                              label: Text(
                                isSinhala
                                    ? 'Call මතක් කිරීම'
                                    : 'Call Reminder',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              style: FilledButton.styleFrom(
                                backgroundColor: urgent
                                    ? const Color(0xFFEF4444)
                                    : const Color(0xFF4F46E5),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(11),
                                ),
                              ),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => _toggleCompleted(b),
                              icon: Icon(
                                b.isCompleted
                                    ? LucideIcons.rotateCcw
                                    : LucideIcons.checkCheck,
                                size: 14,
                              ),
                              label: Text(
                                b.isCompleted
                                    ? (isSinhala ? 'නැවත විවෘත' : 'Reopen')
                                    : (isSinhala
                                        ? 'සම්පූර්ණයි'
                                        : 'Mark Complete'),
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFF0F766E),
                                side: const BorderSide(
                                  color: Color(0xFF99F6E4),
                                ),
                                backgroundColor: const Color(0xFFF0FDFA),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 13,
                                  vertical: 10,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(11),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Tooltip(
                        message: isSinhala ? 'සංස්කරණය' : 'Edit',
                        child: InkWell(
                          onTap: () => _openBookingFormPage(
                            isSinhala: isSinhala,
                            existing: b,
                          ),
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: const Color(0xFFEEF2FF),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              LucideIcons.pencil,
                              size: 15,
                              color: Color(0xFF4F46E5),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Tooltip(
                        message: isSinhala ? 'මකන්න' : 'Delete',
                        child: InkWell(
                          onTap: () => _confirmAndDeleteBooking(b, isSinhala),
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF2F2),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              LucideIcons.trash2,
                              size: 15,
                              color: Color(0xFFEF4444),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(bool isSinhala) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 40),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFFFFFFF), Color(0xFFF6F4FF), Color(0xFFF0FDFA)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFE4DDFB), width: 1.3),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF4F46E5).withValues(alpha: 0.05),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFEEF2FF), Color(0xFFCCFBF1)],
              ),
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFFC7D2FE)),
            ),
            child: const Center(
              child: Icon(
                LucideIcons.heartHandshake,
                size: 32,
                color: Color(0xFF4F46E5),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            _bookings.isEmpty
                ? (isSinhala
                    ? 'තවම දාන සටහන් කිසිවක් ඇතුළත් කර නොමැත'
                    : 'No Meals or Donations Recorded Yet')
                : (isSinhala
                    ? 'මෙම කොටසේ දැනට දාන සටහන් නොමැත'
                    : 'No bookings match this filter'),
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w900,
              color: AppColors.navy,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _bookings.isEmpty
                ? (isSinhala
                    ? 'වැඩිහිටි නිවාසයේ ඉදිරි දාන, වැඩිහිටි සංඛ්‍යාව සහ දින 2 ඇමතුම් මතක් කිරීම් සුරක්ෂිතව සටහන් කරන්න.'
                    : 'Record upcoming sponsored meals and supply donations safely in the facility database with automatic 2-day reminders.')
                : (isSinhala
                    ? 'වෙනත් filter එකක් තෝරන්න හෝ අලුත් දාන සටහනක් එක් කරන්න.'
                    : 'Try another filter tab or add a new booking.'),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.muted,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: () => _openBookingFormPage(isSinhala: isSinhala),
            icon: const Icon(LucideIcons.plusCircle, size: 18),
            label: Text(
              isSinhala ? 'නව දානයක් එක් කරන්න' : 'Add New Booking',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF4F46E5),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Serene animated Lotus Petal & Warm Aurora backdrop exclusively for Dana & Alms.
class _DanaLotusAuroraBackdrop extends StatefulWidget {
  const _DanaLotusAuroraBackdrop();

  @override
  State<_DanaLotusAuroraBackdrop> createState() =>
      _DanaLotusAuroraBackdropState();
}

class _DanaLotusAuroraBackdropState extends State<_DanaLotusAuroraBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 26),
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
            painter: _DanaLotusAuroraPainter(_controller.value),
            size: Size.infinite,
          );
        },
      ),
    );
  }
}

class _DanaLotusAuroraPainter extends CustomPainter {
  final double t;

  const _DanaLotusAuroraPainter(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final tau = math.pi * 2;

    // 1. Soft breathing aurora halos (lavender, warm gold, calm teal)
    final halos = [
      (
        Offset(
          w * (0.14 + 0.04 * math.sin(t * tau)),
          h * (0.18 + 0.03 * math.cos(t * tau)),
        ),
        math.min(w, h) * 0.36,
        const Color(0xFF8B5CF6).withValues(alpha: 0.075),
      ),
      (
        Offset(
          w * (0.86 + 0.035 * math.cos(t * tau)),
          h * (0.24 + 0.04 * math.sin(t * tau)),
        ),
        math.min(w, h) * 0.34,
        const Color(0xFF14B8A6).withValues(alpha: 0.07),
      ),
      (
        Offset(
          w * (0.76 + 0.04 * math.sin(t * tau + 1.4)),
          h * (0.82 + 0.03 * math.cos(t * tau + 0.9)),
        ),
        math.min(w, h) * 0.32,
        const Color(0xFFF59E0B).withValues(alpha: 0.06),
      ),
    ];

    for (final (center, radius, color) in halos) {
      final paint = Paint()
        ..shader = RadialGradient(
          colors: [color, color.withValues(alpha: 0.0)],
        ).createShader(Rect.fromCircle(center: center, radius: radius));
      canvas.drawCircle(center, radius, paint);
    }

    // 2. Gentle concentric serenity ripples (bottom-left & top-right)
    final rippleCenters = [
      Offset(w * 0.08, h * 0.78),
      Offset(w * 0.92, h * 0.62),
    ];
    for (int cIdx = 0; cIdx < rippleCenters.length; cIdx++) {
      final c = rippleCenters[cIdx];
      for (int ring = 0; ring < 3; ring++) {
        final phase = (t + ring / 3.0 + cIdx * 0.25) % 1.0;
        final r = 24.0 + phase * 110.0;
        final alpha = ((1.0 - phase) * 0.14).clamp(0.0, 0.14);
        final p = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = (cIdx == 0
                  ? const Color(0xFF7C3AED)
                  : const Color(0xFF0D9488))
              .withValues(alpha: alpha);
        canvas.drawCircle(c, r, p);
      }
    }

    // 3. Gently drifting translucent lotus petals
    const petalSpecs = [
      (0.10, 0.25, 13.0, 0.12, Color(0xFFEC4899)),
      (0.26, 0.72, 11.0, 0.45, Color(0xFF8B5CF6)),
      (0.48, 0.14, 10.0, 0.72, Color(0xFF14B8A6)),
      (0.68, 0.85, 14.0, 0.28, Color(0xFFF59E0B)),
      (0.84, 0.38, 12.0, 0.61, Color(0xFFEC4899)),
      (0.92, 0.78, 11.0, 0.88, Color(0xFF6366F1)),
      (0.35, 0.46, 9.5, 0.19, Color(0xFF0D9488)),
      (0.58, 0.60, 10.5, 0.52, Color(0xFFA855F7)),
    ];

    for (int i = 0; i < petalSpecs.length; i++) {
      final (bx, by, len, offset, baseColor) = petalSpecs[i];
      final yNorm = (by - ((t + offset) % 1.0) * 0.35 + 1.0) % 1.0;
      final xNorm = bx + 0.025 * math.sin((t + offset) * tau + i);
      final cx = w * xNorm;
      final cy = h * yNorm;
      final angle = 0.55 * math.sin((t + offset) * tau + i * 0.7);

      canvas.save();
      canvas.translate(cx, cy);
      canvas.rotate(angle);

      final path = Path()
        ..moveTo(0, -len)
        ..quadraticBezierTo(len * 0.65, -len * 0.15, 0, len)
        ..quadraticBezierTo(-len * 0.65, -len * 0.15, 0, -len)
        ..close();

      final fill = Paint()
        ..color = baseColor.withValues(alpha: 0.14)
        ..style = PaintingStyle.fill;
      final stroke = Paint()
        ..color = baseColor.withValues(alpha: 0.24)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9;

      canvas.drawPath(path, fill);
      canvas.drawPath(path, stroke);
      canvas.restore();
    }

    // 4. Subtle twinkling 4-point blessing sparkles
    const sparkleCoords = [
      (0.18, 0.42, 0.1),
      (0.42, 0.82, 0.35),
      (0.62, 0.22, 0.6),
      (0.79, 0.54, 0.8),
      (0.29, 0.18, 0.5),
      (0.88, 0.16, 0.22),
    ];
    for (final (sx, sy, phase) in sparkleCoords) {
      final pulse = 0.5 + 0.5 * math.sin((t * 2 + phase) * tau);
      final cx = w * sx;
      final cy = h * sy;
      final r = 4.0 + pulse * 3.5;
      final p = Paint()
        ..color = const Color(0xFFF59E0B).withValues(alpha: 0.10 + pulse * 0.18)
        ..strokeWidth = 1.2
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(cx - r, cy), Offset(cx + r, cy), p);
      canvas.drawLine(Offset(cx, cy - r), Offset(cx, cy + r), p);
    }
  }

  @override
  bool shouldRepaint(covariant _DanaLotusAuroraPainter oldDelegate) =>
      oldDelegate.t != t;
}
