package com.carevora.repository;

import com.carevora.entity.LonelinessActivityParticipation;
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;
import java.util.Optional;

public interface LonelinessActivityParticipationRepository
        extends JpaRepository<LonelinessActivityParticipation, Long> {

    Optional<LonelinessActivityParticipation> findByScheduledActivityId(Long scheduledActivityId);

    List<LonelinessActivityParticipation> findByResidentIdOrderByUpdatedAtDesc(Long residentId);
}
