package com.carevora.entity;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import jakarta.persistence.*;
import lombok.*;
import org.hibernate.annotations.CreationTimestamp;

import java.time.LocalDateTime;

/**
 * Post-activity feedback record strictly separated from validated loneliness
 * assessment scores.
 *
 * Feedback options:
 *   - ENJOYED_ACTIVITY ("I enjoyed this activity")
 *   - FEEL_MORE_CONNECTED ("I feel more connected")
 *   - FEEL_A_LITTLE_BETTER ("I feel a little better")
 *   - NO_NOTICEABLE_CHANGE ("No noticeable change")
 *   - DID_NOT_ENJOY ("I did not enjoy this activity")
 *
 * Never modifies DailyLonelinessCheckIn, FormalUclaLonelinessAssessment,
 * or RALPA 149-feature ML inputs.
 */
@Entity
@Table(name = "loneliness_activity_feedbacks")
@Getter
@Setter
@NoArgsConstructor
@AllArgsConstructor
@Builder
@JsonIgnoreProperties({"hibernateLazyInitializer", "handler"})
public class LonelinessActivityFeedback {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "scheduled_activity_id", nullable = false)
    @JsonIgnoreProperties({"hibernateLazyInitializer", "handler"})
    private LonelinessScheduledActivity scheduledActivity;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "resident_id", nullable = false)
    @JsonIgnoreProperties({"hibernateLazyInitializer", "handler"})
    private Resident resident;

    /** ENJOYED_ACTIVITY, FEEL_MORE_CONNECTED, FEEL_A_LITTLE_BETTER, NO_NOTICEABLE_CHANGE, DID_NOT_ENJOY */
    @Column(name = "elder_feedback_option", nullable = false, length = 36)
    private String elderFeedbackOption;

    @Column(name = "elder_optional_note", length = 350)
    private String elderOptionalNote;

    /** Optional caregiver-recorded observation of resident's response (staff-only). */
    @Column(name = "caregiver_observed_response", length = 450)
    private String caregiverObservedResponse;

    @Column(name = "submitted_by_user_id")
    private Long submittedByUserId;

    /** ELDER or CAREGIVER */
    @Column(name = "submitted_by_role", nullable = false, length = 24)
    private String submittedByRole;

    @CreationTimestamp
    @Column(name = "created_at", updatable = false)
    private LocalDateTime createdAt;
}
