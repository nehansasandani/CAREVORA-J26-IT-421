import 'package:flutter/foundation.dart';
import 'elder_music_player_service.dart';

ElderMusicPlayerService createElderMusicPlayerService() =>
    StubElderMusicPlayerService();

class StubElderMusicPlayerService implements ElderMusicPlayerService {
  @override
  bool get isPlaying => false;

  @override
  bool get isPaused => false;

  @override
  bool get isBuffering => false;

  @override
  double get currentPositionSeconds => 0.0;

  @override
  double get totalDurationSeconds => 0.0;

  @override
  double get volume => 0.85;

  @override
  bool get loop => false;

  @override
  void playSong(
    String primaryUrl, {
    String? fallbackAssetPath,
    bool loop = false,
    double volume = 0.85,
    void Function(double positionSeconds, double durationSeconds)? onProgress,
    void Function(bool isBuffering)? onBufferingChanged,
    VoidCallback? onStarted,
    VoidCallback? onFallbackUsed,
    VoidCallback? onEnded,
    void Function(String message)? onError,
  }) {}

  @override
  void pause() {}

  @override
  void resume() {}

  @override
  void stop() {}

  @override
  void seekTo(double seconds) {}

  @override
  void setVolume(double volume) {}

  @override
  void setLoop(bool loop) {}
}
