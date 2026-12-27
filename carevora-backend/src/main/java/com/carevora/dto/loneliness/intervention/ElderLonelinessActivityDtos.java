package com.carevora.dto.loneliness.intervention;

import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Data;
import lombok.NoArgsConstructor;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;

/**
 * Strictly sanitized Elder-facing DTOs for the Personalized Loneliness Activities
 * experience.
 *
 * SECURITY INVARIANT: These DTOs physically omit clinical risk tiers, raw/normalized
 * loneliness scores, Formal UCLA-3 scores/categories, caregiver rationales, and
 * staff-only clinical observations so sensitive clinical labels never reach the Elder.
 */
public final class ElderLonelinessActivityDtos {

    private ElderLonelinessActivityDtos() {}

    @Data
    @Builder
    @NoArgsConstructor
    @AllArgsConstructor
    public static class ElderCatalogItemDto {
        private Long id;
        private String code;
        private String domain;
        private String titleEn;
        private String titleSi;
        private String descriptionEn;
        private String descriptionSi;
        private Integer defaultDurationMinutes;
        private String iconKey;
        private String imageAssetPath;
        private String inAppRoute;
        private String preferenceLevel; // ENJOYS, OPEN_TO_TRY, PREFERS_NOT, or null
    }

    @Data
    @Builder
    @NoArgsConstructor
    @AllArgsConstructor
    public static class ElderScheduledActivityDto {
        private Long id;
        private Long catalogActivityId;
        private String activityCode;
        private String domain;
        private String titleEn;
        private String titleSi;
        private String descriptionEn;
        private String descriptionSi;
        private String invitationEn;
        private String invitationSi;
        private String friendlyNote;
        private LocalDate scheduledDate;
        private String timeSlot;
        private String plannedTimeLabel;
        private Integer plannedDurationMinutes;
        private String elderChoiceStatus; // AWAITING_ELDER, ACCEPTED, DECLINED
        private String activityStatus; // SCHEDULED, IN_PROGRESS, COMPLETED, SKIPPED, DECLINED
        private String iconKey;
        private String imageAssetPath;
        private String inAppRoute;
        private LocalDateTime startedAt;
        private LocalDateTime completedAt;
        private Integer actualDurationMinutes;
        private String elderFeedbackOption;
        private String elderOptionalNote;
    }

    @Data
    @Builder
    @NoArgsConstructor
    @AllArgsConstructor
    public static class ElderActivitiesFeedDto {
        private Long residentId;
        private LocalDate date;
        private String encouragementEn;
        private String encouragementSi;
        private List<ElderScheduledActivityDto> todayActivities;
        private List<ElderScheduledActivityDto> completedHistory;
        private List<ElderCatalogItemDto> catalogue;
    }

    @Data
    @Builder
    @NoArgsConstructor
    @AllArgsConstructor
    public static class ElderChooseActivityRequest {
        private Long catalogActivityId;
        private LocalDate scheduledDate;
        private String timeSlot;
    }

    @Data
    @Builder
    @NoArgsConstructor
    @AllArgsConstructor
    public static class ElderActivityDecisionRequest {
        /** ACCEPT or DECLINE */
        private String decision;
        private String optionalNote;
    }

    @Data
    @Builder
    @NoArgsConstructor
    @AllArgsConstructor
    public static class ElderActivityProgressRequest {
        /** START or COMPLETE */
        private String action;
        private Integer actualDurationMinutes;
    }

    @Data
    @Builder
    @NoArgsConstructor
    @AllArgsConstructor
    public static class ElderActivityFeedbackRequest {
        /** ENJOYED_ACTIVITY, FEEL_MORE_CONNECTED, FEEL_A_LITTLE_BETTER, NO_NOTICEABLE_CHANGE, DID_NOT_ENJOY */
        private String feedbackOption;
        private String optionalNote;
    }

    @Data
    @Builder
    @NoArgsConstructor
    @AllArgsConstructor
    public static class ElderPreferenceUpdateRequest {
        private Long catalogActivityId;
        /** ENJOYS, OPEN_TO_TRY, PREFERS_NOT */
        private String preferenceLevel;
        private String preferredTimeSlot;
    }
}
