package com.carevora.dto.loneliness;

import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Data;
import lombok.NoArgsConstructor;

import java.time.LocalDate;
import java.util.Map;

@Data
@Builder
@NoArgsConstructor
@AllArgsConstructor
public class DailyLonelinessCheckInRequest {
    /** Optional date; defaults to today on server if omitted. */
    private LocalDate checkInDate;

    /** MORNING, AFTERNOON, or NIGHT. */
    private String timeSlot;

    /**
     * Map of questionId (e.g. M1, M2, M3) -> response option (RARELY, SOMETIMES, OFTEN).
     * Null or omitted answers are recorded as unanswered (INCOMPLETE), never scored as 0.
     */
    private Map<String, String> responses;

    /** Explicit reassessment flag; defaults to false (prevents duplicate completed submissions). */
    @Builder.Default
    private Boolean allowReassessment = false;
}
