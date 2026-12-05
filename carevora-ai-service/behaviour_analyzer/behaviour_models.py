"""Pydantic models for AI Behaviour Analysis responses, baselines, and indicators."""

from typing import Any, Dict, List, Literal, Optional
from pydantic import BaseModel, Field


IndicatorCategory = Literal["body_posture", "body_movement", "hand_gestures"]
IndicatorStatus = Literal[
    "normal",
    "reduced",
    "increased",
    "changed",
    "baseline_establishing",
    "insufficient_quality",
]
BaselineState = Literal[
    "BASELINE_ESTABLISHING",
    "WITHIN_BASELINE",
    "DEVIATION_NOTED",
]


class BehaviourIndicatorDto(BaseModel):
    indicator_id: str
    indicator_name: str
    category: IndicatorCategory
    measured_metric: float
    metric_unit: str
    baseline_value: Optional[float] = None
    observation_duration: float
    detection_confidence: float = Field(..., ge=0.0, le=1.0)
    status: IndicatorStatus
    baseline_state: BaselineState
    timestamp: str
    data_source: str = "Camera AI - MediaPipe Pose & Hands (Geometric/Temporal)"
    explanation: str
    limitations: str


class LandmarkOverlaySummary(BaseModel):
    pose_detected: bool
    pose_landmark_count: int = 0
    left_hand_detected: bool = False
    right_hand_detected: bool = False
    pose_visibility_avg: float = 0.0
    normalized_pose_points: List[List[float]] = Field(default_factory=list)
    normalized_left_hand_points: List[List[float]] = Field(default_factory=list)
    normalized_right_hand_points: List[List[float]] = Field(default_factory=list)


class ContextualQualityMetadata(BaseModel):
    frames_processed: int
    frames_with_pose: int
    frames_with_hands: int
    sampling_fps: float
    recording_duration_sec: float
    camera_angle_note: str
    quality_adequate: bool
    quality_note: str
    raw_media_retained: bool = False


class BehaviourAnalysisReport(BaseModel):
    analysis_id: str
    resident_id: int
    source_type: Literal["live_camera", "uploaded_video"]
    status: Literal["completed", "partial_quality", "insufficient_data"]
    timestamp: str
    baseline_status: BaselineState
    baseline_observations_count: int
    methodology_disclosure: str
    non_diagnostic_notice: str
    quality_context: ContextualQualityMetadata
    latest_landmarks: Optional[LandmarkOverlaySummary] = None
    indicators: List[BehaviourIndicatorDto]
    data_provenance: Dict[str, Any]


class BehaviourHistoryResponse(BaseModel):
    success: bool
    resident_id: int
    baseline_status: BaselineState
    baseline_observations_count: int
    analyses: List[BehaviourAnalysisReport]
