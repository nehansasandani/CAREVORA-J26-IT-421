package com.carevora.dto.auth;

import lombok.Data;

@Data
public class UpdateAvatarRequest {
    /**
     * Base64 data URL (e.g. data:image/jpeg;base64,...) or image URL.
     * Null or blank clears the user's current profile picture.
     */
    private String avatarUrl;
}
