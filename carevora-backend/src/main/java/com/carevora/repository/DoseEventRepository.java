package com.carevora.repository;

import com.carevora.entity.DoseEventEntity;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.stereotype.Repository;

import java.time.LocalDate;
import java.util.List;

@Repository
public interface DoseEventRepository extends JpaRepository<DoseEventEntity, Long> {

    @Query("SELECT d FROM DoseEventEntity d JOIN FETCH d.prescription p JOIN FETCH d.resident r ORDER BY d.doseDate DESC, d.id ASC")
    List<DoseEventEntity> findAllWithRefs();

    @Query("SELECT d FROM DoseEventEntity d JOIN FETCH d.prescription p JOIN FETCH d.resident r WHERE r.elderHome.id = :homeId ORDER BY d.doseDate DESC, d.id ASC")
    List<DoseEventEntity> findByElderHomeIdWithRefs(@Param("homeId") Long homeId);

    @Query("SELECT d FROM DoseEventEntity d JOIN FETCH d.prescription p JOIN FETCH d.resident r WHERE r.id = :residentId ORDER BY d.doseDate DESC, d.id ASC")
    List<DoseEventEntity> findByResidentIdWithRefs(@Param("residentId") Long residentId);

    List<DoseEventEntity> findByResidentIdAndDoseDateAndSlot(Long residentId, LocalDate doseDate, String slot);

    List<DoseEventEntity> findByPrescriptionIdAndStatus(Long prescriptionId, String status);
}
