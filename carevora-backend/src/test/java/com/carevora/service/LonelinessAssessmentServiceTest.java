package com.carevora.service;

import com.carevora.dto.ApiResponse;
import com.carevora.dto.loneliness.*;
import com.carevora.entity.DailyLonelinessCheckIn;
import com.carevora.entity.FormalUclaLonelinessAssessment;
import com.carevora.entity.Resident;
import com.carevora.repository.DailyLonelinessCheckInRepository;
import com.carevora.repository.FormalUclaLonelinessAssessmentRepository;
import com.carevora.repository.ResidentRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;

import java.time.LocalDate;
import java.util.List;
import java.util.Map;
import java.util.Optional;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.*;

@ExtendWith(MockitoExtension.class)
class LonelinessAssessmentServiceTest {

    @Mock
    private ResidentRepository residentRepository;
    @Mock
    private DailyLonelinessCheckInRepository dailyRepo;
    @Mock
    private FormalUclaLonelinessAssessmentRepository ucla3Repo;

    private LonelinessAssessmentService service;
    private Resident resident;

    @BeforeEach
    void setUp() {
        service = new LonelinessAssessmentService(residentRepository, dailyRepo, ucla3Repo);
        service.setUcla3FrequencyDays(7);
        resident = new Resident();
        resident.setId(42L);
    }

    @Test
    void dailyCheckIn_morningAfternoonNight_appliesPositiveAndReverseScoringIndependently() {
        when(residentRepository.findById(42L)).thenReturn(Optional.of(resident));
        when(dailyRepo.findByResidentIdAndCheckInDateAndTimeSlot(any(), any(), any()))
                .thenReturn(Optional.empty());
        when(dailyRepo.save(any(DailyLonelinessCheckIn.class))).thenAnswer(inv -> inv.getArgument(0));

        // Morning: M1=OFTEN(rev->0), M2=RARELY(dir->0), M3=OFTEN(rev->0) => total 0/6 (lowest loneliness)
        ApiResponse<DailyLonelinessCheckInDto> morning = service.submitDailyCheckIn(
                42L,
                DailyLonelinessCheckInRequest.builder()
                        .checkInDate(LocalDate.of(2026, 12, 25))
                        .timeSlot("MORNING")
                        .responses(Map.of("M1", "OFTEN", "M2", "RARELY", "M3", "OFTEN"))
                        .build()
        );
        assertEquals("COMPLETED", morning.getData().getCompletionStatus());
        assertEquals(0, morning.getData().getTotalScore());
        assertEquals(0.0, morning.getData().getNormalizedScore());

        // Afternoon: A1=RARELY(rev->2), A2=OFTEN(dir->2), A3=RARELY(rev->2) => total 6/6 (highest loneliness)
        ApiResponse<DailyLonelinessCheckInDto> afternoon = service.submitDailyCheckIn(
                42L,
                DailyLonelinessCheckInRequest.builder()
                        .checkInDate(LocalDate.of(2026, 12, 25))
                        .timeSlot("AFTERNOON")
                        .responses(Map.of("A1", "RARELY", "A2", "OFTEN", "A3", "RARELY"))
                        .build()
        );
        assertEquals("COMPLETED", afternoon.getData().getCompletionStatus());
        assertEquals(6, afternoon.getData().getTotalScore());
        assertEquals(100.0, afternoon.getData().getNormalizedScore());

        // Night: N1=SOMETIMES(rev->1), N2=SOMETIMES(dir->1), N3=OFTEN(rev->0) => total 2/6
        ApiResponse<DailyLonelinessCheckInDto> night = service.submitDailyCheckIn(
                42L,
                DailyLonelinessCheckInRequest.builder()
                        .checkInDate(LocalDate.of(2026, 12, 25))
                        .timeSlot("NIGHT")
                        .responses(Map.of("N1", "SOMETIMES", "N2", "SOMETIMES", "N3", "OFTEN"))
                        .build()
        );
        assertEquals("COMPLETED", night.getData().getCompletionStatus());
        assertEquals(2, night.getData().getTotalScore());
    }

    @Test
    void dailyCheckIn_incompleteResponses_neverAssignZeroScore() {
        when(residentRepository.findById(42L)).thenReturn(Optional.of(resident));
        when(dailyRepo.findByResidentIdAndCheckInDateAndTimeSlot(any(), any(), any()))
                .thenReturn(Optional.empty());
        when(dailyRepo.save(any(DailyLonelinessCheckIn.class))).thenAnswer(inv -> inv.getArgument(0));

        ApiResponse<DailyLonelinessCheckInDto> partial = service.submitDailyCheckIn(
                42L,
                DailyLonelinessCheckInRequest.builder()
                        .checkInDate(LocalDate.of(2026, 12, 25))
                        .timeSlot("MORNING")
                        .responses(Map.of("M1", "OFTEN"))
                        .build()
        );

        assertEquals("INCOMPLETE", partial.getData().getCompletionStatus());
        assertEquals(1, partial.getData().getAnsweredCount());
        assertNull(partial.getData().getTotalScore(), "Incomplete check-in must never default score to 0");
        assertNull(partial.getData().getNormalizedScore());
    }

    @Test
    void dailyCheckIn_duplicateCompletedSlot_throwsDuplicateException() {
        when(residentRepository.findById(42L)).thenReturn(Optional.of(resident));
        DailyLonelinessCheckIn existing = DailyLonelinessCheckIn.builder()
                .resident(resident)
                .checkInDate(LocalDate.of(2026, 12, 25))
                .timeSlot("MORNING")
                .completionStatus("COMPLETED")
                .totalScore(2)
                .build();
        when(dailyRepo.findByResidentIdAndCheckInDateAndTimeSlot(42L, LocalDate.of(2026, 12, 25), "MORNING"))
                .thenReturn(Optional.of(existing));

        assertThrows(LonelinessAssessmentService.DuplicateSubmissionException.class, () ->
                service.submitDailyCheckIn(
                        42L,
                        DailyLonelinessCheckInRequest.builder()
                                .checkInDate(LocalDate.of(2026, 12, 25))
                                .timeSlot("MORNING")
                                .responses(Map.of("M1", "OFTEN", "M2", "RARELY", "M3", "OFTEN"))
                                .build()
                )
        );
    }

    @Test
    void formalUcla3_scoresVerifiedHughes2004ScaleAndHandlesMissingDataSafely() {
        when(residentRepository.findById(42L)).thenReturn(Optional.of(resident));
        when(ucla3Repo.existsByResidentIdAndAssessedDateAndCompletionStatus(any(), any(), any()))
                .thenReturn(false);
        when(ucla3Repo.save(any(FormalUclaLonelinessAssessment.class))).thenAnswer(inv -> inv.getArgument(0));

        // Raw 3 (1+1+1) -> NOT_LONELY, 0.0 linear indicator
        Ucla3AssessmentDto low = service.submitFormalUcla3(
                42L,
                Ucla3AssessmentRequest.builder()
                        .assessedDate(LocalDate.of(2026, 12, 20))
                        .q1LackCompanionship(1)
                        .q2FeelLeftOut(1)
                        .q3FeelIsolated(1)
                        .build(),
                "caregiver@carevora.org"
        ).getData();
        assertEquals("COMPLETED", low.getCompletionStatus());
        assertEquals(3, low.getRawScore());
        assertEquals(0.0, low.getNormalizedIndicator());
        assertEquals("NOT_LONELY", low.getCategory());

        // Raw 7 (2+2+3) -> LONELY, 66.7 linear indicator
        Ucla3AssessmentDto elevated = service.submitFormalUcla3(
                42L,
                Ucla3AssessmentRequest.builder()
                        .assessedDate(LocalDate.of(2026, 12, 25))
                        .q1LackCompanionship(2)
                        .q2FeelLeftOut(2)
                        .q3FeelIsolated(3)
                        .build(),
                "caregiver@carevora.org"
        ).getData();
        assertEquals("COMPLETED", elevated.getCompletionStatus());
        assertEquals(7, elevated.getRawScore());
        assertEquals(66.7, elevated.getNormalizedIndicator());
        assertEquals("LONELY", elevated.getCategory());

        // Incomplete (missing Q3) -> INCOMPLETE, rawScore = null, category = PENDING (never 0)
        Ucla3AssessmentDto incomplete = service.submitFormalUcla3(
                42L,
                Ucla3AssessmentRequest.builder()
                        .assessedDate(LocalDate.of(2026, 12, 26))
                        .q1LackCompanionship(2)
                        .q2FeelLeftOut(3)
                        .q3FeelIsolated(null)
                        .build(),
                "caregiver@carevora.org"
        ).getData();
        assertEquals("INCOMPLETE", incomplete.getCompletionStatus());
        assertNull(incomplete.getRawScore());
        assertNull(incomplete.getNormalizedIndicator());
        assertEquals("PENDING", incomplete.getCategory());
    }

    @Test
    void summary_computesConfigurableFrequencyScheduleWithoutFabricatingScores() {
        LocalDate assessed = LocalDate.of(2026, 12, 20);
        FormalUclaLonelinessAssessment latest = FormalUclaLonelinessAssessment.builder()
                .id(10L)
                .resident(resident)
                .assessedDate(assessed)
                .q1LackCompanionship(2)
                .q2FeelLeftOut(2)
                .q3FeelIsolated(2)
                .rawScore(6)
                .normalizedIndicator(50.0)
                .category("LONELY")
                .completionStatus("COMPLETED")
                .build();

        when(ucla3Repo.findByResidentIdOrderByAssessedDateDescAssessedAtDesc(42L))
                .thenReturn(List.of(latest));
        when(ucla3Repo.findTopByResidentIdAndCompletionStatusOrderByAssessedDateDescAssessedAtDesc(42L, "COMPLETED"))
                .thenReturn(Optional.of(latest));
        when(dailyRepo.findByResidentIdOrderByCheckInDateDescUpdatedAtDesc(42L))
                .thenReturn(List.of());

        ResidentLonelinessSummaryDto summary = service.getResidentLonelinessSummary(
                42L, LocalDate.of(2026, 12, 24)
        ).getData();

        assertEquals(7, summary.getUcla3FrequencyDays());
        assertEquals(LocalDate.of(2026, 12, 27), summary.getNextRecommendedUcla3Date());
        assertFalse(summary.getUcla3Due());
        assertEquals(6, summary.getLatestFormalUcla3().getRawScore());
    }
}
