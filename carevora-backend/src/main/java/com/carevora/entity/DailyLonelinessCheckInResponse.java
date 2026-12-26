package com.carevora.entity;

import com.fasterxml.jackson.annotation.JsonIgnore;
import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import jakarta.persistence.*;
import lombok.*;

import java.time.LocalDate;

/**
 * Individual question-level response row for a Daily Loneliness Check-in.
 */
@Entity
@Table(
        name = "daily_loneliness_check_in_responses",
        uniqueConstraints = @UniqueConstraint(
                name = "uk_daily_loneliness_response_item",
                columnNames = {"resident_id", "check_in_date", "time_slot", "question_id"}
        )
)
@Getter
@Setter
@NoArgsConstructor
@AllArgsConstructor
@Builder
@JsonIgnoreProperties({"hibernateLazyInitializer", "handler"})
public class DailyLonelinessCheckInResponse {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "check_in_id", nullable = false)
    @JsonIgnore
    private DailyLonelinessCheckIn checkIn;

    @Column(name = "resident_id", nullable = false)
    private Long residentId;

    @Column(name = "question_id", nullable = false, length = 20)
    private String questionId; // M1, M2, M3, A1, A2, A3, N1, N2, N3

    @Column(name = "check_in_date", nullable = false)
    private LocalDate checkInDate;

    @Column(name = "time_slot", nullable = false, length = 20)
    private String timeSlot; // MORNING, AFTERNOON, NIGHT

    @Column(name = "response_option", length = 20)
    private String responseOption; // RARELY, SOMETIMES, OFTEN (nullable if unanswered)

    @Column(name = "item_score")
    private Integer itemScore; // 0, 1, or 2 (higher = greater loneliness signal; null if unanswered)

    @Column(name = "reverse_scored", nullable = false)
    private Boolean reverseScored;

    @Column(name = "completion_status", nullable = false, length = 20)
    private String completionStatus; // COMPLETED, INCOMPLETE
}
