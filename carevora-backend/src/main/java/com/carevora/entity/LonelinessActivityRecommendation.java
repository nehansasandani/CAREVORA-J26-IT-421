package com.carevora.entity;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import jakarta.persistence.*;
import lombok.*;
import org.hibernate.annotations.CreationTimestamp;

import java.time.LocalDate;
import java.time.LocalDateTime;

/**
 * Explainable personalized activity recommendation derived read-only from
 * saved Daily Loneliness Check-ins, contextual Formal UCLA-3 status, and
 * explicit resident preferences.
 */
@Entity
@Table(
        name = "loneliness_activity_recommendations",
        uniqueConstraints = @UniqueConstraint(
                name = "uk_loneliness_rec_res_date_slot_cat",
                columnNames = {"resident_id", "recommendation_date", "source_time_slot", "catalog_activity_id"}
        )
)
@Getter
@Setter
@NoArgsConstructor
@AllArgsConstructor
@Builder
@JsonIgnoreProperties({"hibernateLazyInitializer", "handler"})
public class LonelinessActivityRecommendation {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "resident_id", nullable = false)
    @JsonIgnoreProperties({"hibernateLazyInitializer", "handler"})
    private Resident resident;

    @ManyToOne(fetch = FetchType.EAGER)
    @JoinColumn(name = "catalog_activity_id", nullable = false)
    @JsonIgnoreProperties({"hibernateLazyInitializer", "handler"})
    private LonelinessActivityCatalogItem catalogActivity;

    @Column(name = "recommendation_date", nullable = false)
    private LocalDate recommendationDate;

    /** MORNING, AFTERNOON, NIGHT, NEXT_DAY_PLAN */
    @Column(name = "source_time_slot", nullable = false, length = 24)
    private String sourceTimeSlot;

    /** Read-only reference to DailyLonelinessCheckIn.id (never modifies assessment). */
    @Column(name = "source_daily_check_in_id")
    private Long sourceDailyCheckInId;

    @Column(name = "source_daily_score")
    private Integer sourceDailyScore;

    /** LOW, MODERATE, HIGH, CONTEXTUAL_UCLA3 */
    @Column(name = "source_daily_risk_tier", nullable = false, length = 24)
    private String sourceDailyRiskTier;

    /** Read-only reference to FormalUclaLonelinessAssessment.id. */
    @Column(name = "contextual_ucla3_id")
    private Long contextualUcla3Id;

    /** NOT_LONELY, LONELY, PENDING */
    @Column(name = "contextual_ucla3_category", length = 24)
    private String contextualUcla3Category;

    /** ROUTINE, RECOMMENDED, PROMPT_ATTENTION */
    @Column(name = "priority", nullable = false, length = 24)
    @Builder.Default
    private String priority = "RECOMMENDED";

    /** Caregiver-only explainable rationale (never sent to Elder endpoints). */
    @Column(name = "caregiver_rationale_en", nullable = false, length = 600)
    private String caregiverRationaleEn;

    @Column(name = "caregiver_rationale_si", nullable = false, length = 650)
    private String caregiverRationaleSi;

    /** Warm, non-clinical invitation message safe for Elder UI. */
    @Column(name = "elder_invitation_en", nullable = false, length = 450)
    private String elderInvitationEn;

    @Column(name = "elder_invitation_si", nullable = false, length = 500)
    private String elderInvitationSi;

    /** SUGGESTED, APPROVED, DISMISSED */
    @Column(name = "status", nullable = false, length = 24)
    @Builder.Default
    private String status = "SUGGESTED";

    @Column(name = "rule_trace_code", length = 80)
    private String ruleTraceCode;

    @CreationTimestamp
    @Column(name = "created_at", updatable = false)
    private LocalDateTime createdAt;
}
