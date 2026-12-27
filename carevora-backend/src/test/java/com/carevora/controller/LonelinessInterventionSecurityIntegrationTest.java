package com.carevora.controller;

import com.carevora.dto.ApiResponse;
import com.carevora.dto.auth.LoginRequest;
import com.carevora.dto.auth.LoginResponse;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDate;

import static org.hamcrest.Matchers.*;
import static org.junit.jupiter.api.Assertions.*;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest
@AutoConfigureMockMvc
@Transactional
class LonelinessInterventionSecurityIntegrationTest {

    @Autowired
    private MockMvc mockMvc;

    @Autowired
    private ObjectMapper objectMapper;

    private String obtainToken(String email, String password) throws Exception {
        LoginRequest req = new LoginRequest();
        req.setEmail(email);
        req.setPassword(password);

        MvcResult result = mockMvc.perform(post("/api/auth/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(req)))
                .andExpect(status().isOk())
                .andReturn();

        ApiResponse<?> apiResponse = objectMapper.readValue(
                result.getResponse().getContentAsString(), ApiResponse.class);
        LoginResponse loginResp = objectMapper.convertValue(apiResponse.getData(), LoginResponse.class);
        return loginResp.getToken();
    }

    @Test
    @DisplayName("Anonymous requests to Elder and Caregiver loneliness intervention endpoints return 401")
    void anonymousRequestsBlocked() throws Exception {
        mockMvc.perform(get("/api/loneliness-interventions/elder/residents/1/activities"))
                .andExpect(status().isUnauthorized());
        mockMvc.perform(get("/api/loneliness-interventions/caregiver/residents/1/hub"))
                .andExpect(status().isUnauthorized());
    }

    @Test
    @DisplayName("Strict Dual-Role RBAC: Elder cannot access ANY caregiver intervention management endpoint (403)")
    void elderBlockedFromAllCaregiverEndpoints() throws Exception {
        String elder1Token = obtainToken("sarah.jenkins@carevora.com", "carevora123");

        mockMvc.perform(get("/api/loneliness-interventions/caregiver/residents/1/hub")
                        .header("Authorization", "Bearer " + elder1Token))
                .andExpect(status().isForbidden());

        mockMvc.perform(post("/api/loneliness-interventions/caregiver/residents/1/recommendations/generate")
                        .header("Authorization", "Bearer " + elder1Token))
                .andExpect(status().isForbidden());

        mockMvc.perform(put("/api/loneliness-interventions/caregiver/residents/1/preferences")
                        .header("Authorization", "Bearer " + elder1Token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"catalogActivityId\":1,\"preferenceLevel\":\"ENJOYS\"}"))
                .andExpect(status().isForbidden());

        mockMvc.perform(post("/api/loneliness-interventions/caregiver/residents/1/schedule")
                        .header("Authorization", "Bearer " + elder1Token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"catalogActivityId\":1,\"timeSlot\":\"MORNING\"}"))
                .andExpect(status().isForbidden());

        mockMvc.perform(post("/api/loneliness-interventions/caregiver/residents/1/daily-summary")
                        .header("Authorization", "Bearer " + elder1Token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"caregiverNotes\":\"Attempted elder write\"}"))
                .andExpect(status().isForbidden());
    }

    @Test
    @DisplayName("Cross-resident & Cross-facility IDOR blocked (403) across loneliness intervention APIs")
    void crossResidentAndCrossFacilityIdorBlocked() throws Exception {
        String elder1Token = obtainToken("sarah.jenkins@carevora.com", "carevora123");
        String caregiver1Token = obtainToken("eleanor.vance@carevora.com", "carevora_admin");

        // Elder 1 cannot access Resident 2's personalized activities
        mockMvc.perform(get("/api/loneliness-interventions/elder/residents/2/activities")
                        .header("Authorization", "Bearer " + elder1Token))
                .andExpect(status().isForbidden());

        // Caregiver 1 (Facility 1) cannot access Resident 3 (Facility 2)
        mockMvc.perform(get("/api/loneliness-interventions/caregiver/residents/3/hub")
                        .header("Authorization", "Bearer " + caregiver1Token))
                .andExpect(status().isForbidden());
    }

    @Test
    @DisplayName("End-to-End Dual-Role Cycle: Caregiver schedules -> Elder sees zero clinical labels, accepts, completes & submits feedback -> Caregiver views feedback")
    void endToEndDualRoleCycleWithZeroClinicalLeakageToElder() throws Exception {
        String elder1Token = obtainToken("sarah.jenkins@carevora.com", "carevora123");
        String caregiver1Token = obtainToken("eleanor.vance@carevora.com", "carevora_admin");
        String today = LocalDate.now().toString();

        // 1. Caregiver loads hub to ensure catalogue is seeded and obtains first catalogue item id
        MvcResult hubInitRes = mockMvc.perform(get("/api/loneliness-interventions/caregiver/residents/1/hub")
                        .param("date", today)
                        .header("Authorization", "Bearer " + caregiver1Token))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.catalogue", hasSize(greaterThanOrEqualTo(12))))
                .andReturn();

        JsonNode hubInitJson = objectMapper.readTree(hubInitRes.getResponse().getContentAsString());
        long catalogId = hubInitJson.at("/data/catalogue/0/id").asLong();

        // 2. Caregiver assigns activity with both a private clinical note and a friendly elder note
        MvcResult schedRes = mockMvc.perform(post("/api/loneliness-interventions/caregiver/residents/1/schedule")
                        .header("Authorization", "Bearer " + caregiver1Token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"catalogActivityId\":" + catalogId
                                + ",\"scheduledDate\":\"" + today + "\""
                                + ",\"timeSlot\":\"MORNING\""
                                + ",\"caregiverInstructionNote\":\"STAFF-ONLY: monitor high loneliness risk score 5/6 and UCLA-3 8/9\""
                                + ",\"elderFriendlyNote\":\"Enjoy a relaxing game with your friend this morning!\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.elderChoiceStatus", is("AWAITING_ELDER")))
                .andReturn();

        long scheduledId = objectMapper.readTree(schedRes.getResponse().getContentAsString())
                .at("/data/id").asLong();

        // 3. Elder fetches sanitized activities feed -> verify ZERO clinical risk / UCLA-3 / staff note leakage
        MvcResult elderFeedRes = mockMvc.perform(get("/api/loneliness-interventions/elder/residents/1/activities")
                        .param("date", today)
                        .header("Authorization", "Bearer " + elder1Token))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.todayActivities", hasSize(1)))
                .andExpect(jsonPath("$.data.todayActivities[0].friendlyNote",
                        is("Enjoy a relaxing game with your friend this morning!")))
                .andReturn();

        String rawElderJson = elderFeedRes.getResponse().getContentAsString();
        assertFalse(rawElderJson.contains("STAFF-ONLY"), "Staff facilitation note must never leak to Elder");
        assertFalse(rawElderJson.contains("UCLA-3"), "UCLA-3 clinical data must never leak to Elder");
        assertFalse(rawElderJson.contains("caregiverInstructionNote"), "Caregiver note field must not exist in Elder DTO");
        assertFalse(rawElderJson.contains("caregiverRationale"), "Caregiver rationale field must not exist in Elder DTO");
        assertFalse(rawElderJson.contains("dailyRiskTier"), "Clinical risk tier field must not exist in Elder DTO");
        assertFalse(rawElderJson.contains("suitableRiskTiers"), "Risk tier mapping must not exist in Elder catalogue DTO");

        // 4. Elder autonomously accepts, completes, and submits separate 5-option feedback
        mockMvc.perform(post("/api/loneliness-interventions/elder/residents/1/activities/" + scheduledId + "/respond")
                        .header("Authorization", "Bearer " + elder1Token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"decision\":\"ACCEPT\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.elderChoiceStatus", is("ACCEPTED")));

        mockMvc.perform(post("/api/loneliness-interventions/elder/residents/1/activities/" + scheduledId + "/progress")
                        .header("Authorization", "Bearer " + elder1Token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"action\":\"COMPLETE\",\"actualDurationMinutes\":25}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.activityStatus", is("COMPLETED")));

        mockMvc.perform(post("/api/loneliness-interventions/elder/residents/1/activities/" + scheduledId + "/feedback")
                        .header("Authorization", "Bearer " + elder1Token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"feedbackOption\":\"FEEL_MORE_CONNECTED\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.elderFeedbackOption", is("FEEL_MORE_CONNECTED")));

        // 5. Caregiver reviews hub and sees Elder's completion, duration, and feedback
        mockMvc.perform(get("/api/loneliness-interventions/caregiver/residents/1/hub")
                        .param("date", today)
                        .header("Authorization", "Bearer " + caregiver1Token))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.scheduledActivities[0].elderChoiceStatus", is("ACCEPTED")))
                .andExpect(jsonPath("$.data.scheduledActivities[0].activityStatus", is("COMPLETED")))
                .andExpect(jsonPath("$.data.scheduledActivities[0].actualDurationMinutes", is(25)))
                .andExpect(jsonPath("$.data.scheduledActivities[0].elderFeedbackOption", is("FEEL_MORE_CONNECTED")))
                .andExpect(jsonPath("$.data.dailySummary.activitiesCompletedCount", is(1)));
    }
}
