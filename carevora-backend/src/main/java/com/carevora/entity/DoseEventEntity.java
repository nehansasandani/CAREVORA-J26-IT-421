package com.carevora.entity;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import jakarta.persistence.*;
import lombok.*;

import java.time.LocalDate;
import java.time.LocalDateTime;

@Entity
@Table(name = "dose_events")
@Getter
@Setter
@NoArgsConstructor
@AllArgsConstructor
@Builder
@JsonIgnoreProperties({"hibernateLazyInitializer", "handler"})
public class DoseEventEntity {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "prescription_id", nullable = false)
    @JsonIgnoreProperties({"hibernateLazyInitializer", "handler"})
    private PrescriptionEntity prescription;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "resident_id", nullable = false)
    @JsonIgnoreProperties({"hibernateLazyInitializer", "handler"})
    private Resident resident;

    @Column(name = "dose_date", nullable = false)
    private LocalDate doseDate;

    @Column(name = "slot", nullable = false, length = 20)
    private String slot; // morning, afternoon, evening, night

    @Column(name = "status", nullable = false, length = 20)
    @Builder.Default
    private String status = "pending"; // pending, given, refused, held, missed

    @Column(name = "given_by", length = 120)
    private String givenBy;

    @Column(name = "given_at")
    private LocalDateTime givenAt;

    @Column(name = "note", length = 400)
    private String note;
}
