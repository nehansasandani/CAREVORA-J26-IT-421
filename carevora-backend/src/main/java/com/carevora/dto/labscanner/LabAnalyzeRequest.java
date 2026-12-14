package com.carevora.dto.labscanner;

import jakarta.validation.constraints.NotEmpty;
import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Data;
import lombok.NoArgsConstructor;

import java.util.Map;

@Data
@Builder
@NoArgsConstructor
@AllArgsConstructor
public class LabAnalyzeRequest {

    @NotEmpty(message = "At least one clinical lab biomarker value is required")
    private Map<String, Double> biomarkers;

    private Double age;

    private String sex; // "male" | "female"

    private String sourceFileName;
}
