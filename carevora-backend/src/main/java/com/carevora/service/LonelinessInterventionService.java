package com.carevora.service;

import com.carevora.config.LonelinessActivityCatalogInitializer;
import com.carevora.dto.ApiResponse;
import com.carevora.dto.loneliness.intervention.CaregiverLonelinessInterventionDtos.*;
import com.carevora.dto.loneliness.intervention.ElderLonelinessActivityDtos.*;
import com.carevora.entity.*;
import com.carevora.enums.AlertPriority;
import com.carevora.enums.AlertType;
import com.carevora.exception.BadRequestException;
import com.carevora.exception.ResourceNotFoundException;
import com.carevora.repository.*;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Duration;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.*;
import java.util.stream.Collectors;

/**
 * Core service for the Dual-Role Personalized Loneliness Intervention &
 * Activity Management System.
 *
 * STRICT INVARIANTS:
 *  1. Read-only coupling to DailyLonelinessCheckIn and FormalUclaLonelinessAssessment:
 *     never modifies assessment records or reduces loneliness scores after activities.
 *  2. Strictly separate Elder vs Caregiver DTO projections:
 *     Elder DTOs never expose clinical risk labels, UCLA-3 scores, or caregiver notes.
 *  3. Activity feedback is stored separately and reported with non-causal observational wording.
 *  4. Zero coupling to the RALPA 149-feature ML pipeline or Q1-Q10 Emotional Wellness tables.
 */
@Service
@RequiredArgsConstructor
public class LonelinessInterventionService {

    public static final Set<String> VALID_FEEDBACK_OPTIONS = Set.of(
            "ENJOYED_ACTIVITY",
            "FEEL_MORE_CONNECTED",
            "FEEL_A_LITTLE_BETTER",
            "NO_NOTICEABLE_CHANGE",
            "DID_NOT_ENJOY"
    );

    public static final Set<String> VALID_PREFERENCE_LEVELS = Set.of(
            "ENJOYS",
            "OPEN_TO_TRY",
            "PREFERS_NOT",
            "NEEDS_ASSISTANCE"
    );

    public static final Set<String> VALID_SKIP_REASONS = Set.of(
            "RESIDENT_RESTING",
            "DECLINED_PREFERENCE",
            "MEDICAL_APPOINTMENT",
            "FAMILY_VISIT",
            "STAFF_RESCHEDULED",
            "OTHER"
    );

    private final ResidentRepository residentRepository;
    private final DailyLonelinessCheckInRepository dailyCheckInRepository;
    private final FormalUclaLonelinessAssessmentRepository ucla3Repository;
    private final LonelinessActivityCatalogRepository catalogRepository;
    private final ResidentLonelinessActivityPreferenceRepository preferenceRepository;
    private final LonelinessActivityRecommendationRepository recommendationRepository;
    private final LonelinessScheduledActivityRepository scheduledRepository;
    private final LonelinessActivityParticipationRepository participationRepository;
    private final LonelinessActivityFeedbackRepository feedbackRepository;
    private final LonelinessDailyCareSummaryRepository summaryRepository;
    private final AlertRepository alertRepository;

    @Transactional
    public List<LonelinessActivityCatalogItem> ensureCatalogueLoaded() {
        List<LonelinessActivityCatalogItem> active =
                catalogRepository.findByActiveTrueOrderByDomainAscIdAsc();
        if (!active.isEmpty()) {
            return active;
        }
        for (LonelinessActivityCatalogItem seed : LonelinessActivityCatalogInitializer.defaultItems()) {
            if (catalogRepository.findByCode(seed.getCode()).isEmpty()) {
                catalogRepository.save(seed);
            }
        }
        return catalogRepository.findByActiveTrueOrderByDomainAscIdAsc();
    }

    // =========================================================================
    // ELDER EXPERIENCE (Sanitized Non-Clinical Projections)
    // =========================================================================

    @Transactional
    public ApiResponse<ElderActivitiesFeedDto> getElderActivitiesFeed(Long residentId, LocalDate date) {
        requireResident(residentId);
        LocalDate targetDate = date != null ? date : LocalDate.now();
        List<LonelinessActivityCatalogItem> catalogue = ensureCatalogueLoaded();

        Map<Long, String> prefByCatalogId = preferenceRepository
                .findByResidentIdOrderByUpdatedAtDesc(residentId)
                .stream()
                .collect(Collectors.toMap(
                        p -> p.getCatalogActivity().getId(),
                        ResidentLonelinessActivityPreference::getPreferenceLevel,
                        (a, b) -> a
                ));

        List<LonelinessScheduledActivity> todayItems =
                scheduledRepository.findByResidentIdAndScheduledDateOrderByCreatedAtAsc(residentId, targetDate);

        List<LonelinessScheduledActivity> allItems =
                scheduledRepository.findByResidentIdOrderByScheduledDateDescCreatedAtDesc(residentId);

        List<ElderScheduledActivityDto> todayDtos = todayItems.stream()
                .filter(s -> !"SKIPPED".equals(s.getActivityStatus()))
                .filter(s -> !"ELDER_CHOSEN".equals(s.getOriginType()))
                .map(this::toElderScheduledDto)
                .toList();

        List<ElderScheduledActivityDto> completedHistory = allItems.stream()
                .filter(s -> "COMPLETED".equals(s.getActivityStatus()))
                .filter(s -> !"ELDER_CHOSEN".equals(s.getOriginType()))
                .limit(12)
                .map(this::toElderScheduledDto)
                .toList();

        List<ElderCatalogItemDto> catalogDtos = catalogue.stream()
                .map(c -> toElderCatalogDto(c, prefByCatalogId.get(c.getId())))
                .toList();

        ElderActivitiesFeedDto feed = ElderActivitiesFeedDto.builder()
                .residentId(residentId)
                .date(targetDate)
                .encouragementEn("Choose any activity that feels comfortable and enjoyable for you today. Every choice is yours.")
                .encouragementSi("අද ඔබට සතුටක් සහ පහසුවක් දැනෙන ඕනෑම ක්‍රියාකාරකමක් නිදහසේ තෝරාගන්න. තීරණය සම්පූර්ණයෙන්ම ඔබගේය.")
                .todayActivities(todayDtos)
                .completedHistory(completedHistory)
                .catalogue(catalogDtos)
                .build();

        return ApiResponse.ok(feed);
    }

    @Transactional
    public ApiResponse<ElderScheduledActivityDto> elderChooseActivity(
            Long residentId,
            User actor,
            ElderChooseActivityRequest request
    ) {
        Resident resident = requireResident(residentId);
        ensureCatalogueLoaded();
        if (request.getCatalogActivityId() == null) {
            throw new BadRequestException("catalogActivityId is required.");
        }
        LonelinessActivityCatalogItem cat = catalogRepository.findById(request.getCatalogActivityId())
                .orElseThrow(() -> new ResourceNotFoundException("Activity not found in catalogue."));

        LocalDate date = request.getScheduledDate() != null ? request.getScheduledDate() : LocalDate.now();
        String slot = normalizeSlotOrDefault(request.getTimeSlot(), currentSlotName());

        LonelinessScheduledActivity scheduled = LonelinessScheduledActivity.builder()
                .resident(resident)
                .catalogActivity(cat)
                .scheduledDate(date)
                .timeSlot(slot)
                .plannedDurationMinutes(cat.getDefaultDurationMinutes())
                .originType("ELDER_CHOSEN")
                .createdByUserId(actor != null ? actor.getId() : null)
                .elderFriendlyNote("Chosen by you for your day.")
                .elderChoiceStatus("ACCEPTED")
                .elderRespondedAt(LocalDateTime.now())
                .activityStatus("SCHEDULED")
                .build();

        LonelinessScheduledActivity saved = scheduledRepository.save(scheduled);
        return ApiResponse.ok(toElderScheduledDto(saved), "Activity added to your day.");
    }

    @Transactional
    public ApiResponse<ElderScheduledActivityDto> elderRespondToActivity(
            Long residentId,
            Long scheduledId,
            ElderActivityDecisionRequest request
    ) {
        LonelinessScheduledActivity item = requireScheduledForResident(residentId, scheduledId);
        String decision = request.getDecision() == null ? "" : request.getDecision().trim().toUpperCase(Locale.ROOT);
        if ("ACCEPT".equals(decision) || "ACCEPTED".equals(decision)) {
            item.setElderChoiceStatus("ACCEPTED");
            if ("DECLINED".equals(item.getActivityStatus())) {
                item.setActivityStatus("SCHEDULED");
            }
            item.setElderRespondedAt(LocalDateTime.now());
        } else if ("DECLINE".equals(decision) || "DECLINED".equals(decision)) {
            item.setElderChoiceStatus("DECLINED");
            item.setActivityStatus("DECLINED");
            item.setElderDeclinedNote(trimOrNull(request.getOptionalNote()));
            item.setElderRespondedAt(LocalDateTime.now());
        } else {
            throw new BadRequestException("decision must be ACCEPT or DECLINE.");
        }

        LonelinessScheduledActivity saved = scheduledRepository.save(item);
        return ApiResponse.ok(
                toElderScheduledDto(saved),
                "ACCEPTED".equals(saved.getElderChoiceStatus())
                        ? "Wonderful! This activity is ready whenever you feel comfortable."
                        : "No problem at all — your choice has been respected."
        );
    }

    @Transactional
    public ApiResponse<ElderScheduledActivityDto> elderUpdateProgress(
            Long residentId,
            Long scheduledId,
            User actor,
            ElderActivityProgressRequest request
    ) {
        LonelinessScheduledActivity item = requireScheduledForResident(residentId, scheduledId);
        String action = request.getAction() == null ? "" : request.getAction().trim().toUpperCase(Locale.ROOT);

        LonelinessActivityParticipation part = participationRepository
                .findByScheduledActivityId(item.getId())
                .orElseGet(() -> LonelinessActivityParticipation.builder()
                        .scheduledActivity(item)
                        .resident(item.getResident())
                        .build());

        LocalDateTime now = LocalDateTime.now();
        if ("START".equals(action)) {
            item.setElderChoiceStatus("ACCEPTED");
            item.setActivityStatus("IN_PROGRESS");
            if (part.getStartedAt() == null) {
                part.setStartedAt(now);
            }
        } else if ("COMPLETE".equals(action) || "COMPLETED".equals(action)) {
            item.setElderChoiceStatus("ACCEPTED");
            item.setActivityStatus("COMPLETED");
            if (part.getStartedAt() == null) {
                part.setStartedAt(now.minusMinutes(item.getPlannedDurationMinutes()));
            }
            part.setCompletedAt(now);
            int computedMins = request.getActualDurationMinutes() != null && request.getActualDurationMinutes() > 0
                    ? request.getActualDurationMinutes()
                    : Math.max(1, (int) Duration.between(part.getStartedAt(), now).toMinutes());
            part.setActualDurationMinutes(computedMins);
            if (part.getParticipationLevel() == null) {
                part.setParticipationLevel("FULL");
            }
        } else {
            throw new BadRequestException("action must be START or COMPLETE.");
        }

        part.setRecordedByUserId(actor != null ? actor.getId() : null);
        part.setRecordedByRole("ELDER");
        participationRepository.save(part);
        LonelinessScheduledActivity saved = scheduledRepository.save(item);

        return ApiResponse.ok(toElderScheduledDto(saved), "Activity status updated.");
    }

    @Transactional
    public ApiResponse<ElderScheduledActivityDto> elderSubmitFeedback(
            Long residentId,
            Long scheduledId,
            User actor,
            ElderActivityFeedbackRequest request
    ) {
        LonelinessScheduledActivity item = requireScheduledForResident(residentId, scheduledId);
        String option = validateFeedbackOption(request.getFeedbackOption());

        LonelinessActivityFeedback fb = LonelinessActivityFeedback.builder()
                .scheduledActivity(item)
                .resident(item.getResident())
                .elderFeedbackOption(option)
                .elderOptionalNote(trimOrNull(request.getOptionalNote()))
                .submittedByUserId(actor != null ? actor.getId() : null)
                .submittedByRole("ELDER")
                .build();
        feedbackRepository.save(fb);

        return ApiResponse.ok(
                toElderScheduledDto(item),
                "Thank you for sharing how this activity felt for you!"
        );
    }

    @Transactional
    public ApiResponse<ElderCatalogItemDto> elderUpsertPreference(
            Long residentId,
            User actor,
            ElderPreferenceUpdateRequest request
    ) {
        Resident resident = requireResident(residentId);
        if (request.getCatalogActivityId() == null) {
            throw new BadRequestException("catalogActivityId is required.");
        }
        LonelinessActivityCatalogItem cat = catalogRepository.findById(request.getCatalogActivityId())
                .orElseThrow(() -> new ResourceNotFoundException("Catalogue activity not found."));
        String level = validatePreferenceLevel(request.getPreferenceLevel());
        String slot = normalizePreferenceSlot(request.getPreferredTimeSlot());

        ResidentLonelinessActivityPreference pref = preferenceRepository
                .findByResidentIdAndCatalogActivityId(residentId, cat.getId())
                .orElseGet(() -> ResidentLonelinessActivityPreference.builder()
                        .resident(resident)
                        .catalogActivity(cat)
                        .build());

        pref.setPreferenceLevel(level);
        pref.setPreferredTimeSlot(slot);
        pref.setSource("ELDER_STATED");
        pref.setUpdatedByUserId(actor != null ? actor.getId() : null);
        ResidentLonelinessActivityPreference saved = preferenceRepository.save(pref);

        return ApiResponse.ok(toElderCatalogDto(cat, saved.getPreferenceLevel()), "Preference saved.");
    }

    // =========================================================================
    // CAREGIVER / CLINICAL STAFF EXPERIENCE
    // =========================================================================

    @Transactional
    public ApiResponse<CaregiverInterventionHubDto> getCaregiverHub(
            Long residentId,
            LocalDate date,
            boolean autoGenerate
    ) {
        Resident resident = requireResident(residentId);
        LocalDate targetDate = date != null ? date : LocalDate.now();
        List<LonelinessActivityCatalogItem> catalogue = ensureCatalogueLoaded();

        ReadOnlyAssessmentContext ctx = loadReadOnlyAssessmentContext(residentId, targetDate);

        if (autoGenerate && ctx.hasAnyValidAssessmentData()) {
            generateRecommendationsInternal(resident, targetDate, ctx, catalogue);
        }

        List<LonelinessActivityRecommendation> recs = recommendationRepository
                .findByResidentIdAndRecommendationDateOrderByCreatedAtDesc(residentId, targetDate);

        List<LonelinessScheduledActivity> todayScheduled = scheduledRepository
                .findByResidentIdAndScheduledDateOrderByCreatedAtAsc(residentId, targetDate);

        List<LonelinessScheduledActivity> nextDayScheduled = scheduledRepository
                .findByResidentIdAndScheduledDateOrderByCreatedAtAsc(residentId, targetDate.plusDays(1));

        List<LonelinessScheduledActivity> recentHistory = scheduledRepository
                .findByResidentIdOrderByScheduledDateDescCreatedAtDesc(residentId)
                .stream()
                .filter(s -> !targetDate.equals(s.getScheduledDate()))
                .limit(12)
                .toList();

        List<ResidentLonelinessActivityPreference> prefs =
                preferenceRepository.findByResidentIdOrderByUpdatedAtDesc(residentId);

        Map<Long, String> prefByCat = prefs.stream().collect(Collectors.toMap(
                p -> p.getCatalogActivity().getId(),
                ResidentLonelinessActivityPreference::getPreferenceLevel,
                (a, b) -> a
        ));

        CaregiverDailyCareSummaryDto summaryDto = buildOrLoadDailySummaryDto(
                resident, targetDate, ctx, recs, todayScheduled);

        boolean ready = ctx.hasAnyValidAssessmentData();
        String msgEn = ready
                ? "Recommendations generated read-only from recorded loneliness check-ins, contextual UCLA-3, and explicit resident preferences."
                : "Insufficient assessment data for automatic recommendations on this date. No check-in or Formal UCLA-3 is recorded yet — assign preferred activities manually or wait for check-in completion.";
        String msgSi = ready
                ? "සටහන් වූ දෛනික තනිකම පරීක්ෂා, UCLA-3 සන්දර්භය සහ වැඩිහිටියාගේ කැමැත්ත මත පදනම්ව නිර්දේශ සකස් කර ඇත."
                : "ස්වයංක්‍රීය නිර්දේශ සඳහා ප්‍රමාණවත් ඇගයීම් දත්ත තවම නොමැත. පරීක්ෂාවක් සම්පූර්ණ වන තෙක් රැඳී සිටින්න හෝ වැඩිහිටියා කැමති ක්‍රියාකාරකමක් අතින් එක් කරන්න.";

        CaregiverInterventionHubDto hub = CaregiverInterventionHubDto.builder()
                .residentId(residentId)
                .date(targetDate)
                .recommendationReadiness(ready ? "READY" : "INSUFFICIENT_ASSESSMENT_DATA")
                .readinessMessageEn(msgEn)
                .readinessMessageSi(msgSi)
                .morningScore(ctx.morningScore())
                .afternoonScore(ctx.afternoonScore())
                .nightScore(ctx.nightScore())
                .dailyAvgPercent(ctx.dailyAvgPercent)
                .dailyRiskTier(ctx.dailyRiskTier)
                .latestUcla3RawScore(ctx.ucla3RawScore())
                .latestUcla3Category(ctx.ucla3Category())
                .recommendations(recs.stream()
                        .map(r -> toCaregiverRecDto(r, prefByCat.get(r.getCatalogActivity().getId())))
                        .toList())
                .scheduledActivities(todayScheduled.stream().map(this::toCaregiverScheduledDto).toList())
                .nextDayScheduledActivities(nextDayScheduled.stream().map(this::toCaregiverScheduledDto).toList())
                .recentHistory(recentHistory.stream().map(this::toCaregiverScheduledDto).toList())
                .preferences(prefs.stream().map(this::toPreferenceDto).toList())
                .catalogue(catalogue.stream().map(this::toCaregiverCatalogDto).toList())
                .dailySummary(summaryDto)
                .build();

        return ApiResponse.ok(hub);
    }

    @Transactional
    public ApiResponse<CaregiverInterventionHubDto> generateRecommendations(Long residentId, LocalDate date) {
        return getCaregiverHub(residentId, date != null ? date : LocalDate.now(), true);
    }

    @Transactional
    public ApiResponse<ResidentPreferenceDto> caregiverUpsertPreference(
            Long residentId,
            User actor,
            CaregiverPreferenceUpsertRequest request
    ) {
        Resident resident = requireResident(residentId);
        ensureCatalogueLoaded();
        if (request.getCatalogActivityId() == null) {
            throw new BadRequestException("catalogActivityId is required.");
        }
        LonelinessActivityCatalogItem cat = catalogRepository.findById(request.getCatalogActivityId())
                .orElseThrow(() -> new ResourceNotFoundException("Catalogue activity not found."));
        String level = validatePreferenceLevel(request.getPreferenceLevel());
        String slot = normalizePreferenceSlot(request.getPreferredTimeSlot());

        ResidentLonelinessActivityPreference pref = preferenceRepository
                .findByResidentIdAndCatalogActivityId(residentId, cat.getId())
                .orElseGet(() -> ResidentLonelinessActivityPreference.builder()
                        .resident(resident)
                        .catalogActivity(cat)
                        .build());

        pref.setPreferenceLevel(level);
        pref.setPreferredTimeSlot(slot);
        pref.setSource("CAREGIVER_RECORDED");
        pref.setNotes(trimOrNull(request.getNotes()));
        pref.setUpdatedByUserId(actor != null ? actor.getId() : null);
        ResidentLonelinessActivityPreference saved = preferenceRepository.save(pref);

        return ApiResponse.ok(toPreferenceDto(saved), "Resident activity preference recorded.");
    }

    @Transactional
    public ApiResponse<CaregiverScheduledActivityDto> caregiverScheduleActivity(
            Long residentId,
            User actor,
            CaregiverScheduleActivityRequest request
    ) {
        Resident resident = requireResident(residentId);
        ensureCatalogueLoaded();

        LonelinessActivityRecommendation linkedRec = null;
        LonelinessActivityCatalogItem cat;

        if (request.getRecommendationId() != null) {
            linkedRec = recommendationRepository.findById(request.getRecommendationId())
                    .orElseThrow(() -> new ResourceNotFoundException("Recommendation not found."));
            if (!linkedRec.getResident().getId().equals(residentId)) {
                throw new BadRequestException("Recommendation does not belong to residentId=" + residentId);
            }
            linkedRec.setStatus("APPROVED");
            recommendationRepository.save(linkedRec);
            cat = linkedRec.getCatalogActivity();
        } else if (request.getCatalogActivityId() != null) {
            cat = catalogRepository.findById(request.getCatalogActivityId())
                    .orElseThrow(() -> new ResourceNotFoundException("Catalogue activity not found."));
        } else {
            throw new BadRequestException("Either recommendationId or catalogActivityId is required.");
        }

        LocalDate targetDate = request.getScheduledDate() != null ? request.getScheduledDate() : LocalDate.now();
        String slot = normalizeSlotOrDefault(
                request.getTimeSlot(),
                linkedRec != null && List.of("MORNING", "AFTERNOON", "NIGHT").contains(linkedRec.getSourceTimeSlot())
                        ? linkedRec.getSourceTimeSlot()
                        : currentSlotName()
        );
        int duration = request.getPlannedDurationMinutes() != null && request.getPlannedDurationMinutes() > 0
                ? request.getPlannedDurationMinutes()
                : cat.getDefaultDurationMinutes();

        String origin = targetDate.isAfter(LocalDate.now())
                ? "NEXT_DAY_PLAN"
                : (linkedRec != null ? "CAREGIVER_APPROVED" : "CAREGIVER_ASSIGNED");

        LonelinessScheduledActivity scheduled = LonelinessScheduledActivity.builder()
                .resident(resident)
                .recommendation(linkedRec)
                .catalogActivity(cat)
                .scheduledDate(targetDate)
                .timeSlot(slot)
                .plannedTimeLabel(trimOrNull(request.getPlannedTimeLabel()))
                .plannedDurationMinutes(duration)
                .originType(origin)
                .createdByUserId(actor != null ? actor.getId() : null)
                .caregiverInstructionNote(trimOrNull(request.getCaregiverInstructionNote()))
                .elderFriendlyNote(trimOrNull(request.getElderFriendlyNote()))
                .elderChoiceStatus("AWAITING_ELDER")
                .activityStatus("SCHEDULED")
                .build();

        LonelinessScheduledActivity saved = scheduledRepository.save(scheduled);
        return ApiResponse.ok(toCaregiverScheduledDto(saved), "Activity approved and scheduled for resident.");
    }

    @Transactional
    public ApiResponse<CaregiverScheduledActivityDto> caregiverRecordOutcome(
            Long residentId,
            Long scheduledId,
            User actor,
            CaregiverRecordOutcomeRequest request
    ) {
        LonelinessScheduledActivity item = requireScheduledForResident(residentId, scheduledId);
        String status = request.getActivityStatus() == null
                ? "COMPLETED"
                : request.getActivityStatus().trim().toUpperCase(Locale.ROOT);
        if (!List.of("IN_PROGRESS", "COMPLETED", "SKIPPED").contains(status)) {
            throw new BadRequestException("activityStatus must be IN_PROGRESS, COMPLETED, or SKIPPED.");
        }

        LonelinessActivityParticipation part = participationRepository
                .findByScheduledActivityId(item.getId())
                .orElseGet(() -> LonelinessActivityParticipation.builder()
                        .scheduledActivity(item)
                        .resident(item.getResident())
                        .build());

        LocalDateTime now = LocalDateTime.now();
        item.setActivityStatus(status);

        if ("IN_PROGRESS".equals(status)) {
            if (part.getStartedAt() == null) {
                part.setStartedAt(now);
            }
        } else if ("COMPLETED".equals(status)) {
            LocalDateTime doneTime = request.getCompletedAt() != null ? request.getCompletedAt() : now;
            int mins = request.getActualDurationMinutes() != null && request.getActualDurationMinutes() > 0
                    ? request.getActualDurationMinutes()
                    : item.getPlannedDurationMinutes();
            if (part.getStartedAt() == null) {
                part.setStartedAt(doneTime.minusMinutes(mins));
            }
            part.setCompletedAt(doneTime);
            part.setActualDurationMinutes(mins);
            part.setParticipationLevel(
                    request.getParticipationLevel() != null && !request.getParticipationLevel().isBlank()
                            ? request.getParticipationLevel().trim().toUpperCase(Locale.ROOT)
                            : "FULL"
            );
            part.setSkippedReasonCode(null);
            part.setSkippedReasonDetail(null);
        } else if ("SKIPPED".equals(status)) {
            String reasonCode = request.getSkippedReasonCode() != null && !request.getSkippedReasonCode().isBlank()
                    ? request.getSkippedReasonCode().trim().toUpperCase(Locale.ROOT)
                    : "OTHER";
            if (!VALID_SKIP_REASONS.contains(reasonCode)) {
                reasonCode = "OTHER";
            }
            part.setSkippedReasonCode(reasonCode);
            part.setSkippedReasonDetail(trimOrNull(request.getSkippedReasonDetail()));
            part.setParticipationLevel("NOT_PARTICIPATED");
        }

        if (request.getCaregiverObservations() != null) {
            part.setCaregiverObservations(trimOrNull(request.getCaregiverObservations()));
        }
        part.setRecordedByUserId(actor != null ? actor.getId() : null);
        part.setRecordedByRole(actor != null && actor.getRole() != null ? actor.getRole().name() : "CAREGIVER");
        participationRepository.save(part);

        if ((request.getElderFeedbackOption() != null && !request.getElderFeedbackOption().isBlank())
                || (request.getCaregiverObservedResponse() != null && !request.getCaregiverObservedResponse().isBlank())) {
            String fbOpt = request.getElderFeedbackOption() != null && !request.getElderFeedbackOption().isBlank()
                    ? validateFeedbackOption(request.getElderFeedbackOption())
                    : "NO_NOTICEABLE_CHANGE";
            LonelinessActivityFeedback fb = LonelinessActivityFeedback.builder()
                    .scheduledActivity(item)
                    .resident(item.getResident())
                    .elderFeedbackOption(fbOpt)
                    .caregiverObservedResponse(trimOrNull(request.getCaregiverObservedResponse()))
                    .submittedByUserId(actor != null ? actor.getId() : null)
                    .submittedByRole("CAREGIVER")
                    .build();
            feedbackRepository.save(fb);
        }

        LonelinessScheduledActivity saved = scheduledRepository.save(item);
        return ApiResponse.ok(toCaregiverScheduledDto(saved), "Activity outcome recorded.");
    }

    @Transactional
    public ApiResponse<CaregiverDailyCareSummaryDto> saveDailyCareSummary(
            Long residentId,
            User actor,
            CaregiverSaveDailySummaryRequest request
    ) {
        Resident resident = requireResident(residentId);
        ensureCatalogueLoaded();
        LocalDate targetDate = request.getSummaryDate() != null ? request.getSummaryDate() : LocalDate.now();
        ReadOnlyAssessmentContext ctx = loadReadOnlyAssessmentContext(residentId, targetDate);

        List<LonelinessActivityRecommendation> recs = recommendationRepository
                .findByResidentIdAndRecommendationDateOrderByCreatedAtDesc(residentId, targetDate);
        List<LonelinessScheduledActivity> todayScheduled = scheduledRepository
                .findByResidentIdAndScheduledDateOrderByCreatedAtAsc(residentId, targetDate);

        ObservationalNarrative narrative = buildNonCausalNarrative(ctx, todayScheduled);

        LonelinessDailyCareSummary entity = summaryRepository
                .findByResidentIdAndSummaryDate(residentId, targetDate)
                .orElseGet(() -> LonelinessDailyCareSummary.builder()
                        .resident(resident)
                        .summaryDate(targetDate)
                        .build());

        entity.setMorningScoreSnapshot(ctx.morningScore());
        entity.setAfternoonScoreSnapshot(ctx.afternoonScore());
        entity.setNightScoreSnapshot(ctx.nightScore());
        entity.setDailyAvgPctSnapshot(ctx.dailyAvgPercent);
        entity.setDailyRiskPattern(ctx.riskPatternLabel());
        entity.setUcla3RawSnapshot(ctx.ucla3RawScore());
        entity.setUcla3CategorySnapshot(ctx.ucla3Category());
        entity.setActivitiesRecommendedCount(recs.size());
        entity.setActivitiesAcceptedCount((int) todayScheduled.stream()
                .filter(s -> "ACCEPTED".equals(s.getElderChoiceStatus())).count());
        entity.setActivitiesDeclinedCount((int) todayScheduled.stream()
                .filter(s -> "DECLINED".equals(s.getElderChoiceStatus())).count());
        entity.setActivitiesCompletedCount((int) todayScheduled.stream()
                .filter(s -> "COMPLETED".equals(s.getActivityStatus())).count());
        entity.setActivitiesSkippedCount((int) todayScheduled.stream()
                .filter(s -> "SKIPPED".equals(s.getActivityStatus())).count());
        entity.setObservationalNarrativeEn(narrative.en);
        entity.setObservationalNarrativeSi(narrative.si);
        entity.setCaregiverNotes(trimOrNull(request.getCaregiverNotes()));
        entity.setSuggestedFollowUp(trimOrNull(request.getSuggestedFollowUp()));
        entity.setNextDayPlanNotes(trimOrNull(request.getNextDayPlanNotes()));
        entity.setReviewedByUserId(actor != null ? actor.getId() : null);

        summaryRepository.save(entity);

        // Optionally queue tomorrow's scheduled care-plan activities
        if (request.getNextDayCatalogActivityIds() != null && !request.getNextDayCatalogActivityIds().isEmpty()) {
            LocalDate tomorrow = targetDate.plusDays(1);
            String slot = normalizeSlotOrDefault(request.getNextDayDefaultSlot(), "MORNING");
            List<LonelinessScheduledActivity> existingTomorrow = scheduledRepository
                    .findByResidentIdAndScheduledDateOrderByCreatedAtAsc(residentId, tomorrow);
            Set<Long> alreadyQueuedCatIds = existingTomorrow.stream()
                    .map(s -> s.getCatalogActivity().getId())
                    .collect(Collectors.toSet());

            for (Long catId : request.getNextDayCatalogActivityIds()) {
                if (catId == null || alreadyQueuedCatIds.contains(catId)) continue;
                catalogRepository.findById(catId).ifPresent(cat -> {
                    scheduledRepository.save(LonelinessScheduledActivity.builder()
                            .resident(resident)
                            .catalogActivity(cat)
                            .scheduledDate(tomorrow)
                            .timeSlot(slot)
                            .plannedDurationMinutes(cat.getDefaultDurationMinutes())
                            .originType("NEXT_DAY_PLAN")
                            .createdByUserId(actor != null ? actor.getId() : null)
                            .caregiverInstructionNote(trimOrNull(request.getNextDayPlanNotes()))
                            .elderChoiceStatus("AWAITING_ELDER")
                            .activityStatus("SCHEDULED")
                            .build());
                });
            }
        }

        CaregiverDailyCareSummaryDto dto = buildOrLoadDailySummaryDto(
                resident, targetDate, ctx, recs, todayScheduled);
        return ApiResponse.ok(dto, "End-of-Day Daily Care Summary saved.");
    }

    // =========================================================================
    // EXPLAINABLE RECOMMENDATION ENGINE & NON-CAUSAL NARRATIVE BUILDER
    // =========================================================================

    private void generateRecommendationsInternal(
            Resident resident,
            LocalDate targetDate,
            ReadOnlyAssessmentContext ctx,
            List<LonelinessActivityCatalogItem> catalogue
    ) {
        // 1. Trigger prompt staff-only alert if Morning or Afternoon is High Risk (>= 5/6)
        maybePublishPromptHighRiskAlert(resident, targetDate, ctx);

        // 2. Determine active assessment trigger slot (latest completed slot today, else MORNING contextual UCLA-3)
        String activeSlot;
        DailyLonelinessCheckIn activeCheckIn;
        if (ctx.night != null) {
            activeSlot = "NIGHT";
            activeCheckIn = ctx.night;
        } else if (ctx.afternoon != null) {
            activeSlot = "AFTERNOON";
            activeCheckIn = ctx.afternoon;
        } else if (ctx.morning != null) {
            activeSlot = "MORNING";
            activeCheckIn = ctx.morning;
        } else {
            activeSlot = "MORNING";
            activeCheckIn = null;
        }

        String slotTier = activeCheckIn != null
                ? classifySlotScore(activeCheckIn.getTotalScore())
                : ("LONELY".equals(ctx.ucla3Category()) ? "MODERATE" : "LOW");

        boolean elevatedUcla3 = "LONELY".equals(ctx.ucla3Category());

        // 3. Load explicit resident preferences & recent feedback (never invent preferences)
        Map<Long, ResidentLonelinessActivityPreference> prefMap = preferenceRepository
                .findByResidentIdOrderByUpdatedAtDesc(resident.getId())
                .stream()
                .collect(Collectors.toMap(
                        p -> p.getCatalogActivity().getId(),
                        p -> p,
                        (a, b) -> a
                ));

        List<LonelinessScheduledActivity> todayScheduled = scheduledRepository
                .findByResidentIdAndScheduledDateOrderByCreatedAtAsc(resident.getId(), targetDate);
        Set<Long> declinedTodayCatIds = todayScheduled.stream()
                .filter(s -> "DECLINED".equals(s.getElderChoiceStatus()))
                .map(s -> s.getCatalogActivity().getId())
                .collect(Collectors.toSet());

        List<LonelinessActivityFeedback> recentFeedback =
                feedbackRepository.findByResidentIdOrderByCreatedAtDesc(resident.getId());
        Set<Long> dislikedTodayCatIds = recentFeedback.stream()
                .filter(f -> "DID_NOT_ENJOY".equals(f.getElderFeedbackOption())
                        && f.getScheduledActivity() != null
                        && targetDate.equals(f.getScheduledActivity().getScheduledDate()))
                .map(f -> f.getScheduledActivity().getCatalogActivity().getId())
                .collect(Collectors.toSet());
        Set<Long> previouslyEnjoyedCatIds = recentFeedback.stream()
                .filter(f -> "ENJOYED_ACTIVITY".equals(f.getElderFeedbackOption())
                        || "FEEL_MORE_CONNECTED".equals(f.getElderFeedbackOption()))
                .filter(f -> f.getScheduledActivity() != null)
                .map(f -> f.getScheduledActivity().getCatalogActivity().getId())
                .collect(Collectors.toSet());

        // 4. Score and rank suitable catalogue candidates transparently
        record ScoredCandidate(
                LonelinessActivityCatalogItem item,
                int rankScore,
                String priority,
                String rationaleEn,
                String rationaleSi,
                String traceCode
        ) {}

        List<ScoredCandidate> candidates = new ArrayList<>();
        for (LonelinessActivityCatalogItem item : catalogue) {
            ResidentLonelinessActivityPreference pref = prefMap.get(item.getId());
            if (pref != null && "PREFERS_NOT".equals(pref.getPreferenceLevel())) {
                continue; // Strictly respect resident's stated dislike
            }
            if (declinedTodayCatIds.contains(item.getId()) || dislikedTodayCatIds.contains(item.getId())) {
                continue; // Respect resident's decline / negative feedback today
            }

            Set<String> tiers = Arrays.stream(item.getSuitableRiskTiers().split(","))
                    .map(String::trim)
                    .collect(Collectors.toSet());
            boolean tierMatch = tiers.contains(slotTier)
                    || (elevatedUcla3 && "LOW".equals(slotTier) && tiers.contains("MODERATE"));
            if (!tierMatch) {
                continue;
            }

            int points = 50;
            List<String> reasonsEn = new ArrayList<>();
            List<String> reasonsSi = new ArrayList<>();

            if (activeCheckIn != null) {
                reasonsEn.add(activeSlot + " check-in recorded " + activeCheckIn.getTotalScore() + "/6 (" + slotTier + " risk)");
                reasonsSi.add(slotNameSi(activeSlot) + " පරීක්ෂාවේ ලකුණු " + activeCheckIn.getTotalScore() + "/6 (" + riskNameSi(slotTier) + ")");
            }

            if ("HIGH".equals(slotTier)) {
                if ("SOCIAL_CAREGIVER_COMPANIONSHIP".equals(item.getCode())
                        || "FAMILY_VIDEO_CALL".equals(item.getCode())
                        || "FAMILY_PHONE_CALL".equals(item.getCode())) {
                    points += 35;
                    reasonsEn.add("prioritizes warm 1-on-1 human companionship and immediate support");
                    reasonsSi.add("කඩිනම් 1-on-1 සුහද රැකවරණය සහ සමීප සබඳතා සඳහා ප්‍රමුඛතාව දෙයි");
                }
            } else if ("MODERATE".equals(slotTier)) {
                if ("SOCIAL_INTERACTION".equals(item.getDomain())
                        || "FAMILY_RELATIONSHIPS".equals(item.getDomain())) {
                    points += 20;
                    reasonsEn.add("encourages gentle social or family connection");
                    reasonsSi.add("සුහද සමාජ හෝ පවුලේ සබඳතා ගොඩනැගීමට උපකාරී වේ");
                }
            } else {
                // LOW daily tier
                if (elevatedUcla3 && ("SOCIAL_INTERACTION".equals(item.getDomain())
                        || "FAMILY_RELATIONSHIPS".equals(item.getDomain()))) {
                    points += 18;
                    reasonsEn.add("daily loneliness is low today, while recent Formal UCLA-3 (" + ctx.ucla3RawScore() + "/9) remains elevated — maintains supportive social touchpoint");
                    reasonsSi.add("අද දෛනික තනිකම අවම වුවත්, මෑත UCLA-3 අගය (" + ctx.ucla3RawScore() + "/9) ඉහළ මට්ටමක පවතින නිසා සුහද සමාජ සහාය අඛණ්ඩව පවත්වා ගනී");
                } else if ("PERSONAL_ENGAGEMENT".equals(item.getDomain())) {
                    points += 15;
                    reasonsEn.add("supports enjoyable self-directed hobbies and positive daily routine");
                    reasonsSi.add("ප්‍රියතම විනෝදාංශ සහ සතුටුදායක දෛනික රටාව පවත්වා ගැනීමට උපකාරී වේ");
                }
            }

            if (pref != null && "ENJOYS".equals(pref.getPreferenceLevel())) {
                points += 30;
                reasonsEn.add("matches resident's recorded 'Enjoys' preference");
                reasonsSi.add("වැඩිහිටියා 'කැමතියි' ලෙස සටහන් කර ඇති රුචිකත්වයට ගැළපේ");
            } else if (pref != null && "OPEN_TO_TRY".equals(pref.getPreferenceLevel())) {
                points += 12;
                reasonsEn.add("resident indicated openness to try this activity");
                reasonsSi.add("වැඩිහිටියා මෙම ක්‍රියාකාරකම අත්හදා බැලීමට කැමැත්ත පළ කර ඇත");
            }

            if (previouslyEnjoyedCatIds.contains(item.getId())) {
                points += 18;
                reasonsEn.add("positively rated by resident in previous activity feedback");
                reasonsSi.add("පෙර අවස්ථාවකදී වැඩිහිටියා සතුටුදායක ප්‍රතිචාරයක් ලබා දී ඇත");
            }

            String priority = "HIGH".equals(slotTier)
                    ? "PROMPT_ATTENTION"
                    : ("MODERATE".equals(slotTier) || elevatedUcla3 ? "RECOMMENDED" : "ROUTINE");

            String trace = "SLOT_" + activeSlot + "_TIER_" + slotTier
                    + (elevatedUcla3 ? "_UCLA3_ELEVATED" : "");

            candidates.add(new ScoredCandidate(
                    item,
                    points,
                    priority,
                    "Recommended because " + String.join("; ", reasonsEn) + ".",
                    String.join("; ", reasonsSi) + " නිසා නිර්දේශ කෙරේ.",
                    trace
            ));
        }

        candidates.sort(Comparator.comparingInt(ScoredCandidate::rankScore).reversed());
        List<ScoredCandidate> topThree = candidates.stream().limit(3).toList();

        for (ScoredCandidate cand : topThree) {
            Optional<LonelinessActivityRecommendation> existing = recommendationRepository
                    .findByResidentIdAndRecommendationDateAndSourceTimeSlotAndCatalogActivityId(
                            resident.getId(), targetDate, activeSlot, cand.item.getId());
            if (existing.isPresent()) {
                continue;
            }
            String elderInviteEn = "Would you enjoy \"" + cand.item.getTitleEn() + "\" today? You are welcome to join at your own comfortable pace.";
            String elderInviteSi = "අද \"" + cand.item.getTitleSi() + "\" සඳහා එක්වීමට ඔබ කැමතිද? ඔබට පහසු ලෙස නිදහසේ සහභාගී විය හැක.";

            recommendationRepository.save(LonelinessActivityRecommendation.builder()
                    .resident(resident)
                    .catalogActivity(cand.item)
                    .recommendationDate(targetDate)
                    .sourceTimeSlot(activeSlot)
                    .sourceDailyCheckInId(activeCheckIn != null ? activeCheckIn.getId() : null)
                    .sourceDailyScore(activeCheckIn != null ? activeCheckIn.getTotalScore() : null)
                    .sourceDailyRiskTier(activeCheckIn != null ? slotTier : "CONTEXTUAL_UCLA3")
                    .contextualUcla3Id(ctx.latestUcla != null ? ctx.latestUcla.getId() : null)
                    .contextualUcla3Category(ctx.ucla3Category())
                    .priority(cand.priority)
                    .caregiverRationaleEn(cand.rationaleEn)
                    .caregiverRationaleSi(cand.rationaleSi)
                    .elderInvitationEn(elderInviteEn)
                    .elderInvitationSi(elderInviteSi)
                    .status("SUGGESTED")
                    .ruleTraceCode(cand.traceCode)
                    .build());
        }
    }

    private void maybePublishPromptHighRiskAlert(
            Resident resident,
            LocalDate targetDate,
            ReadOnlyAssessmentContext ctx
    ) {
        if (!targetDate.equals(LocalDate.now())) {
            return;
        }
        DailyLonelinessCheckIn highCheckIn = null;
        String slotName = null;
        if (ctx.afternoon != null && ctx.afternoon.getTotalScore() != null && ctx.afternoon.getTotalScore() >= 5) {
            highCheckIn = ctx.afternoon;
            slotName = "AFTERNOON";
        } else if (ctx.morning != null && ctx.morning.getTotalScore() != null && ctx.morning.getTotalScore() >= 5) {
            highCheckIn = ctx.morning;
            slotName = "MORNING";
        }
        if (highCheckIn == null) {
            return;
        }

        String dedupTag = "[" + targetDate + ":" + slotName + "]";
        boolean alreadyAlerted = alertRepository.findByResidentIdOrderByCreatedAtDesc(resident.getId())
                .stream()
                .anyMatch(a -> a.getMessage() != null && a.getMessage().contains(dedupTag));
        if (alreadyAlerted) {
            return;
        }

        String resLabel = resident.getUser() != null ? resident.getUser().getFullName() : ("Resident #" + resident.getId());
        alertRepository.save(Alert.builder()
                .resident(resident)
                .title("Prompt Companionship Attention: " + resLabel)
                .message("High loneliness signal (" + highCheckIn.getTotalScore() + "/6) recorded in " + slotName
                        + " check-in " + dedupTag + ". Please provide warm 1-on-1 caregiver companionship and follow care-home support procedures promptly.")
                .type(AlertType.RECOMMENDATION_ALERT)
                .priority(AlertPriority.HIGH)
                .isRead(false)
                .build());
    }

    private ObservationalNarrative buildNonCausalNarrative(
            ReadOnlyAssessmentContext ctx,
            List<LonelinessScheduledActivity> todayScheduled
    ) {
        List<LonelinessScheduledActivity> completed = todayScheduled.stream()
                .filter(s -> "COMPLETED".equals(s.getActivityStatus()))
                .toList();

        String positiveFeedbackPhraseEn = null;
        String positiveFeedbackPhraseSi = null;
        for (LonelinessScheduledActivity act : completed) {
            List<LonelinessActivityFeedback> fbs =
                    feedbackRepository.findByScheduledActivityIdOrderByCreatedAtDesc(act.getId());
            if (!fbs.isEmpty()) {
                String opt = fbs.get(0).getElderFeedbackOption();
                if ("FEEL_MORE_CONNECTED".equals(opt)) {
                    positiveFeedbackPhraseEn = "feeling more connected";
                    positiveFeedbackPhraseSi = "අන් අය සමඟ වැඩි සමීප බවක් දැනුණු බව";
                    break;
                } else if ("ENJOYED_ACTIVITY".equals(opt)) {
                    positiveFeedbackPhraseEn = "enjoying the activity";
                    positiveFeedbackPhraseSi = "ක්‍රියාකාරකමට කැමති වූ බව";
                    break;
                } else if ("FEEL_A_LITTLE_BETTER".equals(opt)) {
                    positiveFeedbackPhraseEn = "feeling a little better";
                    positiveFeedbackPhraseSi = "සිතට පොඩි සහනයක් දැනුණු බව";
                    break;
                }
            }
        }

        Integer earlier = ctx.morningScore() != null ? ctx.morningScore() : ctx.afternoonScore();
        Integer later = ctx.nightScore() != null ? ctx.nightScore()
                : (ctx.morningScore() != null ? ctx.afternoonScore() : null);

        if (positiveFeedbackPhraseEn != null && earlier != null && later != null && later < earlier) {
            return new ObservationalNarrative(
                    "The resident reported " + positiveFeedbackPhraseEn
                            + " after the activity, and the subsequent assessment showed a lower loneliness score ("
                            + earlier + "/6 to " + later + "/6). Note: Assessment scores and activity feedback are recorded as separate observational indicators without assuming direct causation.",
                    "ක්‍රියාකාරකමෙන් පසු වැඩිහිටියාට " + positiveFeedbackPhraseSi
                            + " සඳහන් කළ අතර, ඊළඟ පරීක්ෂාවේදී අඩු තනිකම ලකුණක් ("
                            + earlier + "/6 සිට " + later + "/6 දක්වා) වාර්තා විය. (සටහන: ඇගයීම් ලකුණු සහ ක්‍රියාකාරකම් ප්‍රතිචාර එකිනෙකින් ස්වාධීන නිරීක්ෂණ ලෙස සටහන් කෙරේ.)"
            );
        }

        if (!completed.isEmpty()) {
            return new ObservationalNarrative(
                    completed.size() + " scheduled activity session(s) completed on this date. Review resident feedback alongside Morning, Afternoon, and Night check-in scores separately when planning tomorrow's care.",
                    "මෙම දිනයේ සැලසුම් කළ ක්‍රියාකාරකම් " + completed.size() + "ක් සම්පූර්ණ කර ඇත. හෙට දවසේ සත්කාර සැලසුම් කිරීමේදී උදෑසන, දහවල්, රාත්‍රී ලකුණු සහ වැඩිහිටියාගේ ප්‍රතිචාර වෙන වෙනම සලකා බලන්න."
            );
        }

        if ("LONELY".equals(ctx.ucla3Category()) && "LOW".equals(ctx.dailyRiskTier)) {
            return new ObservationalNarrative(
                    "Daily check-in loneliness is low today, while the latest Formal UCLA-3 indicator remains elevated ("
                            + ctx.ucla3RawScore() + "/9). Continue daily monitoring and gentle social support.",
                    "අද දෛනික තනිකම මට්ටම අවම වුවත්, නවතම විධිමත් UCLA-3 අගය (" + ctx.ucla3RawScore()
                            + "/9) ඉහළ මට්ටමක පවතී. දෛනික නිරීක්ෂණය සහ සුහද සමාජ සහාය දිගටම ලබා දෙන්න."
            );
        }

        return new ObservationalNarrative(
                "Assessment trajectory and activity participation outcomes are tracked separately to support compassionate daily care planning.",
                "කරුණාබර දෛනික සත්කාර සැලසුම් කිරීම සඳහා තනිකම ඇගයීම් ප්‍රතිඵල සහ ක්‍රියාකාරකම් ප්‍රතිඵල වෙන වෙනම නිරීක්ෂණය කෙරේ."
        );
    }

    private CaregiverDailyCareSummaryDto buildOrLoadDailySummaryDto(
            Resident resident,
            LocalDate targetDate,
            ReadOnlyAssessmentContext ctx,
            List<LonelinessActivityRecommendation> recs,
            List<LonelinessScheduledActivity> todayScheduled
    ) {
        Optional<LonelinessDailyCareSummary> savedOpt =
                summaryRepository.findByResidentIdAndSummaryDate(resident.getId(), targetDate);
        ObservationalNarrative narrative = buildNonCausalNarrative(ctx, todayScheduled);

        int accepted = (int) todayScheduled.stream().filter(s -> "ACCEPTED".equals(s.getElderChoiceStatus())).count();
        int declined = (int) todayScheduled.stream().filter(s -> "DECLINED".equals(s.getElderChoiceStatus())).count();
        int completed = (int) todayScheduled.stream().filter(s -> "COMPLETED".equals(s.getActivityStatus())).count();
        int skipped = (int) todayScheduled.stream().filter(s -> "SKIPPED".equals(s.getActivityStatus())).count();

        return CaregiverDailyCareSummaryDto.builder()
                .id(savedOpt.map(LonelinessDailyCareSummary::getId).orElse(null))
                .residentId(resident.getId())
                .summaryDate(targetDate)
                .morningScore(ctx.morningScore())
                .morningRiskTier(ctx.morning != null ? classifySlotScore(ctx.morningScore()) : "PENDING")
                .afternoonScore(ctx.afternoonScore())
                .afternoonRiskTier(ctx.afternoon != null ? classifySlotScore(ctx.afternoonScore()) : "PENDING")
                .nightScore(ctx.nightScore())
                .nightRiskTier(ctx.night != null ? classifySlotScore(ctx.nightScore()) : "PENDING")
                .dailyAvgPercent(ctx.dailyAvgPercent)
                .dailyRiskTier(ctx.dailyRiskTier)
                .dailyRiskPattern(ctx.riskPatternLabel())
                .ucla3RawScore(ctx.ucla3RawScore())
                .ucla3Category(ctx.ucla3Category())
                .activitiesRecommendedCount(recs.size())
                .activitiesAcceptedCount(accepted)
                .activitiesDeclinedCount(declined)
                .activitiesCompletedCount(completed)
                .activitiesSkippedCount(skipped)
                .observationalNarrativeEn(narrative.en)
                .observationalNarrativeSi(narrative.si)
                .caregiverNotes(savedOpt.map(LonelinessDailyCareSummary::getCaregiverNotes).orElse(null))
                .suggestedFollowUp(savedOpt.map(LonelinessDailyCareSummary::getSuggestedFollowUp).orElse(null))
                .nextDayPlanNotes(savedOpt.map(LonelinessDailyCareSummary::getNextDayPlanNotes).orElse(null))
                .reviewedAt(savedOpt.map(LonelinessDailyCareSummary::getReviewedAt).orElse(null))
                .build();
    }

    // =========================================================================
    // READ-ONLY ASSESSMENT CONTEXT & MAPPERS
    // =========================================================================

    private ReadOnlyAssessmentContext loadReadOnlyAssessmentContext(Long residentId, LocalDate date) {
        List<DailyLonelinessCheckIn> dayRecords = dailyCheckInRepository
                .findByResidentIdAndCheckInDateBetweenOrderByCheckInDateDescUpdatedAtDesc(residentId, date, date);

        DailyLonelinessCheckIn morning = null;
        DailyLonelinessCheckIn afternoon = null;
        DailyLonelinessCheckIn night = null;

        List<Double> completedPcts = new ArrayList<>();
        for (DailyLonelinessCheckIn rec : dayRecords) {
            if (!"COMPLETED".equals(rec.getCompletionStatus()) || rec.getTotalScore() == null) {
                continue;
            }
            double pct = rec.getNormalizedScore() != null
                    ? rec.getNormalizedScore()
                    : ((rec.getTotalScore() / 6.0) * 100.0);
            if ("MORNING".equals(rec.getTimeSlot()) && morning == null) {
                morning = rec;
                completedPcts.add(pct);
            } else if ("AFTERNOON".equals(rec.getTimeSlot()) && afternoon == null) {
                afternoon = rec;
                completedPcts.add(pct);
            } else if ("NIGHT".equals(rec.getTimeSlot()) && night == null) {
                night = rec;
                completedPcts.add(pct);
            }
        }

        Double avgPct = null;
        String dayTier = "PENDING";
        if (!completedPcts.isEmpty()) {
            double sum = completedPcts.stream().mapToDouble(Double::doubleValue).sum();
            avgPct = Math.round((sum / completedPcts.size()) * 10.0) / 10.0;
            dayTier = avgPct <= 35.0 ? "LOW" : (avgPct <= 65.0 ? "MODERATE" : "HIGH");
        }

        FormalUclaLonelinessAssessment latestUcla = ucla3Repository
                .findTopByResidentIdAndCompletionStatusOrderByAssessedDateDescAssessedAtDesc(residentId, "COMPLETED")
                .orElse(null);

        return new ReadOnlyAssessmentContext(morning, afternoon, night, avgPct, dayTier, latestUcla);
    }

    private record ObservationalNarrative(String en, String si) {}

    private record ReadOnlyAssessmentContext(
            DailyLonelinessCheckIn morning,
            DailyLonelinessCheckIn afternoon,
            DailyLonelinessCheckIn night,
            Double dailyAvgPercent,
            String dailyRiskTier,
            FormalUclaLonelinessAssessment latestUcla
    ) {
        boolean hasAnyValidAssessmentData() {
            return morning != null || afternoon != null || night != null || latestUcla != null;
        }

        Integer morningScore() {
            return morning != null ? morning.getTotalScore() : null;
        }

        Integer afternoonScore() {
            return afternoon != null ? afternoon.getTotalScore() : null;
        }

        Integer nightScore() {
            return night != null ? night.getTotalScore() : null;
        }

        Integer ucla3RawScore() {
            return latestUcla != null ? latestUcla.getRawScore() : null;
        }

        String ucla3Category() {
            return latestUcla != null ? latestUcla.getCategory() : "PENDING";
        }

        String riskPatternLabel() {
            String m = morning != null ? classifySlotScore(morning.getTotalScore()) : "PENDING";
            String a = afternoon != null ? classifySlotScore(afternoon.getTotalScore()) : "PENDING";
            String n = night != null ? classifySlotScore(night.getTotalScore()) : "PENDING";
            return "Morning: " + m + " -> Afternoon: " + a + " -> Night: " + n;
        }
    }

    public static String classifySlotScore(Integer score) {
        if (score == null) return "PENDING";
        if (score >= 5) return "HIGH";
        if (score >= 3) return "MODERATE";
        return "LOW";
    }

    private ElderCatalogItemDto toElderCatalogDto(LonelinessActivityCatalogItem c, String prefLevel) {
        return ElderCatalogItemDto.builder()
                .id(c.getId())
                .code(c.getCode())
                .domain(c.getDomain())
                .titleEn(c.getTitleEn())
                .titleSi(c.getTitleSi())
                .descriptionEn(c.getElderDescriptionEn())
                .descriptionSi(c.getElderDescriptionSi())
                .defaultDurationMinutes(c.getDefaultDurationMinutes())
                .iconKey(c.getIconKey())
                .imageAssetPath(c.getImageAssetPath())
                .inAppRoute(c.getInAppRoute())
                .preferenceLevel(prefLevel)
                .build();
    }

    private ElderScheduledActivityDto toElderScheduledDto(LonelinessScheduledActivity s) {
        LonelinessActivityCatalogItem c = s.getCatalogActivity();
        LonelinessActivityParticipation part =
                participationRepository.findByScheduledActivityId(s.getId()).orElse(null);
        List<LonelinessActivityFeedback> fbs =
                feedbackRepository.findByScheduledActivityIdOrderByCreatedAtDesc(s.getId());
        LonelinessActivityFeedback latestFb = fbs.isEmpty() ? null : fbs.get(0);

        String invEn = s.getRecommendation() != null
                ? s.getRecommendation().getElderInvitationEn()
                : "Enjoy this activity whenever you feel ready today.";
        String invSi = s.getRecommendation() != null
                ? s.getRecommendation().getElderInvitationSi()
                : "අද ඔබට පහසු වේලාවක සතුටින් මෙම ක්‍රියාකාරකමට එක්වන්න.";

        return ElderScheduledActivityDto.builder()
                .id(s.getId())
                .catalogActivityId(c.getId())
                .activityCode(c.getCode())
                .domain(c.getDomain())
                .titleEn(c.getTitleEn())
                .titleSi(c.getTitleSi())
                .descriptionEn(c.getElderDescriptionEn())
                .descriptionSi(c.getElderDescriptionSi())
                .invitationEn(invEn)
                .invitationSi(invSi)
                .friendlyNote(s.getElderFriendlyNote())
                .scheduledDate(s.getScheduledDate())
                .timeSlot(s.getTimeSlot())
                .plannedTimeLabel(s.getPlannedTimeLabel())
                .plannedDurationMinutes(s.getPlannedDurationMinutes())
                .elderChoiceStatus(s.getElderChoiceStatus())
                .activityStatus(s.getActivityStatus())
                .iconKey(c.getIconKey())
                .imageAssetPath(c.getImageAssetPath())
                .inAppRoute(c.getInAppRoute())
                .startedAt(part != null ? part.getStartedAt() : null)
                .completedAt(part != null ? part.getCompletedAt() : null)
                .actualDurationMinutes(part != null ? part.getActualDurationMinutes() : null)
                .elderFeedbackOption(latestFb != null ? latestFb.getElderFeedbackOption() : null)
                .elderOptionalNote(latestFb != null ? latestFb.getElderOptionalNote() : null)
                .build();
    }

    private CaregiverCatalogItemDto toCaregiverCatalogDto(LonelinessActivityCatalogItem c) {
        return CaregiverCatalogItemDto.builder()
                .id(c.getId())
                .code(c.getCode())
                .domain(c.getDomain())
                .titleEn(c.getTitleEn())
                .titleSi(c.getTitleSi())
                .elderDescriptionEn(c.getElderDescriptionEn())
                .elderDescriptionSi(c.getElderDescriptionSi())
                .caregiverGuidanceEn(c.getCaregiverGuidanceEn())
                .caregiverGuidanceSi(c.getCaregiverGuidanceSi())
                .defaultDurationMinutes(c.getDefaultDurationMinutes())
                .suitableRiskTiers(c.getSuitableRiskTiers())
                .requiresCompanionOrStaff(c.getRequiresCompanionOrStaff())
                .iconKey(c.getIconKey())
                .imageAssetPath(c.getImageAssetPath())
                .inAppRoute(c.getInAppRoute())
                .build();
    }

    private ResidentPreferenceDto toPreferenceDto(ResidentLonelinessActivityPreference p) {
        LonelinessActivityCatalogItem c = p.getCatalogActivity();
        return ResidentPreferenceDto.builder()
                .id(p.getId())
                .catalogActivityId(c.getId())
                .activityCode(c.getCode())
                .domain(c.getDomain())
                .titleEn(c.getTitleEn())
                .titleSi(c.getTitleSi())
                .preferenceLevel(p.getPreferenceLevel())
                .preferredTimeSlot(p.getPreferredTimeSlot())
                .source(p.getSource())
                .notes(p.getNotes())
                .updatedAt(p.getUpdatedAt())
                .build();
    }

    private CaregiverRecommendationDto toCaregiverRecDto(
            LonelinessActivityRecommendation r,
            String prefAlignment
    ) {
        LonelinessActivityCatalogItem c = r.getCatalogActivity();
        return CaregiverRecommendationDto.builder()
                .id(r.getId())
                .catalogActivityId(c.getId())
                .activityCode(c.getCode())
                .domain(c.getDomain())
                .titleEn(c.getTitleEn())
                .titleSi(c.getTitleSi())
                .caregiverGuidanceEn(c.getCaregiverGuidanceEn())
                .caregiverGuidanceSi(c.getCaregiverGuidanceSi())
                .defaultDurationMinutes(c.getDefaultDurationMinutes())
                .requiresCompanionOrStaff(c.getRequiresCompanionOrStaff())
                .iconKey(c.getIconKey())
                .imageAssetPath(c.getImageAssetPath())
                .inAppRoute(c.getInAppRoute())
                .recommendationDate(r.getRecommendationDate())
                .sourceTimeSlot(r.getSourceTimeSlot())
                .sourceDailyCheckInId(r.getSourceDailyCheckInId())
                .sourceDailyScore(r.getSourceDailyScore())
                .sourceDailyRiskTier(r.getSourceDailyRiskTier())
                .contextualUcla3Id(r.getContextualUcla3Id())
                .contextualUcla3Category(r.getContextualUcla3Category())
                .priority(r.getPriority())
                .caregiverRationaleEn(r.getCaregiverRationaleEn())
                .caregiverRationaleSi(r.getCaregiverRationaleSi())
                .elderInvitationEn(r.getElderInvitationEn())
                .elderInvitationSi(r.getElderInvitationSi())
                .status(r.getStatus())
                .ruleTraceCode(r.getRuleTraceCode())
                .preferenceAlignment(prefAlignment != null ? prefAlignment : "UNRECORDED")
                .build();
    }

    private CaregiverScheduledActivityDto toCaregiverScheduledDto(LonelinessScheduledActivity s) {
        LonelinessActivityCatalogItem c = s.getCatalogActivity();
        LonelinessActivityParticipation part =
                participationRepository.findByScheduledActivityId(s.getId()).orElse(null);
        List<LonelinessActivityFeedback> fbs =
                feedbackRepository.findByScheduledActivityIdOrderByCreatedAtDesc(s.getId());
        LonelinessActivityFeedback latestFb = fbs.isEmpty() ? null : fbs.get(0);

        return CaregiverScheduledActivityDto.builder()
                .id(s.getId())
                .recommendationId(s.getRecommendation() != null ? s.getRecommendation().getId() : null)
                .catalogActivityId(c.getId())
                .activityCode(c.getCode())
                .domain(c.getDomain())
                .titleEn(c.getTitleEn())
                .titleSi(c.getTitleSi())
                .caregiverGuidanceEn(c.getCaregiverGuidanceEn())
                .caregiverGuidanceSi(c.getCaregiverGuidanceSi())
                .iconKey(c.getIconKey())
                .imageAssetPath(c.getImageAssetPath())
                .inAppRoute(c.getInAppRoute())
                .scheduledDate(s.getScheduledDate())
                .timeSlot(s.getTimeSlot())
                .plannedTimeLabel(s.getPlannedTimeLabel())
                .plannedDurationMinutes(s.getPlannedDurationMinutes())
                .originType(s.getOriginType())
                .caregiverInstructionNote(s.getCaregiverInstructionNote())
                .elderFriendlyNote(s.getElderFriendlyNote())
                .elderChoiceStatus(s.getElderChoiceStatus())
                .elderDeclinedNote(s.getElderDeclinedNote())
                .elderRespondedAt(s.getElderRespondedAt())
                .activityStatus(s.getActivityStatus())
                .startedAt(part != null ? part.getStartedAt() : null)
                .completedAt(part != null ? part.getCompletedAt() : null)
                .actualDurationMinutes(part != null ? part.getActualDurationMinutes() : null)
                .participationLevel(part != null ? part.getParticipationLevel() : null)
                .skippedReasonCode(part != null ? part.getSkippedReasonCode() : null)
                .skippedReasonDetail(part != null ? part.getSkippedReasonDetail() : null)
                .caregiverObservations(part != null ? part.getCaregiverObservations() : null)
                .elderFeedbackOption(latestFb != null ? latestFb.getElderFeedbackOption() : null)
                .elderOptionalNote(latestFb != null ? latestFb.getElderOptionalNote() : null)
                .caregiverObservedResponse(latestFb != null ? latestFb.getCaregiverObservedResponse() : null)
                .build();
    }

    private Resident requireResident(Long residentId) {
        return residentRepository.findById(residentId)
                .orElseThrow(() -> new ResourceNotFoundException("Resident not found with id: " + residentId));
    }

    private LonelinessScheduledActivity requireScheduledForResident(Long residentId, Long scheduledId) {
        LonelinessScheduledActivity item = scheduledRepository.findById(scheduledId)
                .orElseThrow(() -> new ResourceNotFoundException("Scheduled activity not found with id: " + scheduledId));
        if (item.getResident() == null || !item.getResident().getId().equals(residentId)) {
            throw new BadRequestException("Scheduled activity does not belong to residentId=" + residentId);
        }
        return item;
    }

    private static String validateFeedbackOption(String raw) {
        if (raw == null || raw.isBlank()) {
            throw new BadRequestException("feedbackOption is required.");
        }
        String norm = raw.trim().toUpperCase(Locale.ROOT);
        if (!VALID_FEEDBACK_OPTIONS.contains(norm)) {
            throw new BadRequestException("Invalid feedbackOption '" + raw + "'. Allowed: " + VALID_FEEDBACK_OPTIONS);
        }
        return norm;
    }

    private static String validatePreferenceLevel(String raw) {
        if (raw == null || raw.isBlank()) {
            throw new BadRequestException("preferenceLevel is required.");
        }
        String norm = raw.trim().toUpperCase(Locale.ROOT);
        if (!VALID_PREFERENCE_LEVELS.contains(norm)) {
            throw new BadRequestException("Invalid preferenceLevel '" + raw + "'. Allowed: " + VALID_PREFERENCE_LEVELS);
        }
        return norm;
    }

    private static String normalizePreferenceSlot(String raw) {
        if (raw == null || raw.isBlank()) return "ANY";
        String norm = raw.trim().toUpperCase(Locale.ROOT);
        return List.of("MORNING", "AFTERNOON", "NIGHT", "ANY").contains(norm) ? norm : "ANY";
    }

    private static String normalizeSlotOrDefault(String raw, String fallback) {
        if (raw == null || raw.isBlank()) return fallback;
        String norm = raw.trim().toUpperCase(Locale.ROOT);
        return List.of("MORNING", "AFTERNOON", "NIGHT").contains(norm) ? norm : fallback;
    }

    private static String currentSlotName() {
        int h = LocalDateTime.now().getHour();
        if (h < 12) return "MORNING";
        if (h < 17) return "AFTERNOON";
        return "NIGHT";
    }

    private static String slotNameSi(String slot) {
        return switch (slot) {
            case "MORNING" -> "උදෑසන";
            case "AFTERNOON" -> "දහවල්";
            case "NIGHT" -> "රාත්‍රී";
            default -> slot;
        };
    }

    private static String riskNameSi(String tier) {
        return switch (tier) {
            case "HIGH" -> "ඉහළ අවදානම";
            case "MODERATE" -> "මධ්‍යම අවදානම";
            case "LOW" -> "අවම අවදානම";
            default -> "සන්දර්භය";
        };
    }

    private static String trimOrNull(String s) {
        if (s == null) return null;
        String t = s.trim();
        return t.isEmpty() ? null : t;
    }
}
