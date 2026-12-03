package com.carevora.dto.auth;

import jakarta.validation.constraints.NotBlank;
import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Data;
import lombok.NoArgsConstructor;

@Data
@Builder
@NoArgsConstructor
@AllArgsConstructor
public class FaceLoginRequest {

    @NotBlank(message = "Face photo is required")
    private String imageBase64;

    /**
     * Optional second live frame captured ~550ms later for automatic liveness / anti-spoofing verification.
     */
    private String livenessFrameBase64;
}
