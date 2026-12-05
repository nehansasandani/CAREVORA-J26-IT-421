import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
        'dateIso': date.toIso8601String(),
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
      residentCount: (json['residentCount'] as num?)?.toInt() ?? 25,
      items: rawItems
          .map((e) => _DanaItem.fromJson(e as Map<String, dynamic>))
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
  static const String _prefsBookingsKey = 'carevora_dana_bookings_v1';
  static const String _prefsHeadcountKey = 'carevora_dana_default_headcount_v1';

  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  _DanaFilterTab _activeTab = _DanaFilterTab.upcoming;
  _DanaMealType? _mealFilter;

  int _defaultResidentCount = 28;
  List<_DanaBooking> _bookings = [];
  bool _isLoading = true;

  // Dedicated Full-Page Add / Edit Form State (replaces popup dialog)
  bool _isFormPageOpen = false;
  _DanaBooking? _editingBooking;
  final TextEditingController _donorCtrl = TextEditingController();
  final TextEditingController _phoneCtrl = TextEditingController();
  final TextEditingController _occasionCtrl = TextEditingController();
  final TextEditingController _dietaryCtrl = TextEditingController();
  final TextEditingController _customItemCtrl = TextEditingController();
  DateTime _formDate = DateTime.now().add(const Duration(days: 2));
  _DanaMealType _formMeal = _DanaMealType.lunch;
  int _formHeadcount = 28;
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

  List<_DanaBooking> _seedDefaultBookings() {
    final today = _todayDateOnly();
    return [
      _DanaBooking(
        id: 'dana_seed_1',
        donorName: 'කමල් පෙරේරා මහතා සහ පවුල',
        phone: '0774528910',
        occasionOrGroup: 'පියාණන්ගේ අනුස්මරණ දානය • මහරගම',
        date: today.add(const Duration(days: 1)),
        mealType: _DanaMealType.lunch,
        residentCount: 28,
        items: const [
          _DanaItem(name: 'සුදු බත් සහ රතු බත්', checked: true),
          _DanaItem(name: 'පරිප්පු, මාළු හා පලා මැල්ලුම්', checked: true),
          _DanaItem(name: 'පලතුරු සහ යෝගට් අතුරුපස', checked: false),
          _DanaItem(name: 'පානීය ජල බෝතල් 30', checked: false),
        ],
        dietaryNote: 'දියවැඩියා වැඩිහිටියන් 6 දෙනෙකුට සීනි රහිත අතුරුපස සූදානම් කරන්න.',
        reminderSent: false,
      ),
      _DanaBooking(
        id: 'dana_seed_2',
        donorName: 'ශ්‍රී ලංකා කාන්තා සමිතිය (නදීකා මිය)',
        phone: '0718934420',
        occasionOrGroup: 'මාසික ආශිර්වාද තේ පැන් හා පිරිකර',
        date: today.add(const Duration(days: 2)),
        mealType: _DanaMealType.eveningTea,
        residentCount: 28,
        items: const [
          _DanaItem(name: 'සීනි අඩු කිරි තේ සහ කෝපි', checked: true),
          _DanaItem(name: 'හැලප, කෙසෙල් හා බිස්කට්', checked: true),
          _DanaItem(name: 'සබන් හා දත් බෙහෙත් පැකට් 28', checked: false),
        ],
        dietaryNote: 'සවස 3:30ට පමණ රැගෙන ඒමට නියමිතයි.',
        reminderSent: false,
      ),
      _DanaBooking(
        id: 'dana_seed_3',
        donorName: 'වෛද්‍ය රුවන් ජයසිංහ මහතා',
        phone: '0762140988',
        occasionOrGroup: 'උපන්දින ආශිර්වාද උදෑසන දානය',
        date: today.add(const Duration(days: 5)),
        mealType: _DanaMealType.breakfast,
        residentCount: 30,
        items: const [
          _DanaItem(name: 'රතු කැකුළු කිරිබත් සහ ලුණු මිරිස්', checked: true),
          _DanaItem(name: 'ඉඳිආප්ප 300 හා කිරි හොදි', checked: true),
          _DanaItem(name: 'කෝලිකුට්ටු කෙසෙල් සහ කිරි තේ', checked: true),
        ],
        dietaryNote: 'ලුණු අඩු සහ මෘදු ආහාර ලෙස පිසීමට පොරොන්දු වී ඇත.',
        reminderSent: false,
      ),
      _DanaBooking(
        id: 'dana_seed_4',
        donorName: 'සඳමාලි විජේසේකර මහත්මිය',
        phone: '0703319945',
        occasionOrGroup: 'වියළි ආහාර සහ ඖෂධ පරිත්‍යාගය',
        date: today.add(const Duration(days: 2)),
        mealType: _DanaMealType.supplies,
        residentCount: 28,
        items: const [
          _DanaItem(name: 'රතු සහල් කි.ග්‍රෑ. 25', checked: true),
          _DanaItem(name: 'පරිප්පු, සීනි සහ කිරිපිටි පැකට්', checked: true),
          _DanaItem(name: 'වැඩිහිටි සනීපාරක්ෂක ද්‍රව්‍ය', checked: true),
        ],
        dietaryNote: 'දින 2කට පෙර ඇමතුම ලබා දී තහවුරු කර ගන්නා ලදී.',
        reminderSent: true,
        reminderCallTime: 'අද පෙ.ව. 9:40',
      ),
      _DanaBooking(
        id: 'dana_seed_5',
        donorName: 'සුනිල් රණතුංග මහතා',
        phone: '0779012233',
        occasionOrGroup: 'රාත්‍රී සරල ආහාර දානය',
        date: today.subtract(const Duration(days: 2)),
        mealType: _DanaMealType.dinner,
        residentCount: 28,
        items: const [
          _DanaItem(name: 'කුරක්කන් තලප හා එළවළු හොදි', checked: true),
          _DanaItem(name: 'උණුසුම් කැඳ සහ ඉඳිආප්ප', checked: true),
        ],
        dietaryNote: 'සියලු ආහාර නියමිත වේලාවට ලැබුණි.',
        reminderSent: true,
        reminderCallTime: 'සම්පූර්ණයි',
        isCompleted: true,
      ),
    ];
  }

  Future<void> _loadDanaBookings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedHeadcount = prefs.getInt(_prefsHeadcountKey) ?? 28;
      final raw = prefs.getString(_prefsBookingsKey);

      List<_DanaBooking> loaded;
      if (raw != null && raw.isNotEmpty) {
        final list = jsonDecode(raw) as List<dynamic>;
        loaded = list
            .map((e) => _DanaBooking.fromJson(e as Map<String, dynamic>))
            .toList();
      } else {
        loaded = _seedDefaultBookings();
        await prefs.setString(
          _prefsBookingsKey,
          jsonEncode(loaded.map((e) => e.toJson()).toList()),
        );
      }

      loaded.sort((a, b) => a.date.compareTo(b.date));
      if (mounted) {
        setState(() {
          _defaultResidentCount = savedHeadcount;
          _bookings = loaded;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _bookings = _seedDefaultBookings();
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _persistBookings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_prefsHeadcountKey, _defaultResidentCount);
      await prefs.setString(
        _prefsBookingsKey,
        jsonEncode(_bookings.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  String _mealLabel(_DanaMealType type, bool isSi) {
    switch (type) {
      case _DanaMealType.breakfast:
        return isSi ? 'උදෑසන දානය' : 'Breakfast Dana';
      case _DanaMealType.lunch:
        return isSi ? 'දවල් දානය' : 'Lunch Dana';
      case _DanaMealType.eveningTea:
        return isSi ? 'සවස තේ / ගිලන්පස' : 'Evening Tea';
      case _DanaMealType.dinner:
        return isSi ? 'රාත්‍රී දානය' : 'Dinner Dana';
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

  void _toggleReminderSent(_DanaBooking booking, bool isSi) {
    final now = TimeOfDay.now();
    final period = now.hour < 12 ? (isSi ? 'පෙ.ව.' : 'AM') : (isSi ? 'ප.ව.' : 'PM');
    final h = now.hourOfPeriod == 0 ? 12 : now.hourOfPeriod;
    final m = now.minute.toString().padLeft(2, '0');
    final stamp = '$period $h:$m';

    setState(() {
      _bookings = _bookings.map((b) {
        if (b.id != booking.id) return b;
        final next = !b.reminderSent;
        return b.copyWith(
          reminderSent: next,
          reminderCallTime: next ? stamp : null,
        );
      }).toList();
    });
    _persistBookings();
  }

  void _toggleCompleted(_DanaBooking booking) {
    setState(() {
      _bookings = _bookings.map((b) {
        if (b.id != booking.id) return b;
        return b.copyWith(isCompleted: !b.isCompleted);
      }).toList();
    });
    _persistBookings();
  }

  void _toggleBookingItem(_DanaBooking booking, int itemIndex) {
    setState(() {
      _bookings = _bookings.map((b) {
        if (b.id != booking.id) return b;
        final nextItems = List<_DanaItem>.from(b.items);
        nextItems[itemIndex] =
            nextItems[itemIndex].copyWith(checked: !nextItems[itemIndex].checked);
        return b.copyWith(items: nextItems);
      }).toList();
    });
    _persistBookings();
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
                          label: Text(isSi ? 'Copy' : 'Copy'),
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
      _formDate =
          existing?.date ?? _todayDateOnly().add(const Duration(days: 2));
      _formMeal = existing?.mealType ?? _DanaMealType.lunch;
      _formHeadcount = existing?.residentCount ?? _defaultResidentCount;
      _formItems = existing != null
          ? List<_DanaItem>.from(existing.items)
          : [
              const _DanaItem(name: 'සුදු/රතු බත් සහ ව්‍යංජන', checked: true),
              const _DanaItem(name: 'පලතුරු සහ යෝගට්', checked: false),
            ];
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

  void _saveBookingForm(bool isSinhala) {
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

    final existing = _editingBooking;
    final newEntry = _DanaBooking(
      id: existing?.id ?? 'dana_${DateTime.now().millisecondsSinceEpoch}',
      donorName: name,
      phone: phone,
      occasionOrGroup: _occasionCtrl.text.trim(),
      date: _formDate,
      mealType: _formMeal,
      residentCount: _formHeadcount,
      items: _formItems.isEmpty
          ? [_DanaItem(name: _mealLabel(_formMeal, isSinhala))]
          : List<_DanaItem>.from(_formItems),
      dietaryNote: _dietaryCtrl.text.trim(),
      reminderSent: existing?.reminderSent ?? false,
      reminderCallTime: existing?.reminderCallTime,
      isCompleted: existing?.isCompleted ?? false,
    );

    setState(() {
      if (existing != null) {
        _bookings =
            _bookings.map((b) => b.id == existing.id ? newEntry : b).toList();
      } else {
        _bookings = [..._bookings, newEntry];
      }
      _bookings.sort((a, b) => a.date.compareTo(b.date));
      _isFormPageOpen = false;
      _editingBooking = null;
    });
    _persistBookings();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: const Color(0xFF059669),
        content: Text(
          existing != null
              ? (isSinhala
                    ? 'දාන සටහන සාර්ථකව යාවත්කාලීන කළා ✓'
                    : 'Dana booking updated ✓')
              : (isSinhala
                    ? 'නව දානය සාර්ථකව සටහන් කළා ✓'
                    : 'New Dana booking saved ✓'),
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
    final remindDate = _formDate.subtract(const Duration(days: 2));

    const quickItemsSi = [
      'සුදු/රතු බත් සහ ව්‍යංජන',
      'පරිප්පු, මාළු හා පලා මැල්ලුම්',
      'කිරිබත් සහ ලුණු මිරිස්',
      'ඉඳිආප්ප / පිට්ටු',
      'සීනි අඩු කිරි තේ සහ බිස්කට්',
      'පලතුරු සහ යෝගට්',
      'පානීය ජල බෝතල්',
      'වියළි ආහාර මලු (හාල්/පරිප්පු)',
      'බෙහෙත් හා සනීපාරක්ෂක ද්‍රව්‍ය',
    ];

    const quickDietarySi = [
      'දියවැඩියා වැඩිහිටියන් සඳහා සීනි රහිත',
      'අධි රුධිර පීඩනය සඳහා ලුණු අඩු',
      'මෘදු / දිරවීමට පහසු ආහාර',
    ];

    Widget buildLeftDonorCard({required bool stretchHeight}) {
      final innerBody = Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
                    TextField(
                      controller: _donorCtrl,
                      onChanged: (_) => setState(() {}),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppColors.navy,
                      ),
                      decoration: InputDecoration(
                        labelText: isSinhala
                            ? 'දානය භාරගත් පුද්ගලයා / පවුල / ආයතනය *'
                            : 'Donor / Family / Group Name *',
                        prefixIcon: const Icon(
                          LucideIcons.user,
                          color: AppColors.primary,
                        ),
                        filled: true,
                        fillColor: AppColors.surfaceSecondary,
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(15),
                          borderSide: const BorderSide(
                            color: AppColors.border,
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(15),
                          borderSide: const BorderSide(
                            color: AppColors.primary,
                            width: 1.8,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    LayoutBuilder(
                      builder: (context, fieldConstraints) {
                        final phoneField = TextField(
                          controller: _phoneCtrl,
                          onChanged: (_) => setState(() {}),
                          keyboardType: TextInputType.phone,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: AppColors.navy,
                          ),
                          decoration: InputDecoration(
                            labelText: isSinhala
                                ? 'දුරකථන අංකය *'
                                : 'Phone Number *',
                            hintText: '077 123 4567',
                            prefixIcon: const Icon(
                              LucideIcons.phone,
                              color: AppColors.primary,
                            ),
                            filled: true,
                            fillColor: AppColors.surfaceSecondary,
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(15),
                              borderSide: const BorderSide(
                                color: AppColors.border,
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(15),
                              borderSide: const BorderSide(
                                color: AppColors.primary,
                                width: 1.8,
                              ),
                            ),
                          ),
                        );
                        final occasionField = TextField(
                          controller: _occasionCtrl,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: AppColors.navy,
                          ),
                          decoration: InputDecoration(
                            labelText: isSinhala
                                ? 'අරමුණ / ප්‍රදේශය (විකල්ප)'
                                : 'Occasion / Area (Optional)',
                            prefixIcon: const Icon(
                              LucideIcons.sparkles,
                              color: AppColors.primary,
                            ),
                            filled: true,
                            fillColor: AppColors.surfaceSecondary,
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(15),
                              borderSide: const BorderSide(
                                color: AppColors.border,
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(15),
                              borderSide: const BorderSide(
                                color: AppColors.primary,
                                width: 1.8,
                              ),
                            ),
                          ),
                        );
                        if (fieldConstraints.maxWidth >= 560) {
                          return Row(
                            children: [
                              Expanded(child: phoneField),
                              const SizedBox(width: 14),
                              Expanded(child: occasionField),
                            ],
                          );
                        }
                        return Column(
                          children: [
                            phoneField,
                            const SizedBox(height: 14),
                            occasionField,
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 16),
                    InkWell(
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _formDate,
                          firstDate: DateTime.now().subtract(
                            const Duration(days: 30),
                          ),
                          lastDate: DateTime.now().add(
                            const Duration(days: 365),
                          ),
                          builder: (ctx, child) => Theme(
                            data: Theme.of(ctx).copyWith(
                              colorScheme: Theme.of(ctx).colorScheme.copyWith(
                                primary: AppColors.primary,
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
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.lavenderBg,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: AppColors.lilac,
                            width: 1.4,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(9),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(
                                LucideIcons.calendar,
                                color: AppColors.primary,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    isSinhala
                                        ? 'දානය පැවැත්වෙන දිනය'
                                        : 'Dana Date',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.muted,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _formatDateLabel(_formDate, isSinhala),
                                    style: const TextStyle(
                                      fontSize: 16.5,
                                      fontWeight: FontWeight.w900,
                                      color: AppColors.navy,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: AppColors.primary.withValues(
                                    alpha: 0.25,
                                  ),
                                ),
                              ),
                              child: Text(
                                isSinhala ? 'වෙනස් කරන්න' : 'Change',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFFBEB),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFFDE68A)),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            LucideIcons.bellRing,
                            size: 18,
                            color: Color(0xFFD97706),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              isSinhala
                                  ? 'දින 2කට පෙර ඇමතුම් මතක් කිරීම පෙන්වන දිනය: ${_formatDateLabel(remindDate, true)}'
                                  : 'Auto 2-day call reminder triggers on: ${_formatDateLabel(remindDate, false)}',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF92400E),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    // Resident Headcount Selector
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [AppColors.lavenderBg, AppColors.primarySoft],
                        ),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: AppColors.lilac,
                          width: 1.4,
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isSinhala
                                    ? 'වැඩිහිටියන් කී දෙනෙකුටද?'
                                    : 'Resident Headcount',
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.navy,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                isSinhala
                                    ? 'නිවාසයේ වැඩිහිටි සංඛ්‍යාව'
                                    : 'Number of elders served',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: AppColors.body,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                          Row(
                            children: [
                              Material(
                                color: Colors.white,
                                shape: const CircleBorder(),
                                child: IconButton(
                                  onPressed: _formHeadcount > 1
                                      ? () => setState(() => _formHeadcount--)
                                      : null,
                                  icon: const Icon(
                                    LucideIcons.minus,
                                    color: AppColors.primaryDeep,
                                    size: 20,
                                  ),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                ),
                                child: Text(
                                  '$_formHeadcount',
                                  style: const TextStyle(
                                    fontSize: 24,
                                    fontWeight: FontWeight.w900,
                                    color: AppColors.navy,
                                  ),
                                ),
                              ),
                              Material(
                                color: AppColors.primary,
                                shape: const CircleBorder(),
                                child: IconButton(
                                  onPressed: () =>
                                      setState(() => _formHeadcount++),
                                  icon: const Icon(
                                    LucideIcons.plus,
                                    color: Colors.white,
                                    size: 20,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (stretchHeight) const Spacer(),
                    const SizedBox(height: 16),
                    // Live Summary Card (Balances left & right card heights neatly)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceSecondary,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                LucideIcons.clipboardCheck,
                                size: 17,
                                color: AppColors.primary,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                isSinhala
                                    ? 'සටහන් සාරාංශය (පෙරදසුන)'
                                    : 'Booking Summary Preview',
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.navy,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              _buildMiniSummaryBadge(
                                '${_mealEmoji(_formMeal)} ${_mealLabel(_formMeal, isSinhala)}',
                                _mealColor(_formMeal),
                              ),
                              _buildMiniSummaryBadge(
                                '👥 $_formHeadcount ${isSinhala ? "දෙනෙකුට" : "Elders"}',
                                const Color(0xFF4F46E5),
                              ),
                              _buildMiniSummaryBadge(
                                '🍱 ${_formItems.length} ${isSinhala ? "ද්‍රව්‍ය" : "Items"}',
                                AppColors.primary,
                              ),
                            ],
                          ),
                          if (_donorCtrl.text.trim().isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Text(
                              '${isSinhala ? "දානපති:" : "Donor:"} ${_donorCtrl.text.trim()}${_phoneCtrl.text.trim().isNotEmpty ? " (${_phoneCtrl.text.trim()})" : ""}',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.body,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              );

      return Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: AppColors.border, width: 1.4),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF4F46E5).withValues(alpha: 0.08),
              blurRadius: 22,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(25),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Gradient Top Header Band (Matches Carevora Theme)
              Container(
                padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [AppColors.primaryDeep, AppColors.primary],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.32),
                        ),
                      ),
                      child: const Icon(
                        LucideIcons.userCheck,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isSinhala
                                ? '1. දානපති විස්තර සහ දිනය'
                                : '1. Donor Details & Schedule',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            isSinhala
                                ? 'දානය භාරගත් පවුල, දුරකථන අංකය සහ වැඩිහිටි සංඛ්‍යාව'
                                : 'Donor contact, booked date & elder headcount',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: Colors.white.withValues(alpha: 0.88),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (stretchHeight) Expanded(child: innerBody) else innerBody,
            ],
          ),
        ),
      );
    }

    final rightItemsCard = Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: AppColors.border, width: 1.4),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF4F46E5).withValues(alpha: 0.08),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(25),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Gradient Top Header Band (Matches Carevora Card Design)
            Container(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF312E81), Color(0xFF4F46E5)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.32),
                      ),
                    ),
                    child: const Icon(
                      LucideIcons.utensils,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isSinhala
                              ? '2. දාන වේල සහ භාරගත් දේවල්'
                              : '2. Meal Slot & Committed Items',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isSinhala
                              ? 'ආහාර වේල, භාරගත් ද්‍රව්‍ය සහ සෞඛ්‍ය සටහන් තෝරන්න'
                              : 'Choose meal time, committed food items & dietary notes',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Colors.white.withValues(alpha: 0.88),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    isSinhala ? 'දාන වේල / වර්ගය:' : 'Meal Slot / Category:',
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.navy,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _DanaMealType.values.map((m) {
                      final active = _formMeal == m;
                      return ChoiceChip(
                        label: Text(
                          '${_mealEmoji(m)} ${_mealLabel(m, isSinhala)}',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: active ? Colors.white : AppColors.navy,
                          ),
                        ),
                        selected: active,
                        selectedColor: _mealColor(m),
                        onSelected: (_) => setState(() => _formMeal = m),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    isSinhala
                        ? 'භාරගත් දේවල් මොනවාද? (Mark කරන්න හෝ අලුතින් එක් කරන්න):'
                        : 'Committed Items (Select or Add Custom):',
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.navy,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: quickItemsSi.map((label) {
                      final exists = _formItems.any((it) => it.name == label);
                      return FilterChip(
                        label: Text(
                          label,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: exists ? AppColors.navy : AppColors.body,
                          ),
                        ),
                        selected: exists,
                        selectedColor: AppColors.primarySoft,
                        checkmarkColor: AppColors.primaryDeep,
                        backgroundColor: AppColors.surfaceSecondary,
                        side: BorderSide(
                          color: exists ? AppColors.lilac : AppColors.border,
                        ),
                        onSelected: (val) {
                          setState(() {
                            if (val) {
                              _formItems.add(_DanaItem(name: label));
                            } else {
                              _formItems.removeWhere((it) => it.name == label);
                            }
                          });
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _customItemCtrl,
                          onSubmitted: (_) {
                            final txt = _customItemCtrl.text.trim();
                            if (txt.isEmpty) return;
                            setState(() {
                              _formItems.add(_DanaItem(name: txt));
                              _customItemCtrl.clear();
                            });
                          },
                          decoration: InputDecoration(
                            hintText: isSinhala
                                ? 'වෙනත් ද්‍රව්‍යයක් එක් කරන්න (උදා: කිරිපැකට් 30)'
                                : 'Add custom item (e.g. Milk packs 30)',
                            filled: true,
                            fillColor: const Color(0xFFF8FAFC),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: const BorderSide(
                                color: AppColors.border,
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: const BorderSide(
                                color: AppColors.primary,
                                width: 1.8,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      FilledButton.icon(
                        onPressed: () {
                          final txt = _customItemCtrl.text.trim();
                          if (txt.isEmpty) return;
                          setState(() {
                            _formItems.add(_DanaItem(name: txt));
                            _customItemCtrl.clear();
                          });
                        },
                        icon: const Icon(LucideIcons.plus, size: 16),
                        label: Text(isSinhala ? 'එක් කරන්න' : 'Add'),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_formItems.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _formItems
                          .map(
                            (it) => Chip(
                              backgroundColor: AppColors.lavenderBg,
                              side: const BorderSide(
                                color: AppColors.lilac,
                              ),
                              deleteIconColor: AppColors.primaryDeep,
                              label: Text(
                                it.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.navy,
                                ),
                              ),
                              onDeleted: () =>
                                  setState(() => _formItems.remove(it)),
                            ),
                          )
                          .toList(),
                    ),
                  ],
                  const SizedBox(height: 18),
                  Text(
                    isSinhala
                        ? 'විශේෂ සෞඛ්‍ය / ආහාර සටහන් (විකල්ප):'
                        : 'Dietary / Special Elder Instructions:',
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.navy,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: quickDietarySi.map((tip) {
                      return ActionChip(
                        backgroundColor: AppColors.lavenderBg,
                        side: const BorderSide(color: AppColors.lilac),
                        label: Text(
                          '+ $tip',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primaryDeep,
                          ),
                        ),
                        onPressed: () {
                          final cur = _dietaryCtrl.text.trim();
                          setState(() {
                            _dietaryCtrl.text =
                                cur.isEmpty ? tip : '$cur • $tip';
                          });
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _dietaryCtrl,
                    maxLines: 3,
                    decoration: InputDecoration(
                      hintText: isSinhala
                          ? 'උදා: දියවැඩියා වැඩිහිටියන් 6 දෙනෙකුට සීනි රහිත තේ සහ අතුරුපස...'
                          : 'Special dietary instructions...',
                      filled: true,
                      fillColor: AppColors.surfaceSecondary,
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(
                          color: AppColors.border,
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(
                          color: AppColors.primary,
                          width: 1.8,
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

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 940),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
        // Dedicated Form Page Hero Banner (Carevora Official Theme)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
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
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF4F46E5).withValues(alpha: 0.22),
                blurRadius: 22,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 14,
            runSpacing: 12,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Material(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      onTap: _closeBookingFormPage,
                      borderRadius: BorderRadius.circular(14),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              LucideIcons.arrowLeft,
                              color: Colors.white,
                              size: 18,
                            ),
                            const SizedBox(width: 7),
                            Text(
                              isSinhala ? 'ආපසු ලැයිස්තුවට' : 'Back to List',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        existing != null
                            ? (isSinhala
                                  ? '✏️ දාන සටහන සංස්කරණය කරන්න'
                                  : '✏️ Edit Dana Booking')
                            : (isSinhala
                                  ? '🪷 නව දානයක් / පරිත්‍යාගයක් සටහන් කරන්න'
                                  : '🪷 Record New Dana Booking'),
                        style: const TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        isSinhala
                            ? '$homeName • භාරගත් ද්‍රව්‍ය, වැඩිහිටි ගණන සහ දින 2 මතක් කිරීම සුරකින්න'
                            : '$homeName • Save donor details, resident count & committed items',
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.white.withValues(alpha: 0.88),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        buildLeftDonorCard(stretchHeight: false),
        const SizedBox(height: 20),
        rightItemsCard,
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppColors.border, width: 1.4),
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
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    LucideIcons.shieldCheck,
                    size: 18,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    isSinhala
                        ? 'සුරැකූ විට දින 2 මතක් කිරීම ස්වයංක්‍රීයව සක්‍රීය වේ'
                        : '2-day call reminder activates automatically',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.navy,
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  OutlinedButton.icon(
                    onPressed: _closeBookingFormPage,
                    icon: const Icon(LucideIcons.x, size: 17),
                    label: Text(isSinhala ? 'අවලංගු කරන්න' : 'Cancel'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.body,
                      side: const BorderSide(color: AppColors.border),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 14,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  FilledButton.icon(
                    onPressed: () => _saveBookingForm(isSinhala),
                    icon: const Icon(LucideIcons.checkCircle2, size: 18),
                    label: Text(
                      existing != null
                          ? (isSinhala ? 'වෙනස්කම් සුරකින්න' : 'Save Changes')
                          : (isSinhala ? 'දානය සුරකින්න' : 'Save Dana Booking'),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 15,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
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
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              controller: _scrollController,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1200),
                  child: _isFormPageOpen
                      ? _buildBookingFormPage(homeName, isSinhala)
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildHeroHeader(homeName, isSinhala),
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

  Widget _buildHeroHeader(String homeName, bool isSinhala) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 22),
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
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF4F46E5).withValues(alpha: 0.22),
            blurRadius: 22,
            offset: const Offset(0, 8),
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
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.3),
                  ),
                ),
                child: const Center(
                  child: Text('🪷', style: TextStyle(fontSize: 30)),
                ),
              ),
              const SizedBox(width: 16),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isSinhala
                        ? 'දාන සහ පරිත්‍යාග කළමනාකරණය'
                        : 'Dana & Alms Booking Manager',
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    isSinhala
                        ? '$homeName • වෙන්කරගත් දාන, කී දෙනෙකුටද, භාරගත් ද්‍රව්‍ය සහ දින 2කට පෙර ඇමතුම් මතක් කිරීම්'
                        : '$homeName • Track bookings, elder headcount, committed items & 2-day call reminders',
                    style: TextStyle(
                      fontSize: 13.5,
                      color: Colors.white.withValues(alpha: 0.88),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ],
          ),
          FilledButton.icon(
            onPressed: () => _openBookingFormPage(isSinhala: isSinhala),
            icon: const Icon(LucideIcons.plusCircle, size: 19),
            label: Text(
              isSinhala
                  ? 'නව දානයක් සටහන් කරන්න'
                  : 'Add Dana Booking',
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w900,
              ),
            ),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFFDE68A),
              foregroundColor: AppColors.navy,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // KPI ROW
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
        isSinhala ? 'දින 2 ඇතුළත මතක් කළ යුතු' : 'Call Reminder (≤2 Days)',
        '$dueSoonCount',
        isSinhala ? 'අමතා තහවුරු කරන්න' : 'Pending call confirmation',
        dueSoonCount > 0 ? const Color(0xFFDC2626) : const Color(0xFF059669),
        dueSoonCount > 0 ? const Color(0xFFFEF2F2) : const Color(0xFFECFDF5),
      ),
      (
        LucideIcons.calendarCheck2,
        isSinhala ? 'ඉදිරි දාන වෙන්කිරීම්' : 'Upcoming Bookings',
        '$upcomingCount',
        isSinhala ? 'සැලසුම් කළ දාන' : 'Scheduled meals & donations',
        AppColors.primary,
        AppColors.primarySoft,
      ),
      (
        LucideIcons.users,
        isSinhala ? 'නේවාසික වැඩිහිටි ගණන' : 'Default Elder Headcount',
        '$_defaultResidentCount',
        isSinhala ? 'සෑම දානයකටම සාමාන්‍ය' : 'Elders at the home',
        const Color(0xFF0284C7),
        const Color(0xFFF0F9FF),
      ),
      (
        LucideIcons.checkCircle2,
        isSinhala ? 'සම්පූර්ණ වූ දාන' : 'Completed Alms',
        '$completedCount',
        isSinhala ? 'සාර්ථකව ලැබුණු දාන' : 'Fulfilled donations',
        const Color(0xFF059669),
        const Color(0xFFECFDF5),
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
            final (icon, title, value, sub, color, softBg) = cards[i];
            return SizedBox(
              width: w,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.border),
                  boxShadow: [
                    BoxShadow(
                      color: color.withValues(alpha: 0.06),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: softBg,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(icon, color: color, size: 23),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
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
                                  color: color,
                                ),
                              ),
                              if (i == 2) ...[
                                const SizedBox(width: 6),
                                InkWell(
                                  onTap: () => _editDefaultHeadcount(isSinhala),
                                  borderRadius: BorderRadius.circular(8),
                                  child: Padding(
                                    padding: const EdgeInsets.all(4),
                                    child: Icon(
                                      LucideIcons.pencil,
                                      size: 14,
                                      color: color,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          Text(
                            sub,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.body,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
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
                _persistBookings();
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
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFFFFBEB), Color(0xFFFEF2F2)],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFFCA5A5), width: 1.6),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFEF4444).withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFEF4444),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  LucideIcons.bellRing,
                  color: Colors.white,
                  size: 18,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  isSinhala
                      ? 'දින 2කට පෙර ඇමතුම් මතක් කිරීම අවශ්‍ය දාන (${dueSoon.length}) — දැන්ම අමතා තහවුරු කරන්න!'
                      : '2-Day Advance Call Reminders Needed (${dueSoon.length})',
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF991B1B),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: dueSoon.map((b) {
              return Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFFECACA)),
                ),
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 14,
                  runSpacing: 10,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${_relativeDayChip(b, isSinhala)} • ${_mealEmoji(b.mealType)} ${_mealLabel(b.mealType, isSinhala)}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFFDC2626),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${b.donorName} (${b.phone})',
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.navy,
                          ),
                        ),
                        Text(
                          isSinhala
                              ? 'වැඩිහිටියන් ${b.residentCount} දෙනෙකුට • ද්‍රව්‍ය ${b.items.length}ක්'
                              : 'For ${b.residentCount} elders • ${b.items.length} committed items',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF047857),
                          ),
                        ),
                      ],
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FilledButton.icon(
                          onPressed: () => _openCallReminderSheet(b, isSinhala),
                          icon: const Icon(LucideIcons.phoneCall, size: 15),
                          label: Text(
                            isSinhala ? '📞 Call කර මතක් කරන්න' : '📞 Call',
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF059669),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton(
                          onPressed: () => _toggleReminderSent(b, isSinhala),
                          child: Text(isSinhala ? 'මතක් කළා ✓' : 'Done ✓'),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // FILTER TOOLBAR & SEARCH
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
        isSinhala
            ? '🔔 දින 2 මතක් කිරීම් ($dueSoonCount)'
            : '🔔 Due ≤2 Days ($dueSoonCount)',
      ),
      (
        _DanaFilterTab.upcoming,
        isSinhala ? '📅 ඉදිරි දාන ($upcomingCount)' : '📅 Upcoming ($upcomingCount)',
      ),
      (
        _DanaFilterTab.completed,
        isSinhala
            ? '✅ සම්පූර්ණ වූ ($completedCount)'
            : '✅ Completed ($completedCount)',
      ),
      (
        _DanaFilterTab.all,
        isSinhala ? '📋 සියල්ල (${_bookings.length})' : '📋 All (${_bookings.length})',
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 12,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: tabs.map((t) {
                  final active = _activeTab == t.$1;
                  return ChoiceChip(
                    label: Text(
                      t.$2,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: active ? Colors.white : AppColors.navy,
                      ),
                    ),
                    selected: active,
                    selectedColor: AppColors.primary,
                    backgroundColor: AppColors.surfaceSecondary,
                    side: BorderSide(
                      color: active ? AppColors.primary : AppColors.border,
                    ),
                    onSelected: (_) => setState(() => _activeTab = t.$1),
                  );
                }).toList(),
              ),
              SizedBox(
                width: 300,
                child: TextField(
                  controller: _searchController,
                  onChanged: (v) => setState(() => _searchQuery = v),
                  decoration: InputDecoration(
                    hintText: isSinhala
                        ? 'නම, අංකය හෝ ආහාර සොයන්න...'
                        : 'Search donor, phone or item...',
                    prefixIcon: const Icon(LucideIcons.search, size: 18),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                            icon: const Icon(LucideIcons.x, size: 16),
                          )
                        : null,
                    isDense: true,
                    filled: true,
                    fillColor: const Color(0xFFF8FAFC),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilterChip(
                label: Text(
                  isSinhala ? 'සියලු වේලාවන්' : 'All Slots',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: _mealFilter == null
                        ? AppColors.primaryDeep
                        : AppColors.navy,
                  ),
                ),
                selected: _mealFilter == null,
                selectedColor: AppColors.primarySoft,
                checkmarkColor: AppColors.primaryDeep,
                backgroundColor: AppColors.surfaceSecondary,
                side: BorderSide(
                  color: _mealFilter == null
                      ? AppColors.lilac
                      : AppColors.border,
                ),
                onSelected: (_) => setState(() => _mealFilter = null),
              ),
              ..._DanaMealType.values.map(
                (m) => FilterChip(
                  label: Text(
                    '${_mealEmoji(m)} ${_mealLabel(m, isSinhala)}',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: _mealFilter == m
                          ? AppColors.primaryDeep
                          : AppColors.navy,
                    ),
                  ),
                  selected: _mealFilter == m,
                  selectedColor: AppColors.primarySoft,
                  checkmarkColor: AppColors.primaryDeep,
                  backgroundColor: AppColors.surfaceSecondary,
                  side: BorderSide(
                    color: _mealFilter == m
                        ? AppColors.lilac
                        : AppColors.border,
                  ),
                  onSelected: (_) => setState(
                    () => _mealFilter = _mealFilter == m ? null : m,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // DANA BOOKING CARD
  // ===========================================================================
  Widget _buildBookingCard(_DanaBooking b, bool isSinhala) {
    final mealClr = _mealColor(b.mealType);
    final urgent = _needsTwoDayReminder(b);
    final days = _daysUntil(b);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: urgent
              ? const Color(0xFFF87171)
              : (b.isCompleted ? const Color(0xFF86EFAC) : AppColors.border),
          width: urgent ? 1.8 : 1.3,
        ),
        boxShadow: [
          BoxShadow(
            color: (urgent ? const Color(0xFFEF4444) : mealClr)
                .withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Date + Status Row
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: mealClr.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _mealEmoji(b.mealType),
                      style: const TextStyle(fontSize: 15),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${_mealLabel(b.mealType, isSinhala)} • ${_mealTimeHint(b.mealType, isSinhala)}',
                      style: TextStyle(
                        fontSize: 12.5,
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
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: b.isCompleted
                      ? const Color(0xFFDCFCE7)
                      : (urgent
                          ? const Color(0xFFFEE2E2)
                          : (days <= 5
                              ? const Color(0xFFFEF3C7)
                              : const Color(0xFFF1F5F9))),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _relativeDayChip(b, isSinhala),
                  style: TextStyle(
                    fontSize: 12,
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
          const SizedBox(height: 12),

          // Donor Name, Date & Headcount
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      b.donorName,
                      style: const TextStyle(
                        fontSize: 17.5,
                        fontWeight: FontWeight.w900,
                        color: AppColors.navy,
                      ),
                    ),
                    if (b.occasionOrGroup.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        b.occasionOrGroup,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.lilac),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      LucideIcons.users,
                      size: 15,
                      color: AppColors.primaryDeep,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      isSinhala
                          ? 'වැඩිහිටියන් ${b.residentCount} කට'
                          : '${b.residentCount} Elders',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                        color: AppColors.navy,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Date & Phone Pills
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      LucideIcons.calendar,
                      size: 14,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _formatDateLabel(b.date, isSinhala),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.navy,
                      ),
                    ),
                  ],
                ),
              ),
              InkWell(
                onTap: () => _openCallReminderSheet(b, isSinhala),
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFBFDBFE)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        LucideIcons.phone,
                        size: 14,
                        color: Color(0xFF1D4ED8),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        b.phone,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF1D4ED8),
                        ),
                      ),
                    ],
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
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  b.reminderSent
                      ? (isSinhala
                          ? '🔔 මතක් කළා (${b.reminderCallTime ?? "✓"})'
                          : '🔔 Reminded (${b.reminderCallTime ?? "✓"})')
                      : (isSinhala
                          ? '⏳ දින 2 මතක් කිරීම බලාපොරොත්තු'
                          : '⏳ Awaiting 2-day call'),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: b.reminderSent
                        ? const Color(0xFF15803D)
                        : const Color(0xFFB45309),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Committed Items Interactive Checklist
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isSinhala
                      ? 'භාරගත් දේවල් (${b.items.where((i) => i.checked).length}/${b.items.length} තහවුරුයි):'
                      : 'Committed Items (${b.items.where((i) => i.checked).length}/${b.items.length} verified):',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: List.generate(b.items.length, (idx) {
                    final item = b.items[idx];
                    return InkWell(
                      onTap: () => _toggleBookingItem(b, idx),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: item.checked
                              ? const Color(0xFFDCFCE7)
                              : Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: item.checked
                                ? const Color(0xFF4ADE80)
                                : const Color(0xFFCBD5E1),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              item.checked
                                  ? LucideIcons.checkSquare
                                  : LucideIcons.square,
                              size: 14,
                              color: item.checked
                                  ? const Color(0xFF15803D)
                                  : AppColors.muted,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              item.name,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: item.checked
                                    ? const Color(0xFF065F46)
                                    : AppColors.navy,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                ),
                if (b.dietaryNote.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        LucideIcons.heartPulse,
                        size: 14,
                        color: Color(0xFFD97706),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          b.dietaryNote,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF92400E),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Card Action Buttons Row
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: () => _openCallReminderSheet(b, isSinhala),
                    icon: const Icon(LucideIcons.phoneCall, size: 15),
                    label: Text(
                      isSinhala ? '📞 Call මතක් කිරීම' : '📞 Call Reminder',
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: urgent
                          ? const Color(0xFFEF4444)
                          : AppColors.primary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 10,
                      ),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _toggleCompleted(b),
                    icon: Icon(
                      b.isCompleted
                          ? LucideIcons.rotateCcw
                          : LucideIcons.checkCheck,
                      size: 15,
                    ),
                    label: Text(
                      b.isCompleted
                          ? (isSinhala ? 'නැවත විවෘත කරන්න' : 'Reopen')
                          : (isSinhala ? 'ලැබුණා / සම්පූර්ණයි ✓' : 'Complete ✓'),
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: isSinhala ? 'සංස්කරණය' : 'Edit',
                    onPressed: () => _openBookingFormPage(
                      isSinhala: isSinhala,
                      existing: b,
                    ),
                    icon: const Icon(
                      LucideIcons.pencil,
                      size: 18,
                      color: AppColors.primary,
                    ),
                  ),
                  IconButton(
                    tooltip: isSinhala ? 'මකන්න' : 'Delete',
                    onPressed: () {
                      setState(() {
                        _bookings.removeWhere((item) => item.id == b.id);
                      });
                      _persistBookings();
                    },
                    icon: const Icon(
                      LucideIcons.trash2,
                      size: 18,
                      color: Color(0xFFEF4444),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(bool isSinhala) {
    return Container(
      padding: const EdgeInsets.all(36),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          const Text('🪷', style: TextStyle(fontSize: 42)),
          const SizedBox(height: 10),
          Text(
            isSinhala
                ? 'මෙම කොටසේ දැනට දාන සටහන් නොමැත.'
                : 'No Dana bookings match this filter right now.',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () => _openBookingFormPage(isSinhala: isSinhala),
            icon: const Icon(LucideIcons.plus, size: 17),
            label: Text(
              isSinhala ? 'නව දානයක් එක් කරන්න' : 'Add New Dana Booking',
            ),
          ),
        ],
      ),
    );
  }
}
