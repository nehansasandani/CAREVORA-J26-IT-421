package com.carevora.service;

import com.carevora.dto.ApiResponse;
import com.carevora.dto.labscanner.LabAnalyzeRequest;
import com.carevora.dto.labscanner.LabFacilitySummaryResponse;
import com.carevora.dto.labscanner.LabScanReportResponse;
import com.carevora.entity.Alert;
import com.carevora.entity.Caregiver;
import com.carevora.entity.LabScanReport;
import com.carevora.entity.Recommendation;
import com.carevora.entity.Resident;
import com.carevora.entity.User;
import com.carevora.enums.AlertPriority;
import com.carevora.enums.AlertType;
import com.carevora.enums.UserRole;
import com.carevora.exception.AiServiceException;
import com.carevora.exception.BadRequestException;
import com.carevora.exception.ResourceNotFoundException;
import com.carevora.repository.AlertRepository;
import com.carevora.repository.CaregiverRepository;
import com.carevora.repository.LabScanReportRepository;
import com.carevora.repository.RecommendationRepository;
import com.carevora.repository.ResidentRepository;
import com.carevora.repository.UserRepository;
import com.carevora.security.ResidentAccessControlService;
import com.carevora.security.SecurityUtils;
import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.core.type.TypeReference;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.core.io.ByteArrayResource;
import org.springframework.http.*;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.util.LinkedMultiValueMap;
import org.springframework.util.MultiValueMap;
import org.springframework.web.client.HttpClientErrorException;
import org.springframework.web.client.RestClientException;
import org.springframework.web.client.RestTemplate;
import org.springframework.web.multipart.MultipartFile;

import java.io.IOException;
import java.util.*;

/**
 * Independent service for the Lab Report Scanner (OCR extraction, Hybrid Clinical + ML
 * risk assessment, bilingual recommendations, caregiver alerts, and facility analytics).
 */
@Service
public class LabScanService {

    private static final Logger log = LoggerFactory.getLogger(LabScanService.class);
    private static final long MAX_FILE_BYTES = 10L * 1024 * 1024; // 10 MB
    private static final Set<String> ALLOWED_EXTENSIONS = Set.of("jpg", "jpeg", "png", "webp", "bmp", "pdf");

    private final LabScanReportRepository labScanReportRepository;
    private final ResidentRepository residentRepository;
    private final UserRepository userRepository;
    private final CaregiverRepository caregiverRepository;
    private final AlertRepository alertRepository;
    private final RecommendationRepository recommendationRepository;
    private final RestTemplate restTemplate;
    private final ObjectMapper objectMapper;
    private final String aiServiceBaseUrl;
    private ResidentAccessControlService accessControlService;

    @Autowired
    public LabScanService(
            LabScanReportRepository labScanReportRepository,
            ResidentRepository residentRepository,
            UserRepository userRepository,
            CaregiverRepository caregiverRepository,
            AlertRepository alertRepository,
            RecommendationRepository recommendationRepository,
            RestTemplate restTemplate,
            ObjectMapper objectMapper,
            @Value("${application.ai-service.base-url:http://127.0.0.1:8000}") String aiServiceBaseUrl
    ) {
        this.labScanReportRepository = labScanReportRepository;
        this.residentRepository = residentRepository;
        this.userRepository = userRepository;
        this.caregiverRepository = caregiverRepository;
        this.alertRepository = alertRepository;
        this.recommendationRepository = recommendationRepository;
        this.restTemplate = restTemplate;
        this.objectMapper = objectMapper;
        this.aiServiceBaseUrl = (aiServiceBaseUrl != null && aiServiceBaseUrl.endsWith("/"))
                ? aiServiceBaseUrl.substring(0, aiServiceBaseUrl.length() - 1)
                : aiServiceBaseUrl;
    }

    @Autowired(required = false)
    public void setAccessControlService(ResidentAccessControlService accessControlService) {
        this.accessControlService = accessControlService;
    }

    public ApiResponse<Map<String, Object>> extractOcr(MultipartFile file) {
        if (file == null || file.isEmpty()) {
            throw new BadRequestException("Please upload a non-empty lab report image or PDF.");
        }
        if (file.getSize() > MAX_FILE_BYTES) {
            throw new BadRequestException("Uploaded lab report exceeds the 10 MB maximum file size.");
        }
        String filename = file.getOriginalFilename() != null ? file.getOriginalFilename() : "lab_report.png";
        validateExtension(filename);

        byte[] bytes;
        try {
            bytes = file.getBytes();
        } catch (IOException e) {
            throw new BadRequestException("Could not read uploaded lab report file.");
        }

        HttpHeaders headers = new HttpHeaders();
        headers.setContentType(MediaType.MULTIPART_FORM_DATA);

        ByteArrayResource resource = new ByteArrayResource(bytes) {
            @Override
            public String getFilename() {
                return filename;
            }
        };
        MultiValueMap<String, Object> body = new LinkedMultiValueMap<>();
        body.add("file", resource);

        HttpEntity<MultiValueMap<String, Object>> entity = new HttpEntity<>(body, headers);
        String url = aiServiceBaseUrl + "/api/ml/lab-scanner/ocr-extract";
        Map<String, Object> response = postForMap(url, entity, "OCR extraction failed");
        return ApiResponse.ok(response, "Lab report OCR extraction completed");
    }

    public ApiResponse<Map<String, Object>> parseSampleText(String rawText) {
        if (rawText == null || rawText.trim().length() < 3) {
            throw new BadRequestException("Sample lab report text cannot be empty.");
        }
        HttpHeaders headers = new HttpHeaders();
        headers.setContentType(MediaType.APPLICATION_JSON);
        Map<String, Object> payload = Map.of("raw_text", rawText);
        String url = aiServiceBaseUrl + "/api/ml/lab-scanner/parse-text";
        Map<String, Object> response = postForMap(url, new HttpEntity<>(payload, headers), "Lab text parsing failed");
        return ApiResponse.ok(response, "Lab text parsed successfully");
    }

    public ApiResponse<Map<String, Object>> getSamples() {
        String url = aiServiceBaseUrl + "/api/ml/lab-scanner/samples";
        Map<String, Object> response = getForMap(url, "Could not retrieve sample lab reports");
        return ApiResponse.ok(response, "Sample lab reports retrieved");
    }

    public ApiResponse<Map<String, Object>> getModelInfo() {
        String url = aiServiceBaseUrl + "/api/ml/lab-scanner/model-info";
        Map<String, Object> response = getForMap(url, "Could not retrieve lab scanner model info");
        return ApiResponse.ok(response, "Lab scanner model info retrieved");
    }

    @Transactional
    public ApiResponse<LabScanReportResponse> analyzeAndSave(Long residentId, LabAnalyzeRequest request) {
        Resident resident = residentRepository.findById(residentId)
                .orElseThrow(() -> new ResourceNotFoundException("Resident not found with id: " + residentId));

        if (request.getBiomarkers() == null || request.getBiomarkers().isEmpty()) {
            throw new BadRequestException("At least one clinical lab biomarker is required.");
        }

        Double effectiveAge = request.getAge() != null
                ? request.getAge()
                : (resident.getAge() != null ? resident.getAge().doubleValue() : null);

        Map<String, Object> payload = new LinkedHashMap<>();
        payload.put("resident_id", residentId);
        if (effectiveAge != null) {
            payload.put("age", effectiveAge);
        }
        if (request.getSex() != null && !request.getSex().isBlank()) {
            payload.put("sex", request.getSex().trim().toLowerCase());
        }
        payload.put("biomarkers", request.getBiomarkers());

        HttpHeaders headers = new HttpHeaders();
        headers.setContentType(MediaType.APPLICATION_JSON);
        String url = aiServiceBaseUrl + "/api/ml/lab-scanner/analyze";
        Map<String, Object> analysis = postForMap(url, new HttpEntity<>(payload, headers), "Lab risk analysis failed");

        String overallTier = asString(analysis.get("overall_risk_tier"), "LOW");
        Double wellnessScore = asDouble(analysis.get("overall_wellness_score"));
        Integer abnormalCount = asInt(analysis.get("abnormal_count"));
        boolean criticalAlert = Boolean.TRUE.equals(analysis.get("critical_alert_triggered"));

        LabScanReport entity = LabScanReport.builder()
                .resident(resident)
                .scannedBy(SecurityUtils.getCurrentUserEmail().orElse("caregiver"))
                .sourceFileName(request.getSourceFileName() != null ? request.getSourceFileName() : "Lab Report Scan")
                .engineVersion(asString(analysis.get("engine_version"), "carevora_lab_hybrid_v1"))
                .biomarkersJson(writeJson(request.getBiomarkers()))
                .analysisJson(writeJson(analysis))
                .overallWellnessScore(wellnessScore)
                .overallRiskTier(overallTier)
                .glycemicTier(extractDomainTier(analysis, "glycemic"))
                .cardiovascularTier(extractDomainTier(analysis, "cardiovascular"))
                .liverTier(extractDomainTier(analysis, "liver"))
                .kidneyTier(extractDomainTier(analysis, "kidney"))
                .abnormalCount(abnormalCount)
                .criticalAlertTriggered(criticalAlert)
                .build();

        LabScanReport saved = labScanReportRepository.save(entity);

        raiseCaregiverAlertIfNeeded(resident, overallTier, wellnessScore, abnormalCount, criticalAlert);
        syncTopRecommendations(resident, analysis);

        return ApiResponse.ok(toResponse(saved), "Lab report risk analysis completed and saved");
    }

    @Transactional(readOnly = true)
    public ApiResponse<List<LabScanReportResponse>> getResidentHistory(Long residentId) {
        if (!residentRepository.existsById(residentId)) {
            throw new ResourceNotFoundException("Resident not found with id: " + residentId);
        }
        List<LabScanReportResponse> items = labScanReportRepository
                .findByResidentIdOrderByCreatedAtDesc(residentId)
                .stream()
                .map(this::toResponse)
                .toList();
        return ApiResponse.ok(items, "Resident lab scan history retrieved");
    }

    @Transactional(readOnly = true)
    public ApiResponse<LabScanReportResponse> getResidentLatest(Long residentId) {
        if (!residentRepository.existsById(residentId)) {
            throw new ResourceNotFoundException("Resident not found with id: " + residentId);
        }
        LabScanReport latest = labScanReportRepository
                .findFirstByResidentIdOrderByCreatedAtDesc(residentId)
                .orElse(null);
        return ApiResponse.ok(latest != null ? toResponse(latest) : null, "Latest lab scan retrieved");
    }

    @Transactional(readOnly = true)
    public ApiResponse<LabFacilitySummaryResponse> getFacilitySummary() {
        List<Resident> scopedResidents = resolveAccessibleResidents();
        Set<Long> scopedResidentIds = new HashSet<>();
        for (Resident r : scopedResidents) {
            scopedResidentIds.add(r.getId());
        }

        List<LabScanReport> allReports = labScanReportRepository.findAllByOrderByCreatedAtDesc()
                .stream()
                .filter(r -> r.getResident() != null && scopedResidentIds.contains(r.getResident().getId()))
                .toList();

        // Keep newest report per resident in this elder care home
        Map<Long, LabScanReport> latestByResident = new LinkedHashMap<>();
        for (LabScanReport r : allReports) {
            Long resId = r.getResident().getId();
            if (!latestByResident.containsKey(resId)) {
                latestByResident.put(resId, r);
            }
        }

        int low = 0, watch = 0, high = 0, critical = 0;
        double scoreSum = 0.0;
        int scoreCount = 0;
        Map<String, Integer> abnormalCounts = new LinkedHashMap<>();
        List<LabFacilitySummaryResponse.ResidentLabSnapshot> snapshots = new ArrayList<>();

        for (Resident res : scopedResidents) {
            LabScanReport latest = latestByResident.get(res.getId());
            String resName = res.getUser() != null ? res.getUser().getFullName() : "Resident #" + res.getId();

            if (latest != null) {
                String tier = latest.getOverallRiskTier() != null ? latest.getOverallRiskTier().toUpperCase() : "LOW";
                switch (tier) {
                    case "CRITICAL" -> critical++;
                    case "HIGH" -> high++;
                    case "WATCH" -> watch++;
                    default -> low++;
                }
                if (latest.getOverallWellnessScore() != null) {
                    scoreSum += latest.getOverallWellnessScore();
                    scoreCount++;
                }
                countAbnormalBiomarkers(latest.getAnalysisJson(), abnormalCounts);

                snapshots.add(LabFacilitySummaryResponse.ResidentLabSnapshot.builder()
                        .residentId(res.getId())
                        .residentName(resName)
                        .roomNumber(res.getRoomNumber())
                        .latestReportId(latest.getId())
                        .wellnessScore(latest.getOverallWellnessScore())
                        .overallRiskTier(tier)
                        .glycemicTier(latest.getGlycemicTier())
                        .cardiovascularTier(latest.getCardiovascularTier())
                        .liverTier(latest.getLiverTier())
                        .kidneyTier(latest.getKidneyTier())
                        .abnormalCount(latest.getAbnormalCount())
                        .criticalAlertTriggered(latest.getCriticalAlertTriggered())
                        .lastScannedAt(latest.getCreatedAt())
                        .build());
            } else {
                snapshots.add(LabFacilitySummaryResponse.ResidentLabSnapshot.builder()
                        .residentId(res.getId())
                        .residentName(resName)
                        .roomNumber(res.getRoomNumber())
                        .overallRiskTier("UNSCANNED")
                        .build());
            }
        }

        // Sort snapshots: CRITICAL -> HIGH -> WATCH -> LOW -> UNSCANNED
        snapshots.sort(Comparator.comparingInt(s -> tierSortRank(s.getOverallRiskTier())));

        // Sort abnormal biomarker counts descending
        Map<String, Integer> sortedAbnormal = new LinkedHashMap<>();
        abnormalCounts.entrySet().stream()
                .sorted((a, b) -> Integer.compare(b.getValue(), a.getValue()))
                .forEach(e -> sortedAbnormal.put(e.getKey(), e.getValue()));

        Double avgScore = scoreCount > 0 ? Math.round((scoreSum / scoreCount) * 10.0) / 10.0 : null;

        LabFacilitySummaryResponse summary = LabFacilitySummaryResponse.builder()
                .totalResidents(scopedResidents.size())
                .scannedResidents(latestByResident.size())
                .totalReports(allReports.size())
                .averageWellnessScore(avgScore)
                .lowRiskCount(low)
                .watchRiskCount(watch)
                .highRiskCount(high)
                .criticalRiskCount(critical)
                .abnormalBiomarkerCounts(sortedAbnormal)
                .residentSnapshots(snapshots)
                .build();

        return ApiResponse.ok(summary, "Facility lab scanner analytics retrieved");
    }

    /**
     * Resolve residents strictly scoped to the currently authenticated user's Elder Home
     * (mirrors ResidentService access rules).
     */
    private List<Resident> resolveAccessibleResidents() {
        Optional<User> currentUserOpt = SecurityUtils.getCurrentUser(userRepository);
        if (currentUserOpt.isEmpty()) {
            return Collections.emptyList();
        }
        User currentUser = currentUserOpt.get();
        UserRole role = currentUser.getRole();

        if (role == UserRole.ADMIN) {
            return residentRepository.findAll();
        }
        if (role == UserRole.CAREGIVER) {
            Optional<Caregiver> caregiverOpt = caregiverRepository.findByUserId(currentUser.getId());
            if (caregiverOpt.isPresent() && caregiverOpt.get().getElderHome() != null) {
                return residentRepository.findByElderHomeId(caregiverOpt.get().getElderHome().getId());
            }
            return Collections.emptyList();
        }
        if (role == UserRole.DOCTOR) {
            List<Resident> all = residentRepository.findAll();
            return accessControlService != null
                    ? accessControlService.filterAccessibleResidents(currentUser, all)
                    : Collections.emptyList();
        }
        return Collections.emptyList();
    }

    @Transactional
    public ApiResponse<Void> deleteReport(Long reportId) {
        if (!labScanReportRepository.existsById(reportId)) {
            throw new ResourceNotFoundException("Lab scan report not found with id: " + reportId);
        }
        labScanReportRepository.deleteById(reportId);
        return ApiResponse.ok(null, "Lab scan report deleted");
    }

    // ------------------------------------------------------------------ helpers

    private void raiseCaregiverAlertIfNeeded(
            Resident resident,
            String overallTier,
            Double wellnessScore,
            Integer abnormalCount,
            boolean criticalAlert
    ) {
        if (!"HIGH".equalsIgnoreCase(overallTier) && !"CRITICAL".equalsIgnoreCase(overallTier)) {
            return;
        }
        try {
            String name = resident.getUser() != null ? resident.getUser().getFullName() : "Resident #" + resident.getId();
            String title = criticalAlert
                    ? "URGENT Lab Report Alert — " + name
                    : "High-Risk Lab Report — " + name;
            String msg = String.format(
                    "Lab Report Scanner detected %s risk (%d abnormal biomarkers, Wellness Score %.0f/100). Prompt clinical review recommended.",
                    overallTier,
                    abnormalCount != null ? abnormalCount : 0,
                    wellnessScore != null ? wellnessScore : 0.0
            );
            Alert alert = Alert.builder()
                    .resident(resident)
                    .title(title.length() > 148 ? title.substring(0, 148) : title)
                    .message(msg.length() > 495 ? msg.substring(0, 495) : msg)
                    .type(AlertType.RISK_ALERT)
                    .priority(AlertPriority.HIGH)
                    .isRead(false)
                    .build();
            alertRepository.save(alert);
        } catch (Exception ex) {
            log.warn("Failed to raise caregiver alert for lab scan: {}", ex.getMessage());
        }
    }

    @SuppressWarnings("unchecked")
    private void syncTopRecommendations(Resident resident, Map<String, Object> analysis) {
        try {
            Object rawRecs = analysis.get("recommendations");
            if (!(rawRecs instanceof List<?> list) || list.isEmpty()) {
                return;
            }
            int added = 0;
            for (Object obj : list) {
                if (added >= 2) break;
                if (!(obj instanceof Map<?, ?> m)) continue;
                String priority = asString(m.get("priority"), "MEDIUM");
                if ("LOW".equalsIgnoreCase(priority)) continue;

                String title = asString(m.get("title"), "Lab Care Recommendation");
                String desc = asString(m.get("description"), "");
                String category = asString(m.get("category"), "medical_followup");
                String mappedPriority = ("URGENT".equalsIgnoreCase(priority) || "HIGH".equalsIgnoreCase(priority))
                        ? "High" : "Medium";

                Recommendation rec = Recommendation.builder()
                        .resident(resident)
                        .title(truncate("[Lab] " + title, 148))
                        .reason("Generated by Carevora Lab Report Scanner Hybrid AI")
                        .priority(mappedPriority)
                        .suggestedAction(truncate(desc, 495))
                        .iconKey("diet_plan".equals(category) ? "nutrition" : "stethoscope")
                        .active(true)
                        .build();
                recommendationRepository.save(rec);
                added++;
            }
        } catch (Exception ex) {
            log.warn("Could not sync lab recommendations to recommendations table: {}", ex.getMessage());
        }
    }

    @SuppressWarnings("unchecked")
    private void countAbnormalBiomarkers(String analysisJson, Map<String, Integer> counts) {
        Map<String, Object> parsed = readJsonMap(analysisJson);
        Object raw = parsed.get("abnormal_biomarkers");
        if (raw instanceof List<?> list) {
            for (Object item : list) {
                if (item instanceof Map<?, ?> m) {
                    String label = asString(m.get("label"), null);
                    if (label != null && !label.isBlank()) {
                        counts.merge(label, 1, Integer::sum);
                    }
                }
            }
        }
    }

    private LabScanReportResponse toResponse(LabScanReport entity) {
        Resident res = entity.getResident();
        String name = (res != null && res.getUser() != null) ? res.getUser().getFullName() : null;
        return LabScanReportResponse.builder()
                .id(entity.getId())
                .residentId(res != null ? res.getId() : null)
                .residentName(name)
                .roomNumber(res != null ? res.getRoomNumber() : null)
                .scannedBy(entity.getScannedBy())
                .sourceFileName(entity.getSourceFileName())
                .engineVersion(entity.getEngineVersion())
                .overallWellnessScore(entity.getOverallWellnessScore())
                .overallRiskTier(entity.getOverallRiskTier())
                .glycemicTier(entity.getGlycemicTier())
                .cardiovascularTier(entity.getCardiovascularTier())
                .liverTier(entity.getLiverTier())
                .kidneyTier(entity.getKidneyTier())
                .abnormalCount(entity.getAbnormalCount())
                .criticalAlertTriggered(entity.getCriticalAlertTriggered())
                .biomarkers(readJsonMap(entity.getBiomarkersJson()))
                .analysis(readJsonMap(entity.getAnalysisJson()))
                .createdAt(entity.getCreatedAt())
                .build();
    }

    private Map<String, Object> postForMap(String url, HttpEntity<?> entity, String errorPrefix) {
        try {
            ResponseEntity<String> res = restTemplate.postForEntity(url, entity, String.class);
            return readJsonMap(res.getBody());
        } catch (HttpClientErrorException ex) {
            String detail = extractDetail(ex.getResponseBodyAsString());
            throw new BadRequestException(detail != null ? detail : (errorPrefix + ": " + ex.getStatusCode()));
        } catch (RestClientException ex) {
            throw new AiServiceException(errorPrefix + ": Unable to reach Carevora AI service at " + aiServiceBaseUrl, ex);
        }
    }

    private Map<String, Object> getForMap(String url, String errorPrefix) {
        try {
            ResponseEntity<String> res = restTemplate.getForEntity(url, String.class);
            return readJsonMap(res.getBody());
        } catch (RestClientException ex) {
            throw new AiServiceException(errorPrefix + ": Unable to reach Carevora AI service at " + aiServiceBaseUrl, ex);
        }
    }

    private String extractDetail(String body) {
        if (body == null || body.isBlank()) return null;
        Map<String, Object> map = readJsonMap(body);
        Object d = map.get("detail");
        return d != null ? d.toString() : null;
    }

    private void validateExtension(String filename) {
        int dot = filename.lastIndexOf('.');
        if (dot >= 0 && dot < filename.length() - 1) {
            String ext = filename.substring(dot + 1).toLowerCase(Locale.ROOT);
            if (!ALLOWED_EXTENSIONS.contains(ext)) {
                throw new BadRequestException("Unsupported file format '." + ext + "'. Upload JPG, PNG, WEBP, or PDF.");
            }
        }
    }

    @SuppressWarnings("unchecked")
    private String extractDomainTier(Map<String, Object> analysis, String key) {
        Object domainsObj = analysis.get("domains");
        if (domainsObj instanceof Map<?, ?> domains) {
            Object d = domains.get(key);
            if (d instanceof Map<?, ?> dm) {
                return asString(dm.get("risk_tier"), "NOT_ASSESSED");
            }
        }
        return "NOT_ASSESSED";
    }

    private int tierSortRank(String tier) {
        if (tier == null) return 5;
        return switch (tier.toUpperCase(Locale.ROOT)) {
            case "CRITICAL" -> 0;
            case "HIGH" -> 1;
            case "WATCH" -> 2;
            case "LOW" -> 3;
            default -> 4;
        };
    }

    private String writeJson(Object obj) {
        try {
            return objectMapper.writeValueAsString(obj);
        } catch (JsonProcessingException e) {
            return "{}";
        }
    }

    private Map<String, Object> readJsonMap(String json) {
        if (json == null || json.isBlank()) return new LinkedHashMap<>();
        try {
            return objectMapper.readValue(json, new TypeReference<>() {});
        } catch (Exception e) {
            return new LinkedHashMap<>();
        }
    }

    private String asString(Object o, String fallback) {
        return o != null ? o.toString() : fallback;
    }

    private Double asDouble(Object o) {
        if (o instanceof Number n) return n.doubleValue();
        if (o != null) {
            try { return Double.parseDouble(o.toString()); } catch (NumberFormatException ignored) {}
        }
        return null;
    }

    private Integer asInt(Object o) {
        if (o instanceof Number n) return n.intValue();
        if (o != null) {
            try { return Integer.parseInt(o.toString()); } catch (NumberFormatException ignored) {}
        }
        return 0;
    }

    private String truncate(String s, int maxLen) {
        if (s == null) return "";
        return s.length() > maxLen ? s.substring(0, maxLen) : s;
    }
}
