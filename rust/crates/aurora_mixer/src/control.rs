//! Mixer-wide controls shared by the UI and the real-time core.

use std::sync::atomic::{AtomicBool, AtomicU32, AtomicU64, AtomicU8, Ordering};
use std::sync::{Arc, Mutex};

use crate::crossfader::{gains, CrossfaderCurve};
use crate::recorder::RecorderShared;

/// Lowest master gain in dB (silence).
pub const MASTER_MIN_DB: f32 = -60.0;
/// Highest master gain in dB.
pub const MASTER_MAX_DB: f32 = 6.0;

/// Converts dB to a linear gain.
pub fn db_to_linear(db: f32) -> f32 {
    10f32.powf(db / 20.0)
}

/// Crossfader, master gain, output peaks and the recording slot.
///
/// Every field read by the audio callback is atomic; the recorder handle is the
/// only mutex and is polled with `try_lock` from the callback.
pub struct MixControl {
    crossfader: AtomicU32,
    curve: AtomicU8,
    master_gain_db: AtomicU32,
    peak_left: AtomicU32,
    peak_right: AtomicU32,
    recording_frames: Arc<AtomicU64>,
    recording: AtomicBool,
    recorder_slot: Mutex<Option<Arc<RecorderShared>>>,
}

impl MixControl {
    pub fn new() -> Self {
        Self {
            crossfader: AtomicU32::new(0.0f32.to_bits()),
            curve: AtomicU8::new(CrossfaderCurve::Linear.as_u8()),
            master_gain_db: AtomicU32::new(0.0f32.to_bits()),
            peak_left: AtomicU32::new(0.0f32.to_bits()),
            peak_right: AtomicU32::new(0.0f32.to_bits()),
            recording_frames: Arc::new(AtomicU64::new(0)),
            recording: AtomicBool::new(false),
            recorder_slot: Mutex::new(None),
        }
    }

    pub fn set_crossfader(&self, position: f32) -> f32 {
        let position = position.clamp(-1.0, 1.0);
        self.crossfader.store(position.to_bits(), Ordering::Release);
        position
    }

    pub fn crossfader(&self) -> f32 {
        f32::from_bits(self.crossfader.load(Ordering::Relaxed))
    }

    pub fn set_curve(&self, curve: CrossfaderCurve) {
        self.curve.store(curve.as_u8(), Ordering::Release);
    }

    pub fn curve(&self) -> CrossfaderCurve {
        CrossfaderCurve::from_u8(self.curve.load(Ordering::Relaxed))
    }

    /// Current `(deck_a, deck_b)` gains from the crossfader.
    pub fn deck_gains(&self) -> (f32, f32) {
        gains(self.crossfader(), self.curve())
    }

    pub fn set_master_gain_db(&self, gain_db: f32) -> f32 {
        let gain_db = gain_db.clamp(MASTER_MIN_DB, MASTER_MAX_DB);
        self.master_gain_db
            .store(gain_db.to_bits(), Ordering::Release);
        gain_db
    }

    pub fn master_gain_db(&self) -> f32 {
        f32::from_bits(self.master_gain_db.load(Ordering::Relaxed))
    }

    pub fn master_linear(&self) -> f32 {
        db_to_linear(self.master_gain_db())
    }

    /// Records the peak of the last rendered block.
    pub(crate) fn store_peaks(&self, left: f32, right: f32) {
        self.peak_left.store(left.to_bits(), Ordering::Relaxed);
        self.peak_right.store(right.to_bits(), Ordering::Relaxed);
    }

    pub fn peaks(&self) -> (f32, f32) {
        (
            f32::from_bits(self.peak_left.load(Ordering::Relaxed)),
            f32::from_bits(self.peak_right.load(Ordering::Relaxed)),
        )
    }

    pub(crate) fn recorder_slot(&self) -> &Mutex<Option<Arc<RecorderShared>>> {
        &self.recorder_slot
    }

    pub(crate) fn recording_frames(&self) -> Arc<AtomicU64> {
        Arc::clone(&self.recording_frames)
    }

    pub fn is_recording(&self) -> bool {
        self.recording.load(Ordering::Acquire)
    }

    /// Seconds written to the recording since it started.
    pub fn recording_secs(&self, sample_rate: u32) -> f64 {
        if !self.is_recording() {
            return 0.0;
        }
        self.recording_frames.load(Ordering::Relaxed) as f64 / sample_rate as f64
    }

    pub(crate) fn set_recording(&self, recording: bool) {
        self.recording.store(recording, Ordering::Release);
    }
}

impl Default for MixControl {
    fn default() -> Self {
        Self::new()
    }
}
