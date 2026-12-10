package com.carevora.entity;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import jakarta.persistence.*;
import lombok.*;
import org.hibernate.annotations.CreationTimestamp;
import org.hibernate.annotations.UpdateTimestamp;

import java.time.LocalDate;
import java.time.LocalDateTime;

@Entity
@Table(name = "dana_bookings")
@Getter
@Setter
@NoArgsConstructor
@AllArgsConstructor
@Builder
@JsonIgnoreProperties({"hibernateLazyInitializer", "handler"})
public class DanaBooking {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(name = "elder_home_id", nullable = false)
    private Long elderHomeId;

    @Column(name = "donor_name", nullable = false, length = 160)
    private String donorName;

    @Column(nullable = false, length = 40)
    private String phone;

    @Column(name = "occasion_or_group", length = 240)
    @Builder.Default
    private String occasionOrGroup = "";

    @Column(name = "booking_date", nullable = false)
    private LocalDate bookingDate;

    @Column(name = "meal_type", nullable = false, length = 30)
    private String mealType;

    @Column(name = "resident_count", nullable = false)
    @Builder.Default
    private Integer residentCount = 1;

    @Column(name = "items_json", columnDefinition = "LONGTEXT")
    @Builder.Default
    private String itemsJson = "[]";

    @Column(name = "dietary_note", length = 500)
    @Builder.Default
    private String dietaryNote = "";

    @Column(name = "reminder_sent", nullable = false)
    @Builder.Default
    private Boolean reminderSent = false;

    @Column(name = "reminder_call_time", length = 60)
    private String reminderCallTime;

    @Column(name = "is_completed", nullable = false)
    @Builder.Default
    private Boolean isCompleted = false;

    @Column(name = "created_by", length = 120)
    private String createdBy;

    @CreationTimestamp
    @Column(name = "created_at", updatable = false)
    private LocalDateTime createdAt;

    @UpdateTimestamp
    @Column(name = "updated_at")
    private LocalDateTime updatedAt;
}
