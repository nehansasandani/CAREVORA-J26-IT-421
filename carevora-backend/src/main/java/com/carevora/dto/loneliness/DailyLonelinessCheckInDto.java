package com.carevora.dto.loneliness;

import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Data;
import lombok.NoArgsConstructor;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;

@Data
@Builder
@NoArgsConstructor
@AllArgsConstructor
public class DailyLonelinessCheckInDto {
    private Long id;
    private Long residentId;
    private LocalDate checkInDate;
    private String timeSlot;
    private String completionStatus; // COMPLETED, INCOMPLETE
    private Integer answeredCount;
    private Integer totalQuestions;
    private Integer totalScore; // 0..6 when COMPLETED, null when INCOMPLETE
    private Double normalizedScore; // 0..100 linear scaling when COMPLETED, null when INCOMPLETE
    private String label; // "Daily Loneliness Check-in" (non-diagnostic custom check-in)
    private List<ItemResponse> responses;
    private LocalDateTime updatedAt;

    @Data
    @Builder
    @NoArgsConstructor
    @AllArgsConstructor
    public static class ItemResponse {
        private String questionId;
        private String responseOption;
        private Integer itemScore;
        private Boolean reverseScored;
        private String completionStatus;
    }
}
