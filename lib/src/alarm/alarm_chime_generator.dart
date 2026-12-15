import 'dart:math' as math;
import 'dart:typed_data';

import '../voice/voice_bridge.dart';

/// Synthesizes deterministic, zero-clipping 24 kHz 16-bit mono PCM WAV audio
/// for Rousegrid's two non-verbal wake-up alarm sounds.
class AlarmChimeGenerator {
  const AlarmChimeGenerator._();

  static const int sampleRateHz = 24000;

  static Uint8List? _cachedTwoSoundPairWav;

  /// Generates (and caches in memory) a 24 kHz mono RIFF WAV containing
  /// **two distinct non-verbal alarm sounds** (`Tone A: D5 587.33 Hz` followed
  /// by `Tone B: A5 880.00 Hz` bell chime). Playing this pair twice delivers
  /// the exact `[2 non-verbal alarm sounds] x 2` lead-in sequence.
  static Uint8List buildTwoNonVerbalSoundsPairWav() {
    final existing = _cachedTwoSoundPairWav;
    if (existing != null) {
      return existing;
    }

    const double toneADurationSec = 0.28;
    const double interToneGapSec = 0.12;
    const double toneBDurationSec = 0.36;
    const double tailGapSec = 0.22;

    final int toneASamples = (toneADurationSec * sampleRateHz).round();
    final int gapSamples = (interToneGapSec * sampleRateHz).round();
    final int toneBSamples = (toneBDurationSec * sampleRateHz).round();
    final int tailSamples = (tailGapSec * sampleRateHz).round();

    final int totalSamples =
        toneASamples + gapSamples + toneBSamples + tailSamples;
    final pcmBytes = ByteData(totalSamples * 2);

    int cursor = 0;
    cursor = _writeBellTone(
      target: pcmBytes,
      startSample: cursor,
      sampleCount: toneASamples,
      fundamentalHz: 587.33, // D5
      overtoneHz: 1174.66, // D6
      decayRate: 4.8,
    );
    cursor += gapSamples; // Zero-filled digital silence between Sound 1 and Sound 2.
    cursor = _writeBellTone(
      target: pcmBytes,
      startSample: cursor,
      sampleCount: toneBSamples,
      fundamentalHz: 880.00, // A5
      overtoneHz: 1760.00, // A6
      decayRate: 4.2,
    );

    final wav = GeminiKoreNeuralSynthesizer.ensureRiffWav(
      pcmBytes.buffer.asUint8List(),
      sampleRateHz: sampleRateHz,
    );
    _cachedTwoSoundPairWav = wav;
    return wav;
  }

  static int _writeBellTone({
    required ByteData target,
    required int startSample,
    required int sampleCount,
    required double fundamentalHz,
    required double overtoneHz,
    required double decayRate,
  }) {
    const double peakAmplitude = 0.68; // Safe headroom preventing speaker clipping.
    final int attackSamples = (0.015 * sampleRateHz).round();
    final int releaseSamples = (0.025 * sampleRateHz).round();

    for (int i = 0; i < sampleCount; i++) {
      final double t = i / sampleRateHz;
      double envelope = math.exp(-decayRate * t);

      if (i < attackSamples) {
        // Raised-cosine click-free attack.
        envelope *= 0.5 * (1.0 - math.cos(math.pi * i / attackSamples));
      } else if (i > sampleCount - releaseSamples) {
        final int rem = sampleCount - i;
        envelope *= (rem / releaseSamples).clamp(0.0, 1.0);
      }

      final double wave = 0.78 * math.sin(2.0 * math.pi * fundamentalHz * t) +
          0.22 * math.sin(2.0 * math.pi * overtoneHz * t);
      final int pcm16 =
          (wave * envelope * peakAmplitude * 32767.0).round().clamp(-32767, 32767);
      target.setInt16((startSample + i) * 2, pcm16, Endian.little);
    }
    return startSample + sampleCount;
  }
}
