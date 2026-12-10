package com.carevora.service;

import com.carevora.dto.ApiResponse;
import com.carevora.dto.dana.DanaBookingRequest;
import com.carevora.dto.dana.DanaBookingResponse;
import com.carevora.entity.Caregiver;
import com.carevora.entity.DanaBooking;
import com.carevora.entity.ElderHome;
import com.carevora.entity.Resident;
import com.carevora.entity.User;
import com.carevora.exception.BadRequestException;
import com.carevora.exception.ResourceNotFoundException;
import com.carevora.repository.CaregiverRepository;
import com.carevora.repository.DanaBookingRepository;
import com.carevora.repository.ElderHomeRepository;
import com.carevora.repository.ResidentRepository;
import com.carevora.repository.UserRepository;
import com.carevora.security.SecurityUtils;
import com.fasterxml.jackson.core.type.TypeReference;
import com.fasterxml.jackson.databind.ObjectMapper;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.Collections;
import java.util.List;
import java.util.Map;

@Service
@RequiredArgsConstructor
public class DanaBookingService {

    private final DanaBookingRepository danaBookingRepository;
    private final UserRepository userRepository;
    private final CaregiverRepository caregiverRepository;
    private final ResidentRepository residentRepository;
    private final ElderHomeRepository elderHomeRepository;
    private final ObjectMapper objectMapper;

    private User requireCurrentUser() {
        return SecurityUtils.getCurrentUser(userRepository)
                .orElseThrow(() -> new BadRequestException("User session expired or not authenticated"));
    }

    private Long resolveElderHomeId(User user) {
        Caregiver cg = caregiverRepository.findByUserId(user.getId()).orElse(null);
        if (cg != null && cg.getElderHome() != null) {
            return cg.getElderHome().getId();
        }
        Resident res = residentRepository.findByUserId(user.getId()).orElse(null);
        if (res != null && res.getElderHome() != null) {
            return res.getElderHome().getId();
        }
        return elderHomeRepository.findAll().stream()
                .findFirst()
                .map(ElderHome::getId)
                .orElse(1L);
    }

    private LocalDate parseBookingDate(String raw) {
        if (raw == null || raw.isBlank()) {
            return LocalDate.now();
        }
        String trimmed = raw.trim();
        try {
            if (trimmed.length() >= 10) {
                return LocalDate.parse(trimmed.substring(0, 10));
            }
            return LocalDate.parse(trimmed);
        } catch (Exception e) {
            try {
                return LocalDateTime.parse(trimmed).toLocalDate();
            } catch (Exception ex) {
                throw new BadRequestException("Invalid booking date format. Expected YYYY-MM-DD.");
            }
        }
    }

    private String serializeItems(List<DanaBookingRequest.DanaItemDto> items) {
        if (items == null) return "[]";
        try {
            return objectMapper.writeValueAsString(items);
        } catch (Exception e) {
            return "[]";
        }
    }

    private List<DanaBookingRequest.DanaItemDto> deserializeItems(String json) {
        if (json == null || json.isBlank()) return Collections.emptyList();
        try {
            return objectMapper.readValue(json, new TypeReference<>() {});
        } catch (Exception e) {
            return Collections.emptyList();
        }
    }

    private DanaBookingResponse toResponse(DanaBooking entity) {
        return DanaBookingResponse.builder()
                .id(entity.getId())
                .elderHomeId(entity.getElderHomeId())
                .donorName(entity.getDonorName())
                .phone(entity.getPhone())
                .occasionOrGroup(entity.getOccasionOrGroup() == null ? "" : entity.getOccasionOrGroup())
                .dateIso(entity.getBookingDate().toString())
                .mealType(entity.getMealType())
                .residentCount(entity.getResidentCount())
                .items(deserializeItems(entity.getItemsJson()))
                .dietaryNote(entity.getDietaryNote() == null ? "" : entity.getDietaryNote())
                .reminderSent(Boolean.TRUE.equals(entity.getReminderSent()))
                .reminderCallTime(entity.getReminderCallTime())
                .isCompleted(Boolean.TRUE.equals(entity.getIsCompleted()))
                .createdBy(entity.getCreatedBy())
                .build();
    }

    @Transactional(readOnly = true)
    public ApiResponse<Map<String, Object>> getBookingsForCurrentFacility() {
        User user = requireCurrentUser();
        Long homeId = resolveElderHomeId(user);
        List<DanaBookingResponse> bookings = danaBookingRepository
                .findByElderHomeIdOrderByBookingDateAscIdAsc(homeId)
                .stream()
                .map(this::toResponse)
                .toList();
        long facilityResidents = residentRepository.countByElderHomeId(homeId);
        return ApiResponse.ok(Map.of(
                "elderHomeId", homeId,
                "facilityResidentCount", facilityResidents,
                "bookings", bookings
        ));
    }

    @Transactional
    public ApiResponse<DanaBookingResponse> createBooking(DanaBookingRequest req) {
        User user = requireCurrentUser();
        Long homeId = resolveElderHomeId(user);

        DanaBooking entity = DanaBooking.builder()
                .elderHomeId(homeId)
                .donorName(req.getDonorName().trim())
                .phone(req.getPhone().trim())
                .occasionOrGroup(req.getOccasionOrGroup() == null ? "" : req.getOccasionOrGroup().trim())
                .bookingDate(parseBookingDate(req.getDateIso()))
                .mealType(req.getMealType().trim())
                .residentCount(req.getResidentCount() == null || req.getResidentCount() < 1 ? 1 : req.getResidentCount())
                .itemsJson(serializeItems(req.getItems()))
                .dietaryNote(req.getDietaryNote() == null ? "" : req.getDietaryNote().trim())
                .reminderSent(Boolean.TRUE.equals(req.getReminderSent()))
                .reminderCallTime(req.getReminderCallTime())
                .isCompleted(Boolean.TRUE.equals(req.getIsCompleted()))
                .createdBy(user.getFullName())
                .build();

        DanaBooking saved = danaBookingRepository.save(entity);
        return ApiResponse.ok(toResponse(saved), "Dana booking created successfully");
    }

    @Transactional
    public ApiResponse<DanaBookingResponse> updateBooking(Long id, DanaBookingRequest req) {
        User user = requireCurrentUser();
        Long homeId = resolveElderHomeId(user);

        DanaBooking entity = danaBookingRepository.findByIdAndElderHomeId(id, homeId)
                .orElseThrow(() -> new ResourceNotFoundException("Dana booking not found with id: " + id));

        entity.setDonorName(req.getDonorName().trim());
        entity.setPhone(req.getPhone().trim());
        entity.setOccasionOrGroup(req.getOccasionOrGroup() == null ? "" : req.getOccasionOrGroup().trim());
        entity.setBookingDate(parseBookingDate(req.getDateIso()));
        entity.setMealType(req.getMealType().trim());
        entity.setResidentCount(req.getResidentCount() == null || req.getResidentCount() < 1 ? 1 : req.getResidentCount());
        if (req.getItems() != null) {
            entity.setItemsJson(serializeItems(req.getItems()));
        }
        entity.setDietaryNote(req.getDietaryNote() == null ? "" : req.getDietaryNote().trim());
        if (req.getReminderSent() != null) {
            entity.setReminderSent(req.getReminderSent());
        }
        entity.setReminderCallTime(req.getReminderCallTime());
        if (req.getIsCompleted() != null) {
            entity.setIsCompleted(req.getIsCompleted());
        }

        DanaBooking saved = danaBookingRepository.save(entity);
        return ApiResponse.ok(toResponse(saved), "Dana booking updated successfully");
    }

    @Transactional
    public ApiResponse<Void> deleteBooking(Long id) {
        User user = requireCurrentUser();
        Long homeId = resolveElderHomeId(user);

        DanaBooking entity = danaBookingRepository.findByIdAndElderHomeId(id, homeId)
                .orElseThrow(() -> new ResourceNotFoundException("Dana booking not found with id: " + id));

        danaBookingRepository.delete(entity);
        return ApiResponse.ok(null, "Dana booking deleted successfully");
    }
}
