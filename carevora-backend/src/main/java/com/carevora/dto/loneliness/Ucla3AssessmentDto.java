package com.carevora.dto.loneliness;

import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Data;
import lombok.NoArgsConstructor;

import java.time.LocalDate;
import java.time.LocalDateTime;

@Data
@Builder
@NoArgsConstructor
@AllArgsConstructor
public class Ucla3AssessmentDto {
    private Long id;
    private Long residentId;
    private LocalDate assessedDate;
    private Integer q1LackCompanionship;
    private Integer q2FeelLeftOut;
    private Integer q3FeelIsolated;
    private Integer rawScore; // 3..9 when COMPLETED, null when INCOMPLETE
    private Double normalizedIndicator; // ((rawScore - 3) / 6.0) * 100 when COMPLETED, null when INCOMPLETE
    private String category; // NOT_LONELY (3-5), LONELY (6-9), PENDING (incomplete)
    private String completionStatus; // COMPLETED, INCOMPLETE
    private String languageCode;
    private String administeredBy;
    private String notes;
    private String scaleName; // "UCLA-3 Loneliness Assessment (Hughes et al., 2004)"
    private String transformationNote;
    private LocalDateTime assessedAt;
}
