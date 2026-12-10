package com.carevora.dto.dana;

import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Data;
import lombok.NoArgsConstructor;

import java.util.List;

@Data
@Builder
@NoArgsConstructor
@AllArgsConstructor
public class DanaBookingResponse {
    private Long id;
    private Long elderHomeId;
    private String donorName;
    private String phone;
    private String occasionOrGroup;
    private String dateIso;
    private String mealType;
    private Integer residentCount;
    private List<DanaBookingRequest.DanaItemDto> items;
    private String dietaryNote;
    private Boolean reminderSent;
    private String reminderCallTime;
    private Boolean isCompleted;
    private String createdBy;
}
