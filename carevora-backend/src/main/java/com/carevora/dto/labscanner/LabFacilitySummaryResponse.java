package com.carevora.dto.labscanner;

import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Data;
import lombok.NoArgsConstructor;

import java.time.LocalDateTime;
import java.util.List;
import java.util.Map;

@Data
@Builder
@NoArgsConstructor
@AllArgsConstructor
public class LabFacilitySummaryResponse {
    private int totalResidents;
    private int scannedResidents;
    private int totalReports;
    private Double averageWellnessScore;
    private int lowRiskCount;
    private int watchRiskCount;
    private int highRiskCount;
    private int criticalRiskCount;
    private Map<String, Integer> abnormalBiomarkerCounts;
    private List<ResidentLabSnapshot> residentSnapshots;

    @Data
    @Builder
    @NoArgsConstructor
    @AllArgsConstructor
    public static class ResidentLabSnapshot {
        private Long residentId;
        private String residentName;
        private String roomNumber;
        private Long latestReportId;
        private Double wellnessScore;
        private String overallRiskTier;
        private String glycemicTier;
        private String cardiovascularTier;
        private String liverTier;
        private String kidneyTier;
        private Integer abnormalCount;
        private Boolean criticalAlertTriggered;
        private LocalDateTime lastScannedAt;
    }
}
