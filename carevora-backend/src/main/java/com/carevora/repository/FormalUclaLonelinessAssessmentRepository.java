package com.carevora.repository;

import com.carevora.entity.FormalUclaLonelinessAssessment;
import org.springframework.data.jpa.repository.JpaRepository;

import java.time.LocalDate;
import java.util.List;
import java.util.Optional;

public interface FormalUclaLonelinessAssessmentRepository extends JpaRepository<FormalUclaLonelinessAssessment, Long> {

    List<FormalUclaLonelinessAssessment> findByResidentIdOrderByAssessedDateDescAssessedAtDesc(Long residentId);

    Optional<FormalUclaLonelinessAssessment> findTopByResidentIdAndCompletionStatusOrderByAssessedDateDescAssessedAtDesc(
            Long residentId,
            String completionStatus
    );

    boolean existsByResidentIdAndAssessedDateAndCompletionStatus(
            Long residentId,
            LocalDate assessedDate,
            String completionStatus
    );
}
