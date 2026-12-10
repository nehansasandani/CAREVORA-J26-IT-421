package com.carevora.controller;

import com.carevora.dto.ApiResponse;
import com.carevora.dto.dana.DanaBookingRequest;
import com.carevora.dto.dana.DanaBookingResponse;
import com.carevora.service.DanaBookingService;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

import java.util.Map;

@RestController
@RequestMapping("/api/dana-bookings")
@RequiredArgsConstructor
@Tag(name = "Dana & Alms Bookings", description = "Facility-scoped meal and donation booking persistence")
public class DanaBookingController {

    private final DanaBookingService danaBookingService;

    @GetMapping
    @Operation(summary = "List all Dana bookings for the authenticated user's elder home")
    public ResponseEntity<ApiResponse<Map<String, Object>>> getBookings() {
        return ResponseEntity.ok(danaBookingService.getBookingsForCurrentFacility());
    }

    @PostMapping
    @Operation(summary = "Create a new Dana booking in the database")
    public ResponseEntity<ApiResponse<DanaBookingResponse>> createBooking(
            @Valid @RequestBody DanaBookingRequest request) {
        return ResponseEntity.ok(danaBookingService.createBooking(request));
    }

    @PutMapping("/{id}")
    @Operation(summary = "Update an existing Dana booking (details, items, call reminder, or completion)")
    public ResponseEntity<ApiResponse<DanaBookingResponse>> updateBooking(
            @PathVariable Long id,
            @Valid @RequestBody DanaBookingRequest request) {
        return ResponseEntity.ok(danaBookingService.updateBooking(id, request));
    }

    @DeleteMapping("/{id}")
    @Operation(summary = "Delete a Dana booking from the database")
    public ResponseEntity<ApiResponse<Void>> deleteBooking(@PathVariable Long id) {
        return ResponseEntity.ok(danaBookingService.deleteBooking(id));
    }
}
