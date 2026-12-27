package com.carevora.repository;

import com.carevora.entity.LonelinessScheduledActivity;
import org.springframework.data.jpa.repository.JpaRepository;

import java.time.LocalDate;
import java.util.List;

public interface LonelinessScheduledActivityRepository
        extends JpaRepository<LonelinessScheduledActivity, Long> {

    List<LonelinessScheduledActivity> findByResidentIdAndScheduledDateOrderByCreatedAtAsc(
            Long residentId,
            LocalDate scheduledDate
    );

    List<LonelinessScheduledActivity> findByResidentIdOrderByScheduledDateDescCreatedAtDesc(
            Long residentId
    );
}
