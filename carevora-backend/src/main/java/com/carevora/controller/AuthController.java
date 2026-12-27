package com.carevora.controller;

import com.carevora.dto.ApiResponse;
import com.carevora.dto.auth.ChangePasswordRequest;
import com.carevora.dto.auth.FaceLoginRequest;
import com.carevora.dto.auth.FacilityAccessRequest;
import com.carevora.dto.auth.LoginRequest;
import com.carevora.dto.auth.LoginResponse;
import com.carevora.dto.auth.RegisterRequest;
import com.carevora.dto.auth.UpdateAvatarRequest;
import com.carevora.dto.elderhome.ElderHomeResponse;
import com.carevora.service.AuthService;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/auth")
@RequiredArgsConstructor
@Tag(name = "Authentication & Onboarding", description = "Endpoints for Elder, Caregiver, Doctor auth and elder home onboarding")
public class AuthController {

    private final AuthService authService;

    @PostMapping("/login")
    @Operation(summary = "Login with email and password")
    public ResponseEntity<ApiResponse<LoginResponse>> login(@Valid @RequestBody LoginRequest request) {
        return ResponseEntity.ok(authService.login(request));
    }

    @PostMapping("/face/login")
    @Operation(summary = "Passwordless login using live facial recognition (elder-friendly)")
    public ResponseEntity<ApiResponse<LoginResponse>> loginWithFace(@Valid @RequestBody FaceLoginRequest request) {
        return ResponseEntity.ok(authService.loginWithFace(request));
    }

    @PostMapping("/face/enroll")
    @Operation(summary = "Register or update face profile for the currently authenticated user")
    public ResponseEntity<ApiResponse<LoginResponse>> enrollFace(@Valid @RequestBody FaceLoginRequest request) {
        return ResponseEntity.ok(authService.enrollFaceForCurrentUser(request));
    }

    @PostMapping("/change-password")
    @Operation(summary = "Update password for the currently authenticated Elder or Caregiver")
    public ResponseEntity<ApiResponse<Void>> changePassword(@Valid @RequestBody ChangePasswordRequest request) {
        return ResponseEntity.ok(authService.changePassword(request));
    }

    @PostMapping("/register")
    @Operation(summary = "Register a new user (Caregiver, Elder, Doctor) with elder home selection")
    public ResponseEntity<ApiResponse<LoginResponse>> register(@Valid @RequestBody RegisterRequest request) {
        return ResponseEntity.ok(authService.register(request));
    }

    @PostMapping("/facility-request")
    @Operation(summary = "Onboard and register an elder care facility community (Request Facility Access modal)")
    public ResponseEntity<ApiResponse<ElderHomeResponse>> requestFacilityAccess(@Valid @RequestBody FacilityAccessRequest request) {
        return ResponseEntity.ok(authService.requestFacilityAccess(request));
    }

    @PostMapping("/avatar")
    @Operation(summary = "Update or remove profile picture for the currently authenticated Elder or Caregiver")
    public ResponseEntity<ApiResponse<LoginResponse>> updateAvatar(@RequestBody UpdateAvatarRequest request) {
        return ResponseEntity.ok(authService.updateCurrentUserAvatar(request));
    }

    @GetMapping("/me")
    @Operation(summary = "Get current authenticated user's profile and assigned elder home")
    public ResponseEntity<ApiResponse<LoginResponse>> getCurrentUser() {
        return ResponseEntity.ok(authService.getCurrentUserProfile());
    }
}
