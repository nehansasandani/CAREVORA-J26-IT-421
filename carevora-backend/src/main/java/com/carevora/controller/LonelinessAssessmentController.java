package com.carevora.controller;

import com.carevora.dto.ApiResponse;
import com.carevora.dto.loneliness.*;
import com.carevora.security.ResidentAccessControlService;
import com.carevora.service.LonelinessAssessmentService;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import lombok.RequiredArgsConstructor;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.*;

import java.time.LocalDate;
import java.util.List;

/**
 * REST API for the dedicated Loneliness Assessment module:
 *   - Daily Loneliness Check-in (Morning / Afternoon / Night rotating items)
 *   - Formal UCLA-3 Loneliness Assessment (Hughes et al., 2004)
 *
 * Strictly separate from Q1-Q10 Emotional Wellness Assessment and Social Audit endpoints.
 */
@RestController
@RequestMapping("/api/residents/{residentId}/loneliness")
@RequiredArgsConstructor
@Tag(name = "Loneliness Assessments", description = "Separate Daily Loneliness Check-in and Formal UCLA-3 Loneliness Assessment APIs")
public class LonelinessAssessmentController {

    private final LonelinessAssessmentService lonelinessService;
    private final ResidentAccessControlService accessControlService;

    @PostMapping("/daily-check-ins")
    @Operation(summary = "Submit a Morning, Afternoon, or Night Daily Loneliness Check-in for a resident")
    public ResponseEntity<ApiResponse<DailyLonelinessCheckInDto>> submitDailyCheckIn(
            @PathVariable Long residentId,
            @RequestBody DailyLonelinessCheckInRequest request
    ) {
        accessControlService.assertCanAccessResident(residentId);
        try {
            return ResponseEntity.ok(lonelinessService.submitDailyCheckIn(residentId, request));
        } catch (LonelinessAssessmentService.DuplicateSubmissionException ex) {
            return ResponseEntity.status(HttpStatus.CONFLICT)
                    .body(ApiResponse.error(ex.getMessage(), "DUPLICATE_CHECK_IN"));
        } catch (IllegalArgumentException ex) {
            return ResponseEntity.badRequest()
                    .body(ApiResponse.error(ex.getMessage(), "INVALID_CHECK_IN"));
        }
    }

    @GetMapping("/daily-check-ins")
    @Operation(summary = "Retrieve Daily Loneliness Check-in history for a resident")
    public ResponseEntity<ApiResponse<List<DailyLonelinessCheckInDto>>> getDailyCheckIns(
            @PathVariable Long residentId,
            @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate startDate,
            @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate endDate
    ) {
        accessControlService.assertCanAccessResident(residentId);
        return ResponseEntity.ok(lonelinessService.getDailyCheckInHistory(residentId, startDate, endDate));
    }

    @PostMapping("/ucla3")
    @Operation(summary = "Submit a Formal UCLA-3 Loneliness Assessment (Hughes et al., 2004)")
    public ResponseEntity<ApiResponse<Ucla3AssessmentDto>> submitFormalUcla3(
            @PathVariable Long residentId,
            @RequestBody Ucla3AssessmentRequest request,
            Authentication authentication
    ) {
        accessControlService.assertCanAccessResident(residentId);
        String actor = authentication != null ? authentication.getName() : null;
        try {
            return ResponseEntity.ok(lonelinessService.submitFormalUcla3(residentId, request, actor));
        } catch (LonelinessAssessmentService.DuplicateSubmissionException ex) {
            return ResponseEntity.status(HttpStatus.CONFLICT)
                    .body(ApiResponse.error(ex.getMessage(), "DUPLICATE_UCLA3"));
        } catch (IllegalArgumentException ex) {
            return ResponseEntity.badRequest()
                    .body(ApiResponse.error(ex.getMessage(), "INVALID_UCLA3"));
        }
    }

    @GetMapping("/ucla3")
    @Operation(summary = "Retrieve Formal UCLA-3 Loneliness Assessment history for a resident")
    public ResponseEntity<ApiResponse<List<Ucla3AssessmentDto>>> getFormalUcla3History(
            @PathVariable Long residentId
    ) {
        accessControlService.assertCanAccessResident(residentId);
        return ResponseEntity.ok(lonelinessService.getFormalUcla3History(residentId));
    }

    @GetMapping("/summary")
    @Operation(summary = "Retrieve separate Formal UCLA-3 and Daily Loneliness Check-in summary for a resident")
    public ResponseEntity<ApiResponse<ResidentLonelinessSummaryDto>> getSummary(
            @PathVariable Long residentId,
            @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate date
    ) {
        accessControlService.assertCanAccessResident(residentId);
        return ResponseEntity.ok(lonelinessService.getResidentLonelinessSummary(residentId, date));
    }
}
