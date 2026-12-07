//! Offline BPM estimation and first-beat detection.
//!
//! The analysis is a pure function over decoded mono samples, so it is tested
//! without audio hardware. It builds an energy-flux onset envelope, estimates
//! the tempo from the median inter-onset interval (robust against accent
//! patterns) and refines it with a local autocorrelation peak. Tempos outside
//! 70–180 BPM are folded by octaves into that range.

/// Lowest accepted tempo.
pub const MIN_BPM: f64 = 70.0;
/// Highest accepted tempo.
pub const MAX_BPM: f64 = 180.0;
/// Envelope frames per second (1 ms hop).
const ENVELOPE_RATE: f64 = 1000.0;
/// Envelope analysis window (10 ms).
const WINDOW_SECS: f64 = 0.010;
/// Minimum distance between detected onsets (100 ms).
const MIN_ONSET_GAP_SECS: f64 = 0.100;
/// A peak below this fraction of the loudest flux is ignored.
const ONSET_FLOOR: f32 = 0.25;
/// Search window around the onset-based lag for the autocorrelation refine.
const REFINE_RANGE: f64 = 0.06;

/// Result of a successful analysis pass.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct BpmInfo {
    /// Refined tempo in beats per minute, inside [`MIN_BPM`]..[`MAX_BPM`].
    pub bpm: f64,
    /// Time of the first detected onset, in seconds from the track start.
    pub first_beat_secs: f64,
    /// Normalised autocorrelation score of the chosen lag, in `0.0..=1.0`.
    pub confidence: f32,
}

/// Detects the tempo of `mono` sampled at `sample_rate`.
///
/// Returns `None` when the signal has no usable onsets (silence, a steady
/// tone or too short a buffer).
pub fn detect_bpm(mono: &[f32], sample_rate: f64) -> Option<BpmInfo> {
    if mono.len() < (sample_rate as usize) || sample_rate <= 0.0 {
        return None;
    }
    let envelope = onset_envelope(mono, sample_rate);
    let loudest = envelope.iter().copied().fold(0.0f32, f32::max);
    let mean_flux = envelope.iter().sum::<f32>() / envelope.len().max(1) as f32;
    // A steady tone has flux values of similar size everywhere; real onsets
    // stand well above the average.
    if loudest <= 1e-9 || loudest <= mean_flux * 8.0 {
        return None;
    }
    let onsets = detect_onsets(&envelope, loudest);
    let (rough_bpm, first_beat_secs) = match onset_tempo(&onsets) {
        Some(tempo) => tempo,
        None => (None, 0.0),
    };
    let rough_bpm = rough_bpm.unwrap_or_else(|| autocorrelation_tempo(&envelope, None));
    let (bpm, confidence) = refine(&envelope, rough_bpm)?;
    Some(BpmInfo {
        bpm,
        first_beat_secs,
        confidence,
    })
}

/// Short-time energy followed by half-wave-rectified flux.
fn onset_envelope(mono: &[f32], sample_rate: f64) -> Vec<f32> {
    let hop = ((sample_rate / ENVELOPE_RATE).round() as usize).max(1);
    let window = ((sample_rate * WINDOW_SECS).round() as usize).max(hop);
    if mono.len() < window {
        return Vec::new();
    }
    let frames = (mono.len() - window) / hop + 1;
    let mut energies = Vec::with_capacity(frames);
    for frame in 0..frames {
        let start = frame * hop;
        let energy: f64 = mono[start..start + window]
            .iter()
            .map(|&sample| (sample as f64) * (sample as f64))
            .sum();
        energies.push(energy);
    }
    let mut envelope = vec![0.0f32; energies.len()];
    for index in 1..energies.len() {
        let flux = energies[index] - energies[index - 1];
        envelope[index] = if flux > 0.0 { flux as f32 } else { 0.0 };
    }
    envelope
}

/// Local maxima of the flux envelope, separated by at least
/// [`MIN_ONSET_GAP_SECS`].
fn detect_onsets(envelope: &[f32], loudest: f32) -> Vec<usize> {
    let threshold = loudest * ONSET_FLOOR;
    let min_gap = (ENVELOPE_RATE * MIN_ONSET_GAP_SECS) as usize;
    let mut onsets = Vec::new();
    let mut last: Option<usize> = None;
    for index in 1..envelope.len().saturating_sub(1) {
        let value = envelope[index];
        if value < threshold || value <= envelope[index - 1] || value < envelope[index + 1] {
            continue;
        }
        if last.is_some_and(|previous| index - previous < min_gap) {
            continue;
        }
        onsets.push(index);
        last = Some(index);
    }
    onsets
}

/// Tempo implied by the median inter-onset interval, plus the first onset.
fn onset_tempo(onsets: &[usize]) -> Option<(Option<f64>, f64)> {
    if onsets.len() < 4 {
        return None;
    }
    let mut intervals: Vec<f64> = onsets
        .windows(2)
        .map(|pair| (pair[1] - pair[0]) as f64 / ENVELOPE_RATE)
        .filter(|interval| *interval > 0.0)
        .collect();
    if intervals.is_empty() {
        return None;
    }
    intervals.sort_by(|a, b| a.partial_cmp(b).unwrap_or(std::cmp::Ordering::Equal));
    let median = intervals[intervals.len() / 2];
    if median <= 0.0 {
        return None;
    }
    let first_beat = onsets[0] as f64 / ENVELOPE_RATE;
    Some((Some(60.0 / median), first_beat))
}

/// Folds a tempo into the 70–180 BPM range by doubling or halving.
fn fold_octaves(bpm: f64) -> f64 {
    let mut bpm = bpm;
    while bpm > MAX_BPM {
        bpm *= 0.5;
    }
    while bpm < MIN_BPM {
        bpm *= 2.0;
    }
    bpm
}

/// Best autocorrelation lag in the allowed tempo range, optionally restricted
/// around `around_bpm`.
fn autocorrelation_tempo(envelope: &[f32], around_bpm: Option<f64>) -> f64 {
    let centered = centered(envelope);
    let (low, high) = match around_bpm {
        Some(bpm) => {
            let lag = 60.0 / fold_octaves(bpm) * ENVELOPE_RATE;
            (
                (lag * (1.0 - REFINE_RANGE)).max(1.0) as usize,
                (lag * (1.0 + REFINE_RANGE)) as usize,
            )
        }
        None => (
            (60.0 / MAX_BPM * ENVELOPE_RATE).ceil() as usize,
            (60.0 / MIN_BPM * ENVELOPE_RATE).floor() as usize,
        ),
    };
    let mut best_lag = low.max(1);
    let mut best_score = f64::NEG_INFINITY;
    for lag in low..=high {
        let score = autocorrelation(&centered, lag);
        if score > best_score {
            best_score = score;
            best_lag = lag;
        }
    }
    let bpm = 60.0 * ENVELOPE_RATE / best_lag as f64;
    fold_octaves(bpm)
}

/// Refines the rough tempo with a parabolic interpolation of the local
/// autocorrelation peak.
fn refine(envelope: &[f32], rough_bpm: f64) -> Option<(f64, f32)> {
    let centered = centered(envelope);
    let lag = (60.0 * ENVELOPE_RATE / rough_bpm).round() as usize;
    let low = (lag as f64 * (1.0 - REFINE_RANGE)).max(1.0) as usize;
    let high = (lag as f64 * (1.0 + REFINE_RANGE)) as usize;
    let mut best_lag = lag.max(1);
    let mut best_score = f64::NEG_INFINITY;
    for candidate in low..=high {
        let score = autocorrelation(&centered, candidate);
        if score > best_score {
            best_score = score;
            best_lag = candidate;
        }
    }
    if best_score <= 0.0 {
        return None;
    }
    let previous = autocorrelation(&centered, best_lag.saturating_sub(1));
    let current = best_score;
    let next = autocorrelation(&centered, best_lag + 1);
    let denominator = previous - 2.0 * current + next;
    let delta = if denominator.abs() < 1e-12 {
        0.0
    } else {
        (0.5 * (previous - next) / denominator).clamp(-1.0, 1.0)
    };
    let refined_lag = best_lag as f64 + delta;
    let bpm = fold_octaves(60.0 * ENVELOPE_RATE / refined_lag);
    Some((bpm, best_score.clamp(0.0, 1.0) as f32))
}

fn centered(envelope: &[f32]) -> Vec<f64> {
    let mean = envelope.iter().map(|&value| value as f64).sum::<f64>() / envelope.len() as f64;
    envelope.iter().map(|&value| value as f64 - mean).collect()
}

fn autocorrelation(centered: &[f64], lag: usize) -> f64 {
    if lag == 0 || lag >= centered.len() {
        return 0.0;
    }
    let samples = centered.len() - lag;
    let mut product = 0.0;
    let mut left = 0.0;
    let mut right = 0.0;
    for index in 0..samples {
        let a = centered[index];
        let b = centered[index + lag];
        product += a * b;
        left += a * a;
        right += b * b;
    }
    if left <= 1e-12 || right <= 1e-12 {
        0.0
    } else {
        product / (left * right).sqrt()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const RATE: f64 = 22_050.0;

    /// Click track: a short decaying 1 kHz burst on every beat.
    fn click_track(bpm: f64, seconds: f64, accent_every: Option<usize>) -> Vec<f32> {
        let rate = RATE;
        let mut samples = vec![0.0f32; (seconds * rate) as usize];
        let period = 60.0 / bpm;
        let burst = (rate * 0.030) as usize;
        let mut beat = 0usize;
        let mut time = 0.0;
        while time < seconds {
            let amplitude = match accent_every {
                Some(step) if beat % step == 1 => 0.55,
                _ => 0.9,
            };
            let start = (time * rate) as usize;
            for index in 0..burst {
                let envelope = (-(index as f64) / (rate * 0.008)).exp();
                let value =
                    (2.0 * std::f64::consts::PI * 1000.0 * index as f64 / rate).sin() * envelope;
                if let Some(slot) = samples.get_mut(start + index) {
                    *slot += (value * amplitude) as f32;
                }
            }
            beat += 1;
            time += period;
        }
        samples
    }

    #[test]
    fn detects_common_dance_tempos_within_half_a_bpm() {
        for bpm in [90.0, 120.0, 128.0, 174.0] {
            let samples = click_track(bpm, 15.0, None);
            let info = detect_bpm(&samples, RATE).expect("tempo");
            assert!(
                (info.bpm - bpm).abs() < 0.5,
                "expected {bpm}, got {}",
                info.bpm
            );
        }
    }

    #[test]
    fn accented_beats_do_not_double_the_tempo() {
        let samples = click_track(128.0, 15.0, Some(2));
        let info = detect_bpm(&samples, RATE).expect("tempo");
        assert!((info.bpm - 128.0).abs() < 0.5, "got {}", info.bpm);
    }

    #[test]
    fn out_of_range_tempos_are_folded_by_octaves() {
        let fast = detect_bpm(&click_track(240.0, 15.0, None), RATE).expect("tempo");
        assert!((fast.bpm - 120.0).abs() < 0.5, "got {}", fast.bpm);
        let slow = detect_bpm(&click_track(45.0, 30.0, None), RATE).expect("tempo");
        assert!((slow.bpm - 90.0).abs() < 0.5, "got {}", slow.bpm);
    }

    #[test]
    fn a_steady_tone_has_no_tempo() {
        let samples: Vec<f32> = (0..(RATE as usize * 5))
            .map(|index| (index as f32 * 0.05).sin() * 0.5)
            .collect();
        assert!(detect_bpm(&samples, RATE).is_none());
    }

    #[test]
    fn the_first_beat_is_reported_in_seconds() {
        let samples = click_track(120.0, 10.0, None);
        let offset = (0.25 * RATE) as usize;
        let mut shifted = vec![0.0f32; offset];
        shifted.extend_from_slice(&samples);
        let info = detect_bpm(&shifted, RATE).expect("tempo");
        let expected = offset as f64 / RATE;
        assert!(
            (info.first_beat_secs - expected).abs() < 0.05,
            "{} vs {}",
            info.first_beat_secs,
            expected
        );
    }
}
