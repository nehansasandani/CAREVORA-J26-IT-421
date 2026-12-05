import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Four primary non-verbal & social behaviour pattern domains observed in senior care.
enum BehaviourCategory {
  bodyPosture,
  gestureMovement,
  socialInteraction,
  nonVerbalEmotional,
}

extension BehaviourCategoryX on BehaviourCategory {
  String get id {
    switch (this) {
      case BehaviourCategory.bodyPosture:
        return 'body_posture';
      case BehaviourCategory.gestureMovement:
        return 'gesture_movement';
      case BehaviourCategory.socialInteraction:
        return 'social_interaction';
      case BehaviourCategory.nonVerbalEmotional:
        return 'nonverbal_emotional';
    }
  }

  String get title => titleFor(false);

  String titleFor(bool isSinhala) {
    if (!isSinhala) {
      switch (this) {
        case BehaviourCategory.bodyPosture:
          return 'Body Posture Patterns';
        case BehaviourCategory.gestureMovement:
          return 'Gesture & Movement Patterns';
        case BehaviourCategory.socialInteraction:
          return 'Social Interaction Patterns';
        case BehaviourCategory.nonVerbalEmotional:
          return 'Non-Verbal Emotional Patterns';
      }
    }
    switch (this) {
      case BehaviourCategory.bodyPosture:
        return 'ශරීර ඉරියව් රටා (Body Posture)';
      case BehaviourCategory.gestureMovement:
        return 'අත් චලන සහ චලනයන් (Gesture & Movement)';
      case BehaviourCategory.socialInteraction:
        return 'සමාජ අන්තර්ක්‍රියා රටා (Social Interaction)';
      case BehaviourCategory.nonVerbalEmotional:
        return 'වචන නොමැති හැඟීම් රටා (Non-Verbal Emotional)';
    }
  }

  String shortCode() {
    switch (this) {
      case BehaviourCategory.bodyPosture:
        return 'A';
      case BehaviourCategory.gestureMovement:
        return 'B';
      case BehaviourCategory.socialInteraction:
        return 'C';
      case BehaviourCategory.nonVerbalEmotional:
        return 'D';
    }
  }

  String summaryFor(bool isSinhala) {
    if (!isSinhala) {
      switch (this) {
        case BehaviourCategory.bodyPosture:
          return 'Seated balance, uprightness, head posture, and physical shift frequency.';
        case BehaviourCategory.gestureMovement:
          return 'Natural hand expressions, movement fluidity, and repetitive actions.';
        case BehaviourCategory.socialInteraction:
          return 'Conversation engagement, group participation, and peer connection.';
        case BehaviourCategory.nonVerbalEmotional:
          return 'Subtle facial shifts, eye contact, head nods, and body cues during chats.';
      }
    }
    switch (this) {
      case BehaviourCategory.bodyPosture:
        return 'වාඩි වී සිටින ඉරියව්ව, හිස පහත් වීම සහ ශරීර චලන වෙනස්වීම්.';
      case BehaviourCategory.gestureMovement:
        return 'කතාබහේදී අත් චලන, නැවත නැවත සිදුවන චලන සහ සාමාන්‍ය චලන රටා.';
      case BehaviourCategory.socialInteraction:
        return 'කතාබහේ වාර ගණන, කණ්ඩායම් ක්‍රියාකාරකම් සහ අන් අය සමඟ සම්බන්ධතා.';
      case BehaviourCategory.nonVerbalEmotional:
        return 'මුහුණේ ඉරියව්, ඇස් බැල්ම, හිස චලන සහ කතාබහේදී පෙන්වන ශරීර භාෂාව.';
    }
  }

  String get localIllustrationAsset {
    switch (this) {
      case BehaviourCategory.bodyPosture:
        return 'assets/images/behaviour_posture.png';
      case BehaviourCategory.gestureMovement:
        return 'assets/images/behaviour_gesture.png';
      case BehaviourCategory.socialInteraction:
        return 'assets/images/behaviour_social.png';
      case BehaviourCategory.nonVerbalEmotional:
        return 'assets/images/behaviour_nonverbal.png';
    }
  }

  IconData get icon {
    switch (this) {
      case BehaviourCategory.bodyPosture:
        return LucideIcons.accessibility;
      case BehaviourCategory.gestureMovement:
        return LucideIcons.hand;
      case BehaviourCategory.socialInteraction:
        return LucideIcons.users;
      case BehaviourCategory.nonVerbalEmotional:
        return LucideIcons.smile;
    }
  }

  Color get accentColor {
    switch (this) {
      case BehaviourCategory.bodyPosture:
        return const Color(0xFF6C3FC5);
      case BehaviourCategory.gestureMovement:
        return const Color(0xFF0D9488);
      case BehaviourCategory.socialInteraction:
        return const Color(0xFF4F46E5);
      case BehaviourCategory.nonVerbalEmotional:
        return const Color(0xFFDB2777);
    }
  }

  static BehaviourCategory fromId(String? raw) {
    for (final c in BehaviourCategory.values) {
      if (c.id == raw) return c;
    }
    return BehaviourCategory.bodyPosture;
  }
}

/// Structured observation status choices for caregiver/doctor recording.
enum ObservationStatus {
  normal,
  reduced,
  increased,
  changed,
  notObserved,
}

extension ObservationStatusX on ObservationStatus {
  String get id {
    switch (this) {
      case ObservationStatus.normal:
        return 'normal';
      case ObservationStatus.reduced:
        return 'reduced';
      case ObservationStatus.increased:
        return 'increased';
      case ObservationStatus.changed:
        return 'changed';
      case ObservationStatus.notObserved:
        return 'not_observed';
    }
  }

  String labelFor(bool isSinhala) {
    if (!isSinhala) {
      switch (this) {
        case ObservationStatus.normal:
          return 'Normal';
        case ObservationStatus.reduced:
          return 'Reduced';
        case ObservationStatus.increased:
          return 'Increased';
        case ObservationStatus.changed:
          return 'Changed';
        case ObservationStatus.notObserved:
          return 'Not Observed';
      }
    }
    switch (this) {
      case ObservationStatus.normal:
        return 'සාමාන්‍යයි (Normal)';
      case ObservationStatus.reduced:
        return 'අඩු වී ඇත (Reduced)';
      case ObservationStatus.increased:
        return 'වැඩි වී ඇත (Increased)';
      case ObservationStatus.changed:
        return 'වෙනස් වී ඇත (Changed)';
      case ObservationStatus.notObserved:
        return 'නිරීක්ෂණය නොවීය (Not Observed)';
    }
  }

  Color get badgeColor {
    switch (this) {
      case ObservationStatus.normal:
        return const Color(0xFF16A34A);
      case ObservationStatus.reduced:
        return const Color(0xFFD97706);
      case ObservationStatus.increased:
        return const Color(0xFF2563EB);
      case ObservationStatus.changed:
        return const Color(0xFFDC2626);
      case ObservationStatus.notObserved:
        return const Color(0xFF64748B);
    }
  }

  Color get badgeBackground {
    switch (this) {
      case ObservationStatus.normal:
        return const Color(0xFFDCFCE7);
      case ObservationStatus.reduced:
        return const Color(0xFFFEF3C7);
      case ObservationStatus.increased:
        return const Color(0xFFDBEAFE);
      case ObservationStatus.changed:
        return const Color(0xFFFEE2E2);
      case ObservationStatus.notObserved:
        return const Color(0xFFF1F5F9);
    }
  }

  bool get highlightsChange =>
      this == ObservationStatus.reduced ||
      this == ObservationStatus.increased ||
      this == ObservationStatus.changed;

  static ObservationStatus fromId(String? raw) {
    for (final s in ObservationStatus.values) {
      if (s.id == raw) return s;
    }
    return ObservationStatus.normal;
  }
}

/// Educational "Look-for Care Cue" guide for a single observable behaviour.
class BehaviourCueGuide {
  final String id;
  final BehaviourCategory category;
  final String titleEn;
  final String titleSi;
  final String whatToObserveEn;
  final String whatToObserveSi;
  final String normalPatternEn;
  final String normalPatternSi;
  final String unusualPatternEn;
  final String unusualPatternSi;
  final String whenToRecordEn;
  final String whenToRecordSi;
  final String contextualFactorsEn;
  final String contextualFactorsSi;

  const BehaviourCueGuide({
    required this.id,
    required this.category,
    required this.titleEn,
    required this.titleSi,
    required this.whatToObserveEn,
    required this.whatToObserveSi,
    required this.normalPatternEn,
    required this.normalPatternSi,
    required this.unusualPatternEn,
    required this.unusualPatternSi,
    required this.whenToRecordEn,
    required this.whenToRecordSi,
    required this.contextualFactorsEn,
    required this.contextualFactorsSi,
  });

  String title(bool isSinhala) => isSinhala ? titleSi : titleEn;
  String whatToObserve(bool isSinhala) => isSinhala ? whatToObserveSi : whatToObserveEn;
  String normalPattern(bool isSinhala) => isSinhala ? normalPatternSi : normalPatternEn;
  String unusualPattern(bool isSinhala) => isSinhala ? unusualPatternSi : unusualPatternEn;
  String whenToRecord(bool isSinhala) => isSinhala ? whenToRecordSi : whenToRecordEn;
  String contextualFactors(bool isSinhala) =>
      isSinhala ? contextualFactorsSi : contextualFactorsEn;
}

/// Source provenance tag ensuring clear distinction between human logs, existing AI, and baseline history.
enum ObservationProvenance {
  caregiverRecorded,
  historicalBaseline,
}

extension ObservationProvenanceX on ObservationProvenance {
  String get id =>
      this == ObservationProvenance.historicalBaseline
          ? 'historical_baseline'
          : 'caregiver_recorded';

  String labelFor(bool isSinhala) {
    if (this == ObservationProvenance.historicalBaseline) {
      return isSinhala ? 'ඓතිහාසික මූලික සටහන (Historical)' : 'Historical Baseline';
    }
    return isSinhala ? 'සත්කාරක සටහන (Caregiver Log)' : 'Caregiver-Recorded Observation';
  }

  static ObservationProvenance fromId(String? raw) {
    if (raw == 'historical_baseline') {
      return ObservationProvenance.historicalBaseline;
    }
    return ObservationProvenance.caregiverRecorded;
  }
}

/// Structured Caregiver/Doctor behaviour observation record (isolated persistence).
class BehaviourObservationRecord {
  final String id;
  final int residentId;
  final String residentName;
  final BehaviourCategory category;
  final String behaviourId;
  final String behaviourTitle;
  final ObservationStatus status;
  final DateTime observedAt;
  final String notes;
  final String? contextualInfo;
  final String recordedBy;
  final String recordedByRole;
  final ObservationProvenance provenance;
  final DateTime? updatedAt;

  const BehaviourObservationRecord({
    required this.id,
    required this.residentId,
    required this.residentName,
    required this.category,
    required this.behaviourId,
    required this.behaviourTitle,
    required this.status,
    required this.observedAt,
    required this.notes,
    this.contextualInfo,
    required this.recordedBy,
    required this.recordedByRole,
    this.provenance = ObservationProvenance.caregiverRecorded,
    this.updatedAt,
  });

  BehaviourObservationRecord copyWith({
    int? residentId,
    String? residentName,
    BehaviourCategory? category,
    String? behaviourId,
    String? behaviourTitle,
    ObservationStatus? status,
    DateTime? observedAt,
    String? notes,
    String? contextualInfo,
    String? recordedBy,
    String? recordedByRole,
    ObservationProvenance? provenance,
    DateTime? updatedAt,
  }) {
    return BehaviourObservationRecord(
      id: id,
      residentId: residentId ?? this.residentId,
      residentName: residentName ?? this.residentName,
      category: category ?? this.category,
      behaviourId: behaviourId ?? this.behaviourId,
      behaviourTitle: behaviourTitle ?? this.behaviourTitle,
      status: status ?? this.status,
      observedAt: observedAt ?? this.observedAt,
      notes: notes ?? this.notes,
      contextualInfo: contextualInfo ?? this.contextualInfo,
      recordedBy: recordedBy ?? this.recordedBy,
      recordedByRole: recordedByRole ?? this.recordedByRole,
      provenance: provenance ?? this.provenance,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'residentId': residentId,
        'residentName': residentName,
        'category': category.id,
        'behaviourId': behaviourId,
        'behaviourTitle': behaviourTitle,
        'status': status.id,
        'observedAt': observedAt.toIso8601String(),
        'notes': notes,
        'contextualInfo': contextualInfo,
        'recordedBy': recordedBy,
        'recordedByRole': recordedByRole,
        'provenance': provenance.id,
        'updatedAt': updatedAt?.toIso8601String(),
      };

  factory BehaviourObservationRecord.fromJson(Map<String, dynamic> json) {
    return BehaviourObservationRecord(
      id: json['id']?.toString() ?? '',
      residentId: (json['residentId'] as num?)?.toInt() ?? 1,
      residentName: json['residentName']?.toString() ?? 'Resident',
      category: BehaviourCategoryX.fromId(json['category']?.toString()),
      behaviourId: json['behaviourId']?.toString() ?? '',
      behaviourTitle: json['behaviourTitle']?.toString() ?? '',
      status: ObservationStatusX.fromId(json['status']?.toString()),
      observedAt: DateTime.tryParse(json['observedAt']?.toString() ?? '') ??
          DateTime.now(),
      notes: json['notes']?.toString() ?? '',
      contextualInfo: json['contextualInfo']?.toString(),
      recordedBy: json['recordedBy']?.toString() ?? 'Caregiver',
      recordedByRole: json['recordedByRole']?.toString() ?? 'Caregiver',
      provenance: ObservationProvenanceX.fromId(json['provenance']?.toString()),
      updatedAt: json['updatedAt'] != null
          ? DateTime.tryParse(json['updatedAt'].toString())
          : null,
    );
  }
}

/// Interactive scenario-based quiz question for caregiver/doctor training.
class BehaviourQuizScenario {
  final String id;
  final BehaviourCategory category;
  final String scenarioEn;
  final String scenarioSi;
  final String questionEn;
  final String questionSi;
  final List<String> optionsEn;
  final List<String> optionsSi;
  final int correctIndex;
  final String explanationEn;
  final String explanationSi;

  const BehaviourQuizScenario({
    required this.id,
    required this.category,
    required this.scenarioEn,
    required this.scenarioSi,
    required this.questionEn,
    required this.questionSi,
    required this.optionsEn,
    required this.optionsSi,
    required this.correctIndex,
    required this.explanationEn,
    required this.explanationSi,
  });

  String scenario(bool isSinhala) => isSinhala ? scenarioSi : scenarioEn;
  String question(bool isSinhala) => isSinhala ? questionSi : questionEn;
  List<String> options(bool isSinhala) => isSinhala ? optionsSi : optionsEn;
  String explanation(bool isSinhala) => isSinhala ? explanationSi : explanationEn;
}

/// Read-only snapshot reference from existing Emotional Wellness AI (explicitly non-postural).
class ExistingAiReferenceSnapshot {
  final String primaryEmotion;
  final double? overallScore;
  final DateTime? createdAt;
  final bool facialIncluded;
  final bool voiceIncluded;

  const ExistingAiReferenceSnapshot({
    required this.primaryEmotion,
    this.overallScore,
    this.createdAt,
    this.facialIncluded = false,
    this.voiceIncluded = false,
  });
}
