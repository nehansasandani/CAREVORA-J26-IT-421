package com.carevora.dto.loneliness;

import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Data;
import lombok.NoArgsConstructor;

import java.time.LocalDate;
import java.util.List;
import java.util.Map;

/**
 * Aggregated resident loneliness view keeping Formal UCLA-3 Loneliness Assessment
 * and Daily Loneliness Check-in strictly separate (never combined or fabricated).
 */
@Data
@Builder
@NoArgsConstructor
@AllArgsConstructor
public class ResidentLonelinessSummaryDto {
    private Long residentId;
    private Ucla3AssessmentDto latestFormalUcla3;
    private List<Ucla3AssessmentDto> formalUcla3History;
    private Integer ucla3FrequencyDays;
    private LocalDate nextRecommendedUcla3Date;
    private Boolean ucla3Due;

    /** Today's daily check-in status keyed by MORNING, AFTERNOON, NIGHT. */
    private Map<String, DailyLonelinessCheckInDto> todayCheckIns;
    private List<DailyLonelinessCheckInDto> dailyCheckInHistory;

    /** Transparent status note on RALPA separation (preserves trained 149-feature schema). */
    private String ralpaIntegrationStatus;
}
