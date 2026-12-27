package com.carevora.repository;

import com.carevora.entity.DailyLonelinessCheckIn;
import org.springframework.data.jpa.repository.JpaRepository;

import java.time.LocalDate;
import java.util.List;
import java.util.Optional;

public interface DailyLonelinessCheckInRepository extends JpaRepository<DailyLonelinessCheckIn, Long> {

    Optional<DailyLonelinessCheckIn> findByResidentIdAndCheckInDateAndTimeSlot(
            Long residentId,
            LocalDate checkInDate,
            String timeSlot
    );

    List<DailyLonelinessCheckIn> findByResidentIdOrderByCheckInDateDescUpdatedAtDesc(Long residentId);

    List<DailyLonelinessCheckIn> findByResidentIdAndCheckInDateBetweenOrderByCheckInDateDescUpdatedAtDesc(
            Long residentId,
            LocalDate startDate,
            LocalDate endDate
    );
}
