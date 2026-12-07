//! Peak/RMS waveform overview built while a track is analysed.
//!
//! The builder is fed mono samples and keeps one [`WAVEFORM_POINTS`] bucket per
//! fraction of the track, so memory stays constant even for long files.

/// Number of buckets in the overview shown by the UI.
pub const WAVEFORM_POINTS: usize = 1000;

/// One bucket of the waveform overview.
#[derive(Debug, Clone, Copy, PartialEq, Default)]
pub struct WaveformPoint {
    pub peak: f32,
    pub rms: f32,
}

/// Accumulates buckets for a track of known duration.
pub struct WaveformBuilder {
    points: Vec<WaveformPoint>,
    sum_squares: Vec<f64>,
    counts: Vec<u32>,
    duration_secs: f64,
    sample_rate: f64,
    frames_seen: u64,
}

impl WaveformBuilder {
    /// `duration_secs` must be positive; otherwise a builder is pointless.
    pub fn new(duration_secs: f64, sample_rate: f64) -> Option<Self> {
        if !duration_secs.is_finite() || duration_secs <= 0.0 || sample_rate <= 0.0 {
            return None;
        }
        Some(Self {
            points: vec![WaveformPoint::default(); WAVEFORM_POINTS],
            sum_squares: vec![0.0; WAVEFORM_POINTS],
            counts: vec![0; WAVEFORM_POINTS],
            duration_secs,
            sample_rate,
            frames_seen: 0,
        })
    }

    /// Adds mono samples; the sample rate is the one passed to [`Self::new`].
    pub fn push_mono(&mut self, samples: &[f32]) {
        for &sample in samples {
            let time = self.frames_seen as f64 / self.sample_rate;
            let bucket = ((time / self.duration_secs) * WAVEFORM_POINTS as f64) as usize;
            let bucket = bucket.min(WAVEFORM_POINTS - 1);
            let value = sample.abs();
            let point = &mut self.points[bucket];
            point.peak = point.peak.max(value);
            self.sum_squares[bucket] += (sample as f64) * (sample as f64);
            self.counts[bucket] = self.counts[bucket].saturating_add(1);
            self.frames_seen += 1;
        }
    }

    /// Turns the accumulators into the final overview.
    pub fn finish(mut self) -> Vec<WaveformPoint> {
        for (index, point) in self.points.iter_mut().enumerate() {
            let count = self.counts[index];
            point.rms = if count == 0 {
                0.0
            } else {
                (self.sum_squares[index] / count as f64).sqrt() as f32
            };
        }
        self.points
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn buckets_split_the_track_and_keep_peak_and_rms() {
        let rate = 1000.0;
        let mut builder = WaveformBuilder::new(10.0, rate).expect("builder");
        let mut mono = vec![0.0f32; 10_000];
        for (index, sample) in mono.iter_mut().enumerate() {
            *sample = if index < 5000 { 0.5 } else { -1.0 };
        }
        builder.push_mono(&mono);
        let points = builder.finish();
        assert_eq!(points.len(), WAVEFORM_POINTS);
        assert!((points[100].peak - 0.5).abs() < 1e-6);
        assert!((points[100].rms - 0.5).abs() < 1e-6);
        assert!((points[900].peak - 1.0).abs() < 1e-6);
    }

    #[test]
    fn unknown_duration_has_no_builder() {
        assert!(WaveformBuilder::new(f64::NAN, 44_100.0).is_none());
        assert!(WaveformBuilder::new(0.0, 44_100.0).is_none());
    }
}
