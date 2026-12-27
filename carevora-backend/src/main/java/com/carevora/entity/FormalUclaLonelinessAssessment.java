package com.carevora.entity;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import jakarta.persistence.*;
import lombok.*;
import org.hibernate.annotations.CreationTimestamp;

import java.time.LocalDate;
import java.time.LocalDateTime;

/**
 * Formal Three-Item UCLA Loneliness Scale assessment (Hughes, Waite, Hawkley, & Cacioppo, 2004).
 *
 * Original items (1 = Hardly ever, 2 = Some of the time, 3 = Often):
 *   Q1: How often do you feel that you lack companionship?
 *   Q2: How often do you feel left out?
 *   Q3: How often do you feel isolated from others?
 *
 * Total raw score: 3 to 9 (only computed when all 3 items are answered; null when INCOMPLETE).
 * Standard research grouping: 3-5 = NOT_LONELY (below threshold), 6-9 = LONELY (elevated).
 * Linearly scaled 0-100 indicator: ((rawScore - 3) / 6.0) * 100.0 (not a clinical probability).
 */
@Entity
@Table(name = "formal_ucla3_loneliness_assessments")
@Getter
@Setter
@NoArgsConstructor
@AllArgsConstructor
@Builder
@JsonIgnoreProperties({"hibernateLazyInitializer", "handler"})
public class FormalUclaLonelinessAssessment {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "resident_id", nullable = false)
    @JsonIgnoreProperties({"hibernateLazyInitializer", "handler"})
    private Resident resident;

    @Column(name = "assessed_date", nullable = false)
    private LocalDate assessedDate;

    /** Q1: Lack companionship (1 = Hardly ever, 2 = Some of the time, 3 = Often). */
    @Column(name = "q1_lack_companionship")
    private Integer q1LackCompanionship;

    /** Q2: Feel left out (1 = Hardly ever, 2 = Some of the time, 3 = Often). */
    @Column(name = "q2_feel_left_out")
    private Integer q2FeelLeftOut;

    /** Q3: Feel isolated from others (1 = Hardly ever, 2 = Some of the time, 3 = Often). */
    @Column(name = "q3_feel_isolated")
    private Integer q3FeelIsolated;

    /** Sum of Q1 + Q2 + Q3 (range 3..9); null when INCOMPLETE. Never fabricated as 0. */
    @Column(name = "raw_score")
    private Integer rawScore;

    /** Linear transformation ((rawScore - 3) / 6.0) * 100.0; null when INCOMPLETE. */
    @Column(name = "normalized_indicator")
    private Double normalizedIndicator;

    /** NOT_LONELY (3-5), LONELY (6-9), or PENDING when INCOMPLETE. */
    @Column(name = "category", nullable = false, length = 24)
    private String category;

    @Column(name = "completion_status", nullable = false, length = 20)
    private String completionStatus; // COMPLETED, INCOMPLETE

    @Column(name = "language_code", length = 10)
    @Builder.Default
    private String languageCode = "en";

    @Column(name = "administered_by", length = 120)
    private String administeredBy;

    @Column(name = "notes", length = 500)
    private String notes;

    @CreationTimestamp
    @Column(name = "assessed_at", updatable = false)
    private LocalDateTime assessedAt;
}
