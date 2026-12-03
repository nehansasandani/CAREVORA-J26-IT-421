import 'package:flutter/foundation.dart';
import 'elder_music_player_stub.dart'
    if (dart.library.html) 'elder_music_player_web.dart';

/// Dedicated cross-platform full-song audio player for the Elder Music Lounge.
/// Supports real-time position/duration updates, seek, volume, repeat toggle,
/// clean stop, and automatic local-asset fallback when offline.
abstract class ElderMusicPlayerService {
  static final ElderMusicPlayerService instance =
      createElderMusicPlayerService();

  bool get isPlaying;
  bool get isPaused;
  bool get isBuffering;
  double get currentPositionSeconds;
  double get totalDurationSeconds;
  double get volume;
  bool get loop;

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
  });

  void pause();
  void resume();
  void stop();
  void seekTo(double seconds);
  void setVolume(double volume);
  void setLoop(bool loop);
}
