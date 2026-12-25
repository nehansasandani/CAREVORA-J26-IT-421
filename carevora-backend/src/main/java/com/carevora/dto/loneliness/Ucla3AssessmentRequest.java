package com.carevora.dto.loneliness;

import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Data;
import lombok.NoArgsConstructor;

import java.time.LocalDate;

@Data
@Builder
@NoArgsConstructor
@AllArgsConstructor
public class Ucla3AssessmentRequest {
    /** Optional date; defaults to today on server if omitted. */
    private LocalDate assessedDate;

    /** Q1: How often do you feel that you lack companionship? (1=Hardly ever, 2=Some of the time, 3=Often) */
    private Integer q1LackCompanionship;

    /** Q2: How often do you feel left out? (1=Hardly ever, 2=Some of the time, 3=Often) */
    private Integer q2FeelLeftOut;

    /** Q3: How often do you feel isolated from others? (1=Hardly ever, 2=Some of the time, 3=Often) */
    private Integer q3FeelIsolated;

    private String languageCode;
    private String notes;

    /** Explicit reassessment flag; defaults to false to enforce configured frequency / prevent duplicates. */
    @Builder.Default
    private Boolean allowReassessment = false;
}
