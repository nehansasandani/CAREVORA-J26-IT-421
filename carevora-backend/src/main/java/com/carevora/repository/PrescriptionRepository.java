package com.carevora.repository;

import com.carevora.entity.PrescriptionEntity;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.stereotype.Repository;

import java.util.List;

@Repository
public interface PrescriptionRepository extends JpaRepository<PrescriptionEntity, Long> {

    @Query("SELECT p FROM PrescriptionEntity p JOIN FETCH p.resident r ORDER BY p.createdAt DESC")
    List<PrescriptionEntity> findAllWithResident();

    @Query("SELECT p FROM PrescriptionEntity p JOIN FETCH p.resident r WHERE r.elderHome.id = :homeId ORDER BY p.createdAt DESC")
    List<PrescriptionEntity> findByElderHomeIdWithResident(@Param("homeId") Long homeId);

    @Query("SELECT p FROM PrescriptionEntity p JOIN FETCH p.resident r WHERE r.id = :residentId ORDER BY p.createdAt DESC")
    List<PrescriptionEntity> findByResidentIdWithResident(@Param("residentId") Long residentId);
}
