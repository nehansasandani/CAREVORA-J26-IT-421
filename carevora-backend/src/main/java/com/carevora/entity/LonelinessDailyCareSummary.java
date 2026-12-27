package com.carevora.entity;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import jakarta.persistence.*;
import lombok.*;
import org.hibernate.annotations.UpdateTimestamp;

import java.time.LocalDate;
import java.time.LocalDateTime;

/**
 * End-of-Day Caregiver Daily Care Summary distinguishing read-only loneliness
 * assessment trajectory from activity participation and feedback outcomes.
 *
 * Uses strictly non-causal observational phrasing and supports next-day care planning.
 */
@Entity
@Table(
        name = "loneliness_daily_care_summaries",
        uniqueConstraints = @UniqueConstraint(
                name = "uk_loneliness_daily_care_summary_res_date",
                columnNames = {"resident_id", "summary_date"}
        )
)
@Getter
@Setter
@NoArgsConstructor
@AllArgsConstructor
@Builder
@JsonIgnoreProperties({"hibernateLazyInitializer", "handler"})
public class LonelinessDailyCareSummary {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "resident_id", nullable = false)
    @JsonIgnoreProperties({"hibernateLazyInitializer", "handler"})
    private Resident resident;

    @Column(name = "summary_date", nullable = false)
    private LocalDate summaryDate;

    @Column(name = "morning_score_snapshot")
    private Integer morningScoreSnapshot;

    @Column(name = "afternoon_score_snapshot")
    private Integer afternoonScoreSnapshot;

    @Column(name = "night_score_snapshot")
    private Integer nightScoreSnapshot;

    @Column(name = "daily_avg_pct_snapshot")
    private Double dailyAvgPctSnapshot;

    @Column(name = "daily_risk_pattern", length = 120)
    private String dailyRiskPattern;

    @Column(name = "ucla3_raw_snapshot")
    private Integer ucla3RawSnapshot;

    @Column(name = "ucla3_category_snapshot", length = 24)
    private String ucla3CategorySnapshot;

    @Column(name = "activities_recommended_count", nullable = false)
    @Builder.Default
    private Integer activitiesRecommendedCount = 0;

    @Column(name = "activities_accepted_count", nullable = false)
    @Builder.Default
    private Integer activitiesAcceptedCount = 0;

    @Column(name = "activities_declined_count", nullable = false)
    @Builder.Default
    private Integer activitiesDeclinedCount = 0;

    @Column(name = "activities_completed_count", nullable = false)
    @Builder.Default
    private Integer activitiesCompletedCount = 0;

    @Column(name = "activities_skipped_count", nullable = false)
    @Builder.Default
    private Integer activitiesSkippedCount = 0;

    @Column(name = "observational_narrative_en", length = 800)
    private String observationalNarrativeEn;

    @Column(name = "observational_narrative_si", length = 850)
    private String observationalNarrativeSi;

    @Column(name = "caregiver_notes", length = 800)
    private String caregiverNotes;

    @Column(name = "suggested_follow_up", length = 500)
    private String suggestedFollowUp;

    @Column(name = "next_day_plan_notes", length = 600)
    private String nextDayPlanNotes;

    @Column(name = "reviewed_by_user_id")
    private Long reviewedByUserId;

    @UpdateTimestamp
    @Column(name = "reviewed_at")
    private LocalDateTime reviewedAt;
}
