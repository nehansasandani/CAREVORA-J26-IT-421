package com.carevora.controller;

import com.carevora.dto.ApiResponse;
import com.carevora.dto.labscanner.LabAnalyzeRequest;
import com.carevora.dto.labscanner.LabFacilitySummaryResponse;
import com.carevora.dto.labscanner.LabScanReportResponse;
import com.carevora.service.LabScanService;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.multipart.MultipartFile;

import java.util.List;
import java.util.Map;

/**
 * Independent REST Controller for the Lab Report Scanner (OCR + Hybrid AI Risk & Recommendations).
 * Restricted to CAREGIVER, DOCTOR, and ADMIN roles (elders do not have access).
 */
@RestController
@RequestMapping("/api/lab-scanner")
@PreAuthorize("hasAnyRole('CAREGIVER', 'DOCTOR', 'ADMIN')")
@Tag(name = "Lab Report Scanner", description = "OCR lab report biomarker extraction, hybrid clinical + ML risk screening, and bilingual care recommendations")
public class LabScanController {

    private final LabScanService labScanService;

    public LabScanController(LabScanService labScanService) {
        this.labScanService = labScanService;
    }

    @PostMapping(value = "/ocr-extract", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    @Operation(summary = "Upload a lab report image (JPG/PNG/WEBP) or PDF to extract clinical biomarkers via OCR")
    public ResponseEntity<ApiResponse<Map<String, Object>>> extractOcr(
            @RequestParam("file") MultipartFile file
    ) {
        return ResponseEntity.ok(labScanService.extractOcr(file));
    }

    @PostMapping("/parse-text")
    @Operation(summary = "Parse raw or sample lab report text into structured clinical biomarkers")
    public ResponseEntity<ApiResponse<Map<String, Object>>> parseText(
            @RequestBody Map<String, String> body
    ) {
        return ResponseEntity.ok(labScanService.parseSampleText(body.get("raw_text")));
    }

    @GetMapping("/samples")
    @Operation(summary = "Retrieve built-in Sri Lankan sample lab reports for testing and demo")
    public ResponseEntity<ApiResponse<Map<String, Object>>> getSamples() {
        return ResponseEntity.ok(labScanService.getSamples());
    }

    @GetMapping("/model-info")
    @Operation(summary = "Hybrid Lab Risk ML ensemble metrics and OCR status")
    public ResponseEntity<ApiResponse<Map<String, Object>>> getModelInfo() {
        return ResponseEntity.ok(labScanService.getModelInfo());
    }

    @PostMapping("/residents/{residentId}/analyze")
    @Operation(summary = "Run Hybrid Clinical + ML risk evaluation on verified biomarkers and save report")
    public ResponseEntity<ApiResponse<LabScanReportResponse>> analyzeAndSave(
            @PathVariable Long residentId,
            @Valid @RequestBody LabAnalyzeRequest request
    ) {
        return ResponseEntity.ok(labScanService.analyzeAndSave(residentId, request));
    }

    @GetMapping("/residents/{residentId}/history")
    @Operation(summary = "Get a resident's saved Lab Report Scanner history (newest first)")
    public ResponseEntity<ApiResponse<List<LabScanReportResponse>>> getResidentHistory(
            @PathVariable Long residentId
    ) {
        return ResponseEntity.ok(labScanService.getResidentHistory(residentId));
    }

    @GetMapping("/residents/{residentId}/latest")
    @Operation(summary = "Get a resident's most recent Lab Report Scanner record")
    public ResponseEntity<ApiResponse<LabScanReportResponse>> getResidentLatest(
            @PathVariable Long residentId
    ) {
        return ResponseEntity.ok(labScanService.getResidentLatest(residentId));
    }

    @GetMapping("/facility-summary")
    @Operation(summary = "Facility-wide lab risk analytics summary across all residents")
    public ResponseEntity<ApiResponse<LabFacilitySummaryResponse>> getFacilitySummary() {
        return ResponseEntity.ok(labScanService.getFacilitySummary());
    }

    @DeleteMapping("/reports/{reportId}")
    @Operation(summary = "Delete a stored lab scan report")
    public ResponseEntity<ApiResponse<Void>> deleteReport(@PathVariable Long reportId) {
        return ResponseEntity.ok(labScanService.deleteReport(reportId));
    }
}
