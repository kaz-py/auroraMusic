//! Atomic state of a deck, shared between the control handle, the decoder
//! thread and the real-time core.

use std::sync::atomic::{AtomicBool, AtomicU32, AtomicU64, AtomicU8, AtomicUsize, Ordering};
use std::sync::{Arc, Mutex};

use crate::analysis::Analysis;
use crate::deck::DeckId;
use crate::snapshot::DeckSnapshot;
use crate::waveform::WaveformPoint;

/// State shared with the real-time core and with the UI.
pub(crate) struct DeckShared {
    pub(crate) id: DeckId,
    pub(crate) sample_rate: u32,
    pub(crate) loaded: AtomicBool,
    pub(crate) playing: AtomicBool,
    pub(crate) position_frames: AtomicU64,
    pub(crate) duration_bits: AtomicU64,
    pub(crate) bpm_bits: AtomicU64,
    pub(crate) first_beat_bits: AtomicU64,
    pub(crate) tempo_bits: AtomicU32,
    pub(crate) gain_db_bits: AtomicU32,
    pub(crate) eq_gain_bits: [AtomicU32; 3],
    pub(crate) eq_kill_bits: AtomicU8,
    pub(crate) cue_frames: AtomicU64,
    pub(crate) peak_bits: AtomicU32,
    pub(crate) buffered_samples: AtomicUsize,
    pub(crate) decoder_done: AtomicBool,
    pub(crate) stop: AtomicBool,
    pub(crate) generation: AtomicU64,
    /// Last generation the real-time core drained before reading. The decoder
    /// waits for it so freshly decoded audio is never discarded by the drain.
    consumer_generation: AtomicU64,
    pub(crate) error: Mutex<Option<String>>,
    pub(crate) waveform: Mutex<Arc<Vec<WaveformPoint>>>,
}

impl DeckShared {
    pub(crate) fn new(id: DeckId, sample_rate: u32) -> Self {
        Self {
            id,
            sample_rate,
            loaded: AtomicBool::new(false),
            playing: AtomicBool::new(false),
            position_frames: AtomicU64::new(0),
            duration_bits: AtomicU64::new(opt_bits(None)),
            bpm_bits: AtomicU64::new(opt_bits(None)),
            first_beat_bits: AtomicU64::new(opt_bits(None)),
            tempo_bits: AtomicU32::new(1.0f32.to_bits()),
            gain_db_bits: AtomicU32::new(0.0f32.to_bits()),
            eq_gain_bits: [
                AtomicU32::new(0.0f32.to_bits()),
                AtomicU32::new(0.0f32.to_bits()),
                AtomicU32::new(0.0f32.to_bits()),
            ],
            eq_kill_bits: AtomicU8::new(0),
            cue_frames: AtomicU64::new(0),
            peak_bits: AtomicU32::new(0.0f32.to_bits()),
            buffered_samples: AtomicUsize::new(0),
            decoder_done: AtomicBool::new(true),
            stop: AtomicBool::new(false),
            generation: AtomicU64::new(0),
            consumer_generation: AtomicU64::new(0),
            error: Mutex::new(None),
            waveform: Mutex::new(Arc::new(Vec::new())),
        }
    }

    pub(crate) fn begin_load(&self, analysis: &Analysis) {
        self.loaded.store(true, Ordering::Release);
        self.playing.store(false, Ordering::Release);
        self.position_frames.store(0, Ordering::Release);
        self.duration_bits
            .store(opt_bits(analysis.duration_secs), Ordering::Release);
        self.bpm_bits
            .store(opt_bits(analysis.bpm.map(|bpm| bpm.bpm)), Ordering::Release);
        self.first_beat_bits.store(
            opt_bits(analysis.bpm.map(|bpm| bpm.first_beat_secs)),
            Ordering::Release,
        );
        self.tempo_bits.store(1.0f32.to_bits(), Ordering::Release);
        self.cue_frames.store(0, Ordering::Release);
        self.peak_bits.store(0.0f32.to_bits(), Ordering::Release);
        self.buffered_samples.store(0, Ordering::Release);
        self.decoder_done.store(false, Ordering::Release);
        self.generation.fetch_add(1, Ordering::SeqCst);
        if let Ok(mut error) = self.error.lock() {
            *error = None;
        }
        if let Ok(mut waveform) = self.waveform.lock() {
            *waveform = Arc::new(analysis.waveform.clone());
        }
    }

    pub(crate) fn loaded(&self) -> bool {
        self.loaded.load(Ordering::Acquire)
    }

    pub(crate) fn playing(&self) -> bool {
        self.playing.load(Ordering::Acquire)
    }

    pub(crate) fn tempo(&self) -> f32 {
        f32::from_bits(self.tempo_bits.load(Ordering::Relaxed))
    }

    pub(crate) fn gain_db(&self) -> f32 {
        f32::from_bits(self.gain_db_bits.load(Ordering::Relaxed))
    }

    pub(crate) fn eq_config(&self) -> ([f64; 3], [bool; 3]) {
        let kills = self.eq_kill_bits.load(Ordering::Relaxed);
        let gains = [
            f32::from_bits(self.eq_gain_bits[0].load(Ordering::Relaxed)) as f64,
            f32::from_bits(self.eq_gain_bits[1].load(Ordering::Relaxed)) as f64,
            f32::from_bits(self.eq_gain_bits[2].load(Ordering::Relaxed)) as f64,
        ];
        (gains, [kills & 1 != 0, kills & 2 != 0, kills & 4 != 0])
    }

    pub(crate) fn generation(&self) -> u64 {
        self.generation.load(Ordering::Acquire)
    }

    pub(crate) fn acknowledge_generation(&self, generation: u64) {
        self.consumer_generation
            .store(generation, Ordering::Release);
    }

    pub(crate) fn generation_acknowledged(&self, generation: u64) -> bool {
        self.consumer_generation.load(Ordering::Acquire) == generation
    }

    pub(crate) fn snapshot(&self) -> DeckSnapshot {
        let sample_rate = self.sample_rate as f64;
        DeckSnapshot {
            id: self.id,
            loaded: self.loaded(),
            playing: self.playing(),
            position_secs: self.position_frames.load(Ordering::Relaxed) as f64 / sample_rate,
            duration_secs: opt_f64(self.duration_bits.load(Ordering::Relaxed)),
            bpm: opt_f64(self.bpm_bits.load(Ordering::Relaxed)),
            first_beat_secs: opt_f64(self.first_beat_bits.load(Ordering::Relaxed)),
            tempo: self.tempo(),
            gain_db: self.gain_db(),
            peak: f32::from_bits(self.peak_bits.load(Ordering::Relaxed)),
            buffered_secs: self.buffered_samples.load(Ordering::Relaxed) as f32
                / (self.sample_rate as f32 * 2.0),
            cue_secs: self.cue_frames.load(Ordering::Relaxed) as f64 / sample_rate,
            error: self.error.try_lock().ok().and_then(|error| error.clone()),
        }
    }
}

const fn opt_bits(value: Option<f64>) -> u64 {
    match value {
        Some(value) => value.to_bits(),
        None => f64::NAN.to_bits(),
    }
}

pub(crate) fn opt_f64(bits: u64) -> Option<f64> {
    let value = f64::from_bits(bits);
    if value.is_nan() {
        None
    } else {
        Some(value)
    }
}
