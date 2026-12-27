import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/legacy.dart';

/// Lightweight reactive revision bus for the Dual-Role Personalized Loneliness
/// Intervention & Activity Management System so Elder and Caregiver surfaces
/// refresh cleanly without touching `LonelinessAssessmentService`.
class LonelinessInterventionRevisionNotifier extends ChangeNotifier {
  int _revision = 0;
  int get revision => _revision;

  void bump() {
    _revision++;
    notifyListeners();
  }
}

final lonelinessInterventionRevisionProvider =
    ChangeNotifierProvider<LonelinessInterventionRevisionNotifier>((ref) {
      return LonelinessInterventionRevisionNotifier();
    });
