//! Tempo change by resampling (no key lock in v1: pitch follows tempo).
//!
//! The deck decoder thread feeds this resampler, so the real-time callback
//! never performs resampling. `rubato`'s `FastFixedIn` accepts a variable ratio
//! inside a fixed range and pre-allocates all buffers at construction.

use rubato::{FastFixedIn, PolynomialDegree, Resampler};

use crate::error::MixError;

/// Input frames per resampler call.
pub const TEMPO_CHUNK_FRAMES: usize = 1024;
/// Smallest tempo factor (8 % slower).
pub const MIN_TEMPO: f32 = 0.92;
/// Largest tempo factor (8 % faster).
pub const MAX_TEMPO: f32 = 1.08;
/// Relative ratio headroom handed to rubato.
const MAX_RELATIVE_RATIO: f64 = 1.1;
/// Channels of the deck stream.
const CHANNELS: usize = 2;

/// Resamples interleaved stereo frames by `1 / tempo`.
pub struct TempoResampler {
    tempo: f64,
    inner: FastFixedIn<f32>,
    input: [Vec<f32>; CHANNELS],
    output: [Vec<f32>; CHANNELS],
    filled: usize,
}

impl TempoResampler {
    /// Creates a transparent resampler (tempo 1.0).
    pub fn new() -> Self {
        Self {
            tempo: 1.0,
            inner: make_resampler(1.0),
            input: [vec![0.0; TEMPO_CHUNK_FRAMES], vec![0.0; TEMPO_CHUNK_FRAMES]],
            output: [vec![0.0; output_capacity()], vec![0.0; output_capacity()]],
            filled: 0,
        }
    }

    /// Tempo factor currently applied; 1.0 is unchanged speed.
    pub fn tempo(&self) -> f32 {
        self.tempo as f32
    }

    /// Sets the tempo factor, clamped to [`MIN_TEMPO`]..[`MAX_TEMPO`].
    pub fn set_tempo(&mut self, tempo: f32) -> Result<(), MixError> {
        let tempo = (tempo as f64).clamp(MIN_TEMPO as f64, MAX_TEMPO as f64);
        self.inner
            .set_resample_ratio(1.0 / tempo, false)
            .map_err(|error| MixError::Open(format!("tempo resampler: {error}")))?;
        self.tempo = tempo;
        Ok(())
    }

    /// Clears buffered frames and the internal filter state.
    pub fn reset(&mut self) {
        self.inner = make_resampler(1.0 / self.tempo);
        self.filled = 0;
    }

    /// Resamples an interleaved stereo slice, appending to `out`.
    pub fn process(&mut self, interleaved: &[f32], out: &mut Vec<f32>) -> Result<(), MixError> {
        for frame in interleaved.as_chunks::<CHANNELS>().0 {
            self.input[0][self.filled] = frame[0];
            self.input[1][self.filled] = frame[1];
            self.filled += 1;
            if self.filled == TEMPO_CHUNK_FRAMES {
                self.run_chunk(out)?;
                self.filled = 0;
            }
        }
        Ok(())
    }

    /// Pushes the buffered tail (zero padded) through the resampler.
    pub fn flush(&mut self, out: &mut Vec<f32>) -> Result<(), MixError> {
        if self.filled == 0 {
            return Ok(());
        }
        for channel in &mut self.input {
            channel[self.filled..].fill(0.0);
        }
        self.filled = 0;
        self.run_chunk(out)
    }

    fn run_chunk(&mut self, out: &mut Vec<f32>) -> Result<(), MixError> {
        let in_refs: [&[f32]; CHANNELS] = [&self.input[0], &self.input[1]];
        let [out_left, out_right] = &mut self.output;
        let mut out_refs: [&mut [f32]; CHANNELS] =
            [out_left.as_mut_slice(), out_right.as_mut_slice()];
        let (_, produced) = self
            .inner
            .process_into_buffer(&in_refs, &mut out_refs, None)
            .map_err(|error| MixError::Open(format!("tempo resampler: {error}")))?;
        for frame in 0..produced {
            out.push(self.output[0][frame]);
            out.push(self.output[1][frame]);
        }
        Ok(())
    }
}

impl Default for TempoResampler {
    fn default() -> Self {
        Self::new()
    }
}

fn make_resampler(ratio: f64) -> FastFixedIn<f32> {
    FastFixedIn::<f32>::new(
        ratio,
        MAX_RELATIVE_RATIO,
        PolynomialDegree::Cubic,
        TEMPO_CHUNK_FRAMES,
        CHANNELS,
    )
    .expect("fixed resampler parameters are valid")
}

fn output_capacity() -> usize {
    (TEMPO_CHUNK_FRAMES as f64 * MAX_RELATIVE_RATIO).ceil() as usize + 16
}

#[cfg(test)]
mod tests {
    use super::*;

    const RATE: u32 = 48_000;

    fn sine(frames: usize, rate: u32) -> Vec<f32> {
        let mut samples = Vec::with_capacity(frames * 2);
        for frame in 0..frames {
            let value = (2.0 * std::f32::consts::PI * 440.0 * frame as f32 / rate as f32).sin();
            samples.push(value);
            samples.push(value);
        }
        samples
    }

    fn rendered_frames(tempo: f32) -> usize {
        let mut resampler = TempoResampler::new();
        resampler.set_tempo(tempo).expect("tempo");
        let input = sine(RATE as usize, RATE);
        let mut out = Vec::new();
        resampler.process(&input, &mut out).expect("process");
        resampler.flush(&mut out).expect("flush");
        out.len() / 2
    }

    #[test]
    fn one_second_at_104_percent_renders_about_09615_seconds() {
        let frames = rendered_frames(1.04);
        let expected = RATE as f64 / 1.04;
        let error = (frames as f64 - expected).abs() / expected;
        assert!(error < 0.01, "rendered {frames}, expected {expected}");
    }

    #[test]
    fn one_second_at_normal_speed_is_unchanged() {
        let frames = rendered_frames(1.0);
        let error = (frames as f64 - RATE as f64).abs() / RATE as f64;
        assert!(error < 0.01, "rendered {frames}");
    }

    #[test]
    fn tempo_is_clamped_to_the_supported_range() {
        let mut resampler = TempoResampler::new();
        resampler.set_tempo(2.0).expect("tempo");
        assert!((resampler.tempo() - MAX_TEMPO).abs() < 1e-6);
        resampler.set_tempo(0.1).expect("tempo");
        assert!((resampler.tempo() - MIN_TEMPO).abs() < 1e-6);
    }
}
