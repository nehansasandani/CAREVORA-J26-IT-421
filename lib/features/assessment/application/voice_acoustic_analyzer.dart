import 'dart:math' as math;
import 'dart:typed_data';

/// Single frame of extracted real acoustic DSP properties (one ~25-45ms window).
class AcousticFrameMetrics {
  final double timestampSec;
  final double rms;
  final double zcr;
  final double f0Hz;
  final double harmonicity;
  final double spectralCentroidHz;
  final double spectralFlatness;
  final double highFreqRatio;

  const AcousticFrameMetrics({
    required this.timestampSec,
    required this.rms,
    required this.zcr,
    required this.f0Hz,
    required this.harmonicity,
    required this.spectralCentroidHz,
    required this.spectralFlatness,
    required this.highFreqRatio,
  });
}

/// Aggregated multi-second acoustic feature summary sent to UI and backend.
class AcousticSummaryFeatures {
  final double durationSec;
  final double voicedDurationSec;
  final double voicedRatio;
  final double pauseRatio;
  final double rmsMean;
  final double rmsCv;
  final double noiseFloorRms;
  final double snrRatio;
  final double zcrMean;
  final double f0MeanHz;
  final double f0StdHz;
  final double f0Cv;
  final double f0Jitter;
  final double f0SlopeHzPerSec;
  final double harmonicityMean;
  final double spectralCentroidMeanHz;
  final double spectralFlatnessMean;
  final double highFreqRatioMean;
  final int burstCount;
  final double burstRateHz;
  final double meanBurstDurationMs;
  final double envelopeModulation;
  final bool usableAudio;
  final bool hasNonZeroSignal;

  const AcousticSummaryFeatures({
    required this.durationSec,
    required this.voicedDurationSec,
    required this.voicedRatio,
    required this.pauseRatio,
    required this.rmsMean,
    required this.rmsCv,
    required this.noiseFloorRms,
    required this.snrRatio,
    required this.zcrMean,
    required this.f0MeanHz,
    required this.f0StdHz,
    required this.f0Cv,
    required this.f0Jitter,
    required this.f0SlopeHzPerSec,
    required this.harmonicityMean,
    required this.spectralCentroidMeanHz,
    required this.spectralFlatnessMean,
    required this.highFreqRatioMean,
    required this.burstCount,
    required this.burstRateHz,
    required this.meanBurstDurationMs,
    required this.envelopeModulation,
    required this.usableAudio,
    required this.hasNonZeroSignal,
  });

  factory AcousticSummaryFeatures.empty() {
    return const AcousticSummaryFeatures(
      durationSec: 0.0,
      voicedDurationSec: 0.0,
      voicedRatio: 0.0,
      pauseRatio: 1.0,
      rmsMean: 0.0,
      rmsCv: 0.0,
      noiseFloorRms: 0.004,
      snrRatio: 0.0,
      zcrMean: 0.0,
      f0MeanHz: 0.0,
      f0StdHz: 0.0,
      f0Cv: 0.0,
      f0Jitter: 0.0,
      f0SlopeHzPerSec: 0.0,
      harmonicityMean: 0.0,
      spectralCentroidMeanHz: 0.0,
      spectralFlatnessMean: 1.0,
      highFreqRatioMean: 0.0,
      burstCount: 0,
      burstRateHz: 0.0,
      meanBurstDurationMs: 0.0,
      envelopeModulation: 0.0,
      usableAudio: false,
      hasNonZeroSignal: false,
    );
  }

  Map<String, dynamic> toJson() => {
        'duration_sec': _round(durationSec, 3),
        'voiced_duration_sec': _round(voicedDurationSec, 3),
        'voiced_ratio': _round(voicedRatio, 3),
        'pause_ratio': _round(pauseRatio, 3),
        'rms_mean': _round(rmsMean, 5),
        'rms_cv': _round(rmsCv, 3),
        'noise_floor_rms': _round(noiseFloorRms, 5),
        'snr_ratio': _round(snrRatio, 2),
        'zcr_mean': _round(zcrMean, 4),
        'f0_mean_hz': _round(f0MeanHz, 1),
        'f0_std_hz': _round(f0StdHz, 1),
        'f0_cv': _round(f0Cv, 4),
        'f0_jitter': _round(f0Jitter, 4),
        'f0_slope_hz_per_sec': _round(f0SlopeHzPerSec, 2),
        'harmonicity_mean': _round(harmonicityMean, 3),
        'spectral_centroid_mean_hz': _round(spectralCentroidMeanHz, 1),
        'spectral_flatness_mean': _round(spectralFlatnessMean, 3),
        'high_freq_ratio_mean': _round(highFreqRatioMean, 3),
        'burst_count': burstCount,
        'burst_rate_hz': _round(burstRateHz, 2),
        'mean_burst_duration_ms': _round(meanBurstDurationMs, 1),
        'envelope_modulation': _round(envelopeModulation, 3),
        'usable_audio': usableAudio,
        'has_non_zero_signal': hasNonZeroSignal,
      };

  static double _round(double v, int digits) {
    final p = math.pow(10, digits);
    return (v * p).roundToDouble() / p;
  }
}

/// Result returned by client-side acoustic prosody evaluation.
class AcousticClassification {
  final String profile; // 'HAP', 'SAD', 'NEU', 'FEA', 'ANG', 'INSUFFICIENT'
  final String label;
  final double wellnessScore;
  final double confidence;
  final bool isReliable;
  final bool isLaughingPattern;
  final String status; // 'success' | 'insufficient_audio'
  final String statusNote;
  final Map<String, double> probabilities;

  const AcousticClassification({
    required this.profile,
    required this.label,
    required this.wellnessScore,
    required this.confidence,
    required this.isReliable,
    required this.isLaughingPattern,
    required this.status,
    required this.statusNote,
    required this.probabilities,
  });
}

/// Real-time acoustic signal processor (pure Dart, platform-independent).
///
/// Extracts time-domain and frequency-domain prosody features, applies adaptive
/// noise-floor gating and temporal burst segmentation, and provides calibrated
/// supportive emotional indicators (explicitly non-diagnostic).
class VoiceAcousticAnalyzer {
  static const int _fftSize = 512;

  /// Extracts acoustic features from normalized [-1.0, 1.0] mono audio samples.
  static AcousticFrameMetrics extractFrameFeatures(
    List<double> samples,
    int sampleRate, {
    double timestampSec = 0.0,
  }) {
    if (samples.isEmpty || sampleRate <= 0) {
      return AcousticFrameMetrics(
        timestampSec: timestampSec,
        rms: 0.0,
        zcr: 0.0,
        f0Hz: 0.0,
        harmonicity: 0.0,
        spectralCentroidHz: 0.0,
        spectralFlatness: 1.0,
        highFreqRatio: 0.0,
      );
    }

    final n = samples.length;
    double sumSq = 0.0;
    int zeroCrossings = 0;

    for (int i = 0; i < n; i++) {
      final s = samples[i];
      sumSq += s * s;
      if (i > 0) {
        final prev = samples[i - 1];
        if ((s >= 0 && prev < 0) || (s < 0 && prev >= 0)) {
          zeroCrossings++;
        }
      }
    }

    final rms = math.sqrt(sumSq / n);
    final zcr = n > 1 ? zeroCrossings / (n - 1) : 0.0;

    // Normalize pitch search to 75 Hz - 420 Hz human voice range.
    double f0Hz = 0.0;
    double harmonicity = 0.0;
    if (rms > 0.0015 && n >= (sampleRate / 70).round()) {
      final pitch = _estimatePitchAutocorr(samples, sampleRate);
      f0Hz = pitch.f0Hz;
      harmonicity = pitch.harmonicity;
    }

    final spec = _computeSpectralFeatures(samples, sampleRate);

    return AcousticFrameMetrics(
      timestampSec: timestampSec,
      rms: rms,
      zcr: zcr,
      f0Hz: f0Hz,
      harmonicity: harmonicity,
      spectralCentroidHz: spec.centroidHz,
      spectralFlatness: spec.flatness,
      highFreqRatio: spec.highFreqRatio,
    );
  }

  /// Analyzes a full offline mono [-1.0, 1.0] waveform buffer cleanly.
  static ({AcousticSummaryFeatures summary, AcousticClassification classification})
      analyzeWaveform(
    List<double> samples,
    int sampleRate, {
    double windowMs = 32.0,
    double hopMs = 16.0,
  }) {
    if (samples.isEmpty || sampleRate <= 0) {
      final empty = AcousticSummaryFeatures.empty();
      return (summary: empty, classification: classifyFeatures(empty));
    }

    final winSamples = math.max(256, ((sampleRate * windowMs) / 1000.0).round());
    final hopSamples = math.max(128, ((sampleRate * hopMs) / 1000.0).round());
    final analyzer = VoiceAcousticWindowAnalyzer(windowDurationSec: 30.0);

    if (samples.length < winSamples) {
      final padded = List<double>.filled(winSamples, 0.0);
      for (int i = 0; i < samples.length; i++) {
        padded[i] = samples[i];
      }
      analyzer.addFrame(extractFrameFeatures(padded, sampleRate, timestampSec: 0.0));
    } else {
      for (int start = 0; start + winSamples <= samples.length; start += hopSamples) {
        final frame = samples.sublist(start, start + winSamples);
        final ts = start / sampleRate;
        analyzer.addFrame(extractFrameFeatures(frame, sampleRate, timestampSec: ts));
      }
    }

    final summary = analyzer.summarize(frameStepSec: hopSamples / sampleRate);
    final classification = classifyFeatures(summary);
    return (summary: summary, classification: classification);
  }

  static ({double f0Hz, double harmonicity}) _estimatePitchAutocorr(
    List<double> samples,
    int sampleRate,
  ) {
    final n = math.min(samples.length, 2048);
    // Subtract DC mean so DC bias never creates artificial correlation.
    double mean = 0.0;
    for (int i = 0; i < n; i++) {
      mean += samples[i];
    }
    mean /= n;

    final centered = List<double>.generate(n, (i) => samples[i] - mean);
    final minLag = math.max(2, (sampleRate / 420.0).floor());
    final maxLag = math.min(n ~/ 2, (sampleRate / 75.0).ceil());
    if (maxLag <= minLag) {
      return (f0Hz: 0.0, harmonicity: 0.0);
    }

    final List<double> r = List<double>.filled(maxLag + 1, 0.0);
    double globalMax = 0.0;

    for (int lag = minLag; lag <= maxLag; lag++) {
      double num = 0.0;
      double e1 = 0.0;
      double e2 = 0.0;
      final limit = n - lag;
      for (int i = 0; i < limit; i++) {
        final a = centered[i];
        final b = centered[i + lag];
        num += a * b;
        e1 += a * a;
        e2 += b * b;
      }
      final denom = math.sqrt(e1 * e2);
      final corr = denom > 1e-12 ? (num / denom) : 0.0;
      r[lag] = corr;
      if (corr > globalMax) {
        globalMax = corr;
      }
    }

    if (globalMax <= 0.20) {
      return (f0Hz: 0.0, harmonicity: globalMax.clamp(0.0, 1.0));
    }

    // Choose the first local peak >= 85% of globalMax to prevent octave halving.
    final threshold = globalMax * 0.85;
    int bestLag = minLag;
    for (int lag = minLag + 1; lag < maxLag; lag++) {
      if (r[lag] >= threshold && r[lag] >= r[lag - 1] && r[lag] >= r[lag + 1]) {
        bestLag = lag;
        break;
      }
    }
    if (bestLag == minLag) {
      double bestVal = -1.0;
      for (int lag = minLag; lag <= maxLag; lag++) {
        if (r[lag] > bestVal) {
          bestVal = r[lag];
          bestLag = lag;
        }
      }
    }

    final f0 = sampleRate / bestLag;
    return (f0Hz: f0, harmonicity: globalMax.clamp(0.0, 1.0));
  }

  static ({double centroidHz, double flatness, double highFreqRatio})
      _computeSpectralFeatures(List<double> samples, int sampleRate) {
    final re = List<double>.filled(_fftSize, 0.0);
    final im = List<double>.filled(_fftSize, 0.0);

    final copyLen = math.min(samples.length, _fftSize);
    for (int i = 0; i < copyLen; i++) {
      // Hann window reduces spectral leakage cleanly.
      final win = 0.5 * (1.0 - math.cos((2.0 * math.pi * i) / (copyLen - 1)));
      re[i] = samples[i] * win;
    }

    _radix2Fft(re, im);

    final binHz = sampleRate / _fftSize;
    final minBin = math.max(1, (75.0 / binHz).floor());
    final maxBin = math.min((_fftSize ~/ 2) - 1, (6000.0 / binHz).ceil());
    if (maxBin <= minBin) {
      return (centroidHz: 0.0, flatness: 1.0, highFreqRatio: 0.0);
    }

    double totalPow = 0.0;
    double totalMag = 0.0;
    double weightedFreqSum = 0.0;
    double highPow = 0.0;
    double logPowSum = 0.0;
    int binCount = 0;

    for (int k = minBin; k <= maxBin; k++) {
      final p = (re[k] * re[k]) + (im[k] * im[k]) + 1e-12;
      final mag = math.sqrt(p);
      final freq = k * binHz;
      totalPow += p;
      totalMag += mag;
      weightedFreqSum += freq * mag;
      if (freq >= 1500.0) {
        highPow += p;
      }
      logPowSum += math.log(p);
      binCount++;
    }

    if (totalPow <= 1e-10 || binCount == 0) {
      return (centroidHz: 0.0, flatness: 1.0, highFreqRatio: 0.0);
    }

    final centroid = weightedFreqSum / math.max(totalMag, 1e-12);
    final geoMean = math.exp(logPowSum / binCount);
    final arithMean = totalPow / binCount;
    final flatness = (geoMean / math.max(arithMean, 1e-12)).clamp(0.0, 1.0);
    final highRatio = (highPow / totalPow).clamp(0.0, 1.0);

    return (
      centroidHz: centroid,
      flatness: flatness,
      highFreqRatio: highRatio,
    );
  }

  static void _radix2Fft(List<double> re, List<double> im) {
    final n = re.length;
    int j = 0;
    for (int i = 1; i < n; i++) {
      int bit = n >> 1;
      while ((j & bit) != 0) {
        j ^= bit;
        bit >>= 1;
      }
      j ^= bit;
      if (i < j) {
        final tr = re[i];
        re[i] = re[j];
        re[j] = tr;
        final ti = im[i];
        im[i] = im[j];
        im[j] = ti;
      }
    }

    for (int len = 2; len <= n; len <<= 1) {
      final halfLen = len >> 1;
      final angleStep = -2.0 * math.pi / len;
      for (int i = 0; i < n; i += len) {
        for (int k = 0; k < halfLen; k++) {
          final angle = angleStep * k;
          final wRe = math.cos(angle);
          final wIm = math.sin(angle);
          final idx1 = i + k;
          final idx2 = idx1 + halfLen;
          final tRe = (re[idx2] * wRe) - (im[idx2] * wIm);
          final tIm = (re[idx2] * wIm) + (im[idx2] * wRe);
          re[idx2] = re[idx1] - tRe;
          im[idx2] = im[idx1] - tIm;
          re[idx1] += tRe;
          im[idx1] += tIm;
        }
      }
    }
  }

  /// Classifies aggregated acoustic features into supportive emotion indicators.
  /// Returns `'INSUFFICIENT'` if the signal lacks reliable vocal evidence.
  static AcousticClassification classifyFeatures(AcousticSummaryFeatures f) {
    if (!f.hasNonZeroSignal || !f.usableAudio || f.voicedDurationSec < 0.45) {
      return AcousticClassification(
        profile: 'INSUFFICIENT',
        label: f.hasNonZeroSignal ? 'Insufficient Audio' : 'No Audio Input',
        wellnessScore: 0.0,
        confidence: 0.0,
        isReliable: false,
        isLaughingPattern: false,
        status: 'insufficient_audio',
        statusNote: !f.hasNonZeroSignal
            ? 'No active microphone signal detected.'
            : (f.spectralFlatnessMean > 0.58 || f.harmonicityMean < 0.28)
                ? 'Background noise without clear voice; cannot classify emotion reliably.'
                : 'Not enough clear vocal audio yet to estimate emotion.',
        probabilities: const {'INSUFFICIENT': 1.0},
      );
    }

    // Score each candidate affective profile using multi-feature prosodic evidence
    // (never single-threshold volume alone).
    double happyScore = 0.0;
    double sadScore = 0.0;
    double calmScore = 0.0;
    double anxiousScore = 0.0;

    // 1. Laughter detection: rhythmic staccato voiced bursts (2.1-7.0 Hz),
    // short burst holds (<= 340ms), deep modulation, non-drooping F0, clear energy.
    final bool isRhythmicLaughter = f.burstCount >= 4 &&
        f.burstRateHz >= 1.75 &&
        f.burstRateHz <= 7.5 &&
        f.meanBurstDurationMs <= 185.0 &&
        f.pauseRatio >= 0.36 &&
        f.envelopeModulation >= 0.35 &&
        f.rmsCv >= 0.40 &&
        f.f0MeanHz >= 95.0 &&
        f.f0Jitter < 0.075 &&
        f.f0SlopeHzPerSec > -15.0 &&
        f.spectralCentroidMeanHz >= 380.0;

    if (isRhythmicLaughter) {
      happyScore += 3.2;
    }

    // Upbeat / Happy fluent speech (strong lively pitch range & bright timbre, low instability)
    if (f.rmsMean >= 0.011 &&
        f.f0Cv >= 0.085 &&
        f.f0Jitter < 0.055 &&
        f.spectralCentroidMeanHz >= 400.0 &&
        f.f0SlopeHzPerSec >= -10.0) {
      happyScore += 2.2;
    }
    if (f.f0Cv >= 0.105 &&
        f.rmsMean >= 0.065 &&
        f.f0Jitter < 0.048 &&
        f.f0SlopeHzPerSec >= -8.0) {
      happyScore += 1.0;
    }
    if (f.f0SlopeHzPerSec >= 8.0 && f.rmsMean >= 0.012) {
      happyScore += 0.9;
    }

    // 2. Sad / Crying detection: covers BOTH quiet crying (muted dark timbre / drooping pitch) and loud sobbing.
    final bool quietSad = f.rmsMean >= 0.010 &&
        f.rmsMean < 0.055 &&
        f.f0Jitter < 0.085 &&
        ((f.spectralCentroidMeanHz > 0 && f.spectralCentroidMeanHz < 520.0 && (f.f0SlopeHzPerSec <= -3.0 || f.pauseRatio >= 0.32)) ||
            (f.f0SlopeHzPerSec <= -8.0 && f.f0Cv <= 0.12 && f.rmsMean < 0.025));
    if (quietSad) {
      sadScore += 2.4;
    }
    final bool isUpbeatBright =
        f.f0Cv >= 0.095 && f.f0SlopeHzPerSec > -6.0 && f.spectralCentroidMeanHz >= 420.0;
    final bool isTenseTremor = f.f0Jitter >= 0.065 &&
        f.spectralCentroidMeanHz >= 440.0 &&
        f.f0SlopeHzPerSec > -8.0;
    final bool loudSobbing = !isRhythmicLaughter &&
        !isUpbeatBright &&
        !isTenseTremor &&
        f.burstRateHz <= 2.3 &&
        (f.f0SlopeHzPerSec <= -8.5 || f.meanBurstDurationMs >= 300.0) &&
        (f.f0SlopeHzPerSec <= -8.5 ||
            f.f0Jitter >= 0.055 ||
            (f.pauseRatio >= 0.28 && f.rmsMean < 0.085));
    if (loudSobbing) {
      sadScore += 2.5;
    }
    if (f.f0SlopeHzPerSec <= -10.0 && f.rmsCv > 0.10 && !isTenseTremor) {
      sadScore += 1.3;
    }
    if (f.spectralCentroidMeanHz > 0 && f.spectralCentroidMeanHz < 480.0 && f.rmsMean < 0.075) {
      sadScore += 0.8;
    }

    // 3. Anxious / Tense speech: true contiguous vocal pitch tremor / instability.
    if (f.f0Jitter >= 0.085) {
      anxiousScore += 2.9;
    } else if (f.f0Jitter >= 0.055) {
      anxiousScore += 2.3;
    }
    if (f.rmsMean >= 0.045 &&
        f.f0Cv >= 0.075 &&
        f.f0Jitter >= 0.055 &&
        !isRhythmicLaughter) {
      anxiousScore += 0.8;
    }
    if (f.spectralCentroidMeanHz >= 420.0 &&
        f.f0Jitter >= 0.055 &&
        f.rmsMean >= 0.045 &&
        !isRhythmicLaughter) {
      anxiousScore += 0.7;
    }
    if (f.zcrMean >= 0.15 && f.f0Cv >= 0.14 && !isRhythmicLaughter) {
      anxiousScore += 1.0;
    }
    if (f.burstRateHz >= 2.0 && f.f0Jitter >= 0.055 && !isRhythmicLaughter) {
      anxiousScore += 0.9;
    }

    // 4. Calm / Relaxed speech: comfortable or soft fluent RMS, low pitch jitter, smooth sustained phrases.
    if (f.rmsMean >= 0.011 &&
        f.f0Jitter < 0.052 &&
        f.f0Cv <= 0.21 &&
        f.f0SlopeHzPerSec.abs() <= 15.0 &&
        f.burstRateHz <= 2.2 &&
        !isRhythmicLaughter &&
        !isUpbeatBright) {
      calmScore += 2.6;
    }
    if (f.meanBurstDurationMs >= 260.0 &&
        f.rmsCv <= 0.45 &&
        f.f0Jitter < 0.052 &&
        f.burstRateHz <= 2.2) {
      calmScore += 0.8;
    }

    final rawMap = <String, double>{
      'HAP': math.max(happyScore, 0.05),
      'SAD': math.max(sadScore, 0.05),
      'NEU': math.max(calmScore, 0.05),
      'FEA': math.max(anxiousScore, 0.05),
    };

    // Softmax temperature calibration for realistic probability spread
    const double temp = 1.15;
    final expMap = <String, double>{};
    double sumExp = 0.0;
    rawMap.forEach((k, v) {
      final e = math.exp(v / temp);
      expMap[k] = e;
      sumExp += e;
    });

    final probs = <String, double>{
      for (final e in expMap.entries) e.key: double.parse((e.value / sumExp).toStringAsFixed(3)),
    };

    final sorted = rawMap.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final top = sorted[0];
    final second = sorted[1];

    // If evidence is weak or highly ambiguous (top score barely above noise floor),
    // do not over-claim a confident emotion.
    if (top.value < 1.2) {
      return AcousticClassification(
        profile: 'INSUFFICIENT',
        label: 'Unclear / Neutral Tone',
        wellnessScore: 55.0,
        confidence: 0.35,
        isReliable: false,
        isLaughingPattern: false,
        status: 'insufficient_audio',
        statusNote: 'Mixed or brief acoustic cues; supportive estimate has low certainty.',
        probabilities: probs,
      );
    }

    final double margin = (top.value - second.value).clamp(0.0, 4.0);
    final double durBonus = (f.voicedDurationSec / 2.5).clamp(0.0, 1.0) * 0.14;
    final double calibratedConf =
        (0.52 + (margin / 4.0) * 0.28 + durBonus).clamp(0.50, 0.92);

    String profile = top.key;
    String label;
    double wellness;

    switch (profile) {
      case 'HAP':
        label = isRhythmicLaughter ? 'Happy (Laughter Detected)' : 'Happy';
        wellness = (76.0 + calibratedConf * 18.0).clamp(74.0, 94.0);
        break;
      case 'SAD':
        label = f.rmsMean < 0.055 ? 'Sad (Quiet / Low Energy)' : 'Sad';
        wellness = (42.0 - calibratedConf * 18.0).clamp(22.0, 45.0);
        break;
      case 'FEA':
        label = 'Fear';
        wellness = (54.0 - calibratedConf * 16.0).clamp(34.0, 54.0);
        break;
      default:
        profile = 'NEU';
        label = 'Calm';
        wellness = (68.0 + calibratedConf * 10.0).clamp(66.0, 80.0);
        break;
    }

    return AcousticClassification(
      profile: profile,
      label: label,
      wellnessScore: double.parse(wellness.toStringAsFixed(1)),
      confidence: double.parse(calibratedConf.toStringAsFixed(2)),
      isReliable: true,
      isLaughingPattern: isRhythmicLaughter && profile == 'HAP',
      status: 'success',
      statusNote: 'Estimated from real acoustic prosody features (non-diagnostic).',
      probabilities: probs,
    );
  }

  /// Encodes signed 16-bit mono PCM samples into a valid RIFF WAV byte array.
  static Uint8List encodePcm16ToWavBytes(
    List<int> pcm16Samples, {
    int sampleRate = 16000,
  }) {
    const int numChannels = 1;
    const int bitsPerSample = 16;
    final int byteRate = sampleRate * numChannels * (bitsPerSample ~/ 8);
    const int blockAlign = numChannels * (bitsPerSample ~/ 8);
    final int dataSize = pcm16Samples.length * 2;
    final int fileSizeMinus8 = 36 + dataSize;

    final bd = ByteData(44 + dataSize);
    // 'RIFF'
    bd.setUint8(0, 0x52);
    bd.setUint8(1, 0x49);
    bd.setUint8(2, 0x46);
    bd.setUint8(3, 0x46);
    bd.setUint32(4, fileSizeMinus8, Endian.little);
    // 'WAVE'
    bd.setUint8(8, 0x57);
    bd.setUint8(9, 0x41);
    bd.setUint8(10, 0x56);
    bd.setUint8(11, 0x45);
    // 'fmt '
    bd.setUint8(12, 0x66);
    bd.setUint8(13, 0x6D);
    bd.setUint8(14, 0x74);
    bd.setUint8(15, 0x20);
    bd.setUint32(16, 16, Endian.little); // Subchunk1Size = 16 for PCM
    bd.setUint16(20, 1, Endian.little); // AudioFormat = 1 (PCM)
    bd.setUint16(22, numChannels, Endian.little);
    bd.setUint32(24, sampleRate, Endian.little);
    bd.setUint32(28, byteRate, Endian.little);
    bd.setUint16(32, blockAlign, Endian.little);
    bd.setUint16(34, bitsPerSample, Endian.little);
    // 'data'
    bd.setUint8(36, 0x64);
    bd.setUint8(37, 0x61);
    bd.setUint8(38, 0x74);
    bd.setUint8(39, 0x61);
    bd.setUint32(40, dataSize, Endian.little);

    for (int i = 0; i < pcm16Samples.length; i++) {
      bd.setInt16(44 + (i * 2), pcm16Samples[i].clamp(-32768, 32767), Endian.little);
    }
    return bd.buffer.asUint8List();
  }
}

/// Sliding-window frame aggregator with adaptive noise-floor tracking and burst analysis.
class VoiceAcousticWindowAnalyzer {
  final double windowDurationSec;
  final List<AcousticFrameMetrics> _frames = [];
  double _noiseFloorRms = 0.0015;

  VoiceAcousticWindowAnalyzer({this.windowDurationSec = 4.0});

  void reset() {
    _frames.clear();
    _noiseFloorRms = 0.0015;
  }

  void addFrame(AcousticFrameMetrics frame) {
    _frames.add(frame);
    // Prune older frames outside the sliding window if timestamps advance.
    final latestTs = frame.timestampSec;
    while (_frames.length > 2 &&
        (latestTs - _frames.first.timestampSec) > windowDurationSec) {
      _frames.removeAt(0);
    }

    // Track ambient floor gently from quiet / high-flatness frames.
    if (frame.rms > 0.0005) {
      if (frame.spectralFlatness > 0.58 || frame.rms < _noiseFloorRms * 1.4) {
        _noiseFloorRms = (0.90 * _noiseFloorRms) + (0.10 * frame.rms);
        _noiseFloorRms = _noiseFloorRms.clamp(0.0008, 0.015);
      }
    }
  }

  int get frameCount => _frames.length;

  AcousticSummaryFeatures summarize({double frameStepSec = 0.05}) {
    if (_frames.isEmpty) {
      return AcousticSummaryFeatures.empty();
    }

    final bool hasNonZero = _frames.any((f) => f.rms > 0.0005);
    if (!hasNonZero) {
      return AcousticSummaryFeatures.empty();
    }

    // Estimate noise floor from quiet or flat-noise frames so continuous speech does not skew VAD.
    final quietOrFlat = _frames
        .where((f) => f.rms > 0.0005 && (f.spectralFlatness > 0.55 || f.rms <= 0.015))
        .map((f) => f.rms)
        .toList()
      ..sort();
    final rmsSorted = _frames.map((f) => f.rms).toList()..sort();
    final double estFloor;
    if (quietOrFlat.isNotEmpty) {
      final p25 = ((quietOrFlat.length - 1) * 0.25).floor();
      estFloor = math.max(0.0008, math.min(_noiseFloorRms, quietOrFlat[p25]));
    } else {
      final p10 = ((rmsSorted.length - 1) * 0.10).floor();
      estFloor = math.max(0.0008, math.min(0.006, rmsSorted[p10] * 0.4));
    }

    final activeRmsThreshold = math.max(0.0045, estFloor * 2.2);

    final voicedFrames = <AcousticFrameMetrics>[];
    final voicedFlags = <bool>[];

    for (final f in _frames) {
      final isClearEnergy = f.rms >= activeRmsThreshold;
      // Reject stationary broadband noise: needs either tonal harmonicity or non-flat spectrum.
      final isVocalTimbre = f.harmonicity >= 0.30 || f.spectralFlatness <= 0.52;
      final isVoiced = isClearEnergy && isVocalTimbre;
      voicedFlags.add(isVoiced);
      if (isVoiced) {
        voicedFrames.add(f);
      }
    }

    final totalDuration = _frames.length > 1
        ? math.max(
            frameStepSec * _frames.length,
            _frames.last.timestampSec - _frames.first.timestampSec + frameStepSec,
          )
        : frameStepSec;

    final voicedDuration = voicedFrames.length * frameStepSec;
    final voicedRatio = totalDuration > 0 ? (voicedFrames.length / _frames.length) : 0.0;
    final pauseRatio = 1.0 - voicedRatio;

    if (voicedFrames.isEmpty) {
      final allFlatMean =
          _frames.fold<double>(0.0, (a, f) => a + f.spectralFlatness) / _frames.length;
      final allHarmMean =
          _frames.fold<double>(0.0, (a, f) => a + f.harmonicity) / _frames.length;
      return AcousticSummaryFeatures(
        durationSec: totalDuration,
        voicedDurationSec: 0.0,
        voicedRatio: 0.0,
        pauseRatio: 1.0,
        rmsMean: rmsSorted[rmsSorted.length ~/ 2],
        rmsCv: 0.0,
        noiseFloorRms: estFloor,
        snrRatio: rmsSorted.last / estFloor,
        zcrMean: _frames.fold<double>(0.0, (a, f) => a + f.zcr) / _frames.length,
        f0MeanHz: 0.0,
        f0StdHz: 0.0,
        f0Cv: 0.0,
        f0Jitter: 0.0,
        f0SlopeHzPerSec: 0.0,
        harmonicityMean: allHarmMean,
        spectralCentroidMeanHz: 0.0,
        spectralFlatnessMean: allFlatMean,
        highFreqRatioMean: 0.0,
        burstCount: 0,
        burstRateHz: 0.0,
        meanBurstDurationMs: 0.0,
        envelopeModulation: 0.0,
        usableAudio: false,
        hasNonZeroSignal: true,
      );
    }

    // Aggregate voiced statistics
    final rmsMean =
        voicedFrames.fold<double>(0.0, (a, f) => a + f.rms) / voicedFrames.length;
    final rmsVar = voicedFrames.fold<double>(
          0.0,
          (a, f) => a + math.pow(f.rms - rmsMean, 2),
        ) /
        voicedFrames.length;
    final rmsStd = math.sqrt(rmsVar);
    final rmsCv = rmsMean > 1e-6 ? rmsStd / rmsMean : 0.0;

    final zcrMean =
        voicedFrames.fold<double>(0.0, (a, f) => a + f.zcr) / voicedFrames.length;
    final harmMean =
        voicedFrames.fold<double>(0.0, (a, f) => a + f.harmonicity) / voicedFrames.length;
    final centroidMean =
        voicedFrames.fold<double>(0.0, (a, f) => a + f.spectralCentroidHz) /
            voicedFrames.length;
    final flatnessMean =
        voicedFrames.fold<double>(0.0, (a, f) => a + f.spectralFlatness) /
            voicedFrames.length;
    final highRatioMean =
        voicedFrames.fold<double>(0.0, (a, f) => a + f.highFreqRatio) /
            voicedFrames.length;

    // F0 pitch stats (mean, std, CV, jitter, temporal linear slope)
    final pitchedFrames = voicedFrames.where((f) => f.f0Hz >= 75.0 && f.f0Hz <= 420.0).toList();
    double f0Mean = 0.0;
    double f0Std = 0.0;
    double f0Cv = 0.0;
    double f0Jitter = 0.0;
    double f0Slope = 0.0;

    if (pitchedFrames.isNotEmpty) {
      f0Mean = pitchedFrames.fold<double>(0.0, (a, f) => a + f.f0Hz) / pitchedFrames.length;
      final f0Var = pitchedFrames.fold<double>(
            0.0,
            (a, f) => a + math.pow(f.f0Hz - f0Mean, 2),
          ) /
          pitchedFrames.length;
      f0Std = math.sqrt(f0Var);
      f0Cv = f0Mean > 1.0 ? f0Std / f0Mean : 0.0;

      if (pitchedFrames.length >= 2) {
        // Compute contiguous-frame F0 jitter only across adjacent voiced frames
        // (ignores word-pause gaps & octave halving/doubling spikes in conversational speech).
        final contiguousJumps = <double>[];
        final maxDt = math.max(0.14, frameStepSec * 2.5);
        for (int i = 1; i < pitchedFrames.length; i++) {
          final prev = pitchedFrames[i - 1];
          final curr = pitchedFrames[i];
          final dt = curr.timestampSec - prev.timestampSec;
          if (dt <= maxDt && prev.harmonicity >= 0.42 && curr.harmonicity >= 0.42) {
            final ratio = curr.f0Hz / math.max(prev.f0Hz, 1.0);
            if (ratio >= 0.65 && ratio <= 1.55) {
              contiguousJumps.add((curr.f0Hz - prev.f0Hz).abs() / math.max(f0Mean, 1.0));
            }
          }
        }
        if (contiguousJumps.isNotEmpty) {
          contiguousJumps.sort();
          final p75Idx = ((contiguousJumps.length - 1) * 0.75).round();
          f0Jitter = contiguousJumps[p75Idx];
        } else {
          f0Jitter = 0.0;
        }

        // Ordinary least-squares slope of F0 over time (Hz/sec)
        final tMean =
            pitchedFrames.fold<double>(0.0, (a, f) => a + f.timestampSec) /
                pitchedFrames.length;
        double num = 0.0;
        double den = 0.0;
        for (final f in pitchedFrames) {
          final dt = f.timestampSec - tMean;
          num += dt * (f.f0Hz - f0Mean);
          den += dt * dt;
        }
        f0Slope = den > 1e-6 ? (num / den) : 0.0;
      }
    }

    // Temporal Burst Segmentation (distinguishes staccato laughter vs sustained speech/sobs)
    final peakRms = voicedFrames.map((f) => f.rms).reduce(math.max);
    final burstOnThreshold = math.max(activeRmsThreshold, peakRms * 0.42);
    final burstOffThreshold = math.max(activeRmsThreshold * 0.75, peakRms * 0.25);

    int burstCount = 0;
    bool inBurst = false;
    double curBurstStartTs = 0.0;
    final List<double> burstDurationsMs = [];

    for (int i = 0; i < _frames.length; i++) {
      final f = _frames[i];
      final v = voicedFlags[i];
      if (!inBurst && v && f.rms >= burstOnThreshold) {
        inBurst = true;
        curBurstStartTs = f.timestampSec;
        burstCount++;
      } else if (inBurst && (!v || f.rms < burstOffThreshold)) {
        inBurst = false;
        final durMs = math.max(
          frameStepSec * 1000.0,
          (f.timestampSec - curBurstStartTs) * 1000.0,
        );
        burstDurationsMs.add(durMs);
      }
    }
    if (inBurst) {
      final durMs = math.max(
        frameStepSec * 1000.0,
        (_frames.last.timestampSec - curBurstStartTs + frameStepSec) * 1000.0,
      );
      burstDurationsMs.add(durMs);
    }

    final meanBurstDurMs = burstDurationsMs.isEmpty
        ? 0.0
        : burstDurationsMs.reduce((a, b) => a + b) / burstDurationsMs.length;
    final burstRateHz = totalDuration > 0.2 ? (burstCount / totalDuration) : 0.0;

    // Envelope modulation depth over all frames: (p90 - p10) / max(p90, 1e-6)
    final allRmsSorted = _frames.map((f) => f.rms).toList()..sort();
    final p10 = allRmsSorted[(allRmsSorted.length * 0.10).floor()];
    final p90 = allRmsSorted[((allRmsSorted.length - 1) * 0.90).floor()];
    final envelopeMod = p90 > 1e-6 ? ((p90 - p10) / p90).clamp(0.0, 1.0) : 0.0;

    final snrVal = rmsMean / estFloor;
    final strongPitchedDur =
        pitchedFrames.where((f) => f.harmonicity >= 0.42).length * frameStepSec;
    // Continuous mechanical hum/fan/noise guard: unmodulated continuous drone or fixed-pitch hum
    final bool isStationaryHum = burstCount <= 1 &&
        voicedRatio > 0.82 &&
        ((rmsCv < 0.06 && f0Cv < 0.012 && envelopeMod < 0.15) ||
            (rmsCv < 0.24 && envelopeMod < 0.45 && snrVal < 10.0));
    final bool isMechanicalDrone =
        (f0Cv < 0.016 && snrVal < 15.0) || (f0Cv < 0.010 && burstCount <= 2);

    final bool usable = !isStationaryHum &&
        !isMechanicalDrone &&
        voicedDuration >= 0.45 &&
        strongPitchedDur >= 0.20 &&
        harmMean >= 0.45 &&
        flatnessMean <= 0.58 &&
        zcrMean <= 0.34 &&
        rmsMean >= 0.0085 &&
        snrVal >= 4.0 &&
        !(snrVal < 5.5 && rmsMean < 0.014);

    return AcousticSummaryFeatures(
      durationSec: totalDuration,
      voicedDurationSec: voicedDuration,
      voicedRatio: voicedRatio,
      pauseRatio: pauseRatio,
      rmsMean: rmsMean,
      rmsCv: rmsCv,
      noiseFloorRms: estFloor,
      snrRatio: rmsMean / estFloor,
      zcrMean: zcrMean,
      f0MeanHz: f0Mean,
      f0StdHz: f0Std,
      f0Cv: f0Cv,
      f0Jitter: f0Jitter,
      f0SlopeHzPerSec: f0Slope,
      harmonicityMean: harmMean,
      spectralCentroidMeanHz: centroidMean,
      spectralFlatnessMean: flatnessMean,
      highFreqRatioMean: highRatioMean,
      burstCount: burstCount,
      burstRateHz: burstRateHz,
      meanBurstDurationMs: meanBurstDurMs,
      envelopeModulation: envelopeMod,
      usableAudio: usable,
      hasNonZeroSignal: true,
    );
  }
}
