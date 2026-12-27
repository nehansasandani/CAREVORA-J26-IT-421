import '../application/loneliness_assessment_service.dart';

/// Activity domain categories for personalized loneliness interventions.
enum LonelinessActivityDomain {
  socialInteraction,
  familyRelationships,
  personalEngagement,
}

extension LonelinessActivityDomainX on LonelinessActivityDomain {
  String get apiValue {
    switch (this) {
      case LonelinessActivityDomain.socialInteraction:
        return 'SOCIAL_INTERACTION';
      case LonelinessActivityDomain.familyRelationships:
        return 'FAMILY_RELATIONSHIPS';
      case LonelinessActivityDomain.personalEngagement:
        return 'PERSONAL_ENGAGEMENT';
    }
  }

  String elderLabel({required bool isSinhala}) {
    switch (this) {
      case LonelinessActivityDomain.socialInteraction:
        return isSinhala
            ? 'මිතුරන් සහ භාරකරු සමඟ'
            : 'With Friends & Caregivers';
      case LonelinessActivityDomain.familyRelationships:
        return isSinhala ? 'පවුලේ අය සහ ආදරණීයයන්' : 'Family & Loved Ones';
      case LonelinessActivityDomain.personalEngagement:
        return isSinhala ? 'මගේ ප්‍රියතම විනෝදාංශ' : 'My Favourite Hobbies';
    }
  }

  String caregiverLabel({required bool isSinhala}) {
    switch (this) {
      case LonelinessActivityDomain.socialInteraction:
        return isSinhala ? 'සමාජ සම්බන්ධතා' : 'Social Interaction';
      case LonelinessActivityDomain.familyRelationships:
        return isSinhala ? 'පවුල සහ සබඳතා' : 'Family & Relationships';
      case LonelinessActivityDomain.personalEngagement:
        return isSinhala ? 'පෞද්ගලික විනෝදාංශ' : 'Personal Engagement';
    }
  }

  static LonelinessActivityDomain fromApi(String? raw) {
    switch ((raw ?? '').trim().toUpperCase()) {
      case 'SOCIAL_INTERACTION':
        return LonelinessActivityDomain.socialInteraction;
      case 'FAMILY_RELATIONSHIPS':
        return LonelinessActivityDomain.familyRelationships;
      case 'PERSONAL_ENGAGEMENT':
      default:
        return LonelinessActivityDomain.personalEngagement;
    }
  }
}

/// Separate post-activity feedback options (NOT validated loneliness scale items).
enum ElderActivityFeedbackOption {
  enjoyedActivity,
  feelMoreConnected,
  feelALittleBetter,
  noNoticeableChange,
  didNotEnjoy,
}

extension ElderActivityFeedbackOptionX on ElderActivityFeedbackOption {
  String get apiValue {
    switch (this) {
      case ElderActivityFeedbackOption.enjoyedActivity:
        return 'ENJOYED_ACTIVITY';
      case ElderActivityFeedbackOption.feelMoreConnected:
        return 'FEEL_MORE_CONNECTED';
      case ElderActivityFeedbackOption.feelALittleBetter:
        return 'FEEL_A_LITTLE_BETTER';
      case ElderActivityFeedbackOption.noNoticeableChange:
        return 'NO_NOTICEABLE_CHANGE';
      case ElderActivityFeedbackOption.didNotEnjoy:
        return 'DID_NOT_ENJOY';
    }
  }

  String label({required bool isSinhala}) {
    switch (this) {
      case ElderActivityFeedbackOption.enjoyedActivity:
        return isSinhala
            ? 'මම මෙම ක්‍රියාකාරකමට කැමති වුණා'
            : 'I enjoyed this activity';
      case ElderActivityFeedbackOption.feelMoreConnected:
        return isSinhala
            ? 'මට අන් අය සමඟ වැඩි සමීප බවක් දැනෙනවා'
            : 'I feel more connected';
      case ElderActivityFeedbackOption.feelALittleBetter:
        return isSinhala
            ? 'මගේ සිතට පොඩි සහනයක් දැනෙනවා'
            : 'I feel a little better';
      case ElderActivityFeedbackOption.noNoticeableChange:
        return isSinhala ? 'විශේෂ වෙනසක් දැනුණේ නැහැ' : 'No noticeable change';
      case ElderActivityFeedbackOption.didNotEnjoy:
        return isSinhala
            ? 'මම මෙම ක්‍රියාකාරකමට එතරම් කැමති වුණේ නැහැ'
            : 'I did not enjoy this activity';
    }
  }

  static ElderActivityFeedbackOption? fromApi(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    switch (raw.trim().toUpperCase()) {
      case 'ENJOYED_ACTIVITY':
        return ElderActivityFeedbackOption.enjoyedActivity;
      case 'FEEL_MORE_CONNECTED':
        return ElderActivityFeedbackOption.feelMoreConnected;
      case 'FEEL_A_LITTLE_BETTER':
        return ElderActivityFeedbackOption.feelALittleBetter;
      case 'NO_NOTICEABLE_CHANGE':
        return ElderActivityFeedbackOption.noNoticeableChange;
      case 'DID_NOT_ENJOY':
        return ElderActivityFeedbackOption.didNotEnjoy;
      default:
        return null;
    }
  }
}

/// Explicit resident activity preference levels (never guessed from age/risk).
enum ActivityPreferenceLevel { enjoys, openToTry, prefersNot, needsAssistance }

extension ActivityPreferenceLevelX on ActivityPreferenceLevel {
  String get apiValue {
    switch (this) {
      case ActivityPreferenceLevel.enjoys:
        return 'ENJOYS';
      case ActivityPreferenceLevel.openToTry:
        return 'OPEN_TO_TRY';
      case ActivityPreferenceLevel.prefersNot:
        return 'PREFERS_NOT';
      case ActivityPreferenceLevel.needsAssistance:
        return 'NEEDS_ASSISTANCE';
    }
  }

  String label({required bool isSinhala, bool elderFacing = false}) {
    switch (this) {
      case ActivityPreferenceLevel.enjoys:
        return isSinhala
            ? (elderFacing ? 'මම ගොඩක් කැමතියි' : 'කැමතියි (Enjoys)')
            : (elderFacing ? 'I Love This' : 'Enjoys');
      case ActivityPreferenceLevel.openToTry:
        return isSinhala
            ? (elderFacing
                  ? 'උත්සාහ කර බලන්න කැමතියි'
                  : 'උත්සාහ කිරීමට කැමතියි')
            : (elderFacing ? 'Open to Try' : 'Open to Try');
      case ActivityPreferenceLevel.prefersNot:
        return isSinhala
            ? (elderFacing ? 'මම එතරම් කැමති නැත' : 'කැමති නැත (Prefers Not)')
            : (elderFacing ? 'Not for Me' : 'Prefers Not');
      case ActivityPreferenceLevel.needsAssistance:
        return isSinhala ? 'සහාය අවශ්‍යයි' : 'Needs Assistance';
    }
  }

  static ActivityPreferenceLevel? fromApi(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    switch (raw.trim().toUpperCase()) {
      case 'ENJOYS':
        return ActivityPreferenceLevel.enjoys;
      case 'OPEN_TO_TRY':
        return ActivityPreferenceLevel.openToTry;
      case 'PREFERS_NOT':
        return ActivityPreferenceLevel.prefersNot;
      case 'NEEDS_ASSISTANCE':
        return ActivityPreferenceLevel.needsAssistance;
      default:
        return null;
    }
  }
}

/// Structured reasons when a scheduled activity is skipped.
enum ActivitySkipReason {
  residentResting,
  declinedPreference,
  medicalAppointment,
  familyVisit,
  staffRescheduled,
  other,
}

extension ActivitySkipReasonX on ActivitySkipReason {
  String get apiValue {
    switch (this) {
      case ActivitySkipReason.residentResting:
        return 'RESIDENT_RESTING';
      case ActivitySkipReason.declinedPreference:
        return 'DECLINED_PREFERENCE';
      case ActivitySkipReason.medicalAppointment:
        return 'MEDICAL_APPOINTMENT';
      case ActivitySkipReason.familyVisit:
        return 'FAMILY_VISIT';
      case ActivitySkipReason.staffRescheduled:
        return 'STAFF_RESCHEDULED';
      case ActivitySkipReason.other:
        return 'OTHER';
    }
  }

  String label({required bool isSinhala}) {
    switch (this) {
      case ActivitySkipReason.residentResting:
        return isSinhala ? 'වැඩිහිටියා විවේක ගනිමින් සිටී' : 'Resident resting';
      case ActivitySkipReason.declinedPreference:
        return isSinhala
            ? 'වැඩිහිටියා අකමැත්ත පළ කළා'
            : 'Declined by resident preference';
      case ActivitySkipReason.medicalAppointment:
        return isSinhala
            ? 'වෛද්‍ය හෝ හෙද පරීක්ෂාවක්'
            : 'Medical / nursing care';
      case ActivitySkipReason.familyVisit:
        return isSinhala ? 'පවුලේ අමුත්තන්ගේ පැමිණීම' : 'Family / guest visit';
      case ActivitySkipReason.staffRescheduled:
        return isSinhala ? 'වෙනත් වේලාවකට කල් තබන ලදී' : 'Rescheduled by staff';
      case ActivitySkipReason.other:
        return isSinhala ? 'වෙනත් හේතුවක්' : 'Other reason';
    }
  }

  static ActivitySkipReason? fromApi(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    switch (raw.trim().toUpperCase()) {
      case 'RESIDENT_RESTING':
        return ActivitySkipReason.residentResting;
      case 'DECLINED_PREFERENCE':
        return ActivitySkipReason.declinedPreference;
      case 'MEDICAL_APPOINTMENT':
        return ActivitySkipReason.medicalAppointment;
      case 'FAMILY_VISIT':
        return ActivitySkipReason.familyVisit;
      case 'STAFF_RESCHEDULED':
        return ActivitySkipReason.staffRescheduled;
      case 'OTHER':
        return ActivitySkipReason.other;
      default:
        return null;
    }
  }
}

// =============================================================================
// 1. SANITIZED ELDER-FACING MODELS (ZERO CLINICAL RISK OR UCLA-3 FIELDS)
// =============================================================================

class ElderActivityCatalogItem {
  final int id;
  final String code;
  final LonelinessActivityDomain domain;
  final String titleEn;
  final String titleSi;
  final String descriptionEn;
  final String descriptionSi;
  final int defaultDurationMinutes;
  final String iconKey;
  final String? imageAssetPath;
  final String? inAppRoute;
  final ActivityPreferenceLevel? preferenceLevel;

  const ElderActivityCatalogItem({
    required this.id,
    required this.code,
    required this.domain,
    required this.titleEn,
    required this.titleSi,
    required this.descriptionEn,
    required this.descriptionSi,
    required this.defaultDurationMinutes,
    required this.iconKey,
    this.imageAssetPath,
    this.inAppRoute,
    this.preferenceLevel,
  });

  String title({required bool isSinhala}) => isSinhala ? titleSi : titleEn;
  String description({required bool isSinhala}) =>
      isSinhala ? descriptionSi : descriptionEn;

  factory ElderActivityCatalogItem.fromJson(Map<String, dynamic> json) {
    return ElderActivityCatalogItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      code: json['code']?.toString() ?? '',
      domain: LonelinessActivityDomainX.fromApi(json['domain']?.toString()),
      titleEn: json['titleEn']?.toString() ?? '',
      titleSi: json['titleSi']?.toString() ?? '',
      descriptionEn:
          json['descriptionEn']?.toString() ??
          json['elderDescriptionEn']?.toString() ??
          '',
      descriptionSi:
          json['descriptionSi']?.toString() ??
          json['elderDescriptionSi']?.toString() ??
          '',
      defaultDurationMinutes:
          (json['defaultDurationMinutes'] as num?)?.toInt() ?? 20,
      iconKey: json['iconKey']?.toString() ?? 'companion',
      imageAssetPath: json['imageAssetPath']?.toString(),
      inAppRoute: json['inAppRoute']?.toString(),
      preferenceLevel: ActivityPreferenceLevelX.fromApi(
        json['preferenceLevel']?.toString(),
      ),
    );
  }
}

class ElderScheduledActivityItem {
  final int id;
  final int catalogActivityId;
  final String activityCode;
  final LonelinessActivityDomain domain;
  final String titleEn;
  final String titleSi;
  final String descriptionEn;
  final String descriptionSi;
  final String invitationEn;
  final String invitationSi;
  final String? friendlyNote;
  final String scheduledDate;
  final LonelinessTimeSlot timeSlot;
  final String? plannedTimeLabel;
  final int plannedDurationMinutes;
  final String elderChoiceStatus; // AWAITING_ELDER, ACCEPTED, DECLINED
  final String
  activityStatus; // SCHEDULED, IN_PROGRESS, COMPLETED, SKIPPED, DECLINED
  final String iconKey;
  final String? imageAssetPath;
  final String? inAppRoute;
  final String? startedAt;
  final String? completedAt;
  final int? actualDurationMinutes;
  final ElderActivityFeedbackOption? elderFeedbackOption;
  final String? elderOptionalNote;

  const ElderScheduledActivityItem({
    required this.id,
    required this.catalogActivityId,
    required this.activityCode,
    required this.domain,
    required this.titleEn,
    required this.titleSi,
    required this.descriptionEn,
    required this.descriptionSi,
    required this.invitationEn,
    required this.invitationSi,
    this.friendlyNote,
    required this.scheduledDate,
    required this.timeSlot,
    this.plannedTimeLabel,
    required this.plannedDurationMinutes,
    required this.elderChoiceStatus,
    required this.activityStatus,
    required this.iconKey,
    this.imageAssetPath,
    this.inAppRoute,
    this.startedAt,
    this.completedAt,
    this.actualDurationMinutes,
    this.elderFeedbackOption,
    this.elderOptionalNote,
  });

  bool get isAwaitingChoice => elderChoiceStatus == 'AWAITING_ELDER';
  bool get isAccepted => elderChoiceStatus == 'ACCEPTED';
  bool get isDeclined =>
      elderChoiceStatus == 'DECLINED' || activityStatus == 'DECLINED';
  bool get isInProgress => activityStatus == 'IN_PROGRESS';
  bool get isCompleted => activityStatus == 'COMPLETED';

  String title({required bool isSinhala}) => isSinhala ? titleSi : titleEn;
  String description({required bool isSinhala}) =>
      isSinhala ? descriptionSi : descriptionEn;
  String invitation({required bool isSinhala}) =>
      isSinhala ? invitationSi : invitationEn;

  factory ElderScheduledActivityItem.fromJson(Map<String, dynamic> json) {
    return ElderScheduledActivityItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      catalogActivityId: (json['catalogActivityId'] as num?)?.toInt() ?? 0,
      activityCode: json['activityCode']?.toString() ?? '',
      domain: LonelinessActivityDomainX.fromApi(json['domain']?.toString()),
      titleEn: json['titleEn']?.toString() ?? '',
      titleSi: json['titleSi']?.toString() ?? '',
      descriptionEn: json['descriptionEn']?.toString() ?? '',
      descriptionSi: json['descriptionSi']?.toString() ?? '',
      invitationEn: json['invitationEn']?.toString() ?? '',
      invitationSi: json['invitationSi']?.toString() ?? '',
      friendlyNote: json['friendlyNote']?.toString(),
      scheduledDate: json['scheduledDate']?.toString() ?? '',
      timeSlot: LonelinessTimeSlotX.fromApi(
        json['timeSlot']?.toString() ?? 'MORNING',
      ),
      plannedTimeLabel: json['plannedTimeLabel']?.toString(),
      plannedDurationMinutes:
          (json['plannedDurationMinutes'] as num?)?.toInt() ?? 20,
      elderChoiceStatus:
          json['elderChoiceStatus']?.toString() ?? 'AWAITING_ELDER',
      activityStatus: json['activityStatus']?.toString() ?? 'SCHEDULED',
      iconKey: json['iconKey']?.toString() ?? 'companion',
      imageAssetPath: json['imageAssetPath']?.toString(),
      inAppRoute: json['inAppRoute']?.toString(),
      startedAt: json['startedAt']?.toString(),
      completedAt: json['completedAt']?.toString(),
      actualDurationMinutes: (json['actualDurationMinutes'] as num?)?.toInt(),
      elderFeedbackOption: ElderActivityFeedbackOptionX.fromApi(
        json['elderFeedbackOption']?.toString(),
      ),
      elderOptionalNote: json['elderOptionalNote']?.toString(),
    );
  }
}

class ElderActivitiesFeed {
  final int residentId;
  final String date;
  final String encouragementEn;
  final String encouragementSi;
  final List<ElderScheduledActivityItem> todayActivities;
  final List<ElderScheduledActivityItem> completedHistory;
  final List<ElderActivityCatalogItem> catalogue;

  const ElderActivitiesFeed({
    required this.residentId,
    required this.date,
    required this.encouragementEn,
    required this.encouragementSi,
    required this.todayActivities,
    required this.completedHistory,
    required this.catalogue,
  });

  String encouragement({required bool isSinhala}) =>
      isSinhala ? encouragementSi : encouragementEn;

  factory ElderActivitiesFeed.fromJson(Map<String, dynamic> json) {
    final todayList = json['todayActivities'] is List
        ? (json['todayActivities'] as List)
        : const [];
    final completedList = json['completedHistory'] is List
        ? (json['completedHistory'] as List)
        : const [];
    final catList = json['catalogue'] is List
        ? (json['catalogue'] as List)
        : const [];

    return ElderActivitiesFeed(
      residentId: (json['residentId'] as num?)?.toInt() ?? 0,
      date: json['date']?.toString() ?? '',
      encouragementEn: json['encouragementEn']?.toString() ?? '',
      encouragementSi: json['encouragementSi']?.toString() ?? '',
      todayActivities: todayList
          .whereType<Map>()
          .map(
            (m) => ElderScheduledActivityItem.fromJson(
              Map<String, dynamic>.from(m),
            ),
          )
          .toList(),
      completedHistory: completedList
          .whereType<Map>()
          .map(
            (m) => ElderScheduledActivityItem.fromJson(
              Map<String, dynamic>.from(m),
            ),
          )
          .toList(),
      catalogue: catList
          .whereType<Map>()
          .map(
            (m) =>
                ElderActivityCatalogItem.fromJson(Map<String, dynamic>.from(m)),
          )
          .toList(),
    );
  }
}

// =============================================================================
// 2. CAREGIVER / CLINICAL STAFF MANAGEMENT MODELS
// =============================================================================

class CaregiverActivityCatalogItem {
  final int id;
  final String code;
  final LonelinessActivityDomain domain;
  final String titleEn;
  final String titleSi;
  final String elderDescriptionEn;
  final String elderDescriptionSi;
  final String caregiverGuidanceEn;
  final String caregiverGuidanceSi;
  final int defaultDurationMinutes;
  final String suitableRiskTiers;
  final bool requiresCompanionOrStaff;
  final String iconKey;
  final String? imageAssetPath;
  final String? inAppRoute;

  const CaregiverActivityCatalogItem({
    required this.id,
    required this.code,
    required this.domain,
    required this.titleEn,
    required this.titleSi,
    required this.elderDescriptionEn,
    required this.elderDescriptionSi,
    required this.caregiverGuidanceEn,
    required this.caregiverGuidanceSi,
    required this.defaultDurationMinutes,
    required this.suitableRiskTiers,
    required this.requiresCompanionOrStaff,
    required this.iconKey,
    this.imageAssetPath,
    this.inAppRoute,
  });

  String title({required bool isSinhala}) => isSinhala ? titleSi : titleEn;
  String guidance({required bool isSinhala}) =>
      isSinhala ? caregiverGuidanceSi : caregiverGuidanceEn;

  Map<String, dynamic> toJson() => {
    'id': id,
    'code': code,
    'domain': domain.apiValue,
    'titleEn': titleEn,
    'titleSi': titleSi,
    'elderDescriptionEn': elderDescriptionEn,
    'elderDescriptionSi': elderDescriptionSi,
    'caregiverGuidanceEn': caregiverGuidanceEn,
    'caregiverGuidanceSi': caregiverGuidanceSi,
    'defaultDurationMinutes': defaultDurationMinutes,
    'suitableRiskTiers': suitableRiskTiers,
    'requiresCompanionOrStaff': requiresCompanionOrStaff,
    'iconKey': iconKey,
    'imageAssetPath': imageAssetPath,
    'inAppRoute': inAppRoute,
  };

  factory CaregiverActivityCatalogItem.fromJson(Map<String, dynamic> json) {
    return CaregiverActivityCatalogItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      code: json['code']?.toString() ?? '',
      domain: LonelinessActivityDomainX.fromApi(json['domain']?.toString()),
      titleEn: json['titleEn']?.toString() ?? '',
      titleSi: json['titleSi']?.toString() ?? '',
      elderDescriptionEn: json['elderDescriptionEn']?.toString() ?? '',
      elderDescriptionSi: json['elderDescriptionSi']?.toString() ?? '',
      caregiverGuidanceEn: json['caregiverGuidanceEn']?.toString() ?? '',
      caregiverGuidanceSi: json['caregiverGuidanceSi']?.toString() ?? '',
      defaultDurationMinutes:
          (json['defaultDurationMinutes'] as num?)?.toInt() ?? 20,
      suitableRiskTiers:
          json['suitableRiskTiers']?.toString() ?? 'LOW,MODERATE',
      requiresCompanionOrStaff: json['requiresCompanionOrStaff'] == true,
      iconKey: json['iconKey']?.toString() ?? 'companion',
      imageAssetPath: json['imageAssetPath']?.toString(),
      inAppRoute: json['inAppRoute']?.toString(),
    );
  }
}

class ResidentActivityPreferenceItem {
  final int id;
  final int catalogActivityId;
  final String activityCode;
  final LonelinessActivityDomain domain;
  final String titleEn;
  final String titleSi;
  final ActivityPreferenceLevel preferenceLevel;
  final String preferredTimeSlot;
  final String source;
  final String? notes;
  final String? updatedAt;

  const ResidentActivityPreferenceItem({
    required this.id,
    required this.catalogActivityId,
    required this.activityCode,
    required this.domain,
    required this.titleEn,
    required this.titleSi,
    required this.preferenceLevel,
    required this.preferredTimeSlot,
    required this.source,
    this.notes,
    this.updatedAt,
  });

  String title({required bool isSinhala}) => isSinhala ? titleSi : titleEn;

  Map<String, dynamic> toJson() => {
    'id': id,
    'catalogActivityId': catalogActivityId,
    'activityCode': activityCode,
    'domain': domain.apiValue,
    'titleEn': titleEn,
    'titleSi': titleSi,
    'preferenceLevel': preferenceLevel.apiValue,
    'preferredTimeSlot': preferredTimeSlot,
    'source': source,
    'notes': notes,
    'updatedAt': updatedAt,
  };

  factory ResidentActivityPreferenceItem.fromJson(Map<String, dynamic> json) {
    return ResidentActivityPreferenceItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      catalogActivityId: (json['catalogActivityId'] as num?)?.toInt() ?? 0,
      activityCode: json['activityCode']?.toString() ?? '',
      domain: LonelinessActivityDomainX.fromApi(json['domain']?.toString()),
      titleEn: json['titleEn']?.toString() ?? '',
      titleSi: json['titleSi']?.toString() ?? '',
      preferenceLevel:
          ActivityPreferenceLevelX.fromApi(
            json['preferenceLevel']?.toString(),
          ) ??
          ActivityPreferenceLevel.openToTry,
      preferredTimeSlot: json['preferredTimeSlot']?.toString() ?? 'ANY',
      source: json['source']?.toString() ?? 'CAREGIVER_RECORDED',
      notes: json['notes']?.toString(),
      updatedAt: json['updatedAt']?.toString(),
    );
  }
}

class CaregiverActivityRecommendationItem {
  final int id;
  final int catalogActivityId;
  final String activityCode;
  final LonelinessActivityDomain domain;
  final String titleEn;
  final String titleSi;
  final String caregiverGuidanceEn;
  final String caregiverGuidanceSi;
  final int defaultDurationMinutes;
  final bool requiresCompanionOrStaff;
  final String iconKey;
  final String? imageAssetPath;
  final String? inAppRoute;
  final String recommendationDate;
  final String sourceTimeSlot;
  final int? sourceDailyScore;
  final String sourceDailyRiskTier;
  final String? contextualUcla3Category;
  final String priority; // ROUTINE, RECOMMENDED, PROMPT_ATTENTION
  final String caregiverRationaleEn;
  final String caregiverRationaleSi;
  final String elderInvitationEn;
  final String elderInvitationSi;
  final String status; // SUGGESTED, APPROVED, DISMISSED
  final String preferenceAlignment;

  const CaregiverActivityRecommendationItem({
    required this.id,
    required this.catalogActivityId,
    required this.activityCode,
    required this.domain,
    required this.titleEn,
    required this.titleSi,
    required this.caregiverGuidanceEn,
    required this.caregiverGuidanceSi,
    required this.defaultDurationMinutes,
    required this.requiresCompanionOrStaff,
    required this.iconKey,
    this.imageAssetPath,
    this.inAppRoute,
    required this.recommendationDate,
    required this.sourceTimeSlot,
    this.sourceDailyScore,
    required this.sourceDailyRiskTier,
    this.contextualUcla3Category,
    required this.priority,
    required this.caregiverRationaleEn,
    required this.caregiverRationaleSi,
    required this.elderInvitationEn,
    required this.elderInvitationSi,
    required this.status,
    required this.preferenceAlignment,
  });

  bool get isApproved => status == 'APPROVED';

  String title({required bool isSinhala}) => isSinhala ? titleSi : titleEn;
  String rationale({required bool isSinhala}) =>
      isSinhala ? caregiverRationaleSi : caregiverRationaleEn;
  String guidance({required bool isSinhala}) =>
      isSinhala ? caregiverGuidanceSi : caregiverGuidanceEn;

  factory CaregiverActivityRecommendationItem.fromJson(
    Map<String, dynamic> json,
  ) {
    return CaregiverActivityRecommendationItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      catalogActivityId: (json['catalogActivityId'] as num?)?.toInt() ?? 0,
      activityCode: json['activityCode']?.toString() ?? '',
      domain: LonelinessActivityDomainX.fromApi(json['domain']?.toString()),
      titleEn: json['titleEn']?.toString() ?? '',
      titleSi: json['titleSi']?.toString() ?? '',
      caregiverGuidanceEn: json['caregiverGuidanceEn']?.toString() ?? '',
      caregiverGuidanceSi: json['caregiverGuidanceSi']?.toString() ?? '',
      defaultDurationMinutes:
          (json['defaultDurationMinutes'] as num?)?.toInt() ?? 20,
      requiresCompanionOrStaff: json['requiresCompanionOrStaff'] == true,
      iconKey: json['iconKey']?.toString() ?? 'companion',
      imageAssetPath: json['imageAssetPath']?.toString(),
      inAppRoute: json['inAppRoute']?.toString(),
      recommendationDate: json['recommendationDate']?.toString() ?? '',
      sourceTimeSlot: json['sourceTimeSlot']?.toString() ?? 'MORNING',
      sourceDailyScore: (json['sourceDailyScore'] as num?)?.toInt(),
      sourceDailyRiskTier: json['sourceDailyRiskTier']?.toString() ?? 'LOW',
      contextualUcla3Category: json['contextualUcla3Category']?.toString(),
      priority: json['priority']?.toString() ?? 'RECOMMENDED',
      caregiverRationaleEn: json['caregiverRationaleEn']?.toString() ?? '',
      caregiverRationaleSi: json['caregiverRationaleSi']?.toString() ?? '',
      elderInvitationEn: json['elderInvitationEn']?.toString() ?? '',
      elderInvitationSi: json['elderInvitationSi']?.toString() ?? '',
      status: json['status']?.toString() ?? 'SUGGESTED',
      preferenceAlignment:
          json['preferenceAlignment']?.toString() ?? 'UNRECORDED',
    );
  }
}

class CaregiverScheduledActivityItem {
  final int id;
  final int? recommendationId;
  final int catalogActivityId;
  final String activityCode;
  final LonelinessActivityDomain domain;
  final String titleEn;
  final String titleSi;
  final String caregiverGuidanceEn;
  final String caregiverGuidanceSi;
  final String iconKey;
  final String? imageAssetPath;
  final String? inAppRoute;
  final String scheduledDate;
  final LonelinessTimeSlot timeSlot;
  final String? plannedTimeLabel;
  final int plannedDurationMinutes;
  final String originType;
  final String? caregiverInstructionNote;
  final String? elderFriendlyNote;
  final String elderChoiceStatus; // AWAITING_ELDER, ACCEPTED, DECLINED
  final String? elderDeclinedNote;
  final String
  activityStatus; // SCHEDULED, IN_PROGRESS, COMPLETED, SKIPPED, DECLINED
  final String? startedAt;
  final String? completedAt;
  final int? actualDurationMinutes;
  final String? participationLevel;
  final ActivitySkipReason? skippedReason;
  final String? skippedReasonDetail;
  final String? caregiverObservations;
  final ElderActivityFeedbackOption? elderFeedbackOption;
  final String? elderOptionalNote;
  final String? caregiverObservedResponse;

  const CaregiverScheduledActivityItem({
    required this.id,
    this.recommendationId,
    required this.catalogActivityId,
    required this.activityCode,
    required this.domain,
    required this.titleEn,
    required this.titleSi,
    required this.caregiverGuidanceEn,
    required this.caregiverGuidanceSi,
    required this.iconKey,
    this.imageAssetPath,
    this.inAppRoute,
    required this.scheduledDate,
    required this.timeSlot,
    this.plannedTimeLabel,
    required this.plannedDurationMinutes,
    required this.originType,
    this.caregiverInstructionNote,
    this.elderFriendlyNote,
    required this.elderChoiceStatus,
    this.elderDeclinedNote,
    required this.activityStatus,
    this.startedAt,
    this.completedAt,
    this.actualDurationMinutes,
    this.participationLevel,
    this.skippedReason,
    this.skippedReasonDetail,
    this.caregiverObservations,
    this.elderFeedbackOption,
    this.elderOptionalNote,
    this.caregiverObservedResponse,
  });

  bool get isCompleted => activityStatus == 'COMPLETED';
  bool get isSkipped => activityStatus == 'SKIPPED';
  bool get isDeclinedByElder =>
      elderChoiceStatus == 'DECLINED' || activityStatus == 'DECLINED';

  String title({required bool isSinhala}) => isSinhala ? titleSi : titleEn;
  String guidance({required bool isSinhala}) =>
      isSinhala ? caregiverGuidanceSi : caregiverGuidanceEn;

  Map<String, dynamic> toJson() => {
    'id': id,
    'recommendationId': recommendationId,
    'catalogActivityId': catalogActivityId,
    'activityCode': activityCode,
    'domain': domain.apiValue,
    'titleEn': titleEn,
    'titleSi': titleSi,
    'caregiverGuidanceEn': caregiverGuidanceEn,
    'caregiverGuidanceSi': caregiverGuidanceSi,
    'iconKey': iconKey,
    'imageAssetPath': imageAssetPath,
    'inAppRoute': inAppRoute,
    'scheduledDate': scheduledDate,
    'timeSlot': timeSlot.apiValue,
    'plannedTimeLabel': plannedTimeLabel,
    'plannedDurationMinutes': plannedDurationMinutes,
    'originType': originType,
    'caregiverInstructionNote': caregiverInstructionNote,
    'elderFriendlyNote': elderFriendlyNote,
    'elderChoiceStatus': elderChoiceStatus,
    'elderDeclinedNote': elderDeclinedNote,
    'activityStatus': activityStatus,
    'startedAt': startedAt,
    'completedAt': completedAt,
    'actualDurationMinutes': actualDurationMinutes,
    'participationLevel': participationLevel,
    'skippedReasonCode': skippedReason?.apiValue,
    'skippedReasonDetail': skippedReasonDetail,
    'caregiverObservations': caregiverObservations,
    'elderFeedbackOption': elderFeedbackOption?.apiValue,
    'elderOptionalNote': elderOptionalNote,
    'caregiverObservedResponse': caregiverObservedResponse,
  };

  factory CaregiverScheduledActivityItem.fromJson(Map<String, dynamic> json) {
    return CaregiverScheduledActivityItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      recommendationId: (json['recommendationId'] as num?)?.toInt(),
      catalogActivityId: (json['catalogActivityId'] as num?)?.toInt() ?? 0,
      activityCode: json['activityCode']?.toString() ?? '',
      domain: LonelinessActivityDomainX.fromApi(json['domain']?.toString()),
      titleEn: json['titleEn']?.toString() ?? '',
      titleSi: json['titleSi']?.toString() ?? '',
      caregiverGuidanceEn: json['caregiverGuidanceEn']?.toString() ?? '',
      caregiverGuidanceSi: json['caregiverGuidanceSi']?.toString() ?? '',
      iconKey: json['iconKey']?.toString() ?? 'companion',
      imageAssetPath: json['imageAssetPath']?.toString(),
      inAppRoute: json['inAppRoute']?.toString(),
      scheduledDate: json['scheduledDate']?.toString() ?? '',
      timeSlot: LonelinessTimeSlotX.fromApi(
        json['timeSlot']?.toString() ?? 'MORNING',
      ),
      plannedTimeLabel: json['plannedTimeLabel']?.toString(),
      plannedDurationMinutes:
          (json['plannedDurationMinutes'] as num?)?.toInt() ?? 20,
      originType: json['originType']?.toString() ?? 'CAREGIVER_APPROVED',
      caregiverInstructionNote: json['caregiverInstructionNote']?.toString(),
      elderFriendlyNote: json['elderFriendlyNote']?.toString(),
      elderChoiceStatus:
          json['elderChoiceStatus']?.toString() ?? 'AWAITING_ELDER',
      elderDeclinedNote: json['elderDeclinedNote']?.toString(),
      activityStatus: json['activityStatus']?.toString() ?? 'SCHEDULED',
      startedAt: json['startedAt']?.toString(),
      completedAt: json['completedAt']?.toString(),
      actualDurationMinutes: (json['actualDurationMinutes'] as num?)?.toInt(),
      participationLevel: json['participationLevel']?.toString(),
      skippedReason: ActivitySkipReasonX.fromApi(
        json['skippedReasonCode']?.toString(),
      ),
      skippedReasonDetail: json['skippedReasonDetail']?.toString(),
      caregiverObservations: json['caregiverObservations']?.toString(),
      elderFeedbackOption: ElderActivityFeedbackOptionX.fromApi(
        json['elderFeedbackOption']?.toString(),
      ),
      elderOptionalNote: json['elderOptionalNote']?.toString(),
      caregiverObservedResponse: json['caregiverObservedResponse']?.toString(),
    );
  }
}

class CaregiverDailyCareSummaryItem {
  final int? id;
  final int residentId;
  final String summaryDate;
  final int? morningScore;
  final String morningRiskTier;
  final int? afternoonScore;
  final String afternoonRiskTier;
  final int? nightScore;
  final String nightRiskTier;
  final double? dailyAvgPercent;
  final String dailyRiskTier;
  final String dailyRiskPattern;
  final int? ucla3RawScore;
  final String ucla3Category;
  final int activitiesRecommendedCount;
  final int activitiesAcceptedCount;
  final int activitiesDeclinedCount;
  final int activitiesCompletedCount;
  final int activitiesSkippedCount;
  final String observationalNarrativeEn;
  final String observationalNarrativeSi;
  final String? caregiverNotes;
  final String? suggestedFollowUp;
  final String? nextDayPlanNotes;
  final String? reviewedAt;

  const CaregiverDailyCareSummaryItem({
    this.id,
    required this.residentId,
    required this.summaryDate,
    this.morningScore,
    required this.morningRiskTier,
    this.afternoonScore,
    required this.afternoonRiskTier,
    this.nightScore,
    required this.nightRiskTier,
    this.dailyAvgPercent,
    required this.dailyRiskTier,
    required this.dailyRiskPattern,
    this.ucla3RawScore,
    required this.ucla3Category,
    required this.activitiesRecommendedCount,
    required this.activitiesAcceptedCount,
    required this.activitiesDeclinedCount,
    required this.activitiesCompletedCount,
    required this.activitiesSkippedCount,
    required this.observationalNarrativeEn,
    required this.observationalNarrativeSi,
    this.caregiverNotes,
    this.suggestedFollowUp,
    this.nextDayPlanNotes,
    this.reviewedAt,
  });

  String narrative({required bool isSinhala}) =>
      isSinhala ? observationalNarrativeSi : observationalNarrativeEn;

  Map<String, dynamic> toJson() => {
    'id': id,
    'residentId': residentId,
    'summaryDate': summaryDate,
    'morningScore': morningScore,
    'morningRiskTier': morningRiskTier,
    'afternoonScore': afternoonScore,
    'afternoonRiskTier': afternoonRiskTier,
    'nightScore': nightScore,
    'nightRiskTier': nightRiskTier,
    'dailyAvgPercent': dailyAvgPercent,
    'dailyRiskTier': dailyRiskTier,
    'dailyRiskPattern': dailyRiskPattern,
    'ucla3RawScore': ucla3RawScore,
    'ucla3Category': ucla3Category,
    'activitiesRecommendedCount': activitiesRecommendedCount,
    'activitiesAcceptedCount': activitiesAcceptedCount,
    'activitiesDeclinedCount': activitiesDeclinedCount,
    'activitiesCompletedCount': activitiesCompletedCount,
    'activitiesSkippedCount': activitiesSkippedCount,
    'observationalNarrativeEn': observationalNarrativeEn,
    'observationalNarrativeSi': observationalNarrativeSi,
    'caregiverNotes': caregiverNotes,
    'suggestedFollowUp': suggestedFollowUp,
    'nextDayPlanNotes': nextDayPlanNotes,
    'reviewedAt': reviewedAt,
  };

  factory CaregiverDailyCareSummaryItem.fromJson(Map<String, dynamic> json) {
    return CaregiverDailyCareSummaryItem(
      id: (json['id'] as num?)?.toInt(),
      residentId: (json['residentId'] as num?)?.toInt() ?? 0,
      summaryDate: json['summaryDate']?.toString() ?? '',
      morningScore: (json['morningScore'] as num?)?.toInt(),
      morningRiskTier: json['morningRiskTier']?.toString() ?? 'PENDING',
      afternoonScore: (json['afternoonScore'] as num?)?.toInt(),
      afternoonRiskTier: json['afternoonRiskTier']?.toString() ?? 'PENDING',
      nightScore: (json['nightScore'] as num?)?.toInt(),
      nightRiskTier: json['nightRiskTier']?.toString() ?? 'PENDING',
      dailyAvgPercent: (json['dailyAvgPercent'] as num?)?.toDouble(),
      dailyRiskTier: json['dailyRiskTier']?.toString() ?? 'PENDING',
      dailyRiskPattern: json['dailyRiskPattern']?.toString() ?? '',
      ucla3RawScore: (json['ucla3RawScore'] as num?)?.toInt(),
      ucla3Category: json['ucla3Category']?.toString() ?? 'PENDING',
      activitiesRecommendedCount:
          (json['activitiesRecommendedCount'] as num?)?.toInt() ?? 0,
      activitiesAcceptedCount:
          (json['activitiesAcceptedCount'] as num?)?.toInt() ?? 0,
      activitiesDeclinedCount:
          (json['activitiesDeclinedCount'] as num?)?.toInt() ?? 0,
      activitiesCompletedCount:
          (json['activitiesCompletedCount'] as num?)?.toInt() ?? 0,
      activitiesSkippedCount:
          (json['activitiesSkippedCount'] as num?)?.toInt() ?? 0,
      observationalNarrativeEn:
          json['observationalNarrativeEn']?.toString() ?? '',
      observationalNarrativeSi:
          json['observationalNarrativeSi']?.toString() ?? '',
      caregiverNotes: json['caregiverNotes']?.toString(),
      suggestedFollowUp: json['suggestedFollowUp']?.toString(),
      nextDayPlanNotes: json['nextDayPlanNotes']?.toString(),
      reviewedAt: json['reviewedAt']?.toString(),
    );
  }
}

class CaregiverInterventionHubData {
  final int residentId;
  final String date;
  final String recommendationReadiness; // READY or INSUFFICIENT_ASSESSMENT_DATA
  final String readinessMessageEn;
  final String readinessMessageSi;
  final int? morningScore;
  final int? afternoonScore;
  final int? nightScore;
  final double? dailyAvgPercent;
  final String dailyRiskTier;
  final int? latestUcla3RawScore;
  final String latestUcla3Category;
  final List<CaregiverActivityRecommendationItem> recommendations;
  final List<CaregiverScheduledActivityItem> scheduledActivities;
  final List<CaregiverScheduledActivityItem> nextDayScheduledActivities;
  final List<CaregiverScheduledActivityItem> recentHistory;
  final List<ResidentActivityPreferenceItem> preferences;
  final List<CaregiverActivityCatalogItem> catalogue;
  final CaregiverDailyCareSummaryItem dailySummary;

  const CaregiverInterventionHubData({
    required this.residentId,
    required this.date,
    required this.recommendationReadiness,
    required this.readinessMessageEn,
    required this.readinessMessageSi,
    this.morningScore,
    this.afternoonScore,
    this.nightScore,
    this.dailyAvgPercent,
    required this.dailyRiskTier,
    this.latestUcla3RawScore,
    required this.latestUcla3Category,
    required this.recommendations,
    required this.scheduledActivities,
    required this.nextDayScheduledActivities,
    required this.recentHistory,
    required this.preferences,
    required this.catalogue,
    required this.dailySummary,
  });

  bool get isReady => recommendationReadiness == 'READY';

  String readinessMessage({required bool isSinhala}) =>
      isSinhala ? readinessMessageSi : readinessMessageEn;

  factory CaregiverInterventionHubData.fromJson(Map<String, dynamic> json) {
    List<T> parseList<T>(
      dynamic raw,
      T Function(Map<String, dynamic>) builder,
    ) {
      if (raw is! List) return const [];
      return raw
          .whereType<Map>()
          .map((m) => builder(Map<String, dynamic>.from(m)))
          .toList();
    }

    final resId = (json['residentId'] as num?)?.toInt() ?? 0;
    final dateStr = json['date']?.toString() ?? '';

    return CaregiverInterventionHubData(
      residentId: resId,
      date: dateStr,
      recommendationReadiness:
          json['recommendationReadiness']?.toString() ?? 'READY',
      readinessMessageEn: json['readinessMessageEn']?.toString() ?? '',
      readinessMessageSi: json['readinessMessageSi']?.toString() ?? '',
      morningScore: (json['morningScore'] as num?)?.toInt(),
      afternoonScore: (json['afternoonScore'] as num?)?.toInt(),
      nightScore: (json['nightScore'] as num?)?.toInt(),
      dailyAvgPercent: (json['dailyAvgPercent'] as num?)?.toDouble(),
      dailyRiskTier: json['dailyRiskTier']?.toString() ?? 'PENDING',
      latestUcla3RawScore: (json['latestUcla3RawScore'] as num?)?.toInt(),
      latestUcla3Category: json['latestUcla3Category']?.toString() ?? 'PENDING',
      recommendations: parseList(
        json['recommendations'],
        CaregiverActivityRecommendationItem.fromJson,
      ),
      scheduledActivities: parseList(
        json['scheduledActivities'],
        CaregiverScheduledActivityItem.fromJson,
      ),
      nextDayScheduledActivities: parseList(
        json['nextDayScheduledActivities'],
        CaregiverScheduledActivityItem.fromJson,
      ),
      recentHistory: parseList(
        json['recentHistory'],
        CaregiverScheduledActivityItem.fromJson,
      ),
      preferences: parseList(
        json['preferences'],
        ResidentActivityPreferenceItem.fromJson,
      ),
      catalogue: parseList(
        json['catalogue'],
        CaregiverActivityCatalogItem.fromJson,
      ),
      dailySummary: json['dailySummary'] is Map
          ? CaregiverDailyCareSummaryItem.fromJson(
              Map<String, dynamic>.from(json['dailySummary'] as Map),
            )
          : CaregiverDailyCareSummaryItem(
              residentId: resId,
              summaryDate: dateStr,
              morningRiskTier: 'PENDING',
              afternoonRiskTier: 'PENDING',
              nightRiskTier: 'PENDING',
              dailyRiskTier: 'PENDING',
              dailyRiskPattern: '',
              ucla3Category: 'PENDING',
              activitiesRecommendedCount: 0,
              activitiesAcceptedCount: 0,
              activitiesDeclinedCount: 0,
              activitiesCompletedCount: 0,
              activitiesSkippedCount: 0,
              observationalNarrativeEn: '',
              observationalNarrativeSi: '',
            ),
    );
  }
}
