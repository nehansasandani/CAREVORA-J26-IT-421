package com.carevora.dto.labscanner;

import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Data;
import lombok.NoArgsConstructor;

import java.time.LocalDateTime;
import java.util.Map;

@Data
@Builder
@NoArgsConstructor
@AllArgsConstructor
public class LabScanReportResponse {
    private Long id;
    private Long residentId;
    private String residentName;
    private String roomNumber;
    private String scannedBy;
    private String sourceFileName;
    private String engineVersion;
    private Double overallWellnessScore;
    private String overallRiskTier;
    private String glycemicTier;
    private String cardiovascularTier;
    private String liverTier;
    private String kidneyTier;
    private Integer abnormalCount;
    private Boolean criticalAlertTriggered;
    private Map<String, Object> biomarkers;
    private Map<String, Object> analysis;
    private LocalDateTime createdAt;
}
