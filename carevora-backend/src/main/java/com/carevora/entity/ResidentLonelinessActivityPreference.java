package com.carevora.entity;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import jakarta.persistence.*;
import lombok.*;
import org.hibernate.annotations.UpdateTimestamp;

import java.time.LocalDateTime;

/**
 * Explicit resident activity preference record.
 * Never populated with guessed or age-assumed values; recorded only from
 * resident choice or explicit caregiver observation.
 */
@Entity
@Table(
        name = "resident_loneliness_activity_preferences",
        uniqueConstraints = @UniqueConstraint(
                name = "uk_res_loneliness_pref_resident_activity",
                columnNames = {"resident_id", "catalog_activity_id"}
        )
)
@Getter
@Setter
@NoArgsConstructor
@AllArgsConstructor
@Builder
@JsonIgnoreProperties({"hibernateLazyInitializer", "handler"})
public class ResidentLonelinessActivityPreference {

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

    /** ENJOYS, OPEN_TO_TRY, PREFERS_NOT, NEEDS_ASSISTANCE */
    @Column(name = "preference_level", nullable = false, length = 30)
    private String preferenceLevel;

    /** MORNING, AFTERNOON, NIGHT, ANY */
    @Column(name = "preferred_time_slot", nullable = false, length = 20)
    @Builder.Default
    private String preferredTimeSlot = "ANY";

    /** ELDER_STATED or CAREGIVER_RECORDED */
    @Column(name = "source", nullable = false, length = 30)
    private String source;

    @Column(name = "notes", length = 300)
    private String notes;

    @Column(name = "updated_by_user_id")
    private Long updatedByUserId;

    @UpdateTimestamp
    @Column(name = "updated_at")
    private LocalDateTime updatedAt;
}
