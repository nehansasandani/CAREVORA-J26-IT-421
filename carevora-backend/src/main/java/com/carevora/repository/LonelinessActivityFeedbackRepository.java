package com.carevora.repository;

import com.carevora.entity.LonelinessActivityFeedback;
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;

public interface LonelinessActivityFeedbackRepository
        extends JpaRepository<LonelinessActivityFeedback, Long> {

    List<LonelinessActivityFeedback> findByScheduledActivityIdOrderByCreatedAtDesc(Long scheduledActivityId);

    List<LonelinessActivityFeedback> findByResidentIdOrderByCreatedAtDesc(Long residentId);
}
