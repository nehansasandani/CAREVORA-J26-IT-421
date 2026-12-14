package com.carevora.entity;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import jakarta.persistence.*;
import lombok.*;
import org.hibernate.annotations.CreationTimestamp;

import java.time.LocalDateTime;

/**
 * Independent persisted record of an OCR-scanned clinical laboratory report
 * and its Hybrid Clinical + ML risk & recommendation analysis.
 */
@Entity
@Table(name = "lab_scan_reports", indexes = {
        @Index(name = "idx_lab_scan_resident_created", columnList = "resident_id,created_at")
})
@Getter
@Setter
@NoArgsConstructor
@AllArgsConstructor
@Builder
@JsonIgnoreProperties({"hibernateLazyInitializer", "handler"})
public class LabScanReport {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "resident_id", nullable = false)
    @JsonIgnoreProperties({"hibernateLazyInitializer", "handler"})
    private Resident resident;

    @Column(name = "scanned_by", length = 120)
    private String scannedBy;

    @Column(name = "source_file_name", length = 200)
    private String sourceFileName;

    @Column(name = "engine_version", length = 60)
    private String engineVersion;

    @Lob
    @Column(name = "biomarkers_json", columnDefinition = "LONGTEXT")
    private String biomarkersJson;

    @Lob
    @Column(name = "analysis_json", columnDefinition = "LONGTEXT")
    private String analysisJson;

    @Column(name = "overall_wellness_score")
    private Double overallWellnessScore;

    @Column(name = "overall_risk_tier", length = 20)
    private String overallRiskTier; // LOW | WATCH | HIGH | CRITICAL

    @Column(name = "glycemic_tier", length = 20)
    private String glycemicTier;

    @Column(name = "cardiovascular_tier", length = 20)
    private String cardiovascularTier;

    @Column(name = "liver_tier", length = 20)
    private String liverTier;

    @Column(name = "kidney_tier", length = 20)
    private String kidneyTier;

    @Column(name = "abnormal_count")
    private Integer abnormalCount;

    @Column(name = "critical_alert_triggered", nullable = false)
    @Builder.Default
    private Boolean criticalAlertTriggered = false;

    @CreationTimestamp
    @Column(name = "created_at", updatable = false)
    private LocalDateTime createdAt;
}
