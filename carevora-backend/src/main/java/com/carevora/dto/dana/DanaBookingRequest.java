package com.carevora.dto.dana;

import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import lombok.Data;

import java.util.List;

@Data
public class DanaBookingRequest {

    @NotBlank(message = "Donor name is required")
    private String donorName;

    @NotBlank(message = "Phone number is required")
    private String phone;

    private String occasionOrGroup;

    @NotBlank(message = "Booking date (YYYY-MM-DD) is required")
    private String dateIso;

    @NotBlank(message = "Meal type is required")
    private String mealType;

    @NotNull(message = "Resident count is required")
    @Min(value = 1, message = "Resident count must be at least 1")
    private Integer residentCount;

    private List<DanaItemDto> items;

    private String dietaryNote;

    private Boolean reminderSent;

    private String reminderCallTime;

    private Boolean isCompleted;

    @Data
    public static class DanaItemDto {
        private String name;
        private boolean checked;
    }
}
