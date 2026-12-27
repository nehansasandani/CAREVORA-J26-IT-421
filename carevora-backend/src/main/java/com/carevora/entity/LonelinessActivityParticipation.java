package com.carevora.entity;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import jakarta.persistence.*;
import lombok.*;
import org.hibernate.annotations.UpdateTimestamp;

import java.time.LocalDateTime;

/**
 * Execution, completion time, actual duration, participation level, skipped
 * reason, and caregiver observations for a scheduled loneliness intervention activity.
 */
@Entity
@Table(name = "loneliness_activity_participations")
@Getter
@Setter
@NoArgsConstructor
@AllArgsConstructor
@Builder
@JsonIgnoreProperties({"hibernateLazyInitializer", "handler"})
public class LonelinessActivityParticipation {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @OneToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "scheduled_activity_id", nullable = false, unique = true)
    @JsonIgnoreProperties({"hibernateLazyInitializer", "handler"})
    private LonelinessScheduledActivity scheduledActivity;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "resident_id", nullable = false)
    @JsonIgnoreProperties({"hibernateLazyInitializer", "handler"})
    private Resident resident;

    @Column(name = "started_at")
    private LocalDateTime startedAt;

    @Column(name = "completed_at")
    private LocalDateTime completedAt;

    @Column(name = "actual_duration_minutes")
    private Integer actualDurationMinutes;

    /** FULL, MODERATE, BRIEF, ASSISTED, NOT_PARTICIPATED */
    @Column(name = "participation_level", length = 24)
    private String participationLevel;

    /** RESIDENT_RESTING, DECLINED_PREFERENCE, MEDICAL_APPOINTMENT, FAMILY_VISIT, STAFF_RESCHEDULED, OTHER */
    @Column(name = "skipped_reason_code", length = 40)
    private String skippedReasonCode;

    @Column(name = "skipped_reason_detail", length = 350)
    private String skippedReasonDetail;

    /** Staff-only clinical/caregiver observation (never sent to Elder endpoints). */
    @Column(name = "caregiver_observations", length = 600)
    private String caregiverObservations;

    @Column(name = "recorded_by_user_id")
    private Long recordedByUserId;

    @Column(name = "recorded_by_role", length = 24)
    private String recordedByRole;

    @UpdateTimestamp
    @Column(name = "updated_at")
    private LocalDateTime updatedAt;
}
