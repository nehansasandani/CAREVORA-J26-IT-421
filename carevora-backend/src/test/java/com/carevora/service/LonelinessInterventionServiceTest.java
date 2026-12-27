package com.carevora.service;

import com.carevora.config.LonelinessActivityCatalogInitializer;
import com.carevora.dto.ApiResponse;
import com.carevora.dto.loneliness.intervention.CaregiverLonelinessInterventionDtos.*;
import com.carevora.dto.loneliness.intervention.ElderLonelinessActivityDtos.*;
import com.carevora.entity.*;
import com.carevora.enums.AlertPriority;
import com.carevora.enums.AlertType;
import com.carevora.enums.UserRole;
import com.carevora.repository.*;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.ArgumentCaptor;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;

import java.time.LocalDate;
import java.util.*;
import java.util.concurrent.atomic.AtomicLong;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;

@ExtendWith(MockitoExtension.class)
class LonelinessInterventionServiceTest {

    @Mock
    private ResidentRepository residentRepository;
    @Mock
    private DailyLonelinessCheckInRepository dailyCheckInRepository;
    @Mock
    private FormalUclaLonelinessAssessmentRepository ucla3Repository;
    @Mock
    private LonelinessActivityCatalogRepository catalogRepository;
    @Mock
    private ResidentLonelinessActivityPreferenceRepository preferenceRepository;
    @Mock
    private LonelinessActivityRecommendationRepository recommendationRepository;
    @Mock
    private LonelinessScheduledActivityRepository scheduledRepository;
    @Mock
    private LonelinessActivityParticipationRepository participationRepository;
    @Mock
    private LonelinessActivityFeedbackRepository feedbackRepository;
    @Mock
    private LonelinessDailyCareSummaryRepository summaryRepository;
    @Mock
    private AlertRepository alertRepository;

    private LonelinessInterventionService service;
    private Resident resident;
    private List<LonelinessActivityCatalogItem> seededCatalogue;

    @BeforeEach
    void setUp() {
        service = new LonelinessInterventionService(
                residentRepository,
                dailyCheckInRepository,
                ucla3Repository,
                catalogRepository,
                preferenceRepository,
                recommendationRepository,
                scheduledRepository,
                participationRepository,
                feedbackRepository,
                summaryRepository,
                alertRepository
        );

        User elderUser = User.builder()
                .id(11L)
                .firstName("Kumara")
                .lastName("Perera")
                .role(UserRole.ELDER)
                .build();
        resident = new Resident();
        resident.setId(42L);
        resident.setUser(elderUser);

        AtomicLong idGen = new AtomicLong(1L);
        seededCatalogue = LonelinessActivityCatalogInitializer.defaultItems();
        for (LonelinessActivityCatalogItem item : seededCatalogue) {
            item.setId(idGen.getAndIncrement());
        }
    }

    @Test
    void caregiverHub_whenNoAssessmentsExist_returnsInsufficientAssessmentDataWithoutFabricating() {
        LocalDate date = LocalDate.of(2026, 12, 27);
        when(residentRepository.findById(42L)).thenReturn(Optional.of(resident));
        when(catalogRepository.findByActiveTrueOrderByDomainAscIdAsc()).thenReturn(seededCatalogue);
        when(dailyCheckInRepository.findByResidentIdAndCheckInDateBetweenOrderByCheckInDateDescUpdatedAtDesc(42L, date, date))
                .thenReturn(List.of());
        when(ucla3Repository.findTopByResidentIdAndCompletionStatusOrderByAssessedDateDescAssessedAtDesc(42L, "COMPLETED"))
                .thenReturn(Optional.empty());
        when(recommendationRepository.findByResidentIdAndRecommendationDateOrderByCreatedAtDesc(42L, date))
                .thenReturn(List.of());
        when(scheduledRepository.findByResidentIdAndScheduledDateOrderByCreatedAtAsc(eq(42L), any()))
                .thenReturn(List.of());
        when(scheduledRepository.findByResidentIdOrderByScheduledDateDescCreatedAtDesc(42L))
                .thenReturn(List.of());
        when(preferenceRepository.findByResidentIdOrderByUpdatedAtDesc(42L))
                .thenReturn(List.of());
        when(summaryRepository.findByResidentIdAndSummaryDate(42L, date))
                .thenReturn(Optional.empty());

        ApiResponse<CaregiverInterventionHubDto> res = service.getCaregiverHub(42L, date, true);

        assertEquals("INSUFFICIENT_ASSESSMENT_DATA", res.getData().getRecommendationReadiness());
        assertTrue(res.getData().getReadinessMessageEn().contains("Insufficient assessment data"));
        assertTrue(res.getData().getRecommendations().isEmpty());
        verify(recommendationRepository, never()).save(any());
        verify(dailyCheckInRepository, never()).save(any());
        verify(ucla3Repository, never()).save(any());
    }

    @Test
    void highRiskMorningCheckIn_respectsPreferences_generatesPromptRecommendations_andPublishesStaffAlert() {
        LocalDate today = LocalDate.now();
        when(residentRepository.findById(42L)).thenReturn(Optional.of(resident));
        when(catalogRepository.findByActiveTrueOrderByDomainAscIdAsc()).thenReturn(seededCatalogue);

        DailyLonelinessCheckIn morningHigh = DailyLonelinessCheckIn.builder()
                .id(501L)
                .resident(resident)
                .checkInDate(today)
                .timeSlot("MORNING")
                .totalScore(5)
                .normalizedScore(83.3)
                .completionStatus("COMPLETED")
                .build();

        when(dailyCheckInRepository.findByResidentIdAndCheckInDateBetweenOrderByCheckInDateDescUpdatedAtDesc(42L, today, today))
                .thenReturn(List.of(morningHigh));
        when(ucla3Repository.findTopByResidentIdAndCompletionStatusOrderByAssessedDateDescAssessedAtDesc(42L, "COMPLETED"))
                .thenReturn(Optional.empty());

        // Resident explicitly dislikes SOCIAL_PEER_CHAT and enjoys FAMILY_PHONE_CALL
        LonelinessActivityCatalogItem peerChat = seededCatalogue.stream()
                .filter(c -> "SOCIAL_PEER_CHAT".equals(c.getCode())).findFirst().orElseThrow();
        LonelinessActivityCatalogItem phoneCall = seededCatalogue.stream()
                .filter(c -> "FAMILY_PHONE_CALL".equals(c.getCode())).findFirst().orElseThrow();

        ResidentLonelinessActivityPreference dislikesPeerChat = ResidentLonelinessActivityPreference.builder()
                .id(1L).resident(resident).catalogActivity(peerChat)
                .preferenceLevel("PREFERS_NOT").preferredTimeSlot("ANY").source("ELDER_STATED").build();
        ResidentLonelinessActivityPreference enjoysPhoneCall = ResidentLonelinessActivityPreference.builder()
                .id(2L).resident(resident).catalogActivity(phoneCall)
                .preferenceLevel("ENJOYS").preferredTimeSlot("MORNING").source("CAREGIVER_RECORDED").build();

        when(preferenceRepository.findByResidentIdOrderByUpdatedAtDesc(42L))
                .thenReturn(List.of(dislikesPeerChat, enjoysPhoneCall));
        when(scheduledRepository.findByResidentIdAndScheduledDateOrderByCreatedAtAsc(eq(42L), any()))
                .thenReturn(List.of());
        when(scheduledRepository.findByResidentIdOrderByScheduledDateDescCreatedAtDesc(42L))
                .thenReturn(List.of());
        when(feedbackRepository.findByResidentIdOrderByCreatedAtDesc(42L))
                .thenReturn(List.of());
        when(alertRepository.findByResidentIdOrderByCreatedAtDesc(42L))
                .thenReturn(List.of());
        when(summaryRepository.findByResidentIdAndSummaryDate(42L, today))
                .thenReturn(Optional.empty());

        List<LonelinessActivityRecommendation> persistedRecs = new ArrayList<>();
        AtomicLong recId = new AtomicLong(100L);
        when(recommendationRepository.findByResidentIdAndRecommendationDateAndSourceTimeSlotAndCatalogActivityId(
                eq(42L), eq(today), anyString(), anyLong()))
                .thenReturn(Optional.empty());
        when(recommendationRepository.save(any(LonelinessActivityRecommendation.class)))
                .thenAnswer(inv -> {
                    LonelinessActivityRecommendation r = inv.getArgument(0);
                    r.setId(recId.getAndIncrement());
                    persistedRecs.add(r);
                    return r;
                });
        when(recommendationRepository.findByResidentIdAndRecommendationDateOrderByCreatedAtDesc(42L, today))
                .thenAnswer(inv -> persistedRecs);

        CaregiverInterventionHubDto hub = service.getCaregiverHub(42L, today, true).getData();

        assertEquals("READY", hub.getRecommendationReadiness());
        assertEquals(3, hub.getRecommendations().size());
        // Disliked activity must never be recommended
        assertTrue(hub.getRecommendations().stream()
                .noneMatch(r -> "SOCIAL_PEER_CHAT".equals(r.getActivityCode())));
        // Top recommendation should be PROMPT_ATTENTION and include transparent rationale
        CaregiverRecommendationDto top = hub.getRecommendations().get(0);
        assertEquals("PROMPT_ATTENTION", top.getPriority());
        assertTrue(top.getCaregiverRationaleEn().contains("MORNING check-in recorded 5/6 (HIGH risk)"));

        // Verify prompt staff-only High-Risk alert was published
        ArgumentCaptor<Alert> alertCaptor = ArgumentCaptor.forClass(Alert.class);
        verify(alertRepository, times(1)).save(alertCaptor.capture());
        assertEquals(AlertType.RECOMMENDATION_ALERT, alertCaptor.getValue().getType());
        assertEquals(AlertPriority.HIGH, alertCaptor.getValue().getPriority());
        assertTrue(alertCaptor.getValue().getMessage().contains("5/6"));
    }

    @Test
    void lowDailyCheckIn_withElevatedFormalUcla3_retainsSupportiveSocialTouchpoints() {
        LocalDate date = LocalDate.of(2026, 12, 27);
        when(residentRepository.findById(42L)).thenReturn(Optional.of(resident));
        when(catalogRepository.findByActiveTrueOrderByDomainAscIdAsc()).thenReturn(seededCatalogue);

        DailyLonelinessCheckIn morningLow = DailyLonelinessCheckIn.builder()
                .id(601L).resident(resident).checkInDate(date).timeSlot("MORNING")
                .totalScore(1).normalizedScore(16.7).completionStatus("COMPLETED").build();
        FormalUclaLonelinessAssessment elevatedUcla = FormalUclaLonelinessAssessment.builder()
                .id(701L).resident(resident).assessedDate(date.minusDays(2))
                .rawScore(7).normalizedIndicator(66.7).category("LONELY").completionStatus("COMPLETED").build();

        when(dailyCheckInRepository.findByResidentIdAndCheckInDateBetweenOrderByCheckInDateDescUpdatedAtDesc(42L, date, date))
                .thenReturn(List.of(morningLow));
        when(ucla3Repository.findTopByResidentIdAndCompletionStatusOrderByAssessedDateDescAssessedAtDesc(42L, "COMPLETED"))
                .thenReturn(Optional.of(elevatedUcla));
        when(preferenceRepository.findByResidentIdOrderByUpdatedAtDesc(42L)).thenReturn(List.of());
        when(scheduledRepository.findByResidentIdAndScheduledDateOrderByCreatedAtAsc(eq(42L), any())).thenReturn(List.of());
        when(scheduledRepository.findByResidentIdOrderByScheduledDateDescCreatedAtDesc(42L)).thenReturn(List.of());
        when(feedbackRepository.findByResidentIdOrderByCreatedAtDesc(42L)).thenReturn(List.of());
        when(summaryRepository.findByResidentIdAndSummaryDate(42L, date)).thenReturn(Optional.empty());

        List<LonelinessActivityRecommendation> persistedRecs = new ArrayList<>();
        when(recommendationRepository.findByResidentIdAndRecommendationDateAndSourceTimeSlotAndCatalogActivityId(
                eq(42L), eq(date), anyString(), anyLong())).thenReturn(Optional.empty());
        when(recommendationRepository.save(any(LonelinessActivityRecommendation.class)))
                .thenAnswer(inv -> {
                    LonelinessActivityRecommendation r = inv.getArgument(0);
                    r.setId((long) (persistedRecs.size() + 1));
                    persistedRecs.add(r);
                    return r;
                });
        when(recommendationRepository.findByResidentIdAndRecommendationDateOrderByCreatedAtDesc(42L, date))
                .thenAnswer(inv -> persistedRecs);

        CaregiverInterventionHubDto hub = service.getCaregiverHub(42L, date, true).getData();

        assertFalse(hub.getRecommendations().isEmpty());
        assertTrue(hub.getRecommendations().stream()
                .anyMatch(r -> r.getCaregiverRationaleEn().contains("Formal UCLA-3 (7/9) remains elevated")));
    }

    @Test
    void elderCompletionAndFeedback_neverMutateLonelinessScores_andEndOfDaySummaryUsesNonCausalWording() {
        LocalDate date = LocalDate.of(2026, 12, 27);
        LonelinessActivityCatalogItem musicItem = seededCatalogue.stream()
                .filter(c -> "PERSONAL_FAVOURITE_MUSIC".equals(c.getCode())).findFirst().orElseThrow();

        LonelinessScheduledActivity scheduled = LonelinessScheduledActivity.builder()
                .id(900L)
                .resident(resident)
                .catalogActivity(musicItem)
                .scheduledDate(date)
                .timeSlot("AFTERNOON")
                .plannedDurationMinutes(20)
                .originType("CAREGIVER_APPROVED")
                .elderChoiceStatus("ACCEPTED")
                .activityStatus("SCHEDULED")
                .build();

        when(scheduledRepository.findById(900L)).thenReturn(Optional.of(scheduled));
        when(scheduledRepository.save(any(LonelinessScheduledActivity.class))).thenAnswer(inv -> inv.getArgument(0));
        when(participationRepository.findByScheduledActivityId(900L)).thenReturn(Optional.empty());
        when(participationRepository.save(any(LonelinessActivityParticipation.class))).thenAnswer(inv -> inv.getArgument(0));

        LonelinessActivityFeedback savedFeedback = LonelinessActivityFeedback.builder()
                .id(950L)
                .scheduledActivity(scheduled)
                .resident(resident)
                .elderFeedbackOption("FEEL_MORE_CONNECTED")
                .submittedByRole("ELDER")
                .build();
        when(feedbackRepository.save(any(LonelinessActivityFeedback.class))).thenReturn(savedFeedback);
        when(feedbackRepository.findByScheduledActivityIdOrderByCreatedAtDesc(900L))
                .thenReturn(List.of(savedFeedback));

        // 1. Elder completes activity & submits separate post-activity feedback
        ElderActivityProgressRequest progressReq = new ElderActivityProgressRequest();
        progressReq.setAction("COMPLETE");
        progressReq.setActualDurationMinutes(22);
        ElderScheduledActivityDto afterComplete = service
                .elderUpdateProgress(42L, 900L, resident.getUser(), progressReq)
                .getData();
        assertEquals("COMPLETED", afterComplete.getActivityStatus());

        ElderActivityFeedbackRequest fbReq = new ElderActivityFeedbackRequest();
        fbReq.setFeedbackOption("FEEL_MORE_CONNECTED");
        ElderScheduledActivityDto afterFb = service
                .elderSubmitFeedback(42L, 900L, resident.getUser(), fbReq)
                .getData();
        assertEquals("FEEL_MORE_CONNECTED", afterFb.getElderFeedbackOption());

        // CRITICAL INVARIANT: Completing an activity or submitting feedback MUST NEVER alter assessment tables
        verify(dailyCheckInRepository, never()).save(any());
        verify(ucla3Repository, never()).save(any());

        // 2. End-of-Day Summary reports separate trajectory (Morning 5/6 -> Night 2/6) with non-causal phrasing
        DailyLonelinessCheckIn morning = DailyLonelinessCheckIn.builder()
                .id(1L).resident(resident).checkInDate(date).timeSlot("MORNING")
                .totalScore(5).normalizedScore(83.3).completionStatus("COMPLETED").build();
        DailyLonelinessCheckIn night = DailyLonelinessCheckIn.builder()
                .id(2L).resident(resident).checkInDate(date).timeSlot("NIGHT")
                .totalScore(2).normalizedScore(33.3).completionStatus("COMPLETED").build();

        when(residentRepository.findById(42L)).thenReturn(Optional.of(resident));
        when(catalogRepository.findByActiveTrueOrderByDomainAscIdAsc()).thenReturn(seededCatalogue);
        when(dailyCheckInRepository.findByResidentIdAndCheckInDateBetweenOrderByCheckInDateDescUpdatedAtDesc(42L, date, date))
                .thenReturn(List.of(night, morning));
        when(ucla3Repository.findTopByResidentIdAndCompletionStatusOrderByAssessedDateDescAssessedAtDesc(42L, "COMPLETED"))
                .thenReturn(Optional.empty());
        when(recommendationRepository.findByResidentIdAndRecommendationDateOrderByCreatedAtDesc(42L, date))
                .thenReturn(List.of());
        when(scheduledRepository.findByResidentIdAndScheduledDateOrderByCreatedAtAsc(42L, date))
                .thenReturn(List.of(scheduled));
        when(scheduledRepository.findByResidentIdAndScheduledDateOrderByCreatedAtAsc(42L, date.plusDays(1)))
                .thenReturn(List.of());
        when(summaryRepository.findByResidentIdAndSummaryDate(42L, date))
                .thenReturn(Optional.empty());
        when(summaryRepository.save(any(LonelinessDailyCareSummary.class))).thenAnswer(inv -> inv.getArgument(0));
        when(catalogRepository.findById(musicItem.getId())).thenReturn(Optional.of(musicItem));

        CaregiverSaveDailySummaryRequest summaryReq = new CaregiverSaveDailySummaryRequest();
        summaryReq.setSummaryDate(date);
        summaryReq.setCaregiverNotes("Resident smiled while listening to classic Sinhala songs.");
        summaryReq.setNextDayCatalogActivityIds(List.of(musicItem.getId()));
        summaryReq.setNextDayDefaultSlot("MORNING");

        User caregiverActor = User.builder().id(99L).role(UserRole.CAREGIVER).build();
        CaregiverDailyCareSummaryDto summaryDto = service
                .saveDailyCareSummary(42L, caregiverActor, summaryReq)
                .getData();

        assertEquals(5, summaryDto.getMorningScore());
        assertEquals(2, summaryDto.getNightScore());
        assertEquals(1, summaryDto.getActivitiesCompletedCount());
        assertTrue(summaryDto.getObservationalNarrativeEn().contains(
                "The resident reported feeling more connected after the activity, and the subsequent assessment showed a lower loneliness score (5/6 to 2/6)."
        ));
        assertTrue(summaryDto.getObservationalNarrativeEn().contains("without assuming direct causation"));
    }
}
