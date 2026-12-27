package com.carevora.controller;

import com.carevora.dto.ApiResponse;
import com.carevora.dto.loneliness.intervention.CaregiverLonelinessInterventionDtos.*;
import com.carevora.dto.loneliness.intervention.ElderLonelinessActivityDtos.*;
import com.carevora.entity.User;
import com.carevora.enums.UserRole;
import com.carevora.security.ResidentAccessControlService;
import com.carevora.service.LonelinessInterventionService;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import lombok.RequiredArgsConstructor;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.*;

import java.time.LocalDate;

/**
 * Dual-Role REST Controller for Personalized Loneliness Interventions & Activity Management.
 *
 * Strictly segregates:
 *  - /api/loneliness-interventions/elder/** -> Sanitized Elder DTOs (zero risk labels / UCLA-3 scores / clinical notes)
 *  - /api/loneliness-interventions/caregiver/** -> Staff-only management & End-of-Day summary APIs (403 for ELDER)
 */
@RestController
@RequestMapping("/api/loneliness-interventions")
@RequiredArgsConstructor
@ConditionalOnProperty(
        name = "carevora.loneliness.interventions.enabled",
        havingValue = "true",
        matchIfMissing = true
)
@Tag(name = "Loneliness Interventions", description = "Dual-Role Personalized Loneliness Intervention & Activity Management APIs")
public class LonelinessInterventionController {

    private final LonelinessInterventionService interventionService;
    private final ResidentAccessControlService accessControlService;

    // =========================================================================
    // 1. ELDER-SCOPED ENDPOINTS (Sanitized Non-Clinical DTOs)
    // =========================================================================

    @GetMapping("/elder/residents/{residentId}/activities")
    @Operation(summary = "Retrieve friendly personalized activities, completed history, and catalogue for an Elder")
    public ResponseEntity<ApiResponse<ElderActivitiesFeedDto>> getElderActivities(
            @PathVariable Long residentId,
            @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate date
    ) {
        accessControlService.assertCanAccessResident(residentId);
        return ResponseEntity.ok(interventionService.getElderActivitiesFeed(residentId, date));
    }

    @PostMapping("/elder/residents/{residentId}/activities/choose")
    @Operation(summary = "Allow an Elder to independently choose an activity they enjoy")
    public ResponseEntity<ApiResponse<ElderScheduledActivityDto>> elderChooseActivity(
            @PathVariable Long residentId,
            @RequestBody ElderChooseActivityRequest request
    ) {
        User actor = accessControlService.assertCanAccessResident(residentId);
        return ResponseEntity.ok(interventionService.elderChooseActivity(residentId, actor, request));
    }

    @PostMapping("/elder/residents/{residentId}/activities/{scheduledId}/respond")
    @Operation(summary = "Record Elder's autonomous Accept or Decline decision for a scheduled activity")
    public ResponseEntity<ApiResponse<ElderScheduledActivityDto>> elderRespond(
            @PathVariable Long residentId,
            @PathVariable Long scheduledId,
            @RequestBody ElderActivityDecisionRequest request
    ) {
        accessControlService.assertCanAccessResident(residentId);
        return ResponseEntity.ok(interventionService.elderRespondToActivity(residentId, scheduledId, request));
    }

    @PostMapping("/elder/residents/{residentId}/activities/{scheduledId}/progress")
    @Operation(summary = "Mark an Elder's activity as started or completed")
    public ResponseEntity<ApiResponse<ElderScheduledActivityDto>> elderUpdateProgress(
            @PathVariable Long residentId,
            @PathVariable Long scheduledId,
            @RequestBody ElderActivityProgressRequest request
    ) {
        User actor = accessControlService.assertCanAccessResident(residentId);
        return ResponseEntity.ok(interventionService.elderUpdateProgress(residentId, scheduledId, actor, request));
    }

    @PostMapping("/elder/residents/{residentId}/activities/{scheduledId}/feedback")
    @Operation(summary = "Submit separate post-activity feedback without modifying loneliness scores")
    public ResponseEntity<ApiResponse<ElderScheduledActivityDto>> elderSubmitFeedback(
            @PathVariable Long residentId,
            @PathVariable Long scheduledId,
            @RequestBody ElderActivityFeedbackRequest request
    ) {
        User actor = accessControlService.assertCanAccessResident(residentId);
        return ResponseEntity.ok(interventionService.elderSubmitFeedback(residentId, scheduledId, actor, request));
    }

    @PutMapping("/elder/residents/{residentId}/preferences")
    @Operation(summary = "Record Elder's own activity preference")
    public ResponseEntity<ApiResponse<ElderCatalogItemDto>> elderUpdatePreference(
            @PathVariable Long residentId,
            @RequestBody ElderPreferenceUpdateRequest request
    ) {
        User actor = accessControlService.assertCanAccessResident(residentId);
        return ResponseEntity.ok(interventionService.elderUpsertPreference(residentId, actor, request));
    }

    // =========================================================================
    // 2. CAREGIVER / STAFF-SCOPED ENDPOINTS (403 FORBIDDEN FOR ELDER ROLE)
    // =========================================================================

    @GetMapping("/caregiver/residents/{residentId}/hub")
    @PreAuthorize("hasAnyRole('CAREGIVER', 'DOCTOR', 'ADMIN')")
    @Operation(summary = "Retrieve full Caregiver Activity Management Hub and End-of-Day summary for an assigned resident")
    public ResponseEntity<ApiResponse<CaregiverInterventionHubDto>> getCaregiverHub(
            @PathVariable Long residentId,
            @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate date,
            @RequestParam(defaultValue = "true") boolean autoGenerate
    ) {
        assertStaffAccessToResident(residentId);
        return ResponseEntity.ok(interventionService.getCaregiverHub(residentId, date, autoGenerate));
    }

    @PostMapping("/caregiver/residents/{residentId}/recommendations/generate")
    @PreAuthorize("hasAnyRole('CAREGIVER', 'DOCTOR', 'ADMIN')")
    @Operation(summary = "Evaluate read-only loneliness assessments and preferences to refresh activity suggestions")
    public ResponseEntity<ApiResponse<CaregiverInterventionHubDto>> generateRecommendations(
            @PathVariable Long residentId,
            @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate date
    ) {
        assertStaffAccessToResident(residentId);
        return ResponseEntity.ok(interventionService.generateRecommendations(residentId, date));
    }

    @PutMapping("/caregiver/residents/{residentId}/preferences")
    @PreAuthorize("hasAnyRole('CAREGIVER', 'DOCTOR', 'ADMIN')")
    @Operation(summary = "Record caregiver-observed resident activity preference")
    public ResponseEntity<ApiResponse<ResidentPreferenceDto>> caregiverUpdatePreference(
            @PathVariable Long residentId,
            @RequestBody CaregiverPreferenceUpsertRequest request
    ) {
        User actor = assertStaffAccessToResident(residentId);
        return ResponseEntity.ok(interventionService.caregiverUpsertPreference(residentId, actor, request));
    }

    @PostMapping("/caregiver/residents/{residentId}/schedule")
    @PreAuthorize("hasAnyRole('CAREGIVER', 'DOCTOR', 'ADMIN')")
    @Operation(summary = "Approve a recommendation or manually schedule an activity for today or tomorrow's care plan")
    public ResponseEntity<ApiResponse<CaregiverScheduledActivityDto>> caregiverScheduleActivity(
            @PathVariable Long residentId,
            @RequestBody CaregiverScheduleActivityRequest request
    ) {
        User actor = assertStaffAccessToResident(residentId);
        return ResponseEntity.ok(interventionService.caregiverScheduleActivity(residentId, actor, request));
    }

    @PostMapping("/caregiver/residents/{residentId}/activities/{scheduledId}/outcome")
    @PreAuthorize("hasAnyRole('CAREGIVER', 'DOCTOR', 'ADMIN')")
    @Operation(summary = "Record completion time, duration, participation level, skipped reason, and caregiver observations")
    public ResponseEntity<ApiResponse<CaregiverScheduledActivityDto>> caregiverRecordOutcome(
            @PathVariable Long residentId,
            @PathVariable Long scheduledId,
            @RequestBody CaregiverRecordOutcomeRequest request
    ) {
        User actor = assertStaffAccessToResident(residentId);
        return ResponseEntity.ok(interventionService.caregiverRecordOutcome(residentId, scheduledId, actor, request));
    }

    @PostMapping("/caregiver/residents/{residentId}/daily-summary")
    @PreAuthorize("hasAnyRole('CAREGIVER', 'DOCTOR', 'ADMIN')")
    @Operation(summary = "Save End-of-Day Caregiver Daily Care Summary and optional next-day care plan")
    public ResponseEntity<ApiResponse<CaregiverDailyCareSummaryDto>> saveDailySummary(
            @PathVariable Long residentId,
            @RequestBody CaregiverSaveDailySummaryRequest request
    ) {
        User actor = assertStaffAccessToResident(residentId);
        return ResponseEntity.ok(interventionService.saveDailyCareSummary(residentId, actor, request));
    }

    private User assertStaffAccessToResident(Long residentId) {
        User actor = accessControlService.assertCanAccessResident(residentId);
        if (actor.getRole() == UserRole.ELDER || actor.getRole() == UserRole.RESIDENT) {
            throw new AccessDeniedException("Caregiver activity management endpoints are restricted to care staff.");
        }
        return actor;
    }
}
