package com.carevora.entity;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import jakarta.persistence.*;
import lombok.*;
import org.hibernate.annotations.CreationTimestamp;

import java.time.LocalDate;
import java.time.LocalDateTime;

@Entity
@Table(name = "prescriptions")
@Getter
@Setter
@NoArgsConstructor
@AllArgsConstructor
@Builder
@JsonIgnoreProperties({"hibernateLazyInitializer", "handler"})
public class PrescriptionEntity {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "resident_id", nullable = false)
    @JsonIgnoreProperties({"hibernateLazyInitializer", "handler"})
    private Resident resident;

    @Column(name = "doctor_name", nullable = false, length = 120)
    private String doctorName;

    @Column(name = "entered_by", length = 120)
    private String enteredBy;

    @Column(name = "medicine_name", nullable = false, length = 160)
    private String medicineName;

    @Column(name = "strength", length = 60)
    private String strength;

    @Column(name = "form", length = 30)
    @Builder.Default
    private String form = "tablet";

    @Column(name = "dose_amount", length = 80)
    private String doseAmount;

    @Column(name = "morning_dose")
    @Builder.Default
    private Double morningDose = 0.0;

    @Column(name = "afternoon_dose")
    @Builder.Default
    private Double afternoonDose = 0.0;

    @Column(name = "evening_dose")
    @Builder.Default
    private Double eveningDose = 0.0;

    @Column(name = "night_dose")
    @Builder.Default
    private Double nightDose = 0.0;

    @Column(name = "meal_timing", length = 30)
    @Builder.Default
    private String mealTiming = "afterMeal";

    @Column(name = "start_date", nullable = false)
    private LocalDate startDate;

    @Column(name = "duration_days", nullable = false)
    @Builder.Default
    private Integer durationDays = 7;

    @Column(name = "end_date", nullable = false)
    private LocalDate endDate;

    @Column(name = "instructions", length = 500)
    private String instructions;

    @Column(name = "prescription_type", length = 30)
    @Builder.Default
    private String prescriptionType = "regular";

    @Column(name = "status", length = 30)
    @Builder.Default
    private String status = "active";

    @Column(name = "stop_reason", length = 300)
    private String stopReason;

    @CreationTimestamp
    @Column(name = "created_at", updatable = false)
    private LocalDateTime createdAt;
}
