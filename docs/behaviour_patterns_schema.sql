-- Carevora Behaviour Patterns (Option A) - Isolated Persistence Schema
-- Purpose: Stores structured non-diagnostic caregiver & doctor behaviour pattern
-- observations and educational quiz mastery separately from existing tables
-- (emotional_assessments, social_audits, ralpa_trajectories).
-- Note: Zero existing tables or backend endpoints are altered.

CREATE TABLE IF NOT EXISTS behaviour_pattern_observations (
    id UUID PRIMARY KEY,
    resident_id INTEGER NOT NULL,
    resident_name VARCHAR(160) NOT NULL,
    behaviour_category VARCHAR(40) NOT NULL CHECK (
        behaviour_category IN (
            'body_posture',
            'gesture_movement',
            'social_interaction',
            'nonverbal_emotional'
        )
    ),
    behaviour_id VARCHAR(80) NOT NULL,
    behaviour_title VARCHAR(200) NOT NULL,
    observation_status VARCHAR(24) NOT NULL CHECK (
        observation_status IN (
            'normal',
            'reduced',
            'increased',
            'changed',
            'not_observed'
        )
    ),
    observed_at TIMESTAMPTZ NOT NULL,
    observation_notes TEXT NOT NULL DEFAULT '',
    contextual_info TEXT,
    recorded_by VARCHAR(140) NOT NULL,
    recorded_by_role VARCHAR(32) NOT NULL CHECK (recorded_by_role IN ('Caregiver', 'Doctor')),
    provenance VARCHAR(32) NOT NULL DEFAULT 'caregiver_recorded' CHECK (
        provenance IN ('caregiver_recorded', 'historical_baseline')
    ),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_behaviour_obs_resident_time
    ON behaviour_pattern_observations (resident_id, observed_at DESC);

CREATE TABLE IF NOT EXISTS behaviour_pattern_quiz_progress (
    user_id INTEGER NOT NULL,
    scenario_id VARCHAR(64) NOT NULL,
    behaviour_category VARCHAR(40) NOT NULL,
    selected_option_index INTEGER NOT NULL,
    is_correct BOOLEAN NOT NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (user_id, scenario_id)
);
