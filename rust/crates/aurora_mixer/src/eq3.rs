//! Three-band stereo EQ (low shelf, mid peak, high shelf) with per-band kill.
//!
//! Coefficients are RBJ cookbook formulas; gains are limited to ±12 dB and a
//! killed band is pushed to −60 dB. The structure is transposed direct form II,
//! like `aurora_audio::ParametricEqualizer`.

use std::f64::consts::PI;

/// Low band centre.
pub const LOW_HZ: f64 = 200.0;
/// Mid band centre.
pub const MID_HZ: f64 = 1000.0;
/// High band centre.
pub const HIGH_HZ: f64 = 4000.0;
/// Mid band quality factor.
pub const MID_Q: f64 = 0.9;
/// Maximum boost or cut in dB.
pub const MAX_GAIN_DB: f64 = 12.0;
/// Gain applied to a killed band.
pub const KILL_DB: f64 = -60.0;

const CHANNELS: usize = 2;

/// Which part of the spectrum a setting targets.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum EqBandKind {
    Low,
    Mid,
    High,
}

impl EqBandKind {
    pub fn index(self) -> usize {
        match self {
            EqBandKind::Low => 0,
            EqBandKind::Mid => 1,
            EqBandKind::High => 2,
        }
    }
}

/// One normalised biquad with stereo state.
#[derive(Debug, Clone, Copy)]
struct Biquad {
    b0: f64,
    b1: f64,
    b2: f64,
    a1: f64,
    a2: f64,
    s1: [f64; CHANNELS],
    s2: [f64; CHANNELS],
}

impl Biquad {
    fn identity() -> Self {
        Self {
            b0: 1.0,
            b1: 0.0,
            b2: 0.0,
            a1: 0.0,
            a2: 0.0,
            s1: [0.0; CHANNELS],
            s2: [0.0; CHANNELS],
        }
    }

    fn set_coefficients(&mut self, coefficients: [f64; 5]) {
        self.b0 = coefficients[0];
        self.b1 = coefficients[1];
        self.b2 = coefficients[2];
        self.a1 = coefficients[3];
        self.a2 = coefficients[4];
    }

    fn reset(&mut self) {
        self.s1 = [0.0; CHANNELS];
        self.s2 = [0.0; CHANNELS];
    }

    #[inline]
    fn run(&mut self, channel: usize, input: f64) -> f64 {
        let output = self.b0 * input + self.s1[channel];
        self.s1[channel] = self.b1 * input - self.a1 * output + self.s2[channel];
        self.s2[channel] = self.b2 * input - self.a2 * output;
        output
    }
}

/// Three-band EQ over interleaved stereo `f32`.
pub struct Eq3 {
    sample_rate: f64,
    low: Biquad,
    mid: Biquad,
    high: Biquad,
}

impl Eq3 {
    pub fn new(sample_rate: f64) -> Self {
        let mut eq = Self {
            sample_rate,
            low: Biquad::identity(),
            mid: Biquad::identity(),
            high: Biquad::identity(),
        };
        eq.configure([0.0; 3], [false; 3]);
        eq
    }

    /// Applies gains (dB) and kill flags for low, mid and high, in that order.
    pub fn configure(&mut self, gains_db: [f64; 3], kills: [bool; 3]) {
        let gain = |index: usize| {
            if kills[index] {
                KILL_DB
            } else {
                gains_db[index].clamp(-MAX_GAIN_DB, MAX_GAIN_DB)
            }
        };
        self.low
            .set_coefficients(low_shelf(self.sample_rate, LOW_HZ, gain(0)));
        self.mid
            .set_coefficients(peaking(self.sample_rate, MID_HZ, gain(1), MID_Q));
        self.high
            .set_coefficients(high_shelf(self.sample_rate, HIGH_HZ, gain(2)));
        if gain(0) == 0.0 {
            self.low.reset();
        }
        if gain(1) == 0.0 {
            self.mid.reset();
        }
        if gain(2) == 0.0 {
            self.high.reset();
        }
    }

    /// Processes interleaved stereo samples in place.
    pub fn process(&mut self, samples: &mut [f32]) {
        for frame in samples.as_chunks_mut::<CHANNELS>().0 {
            for (channel, sample) in frame.iter_mut().enumerate() {
                let mut value = *sample as f64;
                if !value.is_finite() {
                    value = 0.0;
                }
                value = self.low.run(channel, value);
                value = self.mid.run(channel, value);
                value = self.high.run(channel, value);
                *sample = value as f32;
            }
        }
    }
}

fn low_shelf(sample_rate: f64, frequency: f64, gain_db: f64) -> [f64; 5] {
    let a = 10f64.powf(gain_db / 40.0);
    let w0 = 2.0 * PI * frequency.min(sample_rate * 0.49) / sample_rate;
    let cos_w = w0.cos();
    let alpha = w0.sin() / 2.0 * 2.0f64.sqrt();
    let sqrt_a = a.sqrt();
    let two_sqrt_a_alpha = 2.0 * sqrt_a * alpha;
    let a0 = (a + 1.0) + (a - 1.0) * cos_w + two_sqrt_a_alpha;
    [
        a * ((a + 1.0) - (a - 1.0) * cos_w + two_sqrt_a_alpha) / a0,
        2.0 * a * ((a - 1.0) - (a + 1.0) * cos_w) / a0,
        a * ((a + 1.0) - (a - 1.0) * cos_w - two_sqrt_a_alpha) / a0,
        -2.0 * ((a - 1.0) + (a + 1.0) * cos_w) / a0,
        ((a + 1.0) + (a - 1.0) * cos_w - two_sqrt_a_alpha) / a0,
    ]
}

fn high_shelf(sample_rate: f64, frequency: f64, gain_db: f64) -> [f64; 5] {
    let a = 10f64.powf(gain_db / 40.0);
    let w0 = 2.0 * PI * frequency.min(sample_rate * 0.49) / sample_rate;
    let cos_w = w0.cos();
    let alpha = w0.sin() / 2.0 * 2.0f64.sqrt();
    let sqrt_a = a.sqrt();
    let two_sqrt_a_alpha = 2.0 * sqrt_a * alpha;
    let a0 = (a + 1.0) - (a - 1.0) * cos_w + two_sqrt_a_alpha;
    [
        a * ((a + 1.0) + (a - 1.0) * cos_w + two_sqrt_a_alpha) / a0,
        -2.0 * a * ((a - 1.0) + (a + 1.0) * cos_w) / a0,
        a * ((a + 1.0) + (a - 1.0) * cos_w - two_sqrt_a_alpha) / a0,
        2.0 * ((a - 1.0) - (a + 1.0) * cos_w) / a0,
        ((a + 1.0) - (a - 1.0) * cos_w - two_sqrt_a_alpha) / a0,
    ]
}

fn peaking(sample_rate: f64, frequency: f64, gain_db: f64, q: f64) -> [f64; 5] {
    let a = 10f64.powf(gain_db / 40.0);
    let w0 = 2.0 * PI * frequency.min(sample_rate * 0.49) / sample_rate;
    let cos_w = w0.cos();
    let alpha = w0.sin() / (2.0 * q);
    let a0 = 1.0 + alpha / a;
    [
        (1.0 + alpha * a) / a0,
        -2.0 * cos_w / a0,
        (1.0 - alpha * a) / a0,
        -2.0 * cos_w / a0,
        (1.0 - alpha / a) / a0,
    ]
}

#[cfg(test)]
fn rms(samples: &[f32]) -> f32 {
    let sum: f64 = samples
        .iter()
        .map(|&sample| (sample as f64) * (sample as f64))
        .sum();
    (sum / samples.len() as f64).sqrt() as f32
}

#[cfg(test)]
fn sine(frequency: f64, rate: f64, frames: usize, amplitude: f32) -> Vec<f32> {
    let mut samples = Vec::with_capacity(frames * 2);
    for frame in 0..frames {
        let value = (2.0 * PI * frequency * frame as f64 / rate).sin() as f32 * amplitude;
        samples.push(value);
        samples.push(value);
    }
    samples
}

#[cfg(test)]
mod tests {
    use super::*;

    const RATE: f64 = 48_000.0;

    #[test]
    fn flat_settings_leave_the_audio_almost_untouched() {
        let mut eq = Eq3::new(RATE);
        let original = sine(440.0, RATE, 4096, 0.5);
        let mut processed = original.clone();
        eq.process(&mut processed);
        for (a, b) in original.iter().zip(&processed) {
            assert!((a - b).abs() < 1e-6);
        }
    }

    #[test]
    fn killing_the_low_band_removes_low_frequencies() {
        let mut eq = Eq3::new(RATE);
        eq.configure([0.0; 3], [true, false, false]);
        let mut low = sine(80.0, RATE, 48_000, 0.5);
        let before = rms(&low);
        eq.process(&mut low);
        let after = rms(&low);
        assert!(after < before * 0.2, "before {before}, after {after}");

        let mut high = sine(8000.0, RATE, 48_000, 0.5);
        let before = rms(&high);
        eq.process(&mut high);
        let after = rms(&high);
        assert!(after > before * 0.8, "before {before}, after {after}");
    }

    #[test]
    fn boosts_are_limited_to_twelve_db() {
        let mut eq = Eq3::new(RATE);
        eq.configure([100.0, 100.0, 100.0], [false; 3]);
        let mut signal = sine(1000.0, RATE, 48_000, 0.05);
        eq.process(&mut signal);
        assert!(signal.iter().all(|sample| sample.abs() <= 1.0));
    }

    #[test]
    fn non_finite_samples_do_not_poison_the_state() {
        let mut eq = Eq3::new(RATE);
        eq.configure([6.0, -3.0, 6.0], [false; 3]);
        let mut signal = vec![0.1f32; 2048];
        signal[7] = f32::NAN;
        signal[600] = f32::INFINITY;
        eq.process(&mut signal);
        assert!(signal.iter().all(|sample| sample.is_finite()));
    }
}
