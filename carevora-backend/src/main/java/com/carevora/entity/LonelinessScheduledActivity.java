package com.carevora.entity;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import jakarta.persistence.*;
import lombok.*;
import org.hibernate.annotations.CreationTimestamp;
import org.hibernate.annotations.UpdateTimestamp;

import java.time.LocalDate;
import java.time.LocalDateTime;

/**
 * Approved, caregiver-scheduled, or elder-chosen personalized activity record
 * shared across both dashboards via role-appropriate DTO projections.
 */
@Entity
@Table(name = "loneliness_scheduled_activities")
@Getter
@Setter
@NoArgsConstructor
@AllArgsConstructor
@Builder
@JsonIgnoreProperties({"hibernateLazyInitializer", "handler"})
public class LonelinessScheduledActivity {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "resident_id", nullable = false)
    @JsonIgnoreProperties({"hibernateLazyInitializer", "handler"})
    private Resident resident;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "recommendation_id")
    @JsonIgnoreProperties({"hibernateLazyInitializer", "handler"})
    private LonelinessActivityRecommendation recommendation;

    @ManyToOne(fetch = FetchType.EAGER)
    @JoinColumn(name = "catalog_activity_id", nullable = false)
    @JsonIgnoreProperties({"hibernateLazyInitializer", "handler"})
    private LonelinessActivityCatalogItem catalogActivity;

    @Column(name = "scheduled_date", nullable = false)
    private LocalDate scheduledDate;

    /** MORNING, AFTERNOON, NIGHT */
    @Column(name = "time_slot", nullable = false, length = 20)
    private String timeSlot;

    @Column(name = "planned_time_label", length = 40)
    private String plannedTimeLabel;

    @Column(name = "planned_duration_minutes", nullable = false)
    @Builder.Default
    private Integer plannedDurationMinutes = 20;

    /** CAREGIVER_APPROVED, CAREGIVER_ASSIGNED, ELDER_CHOSEN, NEXT_DAY_PLAN */
    @Column(name = "origin_type", nullable = false, length = 30)
    @Builder.Default
    private String originType = "CAREGIVER_APPROVED";

    @Column(name = "created_by_user_id")
    private Long createdByUserId;

    /** Staff-only facilitation instruction (never returned in Elder DTOs). */
    @Column(name = "caregiver_instruction_note", length = 450)
    private String caregiverInstructionNote;

    /** Warm optional note visible to the Elder. */
    @Column(name = "elder_friendly_note", length = 350)
    private String elderFriendlyNote;

    /** AWAITING_ELDER, ACCEPTED, DECLINED */
    @Column(name = "elder_choice_status", nullable = false, length = 24)
    @Builder.Default
    private String elderChoiceStatus = "AWAITING_ELDER";

    @Column(name = "elder_declined_note", length = 300)
    private String elderDeclinedNote;

    @Column(name = "elder_responded_at")
    private LocalDateTime elderRespondedAt;

    /** SCHEDULED, IN_PROGRESS, COMPLETED, SKIPPED, DECLINED */
    @Column(name = "activity_status", nullable = false, length = 24)
    @Builder.Default
    private String activityStatus = "SCHEDULED";

    @CreationTimestamp
    @Column(name = "created_at", updatable = false)
    private LocalDateTime createdAt;

    @UpdateTimestamp
    @Column(name = "updated_at")
    private LocalDateTime updatedAt;
}
