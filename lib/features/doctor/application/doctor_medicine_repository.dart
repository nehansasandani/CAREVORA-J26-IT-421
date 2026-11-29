import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../../../core/config/app_config.dart';
import '../domain/models.dart';
import '../../medicine/application/dose_schedule_service.dart';

class MockDataRepository extends ChangeNotifier {
  List<Resident> _residents = [];

  final List<DoctorModel> _doctors = [
    const DoctorModel(
      id: 'DOC-1',
      name: 'Dr. Nimal Fernando',
      specialty: 'Geriatric Specialist & Medical Lead',
      phone: '+94 77 123 4567',
    ),
    const DoctorModel(
      id: 'DOC-2',
      name: 'Dr. Kasun Jayasinghe',
      specialty: 'Neurology & Cognitive Specialist',
      phone: '+94 71 987 6543',
    ),
    const DoctorModel(
      id: 'DOC-3',
      name: 'Dr. Sanduni Wijesinghe',
      specialty: 'General Physician',
      phone: '+94 75 456 7890',
    ),
    const DoctorModel(
      id: 'DOC-4',
      name: 'Dr. Chaminda Perera',
      specialty: 'Internal Medicine Consultant',
      phone: '+94 76 321 8899',
    ),
  ];

  List<Prescription> _prescriptions = [];
  List<DoseEvent> _doseEvents = [];
  final List<AuditLog> _auditLogs = [];

  List<SlotWindow> _slotWindows = [
    const SlotWindow(slot: DoseSlot.morning, startHour: 6, startMinute: 0, endHour: 11, endMinute: 0),
    const SlotWindow(slot: DoseSlot.afternoon, startHour: 12, startMinute: 0, endHour: 15, endMinute: 0),
    const SlotWindow(slot: DoseSlot.evening, startHour: 16, startMinute: 0, endHour: 19, endMinute: 0),
    const SlotWindow(slot: DoseSlot.night, startHour: 20, startMinute: 0, endHour: 23, endMinute: 0),
  ];

  int _overdueGraceMinutes = 30;
  bool _isLoading = false;
  bool _isSaving = false;
  bool _hasSynced = false;
  String? _lastError;
  String? _lastSyncedToken;

  MockDataRepository();

  // Getters
  List<Resident> get residents => List.unmodifiable(_residents);
  List<DoctorModel> get doctors => List.unmodifiable(_doctors);
  List<Prescription> get prescriptions => List.unmodifiable(_prescriptions);
  List<DoseEvent> get doseEvents => List.unmodifiable(_doseEvents);
  List<AuditLog> get auditLogs => List.unmodifiable(_auditLogs);
  List<SlotWindow> get slotWindows => List.unmodifiable(_slotWindows);
  int get overdueGraceMinutes => _overdueGraceMinutes;
  bool get isLoading => _isLoading;
  bool get isSaving => _isSaving;
  bool get hasSynced => _hasSynced;
  String? get lastError => _lastError;

  Map<String, String> _headers(String? token) => {
        'Content-Type': 'application/json',
        if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
      };

  /// Syncs real care-home residents and live DB-persisted prescriptions + dose events.
  Future<void> syncFromBackend({required String? token, bool force = false}) async {
    if (token == null || token.isEmpty) return;
    if (_isLoading) return;
    if (_hasSynced && !force && _lastSyncedToken == token) return;

    _isLoading = true;
    _lastError = null;
    notifyListeners();

    try {
      final baseUrl = AppConfig.backendBaseUrl;
      final hdrs = _headers(token);

      final responses = await Future.wait([
        http
            .get(Uri.parse('$baseUrl/api/residents'), headers: hdrs)
            .timeout(const Duration(seconds: 20)),
        http
            .get(Uri.parse('$baseUrl/api/medications/board'), headers: hdrs)
            .timeout(const Duration(seconds: 20)),
      ]);

      final resResp = responses[0];
      final medResp = responses[1];

      if (resResp.statusCode == 200) {
        final decoded = jsonDecode(resResp.body);
        final list = (decoded['data'] as List?) ?? const [];
        _residents = list.map((raw) {
          final m = (raw as Map).cast<String, dynamic>();
          final idStr = (m['id'] ?? '').toString();
          final rawName = (m['name']?.toString() ?? '').trim();
          final safeName = (rawName.isEmpty || rawName == '-') ? 'Resident #$idStr' : rawName;
          final rawRoom = (m['roomNumber'] ?? m['roomNo'] ?? '101').toString();
          final cleanRoom = rawRoom.replaceFirst(RegExp(r'^Room\s*', caseSensitive: false), '').trim();
          final rawAllergies = m['allergies'];
          final List<String> allergies = rawAllergies is List
              ? rawAllergies.map((e) => e.toString()).where((s) => s.trim().isNotEmpty).toList()
              : const <String>[];
          return Resident(
            id: idStr,
            name: safeName,
            roomNo: cleanRoom.isEmpty ? '101' : cleanRoom,
            age: (m['age'] as num?)?.toInt() ?? 75,
            gender: (m['gender']?.toString() ?? 'Senior Resident').trim(),
            allergies: allergies,
            avatarUrl: m['avatarUrl']?.toString(),
          );
        }).toList();
      }

      if (medResp.statusCode == 200) {
        final decoded = jsonDecode(medResp.body);
        final data = (decoded['data'] as Map?)?.cast<String, dynamic>() ?? const {};
        final rxList = (data['prescriptions'] as List?) ?? const [];
        final doseList = (data['doseEvents'] as List?) ?? const [];

        _prescriptions = rxList.map((e) => _parsePrescription((e as Map).cast<String, dynamic>())).toList();
        _doseEvents = doseList.map((e) => _parseDoseEvent((e as Map).cast<String, dynamic>())).toList();
      } else {
        _lastError = 'Medication service returned HTTP ${medResp.statusCode}. Please restart backend if newly updated.';
      }

      _hasSynced = true;
      _lastSyncedToken = token;
    } catch (e) {
      _lastError = 'Could not sync live medication board: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Persists a new prescription + generated daily dose events in Spring Boot DB.
  Future<bool> createPrescriptionInDb({
    required Prescription rx,
    required String enteredBy,
    required String? token,
  }) async {
    _isSaving = true;
    _lastError = null;
    notifyListeners();

    try {
      final body = {
        'residentId': int.tryParse(rx.residentId) ?? rx.residentId,
        'doctorName': rx.doctorId,
        'enteredBy': enteredBy,
        'medicineName': rx.medicineName,
        'strength': rx.strength,
        'form': rx.form.name,
        'doseAmount': rx.doseAmount,
        'morningDose': rx.pattern.morning.toDouble(),
        'afternoonDose': rx.pattern.afternoon.toDouble(),
        'eveningDose': rx.pattern.evening.toDouble(),
        'nightDose': rx.pattern.night.toDouble(),
        'mealTiming': rx.mealTiming.name,
        'startDate': _isoDate(rx.startDate),
        'durationDays': rx.durationDays,
        'instructions': rx.instructions,
        'prescriptionType': rx.type.name,
      };

      final res = await http
          .post(
            Uri.parse('${AppConfig.backendBaseUrl}/api/medications/prescriptions'),
            headers: _headers(token),
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 20));

      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded['success'] == true && decoded['data'] is Map) {
          final data = (decoded['data'] as Map).cast<String, dynamic>();
          final savedRx = _parsePrescription((data['prescription'] as Map).cast<String, dynamic>());
          final savedDoses = ((data['doseEvents'] as List?) ?? const [])
              .map((e) => _parseDoseEvent((e as Map).cast<String, dynamic>()))
              .toList();
          _prescriptions = [savedRx, ..._prescriptions];
          _doseEvents = [...savedDoses, ..._doseEvents];
          _auditLogs.insert(
            0,
            AuditLog(
              id: 'AUD-${DateTime.now().millisecondsSinceEpoch}',
              userId: enteredBy,
              action: 'PRESCRIBE_MEDICINE',
              entity: 'Prescription #${savedRx.id}',
              before: 'None',
              after: '${savedRx.medicineName} ${savedRx.strength} (${savedRx.pattern.summary}) • Dr: ${savedRx.doctorId}',
              at: DateTime.now(),
            ),
          );
          _isSaving = false;
          notifyListeners();
          return true;
        }
        _lastError = decoded['message']?.toString() ?? 'Failed to save prescription.';
      } else {
        _lastError = 'Server error (HTTP ${res.statusCode}) while saving prescription.';
      }
    } catch (e) {
      _lastError = 'Unable to save prescription to database: $e';
    }

    _isSaving = false;
    notifyListeners();
    return false;
  }

  /// Stops an active prescription in Spring Boot DB and removes future pending doses.
  Future<bool> stopPrescriptionInDb({
    required String rxId,
    required String reason,
    required String userId,
    required String? token,
  }) async {
    _isSaving = true;
    _lastError = null;
    notifyListeners();

    try {
      final res = await http
          .put(
            Uri.parse('${AppConfig.backendBaseUrl}/api/medications/prescriptions/$rxId/stop'),
            headers: _headers(token),
            body: jsonEncode({'reason': reason}),
          )
          .timeout(const Duration(seconds: 15));

      if (res.statusCode == 200) {
        final today = DateTime.now();
        final todayOnly = DateTime(today.year, today.month, today.day);
        _prescriptions = _prescriptions.map((p) {
          if (p.id == rxId) return p.copyWith(status: PrescriptionStatus.stopped);
          return p;
        }).toList();
        _doseEvents = _doseEvents.where((d) {
          if (d.prescriptionId != rxId) return true;
          if (d.status != DoseStatus.pending) return true;
          final dDay = DateTime(d.date.year, d.date.month, d.date.day);
          return dDay.isBefore(todayOnly);
        }).toList();
        _isSaving = false;
        notifyListeners();
        return true;
      }
      _lastError = 'Failed to stop prescription (HTTP ${res.statusCode}).';
    } catch (e) {
      _lastError = 'Error stopping prescription: $e';
    }

    _isSaving = false;
    notifyListeners();
    return false;
  }

  /// Updates a single dose status (given/refused/held/missed/pending) in Spring Boot DB.
  Future<bool> markDoseStatusInDb({
    required String doseEventId,
    required DoseStatus status,
    required String givenBy,
    String? note,
    required String? token,
  }) async {
    // Optimistic local update for snappy UX
    markDoseStatus(doseEventId: doseEventId, status: status, givenBy: givenBy, note: note);

    try {
      final res = await http
          .put(
            Uri.parse('${AppConfig.backendBaseUrl}/api/medications/doses/$doseEventId/status'),
            headers: _headers(token),
            body: jsonEncode({
              'status': status.name,
              'givenBy': givenBy,
              if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
            }),
          )
          .timeout(const Duration(seconds: 15));

      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded['data'] is Map) {
          final updated = _parseDoseEvent((decoded['data'] as Map).cast<String, dynamic>());
          final idx = _doseEvents.indexWhere((e) => e.id == updated.id);
          if (idx != -1) {
            _doseEvents[idx] = updated;
            notifyListeners();
          }
        }
        return true;
      }
      _lastError = 'Failed to save dose status (HTTP ${res.statusCode}).';
      notifyListeners();
      return false;
    } catch (e) {
      _lastError = 'Error saving dose status: $e';
      notifyListeners();
      return false;
    }
  }

  /// Marks all pending doses for a resident in a specific slot & date as given in DB.
  Future<bool> markAllResidentDosesForSlotInDb({
    required String residentId,
    required DoseSlot slot,
    required DateTime date,
    required String givenBy,
    required String? token,
  }) async {
    markAllResidentDosesForSlot(
      residentId: residentId,
      slot: slot,
      date: date,
      givenBy: givenBy,
    );

    try {
      final res = await http
          .put(
            Uri.parse('${AppConfig.backendBaseUrl}/api/medications/doses/mark-slot-given'),
            headers: _headers(token),
            body: jsonEncode({
              'residentId': int.tryParse(residentId) ?? residentId,
              'slot': slot.name,
              'date': _isoDate(date),
              'givenBy': givenBy,
            }),
          )
          .timeout(const Duration(seconds: 15));

      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded['data'] is List) {
          for (final raw in (decoded['data'] as List)) {
            final updated = _parseDoseEvent((raw as Map).cast<String, dynamic>());
            final idx = _doseEvents.indexWhere((e) => e.id == updated.id);
            if (idx != -1) _doseEvents[idx] = updated;
          }
          notifyListeners();
        }
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  // ---------- Parsing helpers ----------
  String _isoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Prescription _parsePrescription(Map<String, dynamic> m) {
    final start = DateTime.tryParse(m['startDate']?.toString() ?? '') ?? DateTime.now();
    final duration = (m['durationDays'] as num?)?.toInt() ?? 7;
    final end = DateTime.tryParse(m['endDate']?.toString() ?? '') ??
        DoseScheduleService.computeEndDate(start, duration);
    final created = DateTime.tryParse(m['createdAt']?.toString() ?? '') ?? DateTime.now();

    num cleanDose(dynamic v) {
      final d = (v as num?)?.toDouble() ?? 0.0;
      return d == d.truncateToDouble() ? d.toInt() : d;
    }

    return Prescription(
      id: (m['id'] ?? '').toString(),
      residentId: (m['residentId'] ?? '').toString(),
      doctorId: (m['doctorName']?.toString() ?? 'Doctor').trim(),
      medicineName: (m['medicineName']?.toString() ?? 'Medicine').trim(),
      strength: (m['strength']?.toString() ?? '').trim(),
      form: _parseEnum(PrescriptionForm.values, m['form']?.toString(), PrescriptionForm.tablet),
      doseAmount: (m['doseAmount']?.toString() ?? '1 tablet').trim(),
      pattern: DosePattern(
        morning: cleanDose(m['morningDose']),
        afternoon: cleanDose(m['afternoonDose']),
        evening: cleanDose(m['eveningDose']),
        night: cleanDose(m['nightDose']),
      ),
      mealTiming: _parseEnum(MealTiming.values, m['mealTiming']?.toString(), MealTiming.afterMeal),
      startDate: start,
      durationDays: duration,
      endDate: end,
      instructions: (m['instructions']?.toString() ?? '').trim(),
      type: _parseEnum(PrescriptionType.values, m['prescriptionType']?.toString(), PrescriptionType.regular),
      status: _parseEnum(PrescriptionStatus.values, m['status']?.toString(), PrescriptionStatus.active),
      createdAt: created,
    );
  }

  DoseEvent _parseDoseEvent(Map<String, dynamic> m) {
    return DoseEvent(
      id: (m['id'] ?? '').toString(),
      prescriptionId: (m['prescriptionId'] ?? '').toString(),
      residentId: (m['residentId'] ?? '').toString(),
      date: DateTime.tryParse(m['doseDate']?.toString() ?? '') ?? DateTime.now(),
      slot: _parseEnum(DoseSlot.values, m['slot']?.toString(), DoseSlot.morning),
      status: _parseEnum(DoseStatus.values, m['status']?.toString(), DoseStatus.pending),
      givenBy: m['givenBy']?.toString(),
      givenAt: m['givenAt'] != null ? DateTime.tryParse(m['givenAt'].toString()) : null,
      note: m['note']?.toString(),
    );
  }

  T _parseEnum<T extends Enum>(List<T> values, String? raw, T fallback) {
    if (raw == null || raw.isEmpty) return fallback;
    final lower = raw.trim().toLowerCase();
    for (final v in values) {
      if (v.name.toLowerCase() == lower) return v;
    }
    return fallback;
  }

  // ---------- Backwards-compatible local state mutators ----------
  void updateSlotWindow(DoseSlot slot, int startH, int startM, int endH, int endM) {
    _slotWindows = _slotWindows.map((w) {
      if (w.slot == slot) {
        return SlotWindow(slot: slot, startHour: startH, startMinute: startM, endHour: endH, endMinute: endM);
      }
      return w;
    }).toList();
    notifyListeners();
  }

  void updateGraceMinutes(int minutes) {
    _overdueGraceMinutes = minutes;
    notifyListeners();
  }

  void addDoctor(DoctorModel doctor) {
    _doctors.add(doctor);
    notifyListeners();
  }

  void addPrescription(Prescription rx, String userId) {
    _prescriptions = [rx, ..._prescriptions];
    final newEvents = DoseScheduleService.generateEventsForPrescription(rx);
    _doseEvents = [...newEvents, ..._doseEvents];
    notifyListeners();
  }

  void stopPrescription(String rxId, String reason, String userId) {
    final index = _prescriptions.indexWhere((p) => p.id == rxId);
    if (index != -1) {
      _prescriptions[index] = _prescriptions[index].copyWith(status: PrescriptionStatus.stopped);
      notifyListeners();
    }
  }

  void markDoseStatus({
    required String doseEventId,
    required DoseStatus status,
    required String givenBy,
    String? note,
  }) {
    final index = _doseEvents.indexWhere((e) => e.id == doseEventId);
    if (index != -1) {
      final oldEvent = _doseEvents[index];
      _doseEvents[index] = oldEvent.copyWith(
        status: status,
        givenBy: givenBy,
        givenAt: DateTime.now(),
        note: note,
      );
      notifyListeners();
    }
  }

  void markAllResidentDosesForSlot({
    required String residentId,
    required DoseSlot slot,
    required DateTime date,
    required String givenBy,
  }) {
    final targetDate = DateTime(date.year, date.month, date.day);
    for (int i = 0; i < _doseEvents.length; i++) {
      final e = _doseEvents[i];
      final eventDate = DateTime(e.date.year, e.date.month, e.date.day);
      if (e.residentId == residentId &&
          e.slot == slot &&
          eventDate.isAtSameMomentAs(targetDate) &&
          e.status == DoseStatus.pending) {
        _doseEvents[i] = e.copyWith(
          status: DoseStatus.given,
          givenBy: givenBy,
          givenAt: DateTime.now(),
        );
      }
    }
    notifyListeners();
  }
}
