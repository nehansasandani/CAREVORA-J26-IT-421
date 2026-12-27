package com.carevora.service;

import com.carevora.dto.ApiResponse;
import com.carevora.dto.loneliness.*;
import com.carevora.entity.DailyLonelinessCheckIn;
import com.carevora.entity.DailyLonelinessCheckInResponse;
import com.carevora.entity.FormalUclaLonelinessAssessment;
import com.carevora.entity.Resident;
import com.carevora.exception.ResourceNotFoundException;
import com.carevora.repository.DailyLonelinessCheckInRepository;
import com.carevora.repository.FormalUclaLonelinessAssessmentRepository;
import com.carevora.repository.ResidentRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDate;
import java.util.*;

/**
 * Dedicated Loneliness Assessment Service implementing Option B:
 *   1. Daily Loneliness Check-in (rotating Morning / Afternoon / Night custom check-in items)
 *   2. Formal UCLA-3 Loneliness Assessment (Hughes, Waite, Hawkley, & Cacioppo, 2004)
 *
 * Strictly separate from:
 *   - Existing Q1-Q10 Emotional Wellness Questionnaire
 *   - Overall Multimodal Emotional Wellness Score (0.40 Q + 0.25 S + 0.20 F + 0.15 V)
 *   - Social Isolation / Social-Behavioral Audit Score
 */
@Service
@RequiredArgsConstructor
public class LonelinessAssessmentService {

    public static final String STATUS_COMPLETED = "COMPLETED";
    public static final String STATUS_INCOMPLETE = "INCOMPLETE";

    public static final Map<String, List<String>> SLOT_QUESTIONS = Map.of(
            "MORNING", List.of("M1", "M2", "M3"),
            "AFTERNOON", List.of("A1", "A2", "A3"),
            "NIGHT", List.of("N1", "N2", "N3")
    );

    /**
     * Reverse-scored protective / social-connectedness questions where:
     *   OFTEN (ඔව්) = 0 (low loneliness), SOMETIMES (සමහර විට) = 1, RARELY (නැහැ) = 2 (higher loneliness).
     * Direct loneliness questions (M2, A2, N2) use:
     *   RARELY (නැහැ) = 0, SOMETIMES (සමහර විට) = 1, OFTEN (ඔව්) = 2.
     */
    public static final Set<String> REVERSE_SCORED_DAILY_QUESTIONS = Set.of(
            "M1", "M3",
            "A1", "A3",
            "N1", "N3"
    );

    private final ResidentRepository residentRepository;
    private final DailyLonelinessCheckInRepository dailyCheckInRepository;
    private final FormalUclaLonelinessAssessmentRepository ucla3Repository;

    @Value("${carevora.loneliness.ucla3-frequency-days:7}")
    private int ucla3FrequencyDays = 7;

    public void setUcla3FrequencyDays(int days) {
        this.ucla3FrequencyDays = Math.max(1, days);
    }

    public int getUcla3FrequencyDays() {
        return Math.max(1, ucla3FrequencyDays);
    }

    /**
     * Scores a single Daily Loneliness Check-in item (0, 1, or 2; higher = greater loneliness indicator).
     * Returns null when responseOption is null/blank (never defaults to 0).
     */
    public static Integer scoreDailyItem(String questionId, String responseOption) {
        if (responseOption == null || responseOption.isBlank()) {
            return null;
        }
        String normOption = responseOption.trim().toUpperCase(Locale.ROOT);
        int base;
        switch (normOption) {
            case "RARELY":
                base = 0;
                break;
            case "SOMETIMES":
                base = 1;
                break;
            case "OFTEN":
                base = 2;
                break;
            default:
                throw new IllegalArgumentException(
                        "Invalid daily check-in response option '" + responseOption + "'. Expected RARELY, SOMETIMES, or OFTEN.");
        }
        boolean reverse = REVERSE_SCORED_DAILY_QUESTIONS.contains(questionId.trim().toUpperCase(Locale.ROOT));
        return reverse ? (2 - base) : base;
    }

    /**
     * Computes formal UCLA-3 raw score (3..9) strictly when all 3 items are valid (1..3).
     * Returns null when any item is missing (never defaults missing items to 0).
     */
    public static Integer computeUcla3RawScore(Integer q1, Integer q2, Integer q3) {
        validateUcla3Item("q1LackCompanionship", q1);
        validateUcla3Item("q2FeelLeftOut", q2);
        validateUcla3Item("q3FeelIsolated", q3);
        if (q1 == null || q2 == null || q3 == null) {
            return null;
        }
        return q1 + q2 + q3;
    }

    /**
     * Linearly transforms UCLA-3 raw score (3..9) to a 0..100 display indicator:
     *   ((raw - 3) / 6.0) * 100.0
     * Explicitly a linear scaling indicator, NOT a clinical probability.
     */
    public static Double normalizeUcla3Score(Integer rawScore) {
        if (rawScore == null) return null;
        double scaled = ((rawScore - 3.0) / 6.0) * 100.0;
        return Math.round(scaled * 10.0) / 10.0;
    }

    public static String categorizeUcla3(Integer rawScore) {
        if (rawScore == null) return "PENDING";
        // Standard Hughes et al. (2004) / ELSA cutoff: 3-5 Not Lonely, 6-9 Lonely
        return rawScore >= 6 ? "LONELY" : "NOT_LONELY";
    }

    private static void validateUcla3Item(String field, Integer value) {
        if (value != null && (value < 1 || value > 3)) {
            throw new IllegalArgumentException(
                    field + " must be 1 (Hardly ever), 2 (Some of the time), or 3 (Often). Got: " + value);
        }
    }

    @Transactional
    public ApiResponse<DailyLonelinessCheckInDto> submitDailyCheckIn(
            Long residentId,
            DailyLonelinessCheckInRequest request
    ) {
        Resident resident = residentRepository.findById(residentId)
                .orElseThrow(() -> new ResourceNotFoundException("Resident not found with id: " + residentId));

        String slot = normalizeSlot(request.getTimeSlot());
        LocalDate date = request.getCheckInDate() != null ? request.getCheckInDate() : LocalDate.now();
        List<String> expectedQuestions = SLOT_QUESTIONS.get(slot);

        Optional<DailyLonelinessCheckIn> existingOpt = dailyCheckInRepository
                .findByResidentIdAndCheckInDateAndTimeSlot(residentId, date, slot);

        boolean allowReassessment = Boolean.TRUE.equals(request.getAllowReassessment());
        if (existingOpt.isPresent()
                && STATUS_COMPLETED.equals(existingOpt.get().getCompletionStatus())
                && !allowReassessment) {
            throw new DuplicateSubmissionException(
                    "Daily Loneliness Check-in for " + slot + " on " + date + " has already been completed.");
        }

        Map<String, String> incomingResponses = request.getResponses() != null
                ? request.getResponses()
                : Collections.emptyMap();

        // Validate that no unexpected question IDs from another time slot are mixed in
        for (String key : incomingResponses.keySet()) {
            String normKey = key == null ? "" : key.trim().toUpperCase(Locale.ROOT);
            if (!expectedQuestions.contains(normKey)) {
                throw new IllegalArgumentException(
                        "Question ID '" + key + "' does not belong to time slot " + slot + ". Expected: " + expectedQuestions);
            }
        }

        DailyLonelinessCheckIn checkIn = existingOpt.orElseGet(() -> DailyLonelinessCheckIn.builder()
                .resident(resident)
                .checkInDate(date)
                .timeSlot(slot)
                .build());

        if (checkIn.getResponses() == null) {
            checkIn.setResponses(new ArrayList<>());
        } else {
            checkIn.getResponses().clear();
        }

        int answered = 0;
        int sum = 0;
        for (String qId : expectedQuestions) {
            String rawOpt = findResponseCaseInsensitive(incomingResponses, qId);
            Integer itemScore = scoreDailyItem(qId, rawOpt);
            boolean itemDone = itemScore != null;
            if (itemDone) {
                answered++;
                sum += itemScore;
            }
            checkIn.getResponses().add(DailyLonelinessCheckInResponse.builder()
                    .checkIn(checkIn)
                    .residentId(residentId)
                    .questionId(qId)
                    .checkInDate(date)
                    .timeSlot(slot)
                    .responseOption(itemDone ? rawOpt.trim().toUpperCase(Locale.ROOT) : null)
                    .itemScore(itemScore)
                    .reverseScored(REVERSE_SCORED_DAILY_QUESTIONS.contains(qId))
                    .completionStatus(itemDone ? STATUS_COMPLETED : STATUS_INCOMPLETE)
                    .build());
        }

        boolean allAnswered = answered == expectedQuestions.size();
        checkIn.setAnsweredCount(answered);
        checkIn.setCompletionStatus(allAnswered ? STATUS_COMPLETED : STATUS_INCOMPLETE);
        // Never assign 0 when incomplete
        checkIn.setTotalScore(allAnswered ? sum : null);
        checkIn.setNormalizedScore(allAnswered ? Math.round(((sum / 6.0) * 100.0) * 10.0) / 10.0 : null);

        DailyLonelinessCheckIn saved = dailyCheckInRepository.save(checkIn);
        return ApiResponse.ok(toDailyDto(saved),
                allAnswered
                        ? "Daily Loneliness Check-in recorded successfully."
                        : "Partial Daily Loneliness Check-in saved as INCOMPLETE (score pending until all 3 items are answered).");
    }

    @Transactional(readOnly = true)
    public ApiResponse<List<DailyLonelinessCheckInDto>> getDailyCheckInHistory(
            Long residentId,
            LocalDate startDate,
            LocalDate endDate
    ) {
        List<DailyLonelinessCheckIn> list = (startDate != null && endDate != null)
                ? dailyCheckInRepository.findByResidentIdAndCheckInDateBetweenOrderByCheckInDateDescUpdatedAtDesc(
                        residentId, startDate, endDate)
                : dailyCheckInRepository.findByResidentIdOrderByCheckInDateDescUpdatedAtDesc(residentId);

        return ApiResponse.ok(list.stream().map(this::toDailyDto).toList());
    }

    @Transactional
    public ApiResponse<Ucla3AssessmentDto> submitFormalUcla3(
            Long residentId,
            Ucla3AssessmentRequest request,
            String administeredBy
    ) {
        Resident resident = residentRepository.findById(residentId)
                .orElseThrow(() -> new ResourceNotFoundException("Resident not found with id: " + residentId));

        LocalDate assessedDate = request.getAssessedDate() != null ? request.getAssessedDate() : LocalDate.now();
        boolean allowReassessment = Boolean.TRUE.equals(request.getAllowReassessment());

        if (!allowReassessment
                && ucla3Repository.existsByResidentIdAndAssessedDateAndCompletionStatus(
                        residentId, assessedDate, STATUS_COMPLETED)) {
            throw new DuplicateSubmissionException(
                    "Formal UCLA-3 Loneliness Assessment has already been completed on " + assessedDate + ".");
        }

        Integer rawScore = computeUcla3RawScore(
                request.getQ1LackCompanionship(),
                request.getQ2FeelLeftOut(),
                request.getQ3FeelIsolated()
        );
        boolean completed = rawScore != null;
        Double normalized = normalizeUcla3Score(rawScore);
        String category = categorizeUcla3(rawScore);

        FormalUclaLonelinessAssessment entity = FormalUclaLonelinessAssessment.builder()
                .resident(resident)
                .assessedDate(assessedDate)
                .q1LackCompanionship(request.getQ1LackCompanionship())
                .q2FeelLeftOut(request.getQ2FeelLeftOut())
                .q3FeelIsolated(request.getQ3FeelIsolated())
                .rawScore(rawScore)
                .normalizedIndicator(normalized)
                .category(category)
                .completionStatus(completed ? STATUS_COMPLETED : STATUS_INCOMPLETE)
                .languageCode(request.getLanguageCode() != null && !request.getLanguageCode().isBlank()
                        ? request.getLanguageCode().trim()
                        : "en")
                .administeredBy(administeredBy)
                .notes(request.getNotes())
                .build();

        FormalUclaLonelinessAssessment saved = ucla3Repository.save(entity);
        return ApiResponse.ok(toUcla3Dto(saved),
                completed
                        ? "Formal UCLA-3 Loneliness Assessment saved successfully."
                        : "Incomplete UCLA-3 Loneliness Assessment saved as PENDING (all 3 items required for scoring).");
    }

    @Transactional(readOnly = true)
    public ApiResponse<List<Ucla3AssessmentDto>> getFormalUcla3History(Long residentId) {
        List<FormalUclaLonelinessAssessment> list =
                ucla3Repository.findByResidentIdOrderByAssessedDateDescAssessedAtDesc(residentId);
        return ApiResponse.ok(list.stream().map(this::toUcla3Dto).toList());
    }

    @Transactional(readOnly = true)
    public ApiResponse<ResidentLonelinessSummaryDto> getResidentLonelinessSummary(
            Long residentId,
            LocalDate referenceDate
    ) {
        LocalDate today = referenceDate != null ? referenceDate : LocalDate.now();
        List<FormalUclaLonelinessAssessment> uclaHistory =
                ucla3Repository.findByResidentIdOrderByAssessedDateDescAssessedAtDesc(residentId);
        Optional<FormalUclaLonelinessAssessment> latestCompletedUcla =
                ucla3Repository.findTopByResidentIdAndCompletionStatusOrderByAssessedDateDescAssessedAtDesc(
                        residentId, STATUS_COMPLETED);

        int freq = getUcla3FrequencyDays();
        LocalDate nextDate = latestCompletedUcla
                .map(a -> a.getAssessedDate().plusDays(freq))
                .orElse(today);
        boolean isDue = latestCompletedUcla.isEmpty() || !today.isBefore(nextDate);

        List<DailyLonelinessCheckIn> dailyHistory =
                dailyCheckInRepository.findByResidentIdOrderByCheckInDateDescUpdatedAtDesc(residentId);
        Map<String, DailyLonelinessCheckInDto> todayMap = new LinkedHashMap<>();
        for (DailyLonelinessCheckIn item : dailyHistory) {
            if (today.equals(item.getCheckInDate())) {
                todayMap.put(item.getTimeSlot(), toDailyDto(item));
            }
        }

        ResidentLonelinessSummaryDto summary = ResidentLonelinessSummaryDto.builder()
                .residentId(residentId)
                .latestFormalUcla3(latestCompletedUcla.map(this::toUcla3Dto).orElse(null))
                .formalUcla3History(uclaHistory.stream().map(this::toUcla3Dto).toList())
                .ucla3FrequencyDays(freq)
                .nextRecommendedUcla3Date(nextDate)
                .ucla3Due(isDue)
                .todayCheckIns(todayMap)
                .dailyCheckInHistory(dailyHistory.stream().map(this::toDailyDto).toList())
                .ralpaIntegrationStatus(
                        "Preserved: Existing RALPA 149-feature ML prediction pipeline is unchanged; Formal UCLA-3 and Daily Check-in are displayed as separate indicators pending model retraining.")
                .build();

        return ApiResponse.ok(summary);
    }

    private String normalizeSlot(String slot) {
        if (slot == null || slot.isBlank()) {
            throw new IllegalArgumentException("timeSlot is required (MORNING, AFTERNOON, or NIGHT).");
        }
        String norm = slot.trim().toUpperCase(Locale.ROOT);
        if (!SLOT_QUESTIONS.containsKey(norm)) {
            throw new IllegalArgumentException("Invalid timeSlot '" + slot + "'. Expected MORNING, AFTERNOON, or NIGHT.");
        }
        return norm;
    }

    private String findResponseCaseInsensitive(Map<String, String> map, String targetKey) {
        for (Map.Entry<String, String> e : map.entrySet()) {
            if (e.getKey() != null && e.getKey().trim().equalsIgnoreCase(targetKey)) {
                return e.getValue();
            }
        }
        return null;
    }

    private DailyLonelinessCheckInDto toDailyDto(DailyLonelinessCheckIn entity) {
        List<DailyLonelinessCheckInDto.ItemResponse> items = entity.getResponses() == null
                ? List.of()
                : entity.getResponses().stream()
                .map(r -> DailyLonelinessCheckInDto.ItemResponse.builder()
                        .questionId(r.getQuestionId())
                        .responseOption(r.getResponseOption())
                        .itemScore(r.getItemScore())
                        .reverseScored(r.getReverseScored())
                        .completionStatus(r.getCompletionStatus())
                        .build())
                .toList();

        return DailyLonelinessCheckInDto.builder()
                .id(entity.getId())
                .residentId(entity.getResident() != null ? entity.getResident().getId() : null)
                .checkInDate(entity.getCheckInDate())
                .timeSlot(entity.getTimeSlot())
                .completionStatus(entity.getCompletionStatus())
                .answeredCount(entity.getAnsweredCount())
                .totalQuestions(3)
                .totalScore(entity.getTotalScore())
                .normalizedScore(entity.getNormalizedScore())
                .label("Daily Loneliness Check-in")
                .responses(items)
                .updatedAt(entity.getUpdatedAt())
                .build();
    }

    private Ucla3AssessmentDto toUcla3Dto(FormalUclaLonelinessAssessment entity) {
        return Ucla3AssessmentDto.builder()
                .id(entity.getId())
                .residentId(entity.getResident() != null ? entity.getResident().getId() : null)
                .assessedDate(entity.getAssessedDate())
                .q1LackCompanionship(entity.getQ1LackCompanionship())
                .q2FeelLeftOut(entity.getQ2FeelLeftOut())
                .q3FeelIsolated(entity.getQ3FeelIsolated())
                .rawScore(entity.getRawScore())
                .normalizedIndicator(entity.getNormalizedIndicator())
                .category(entity.getCategory())
                .completionStatus(entity.getCompletionStatus())
                .languageCode(entity.getLanguageCode())
                .administeredBy(entity.getAdministeredBy())
                .notes(entity.getNotes())
                .scaleName("UCLA-3 Loneliness Assessment (Hughes et al., 2004)")
                .transformationNote("Linear display scaling: ((rawScore - 3) / 6) * 100. Not a clinical probability.")
                .assessedAt(entity.getAssessedAt())
                .build();
    }

    public static class DuplicateSubmissionException extends RuntimeException {
        public DuplicateSubmissionException(String message) {
            super(message);
        }
    }
}
