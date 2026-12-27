package com.carevora.repository;

import com.carevora.entity.LonelinessDailyCareSummary;
import org.springframework.data.jpa.repository.JpaRepository;

import java.time.LocalDate;
import java.util.List;
import java.util.Optional;

public interface LonelinessDailyCareSummaryRepository
        extends JpaRepository<LonelinessDailyCareSummary, Long> {

    Optional<LonelinessDailyCareSummary> findByResidentIdAndSummaryDate(
            Long residentId,
            LocalDate summaryDate
    );

    List<LonelinessDailyCareSummary> findByResidentIdOrderBySummaryDateDesc(Long residentId);
}
