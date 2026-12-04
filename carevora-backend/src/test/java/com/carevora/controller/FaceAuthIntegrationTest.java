package com.carevora.controller;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;

import javax.imageio.ImageIO;
import java.awt.Color;
import java.awt.Graphics2D;
import java.awt.image.BufferedImage;
import java.io.ByteArrayOutputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Base64;
import java.util.HashMap;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class FaceAuthIntegrationTest {

    @Autowired
    private MockMvc mockMvc;

    @Autowired
    private ObjectMapper objectMapper;

    private String loadSampleFaceBase64(String filename) throws Exception {
        Path path = Path.of("..", "assets", "images", "landing", filename);
        if (Files.exists(path)) {
            byte[] bytes = Files.readAllBytes(path);
            return "data:image/jpeg;base64," + Base64.getEncoder().encodeToString(bytes);
        }
        // Fallback synthetic textured face-like image if run outside monorepo root
        BufferedImage img = new BufferedImage(180, 180, BufferedImage.TYPE_INT_RGB);
        Graphics2D g = img.createGraphics();
        g.setColor(new Color(40, 50, 70));
        g.fillRect(0, 0, 180, 180);
        g.setColor(new Color(210, 155, 120));
        g.fillOval(40, 30, 100, 120);
        g.setColor(new Color(45, 30, 25));
        g.fillOval(62, 68, 16, 12);
        g.fillOval(102, 68, 16, 12);
        g.fillRect(85, 84, 10, 24);
        g.fillArc(68, 110, 44, 20, 180, 180);
        g.dispose();
        ByteArrayOutputStream baos = new ByteArrayOutputStream();
        ImageIO.write(img, "jpg", baos);
        return "data:image/jpeg;base64," + Base64.getEncoder().encodeToString(baos.toByteArray());
    }

    private String createBlankImageBase64() throws Exception {
        BufferedImage img = new BufferedImage(120, 120, BufferedImage.TYPE_INT_RGB);
        Graphics2D g = img.createGraphics();
        g.setColor(Color.LIGHT_GRAY);
        g.fillRect(0, 0, 120, 120);
        g.dispose();
        ByteArrayOutputStream baos = new ByteArrayOutputStream();
        ImageIO.write(img, "jpg", baos);
        return "data:image/jpeg;base64," + Base64.getEncoder().encodeToString(baos.toByteArray());
    }

    @Test
    void registerElderWithFaceAndLoginWithFace() throws Exception {
        String elderFaceNeutral = loadSampleFaceBase64("senior_neutral_calm_face.jpg");
        String elderFaceHappy = loadSampleFaceBase64("senior_happy_face.jpg");
        String otherPersonFace = loadSampleFaceBase64("testimonial_2.jpg");
        String blankImage = createBlankImageBase64();

        // 1. Register elder WITH face image
        Map<String, Object> registerReq = new HashMap<>();
        registerReq.put("fullName", "Kamala Perera");
        registerReq.put("email", "kamala.face.test@carevora.com");
        registerReq.put("password", "carevora123");
        registerReq.put("role", "ELDER");
        registerReq.put("age", 74);
        registerReq.put("roomNumber", "205");
        registerReq.put("faceImageBase64", elderFaceNeutral);

        mockMvc.perform(post("/api/auth/register")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(registerReq)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.success").value(true))
                .andExpect(jsonPath("$.data.email").value("kamala.face.test@carevora.com"))
                .andExpect(jsonPath("$.data.faceLoginEnabled").value(true))
                .andExpect(jsonPath("$.data.token").isNotEmpty());

        // 2. Passwordless Face Login with the same elder (different expression)
        Map<String, Object> faceLoginReq = Map.of("imageBase64", elderFaceHappy);
        MvcResult loginResult = mockMvc.perform(post("/api/auth/face/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(faceLoginReq)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.success").value(true))
                .andExpect(jsonPath("$.data.email").value("kamala.face.test@carevora.com"))
                .andExpect(jsonPath("$.data.role").value("ELDER"))
                .andExpect(jsonPath("$.data.token").isNotEmpty())
                .andReturn();

        JsonNode loginJson = objectMapper.readTree(loginResult.getResponse().getContentAsString());
        assertThat(loginJson.path("data").path("token").asText()).isNotBlank();

        // 3. Different person's face must NOT log in as Kamala
        if (Files.exists(Path.of("..", "assets", "images", "landing", "testimonial_2.jpg"))) {
            mockMvc.perform(post("/api/auth/face/login")
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(objectMapper.writeValueAsString(Map.of("imageBase64", otherPersonFace))))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.success").value(false));
        }

        // 4. Static replay liveness spoof (exact same frame sent twice) must be rejected
        Map<String, Object> spoofReq = Map.of(
                "imageBase64", elderFaceHappy,
                "livenessFrameBase64", elderFaceHappy
        );
        mockMvc.perform(post("/api/auth/face/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(spoofReq)))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.success").value(false));

        // 5. Genuine live motion pair (neutral -> happy) must pass liveness and log in
        if (Files.exists(Path.of("..", "assets", "images", "landing", "senior_happy_face.jpg"))) {
            Map<String, Object> livePairReq = Map.of(
                    "imageBase64", elderFaceNeutral,
                    "livenessFrameBase64", elderFaceHappy
            );
            mockMvc.perform(post("/api/auth/face/login")
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(objectMapper.writeValueAsString(livePairReq)))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.success").value(true))
                    .andExpect(jsonPath("$.data.email").value("kamala.face.test@carevora.com"));
        }

        // 6. Blank image must be cleanly rejected
        mockMvc.perform(post("/api/auth/face/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(objectMapper.writeValueAsString(Map.of("imageBase64", blankImage))))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.success").value(false));
    }
}
