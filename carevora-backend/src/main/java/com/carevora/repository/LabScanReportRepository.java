package com.carevora.repository;

import com.carevora.entity.LabScanReport;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

import java.util.List;
import java.util.Optional;

@Repository
public interface LabScanReportRepository extends JpaRepository<LabScanReport, Long> {

    List<LabScanReport> findByResidentIdOrderByCreatedAtDesc(Long residentId);

    Optional<LabScanReport> findFirstByResidentIdOrderByCreatedAtDesc(Long residentId);

    List<LabScanReport> findAllByOrderByCreatedAtDesc();
}
