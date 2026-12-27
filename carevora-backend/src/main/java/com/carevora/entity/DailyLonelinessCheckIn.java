package com.carevora.entity;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import jakarta.persistence.*;
import lombok.*;
import org.hibernate.annotations.CreationTimestamp;
import org.hibernate.annotations.UpdateTimestamp;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.List;

/**
 * Stores a resident's rotating Daily Loneliness Check-in session (Morning / Afternoon / Night).
 *
 * NOTE: Daily Loneliness Check-in questions are proposed CAREVORA daily check-in items
 * designed to reduce repetition fatigue. They are strictly separate from the formal
 * validated UCLA-3 Loneliness Scale and must not be merged with UCLA-3 scores.
 */
@Entity
@Table(
        name = "daily_loneliness_check_ins",
        uniqueConstraints = @UniqueConstraint(
                name = "uk_daily_loneliness_resident_date_slot",
                columnNames = {"resident_id", "check_in_date", "time_slot"}
        )
)
@Getter
@Setter
@NoArgsConstructor
@AllArgsConstructor
@Builder
@JsonIgnoreProperties({"hibernateLazyInitializer", "handler"})
public class DailyLonelinessCheckIn {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "resident_id", nullable = false)
    @JsonIgnoreProperties({"hibernateLazyInitializer", "handler"})
    private Resident resident;

    @Column(name = "check_in_date", nullable = false)
    private LocalDate checkInDate;

    @Column(name = "time_slot", nullable = false, length = 20)
    private String timeSlot; // MORNING, AFTERNOON, NIGHT

    @Column(name = "completion_status", nullable = false, length = 20)
    private String completionStatus; // COMPLETED, INCOMPLETE

    /**
     * Sum of item scores (0..6) when all 3 items are answered; null when INCOMPLETE.
     * Never automatically assigned 0 on missing responses.
     */
    @Column(name = "total_score")
    private Integer totalScore;

    /**
     * Linearly scaled 0..100 display indicator ((totalScore / 6.0) * 100) when COMPLETED;
     * null when INCOMPLETE. Not a clinical probability.
     */
    @Column(name = "normalized_score")
    private Double normalizedScore;

    @Column(name = "answered_count", nullable = false)
    @Builder.Default
    private Integer answeredCount = 0;

    @OneToMany(mappedBy = "checkIn", cascade = CascadeType.ALL, orphanRemoval = true, fetch = FetchType.EAGER)
    @Builder.Default
    private List<DailyLonelinessCheckInResponse> responses = new ArrayList<>();

    @CreationTimestamp
    @Column(name = "created_at", updatable = false)
    private LocalDateTime createdAt;

    @UpdateTimestamp
    @Column(name = "updated_at")
    private LocalDateTime updatedAt;
}
