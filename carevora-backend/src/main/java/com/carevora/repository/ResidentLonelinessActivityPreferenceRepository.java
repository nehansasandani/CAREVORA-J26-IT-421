package com.carevora.repository;

import com.carevora.entity.ResidentLonelinessActivityPreference;
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;
import java.util.Optional;

public interface ResidentLonelinessActivityPreferenceRepository
        extends JpaRepository<ResidentLonelinessActivityPreference, Long> {

    List<ResidentLonelinessActivityPreference> findByResidentIdOrderByUpdatedAtDesc(Long residentId);

    Optional<ResidentLonelinessActivityPreference> findByResidentIdAndCatalogActivityId(
            Long residentId,
            Long catalogActivityId
    );
}
