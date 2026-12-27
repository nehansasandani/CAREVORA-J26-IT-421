package com.carevora.entity;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import jakarta.persistence.*;
import lombok.*;
import org.hibernate.annotations.CreationTimestamp;

import java.time.LocalDateTime;

/**
 * Bilingual activity catalogue item for the Dual-Role Personalized Loneliness
 * Intervention & Activity Management System.
 *
 * Strictly additive entity — does not alter existing Assessment, Recommendation,
 * DailyLonelinessCheckIn, FormalUclaLonelinessAssessment, or ElderDailyActivity tables.
 */
@Entity
@Table(name = "loneliness_activity_catalogue")
@Getter
@Setter
@NoArgsConstructor
@AllArgsConstructor
@Builder
@JsonIgnoreProperties({"hibernateLazyInitializer", "handler"})
public class LonelinessActivityCatalogItem {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(name = "code", nullable = false, unique = true, length = 60)
    private String code;

    /** SOCIAL_INTERACTION, FAMILY_RELATIONSHIPS, PERSONAL_ENGAGEMENT */
    @Column(name = "domain", nullable = false, length = 40)
    private String domain;

    @Column(name = "title_en", nullable = false, length = 160)
    private String titleEn;

    @Column(name = "title_si", nullable = false, length = 200)
    private String titleSi;

    @Column(name = "elder_description_en", nullable = false, length = 450)
    private String elderDescriptionEn;

    @Column(name = "elder_description_si", nullable = false, length = 500)
    private String elderDescriptionSi;

    /** Caregiver-facing facilitation guidance (never exposed in Elder DTOs). */
    @Column(name = "caregiver_guidance_en", nullable = false, length = 500)
    private String caregiverGuidanceEn;

    @Column(name = "caregiver_guidance_si", nullable = false, length = 550)
    private String caregiverGuidanceSi;

    @Column(name = "default_duration_minutes", nullable = false)
    @Builder.Default
    private Integer defaultDurationMinutes = 20;

    /** Comma-separated risk tiers where this activity is suitable: LOW,MODERATE,HIGH */
    @Column(name = "suitable_risk_tiers", nullable = false, length = 40)
    @Builder.Default
    private String suitableRiskTiers = "LOW,MODERATE";

    @Column(name = "requires_companion_or_staff", nullable = false)
    @Builder.Default
    private Boolean requiresCompanionOrStaff = false;

    @Column(name = "icon_key", nullable = false, length = 40)
    @Builder.Default
    private String iconKey = "companion";

    @Column(name = "image_asset_path", length = 180)
    private String imageAssetPath;

    /** Optional in-app route for interactive digital activities (e.g. /dashboard/elder-music). */
    @Column(name = "in_app_route", length = 120)
    private String inAppRoute;

    @Column(name = "active", nullable = false)
    @Builder.Default
    private Boolean active = true;

    @CreationTimestamp
    @Column(name = "created_at", updatable = false)
    private LocalDateTime createdAt;
}
