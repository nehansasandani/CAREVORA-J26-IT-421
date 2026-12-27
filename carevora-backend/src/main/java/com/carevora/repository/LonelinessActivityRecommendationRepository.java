package com.carevora.repository;

import com.carevora.entity.LonelinessActivityRecommendation;
import org.springframework.data.jpa.repository.JpaRepository;

import java.time.LocalDate;
import java.util.List;
import java.util.Optional;

public interface LonelinessActivityRecommendationRepository
        extends JpaRepository<LonelinessActivityRecommendation, Long> {

    List<LonelinessActivityRecommendation> findByResidentIdAndRecommendationDateOrderByCreatedAtDesc(
            Long residentId,
            LocalDate recommendationDate
    );

    Optional<LonelinessActivityRecommendation> findByResidentIdAndRecommendationDateAndSourceTimeSlotAndCatalogActivityId(
            Long residentId,
            LocalDate recommendationDate,
            String sourceTimeSlot,
            Long catalogActivityId
    );
}
