package com.carevora.dto.loneliness.intervention;

import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Data;
import lombok.NoArgsConstructor;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;

/**
 * Caregiver & Clinical Staff DTOs for the Activity Management Hub and End-of-Day
 * Daily Care Summary. Restricted strictly to CAREGIVER, DOCTOR, and ADMIN roles.
 */
public final class CaregiverLonelinessInterventionDtos {

    private CaregiverLonelinessInterventionDtos() {}

    @Data
    @Builder
    @NoArgsConstructor
    @AllArgsConstructor
    public static class CaregiverCatalogItemDto {
        private Long id;
        private String code;
        private String domain;
        private String titleEn;
        private String titleSi;
        private String elderDescriptionEn;
        private String elderDescriptionSi;
        private String caregiverGuidanceEn;
        private String caregiverGuidanceSi;
        private Integer defaultDurationMinutes;
        private String suitableRiskTiers;
        private Boolean requiresCompanionOrStaff;
        private String iconKey;
        private String imageAssetPath;
        private String inAppRoute;
    }

    @Data
    @Builder
    @NoArgsConstructor
    @AllArgsConstructor
    public static class ResidentPreferenceDto {
        private Long id;
        private Long catalogActivityId;
        private String activityCode;
        private String domain;
        private String titleEn;
        private String titleSi;
        private String preferenceLevel;
        private String preferredTimeSlot;
        private String source;
        private String notes;
        private LocalDateTime updatedAt;
    }

    @Data
    @Builder
    @NoArgsConstructor
    @AllArgsConstructor
    public static class CaregiverRecommendationDto {
        private Long id;
        private Long catalogActivityId;
        private String activityCode;
        private String domain;
        private String titleEn;
        private String titleSi;
        private String caregiverGuidanceEn;
        private String caregiverGuidanceSi;
        private Integer defaultDurationMinutes;
        private Boolean requiresCompanionOrStaff;
        private String iconKey;
        private String imageAssetPath;
        private String inAppRoute;
        private LocalDate recommendationDate;
        private String sourceTimeSlot;
        private Long sourceDailyCheckInId;
        private Integer sourceDailyScore;
        private String sourceDailyRiskTier;
        private Long contextualUcla3Id;
        private String contextualUcla3Category;
        private String priority;
        private String caregiverRationaleEn;
        private String caregiverRationaleSi;
        private String elderInvitationEn;
        private String elderInvitationSi;
        private String status;
        private String ruleTraceCode;
        private String preferenceAlignment;
    }

    @Data
    @Builder
    @NoArgsConstructor
    @AllArgsConstructor
    public static class CaregiverScheduledActivityDto {
        private Long id;
        private Long recommendationId;
        private Long catalogActivityId;
        private String activityCode;
        private String domain;
        private String titleEn;
        private String titleSi;
        private String caregiverGuidanceEn;
        private String caregiverGuidanceSi;
        private String iconKey;
        private String imageAssetPath;
        private String inAppRoute;
        private LocalDate scheduledDate;
        private String timeSlot;
        private String plannedTimeLabel;
        private Integer plannedDurationMinutes;
        private String originType;
        private String caregiverInstructionNote;
        private String elderFriendlyNote;
        private String elderChoiceStatus;
        private String elderDeclinedNote;
        private LocalDateTime elderRespondedAt;
        private String activityStatus;
        private LocalDateTime startedAt;
        private LocalDateTime completedAt;
        private Integer actualDurationMinutes;
        private String participationLevel;
        private String skippedReasonCode;
        private String skippedReasonDetail;
        private String caregiverObservations;
        private String elderFeedbackOption;
        private String elderOptionalNote;
        private String caregiverObservedResponse;
    }

    @Data
    @Builder
    @NoArgsConstructor
    @AllArgsConstructor
    public static class CaregiverDailyCareSummaryDto {
        private Long id;
        private Long residentId;
        private LocalDate summaryDate;
        private Integer morningScore;
        private String morningRiskTier;
        private Integer afternoonScore;
        private String afternoonRiskTier;
        private Integer nightScore;
        private String nightRiskTier;
        private Double dailyAvgPercent;
        private String dailyRiskTier;
        private String dailyRiskPattern;
        private Integer ucla3RawScore;
        private String ucla3Category;
        private Integer activitiesRecommendedCount;
        private Integer activitiesAcceptedCount;
        private Integer activitiesDeclinedCount;
        private Integer activitiesCompletedCount;
        private Integer activitiesSkippedCount;
        private String observationalNarrativeEn;
        private String observationalNarrativeSi;
        private String caregiverNotes;
        private String suggestedFollowUp;
        private String nextDayPlanNotes;
        private LocalDateTime reviewedAt;
    }

    @Data
    @Builder
    @NoArgsConstructor
    @AllArgsConstructor
    public static class CaregiverInterventionHubDto {
        private Long residentId;
        private LocalDate date;
        /** READY or INSUFFICIENT_ASSESSMENT_DATA */
        private String recommendationReadiness;
        private String readinessMessageEn;
        private String readinessMessageSi;
        private Integer morningScore;
        private Integer afternoonScore;
        private Integer nightScore;
        private Double dailyAvgPercent;
        private String dailyRiskTier;
        private Integer latestUcla3RawScore;
        private String latestUcla3Category;
        private List<CaregiverRecommendationDto> recommendations;
        private List<CaregiverScheduledActivityDto> scheduledActivities;
        private List<CaregiverScheduledActivityDto> nextDayScheduledActivities;
        private List<CaregiverScheduledActivityDto> recentHistory;
        private List<ResidentPreferenceDto> preferences;
        private List<CaregiverCatalogItemDto> catalogue;
        private CaregiverDailyCareSummaryDto dailySummary;
    }

    @Data
    @Builder
    @NoArgsConstructor
    @AllArgsConstructor
    public static class CaregiverPreferenceUpsertRequest {
        private Long catalogActivityId;
        /** ENJOYS, OPEN_TO_TRY, PREFERS_NOT, NEEDS_ASSISTANCE */
        private String preferenceLevel;
        private String preferredTimeSlot;
        private String notes;
    }

    @Data
    @Builder
    @NoArgsConstructor
    @AllArgsConstructor
    public static class CaregiverScheduleActivityRequest {
        private Long recommendationId;
        private Long catalogActivityId;
        private LocalDate scheduledDate;
        private String timeSlot;
        private String plannedTimeLabel;
        private Integer plannedDurationMinutes;
        private String caregiverInstructionNote;
        private String elderFriendlyNote;
    }

    @Data
    @Builder
    @NoArgsConstructor
    @AllArgsConstructor
    public static class CaregiverRecordOutcomeRequest {
        /** IN_PROGRESS, COMPLETED, SKIPPED */
        private String activityStatus;
        private LocalDateTime completedAt;
        private Integer actualDurationMinutes;
        /** FULL, MODERATE, BRIEF, ASSISTED, NOT_PARTICIPATED */
        private String participationLevel;
        /** RESIDENT_RESTING, DECLINED_PREFERENCE, MEDICAL_APPOINTMENT, FAMILY_VISIT, STAFF_RESCHEDULED, OTHER */
        private String skippedReasonCode;
        private String skippedReasonDetail;
        private String caregiverObservations;
        private String elderFeedbackOption;
        private String caregiverObservedResponse;
    }

    @Data
    @Builder
    @NoArgsConstructor
    @AllArgsConstructor
    public static class CaregiverSaveDailySummaryRequest {
        private LocalDate summaryDate;
        private String caregiverNotes;
        private String suggestedFollowUp;
        private String nextDayPlanNotes;
        private List<Long> nextDayCatalogActivityIds;
        private String nextDayDefaultSlot;
    }
}
