//! Public mixer facade: opens the output device and owns both decks.
//!
//! Headless tests drive [`crate::core::MixerCore`] directly; this type is the
//! device-backed controller a UI would build on.

use std::path::Path;
use std::sync::{Arc, Mutex};

use crate::control::MixControl;
use crate::core::MixerCore;
use crate::crossfader::CrossfaderCurve;
use crate::deck::{Deck, DeckId, LoadInfo};
use crate::device::{self, DeviceHandle};
use crate::error::MixError;
use crate::recorder::{RecordFormat, Recorder};
use crate::snapshot::MixerSnapshot;
use crate::sync::SyncReport;

/// Two decks summed into the default output device.
pub struct Mixer {
    sample_rate: u32,
    deck_a: Deck,
    deck_b: Deck,
    control: Arc<MixControl>,
    recorder: Mutex<Option<Recorder>>,
    _device: Option<DeviceHandle>,
}

impl Mixer {
    /// Opens the default output device and starts rendering silence.
    pub fn new() -> Result<Self, MixError> {
        let sample_rate = device::default_rate().map_err(MixError::Io)?;
        let deck_a = Deck::new(DeckId::A, sample_rate);
        let deck_b = Deck::new(DeckId::B, sample_rate);
        let control = Arc::new(MixControl::new());
        let core = MixerCore::new(sample_rate, &deck_a, &deck_b, Arc::clone(&control))?;
        let device = device::start(core).map_err(MixError::Io)?;
        Ok(Self {
            sample_rate,
            deck_a,
            deck_b,
            control,
            recorder: Mutex::new(None),
            _device: Some(device),
        })
    }

    pub fn sample_rate(&self) -> u32 {
        self.sample_rate
    }

    pub fn deck(&self, id: DeckId) -> &Deck {
        match id {
            DeckId::A => &self.deck_a,
            DeckId::B => &self.deck_b,
        }
    }

    pub fn deck_a(&self) -> &Deck {
        &self.deck_a
    }

    pub fn deck_b(&self) -> &Deck {
        &self.deck_b
    }

    pub fn load(&self, id: DeckId, input: &str) -> Result<LoadInfo, MixError> {
        self.deck(id).load(input)
    }

    pub fn play(&self, id: DeckId) {
        self.deck(id).play();
    }

    pub fn pause(&self, id: DeckId) {
        self.deck(id).pause();
    }

    pub fn set_crossfader(&self, position: f32) -> f32 {
        self.control.set_crossfader(position)
    }

    pub fn crossfader(&self) -> f32 {
        self.control.crossfader()
    }

    pub fn set_crossfader_curve(&self, curve: CrossfaderCurve) {
        self.control.set_curve(curve);
    }

    pub fn crossfader_curve(&self) -> CrossfaderCurve {
        self.control.curve()
    }

    pub fn set_master_gain_db(&self, gain_db: f32) -> f32 {
        self.control.set_master_gain_db(gain_db)
    }

    pub fn master_gain_db(&self) -> f32 {
        self.control.master_gain_db()
    }

    /// Syncs `id` to the other deck, matching BPM and beat phase.
    pub fn sync(&self, id: DeckId) -> Result<SyncReport, MixError> {
        match id {
            DeckId::A => self.deck_a.sync_to(&self.deck_b),
            DeckId::B => self.deck_b.sync_to(&self.deck_a),
        }
    }

    /// Starts recording the master output (WAV only in v1).
    pub fn start_recording(
        &self,
        path: impl AsRef<Path>,
        format: RecordFormat,
    ) -> Result<(), MixError> {
        let mut guard = self
            .recorder
            .lock()
            .map_err(|_| MixError::Recording("recorder mutex poisoned".into()))?;
        if guard.is_some() {
            return Err(MixError::Recording("already recording".into()));
        }
        let frames = self.control.recording_frames();
        frames.store(0, std::sync::atomic::Ordering::Relaxed);
        let recorder = Recorder::start(path, format, self.sample_rate, frames)?;
        let shared = recorder.shared();
        *self
            .control
            .recorder_slot()
            .lock()
            .map_err(|_| MixError::Recording("recorder slot poisoned".into()))? = Some(shared);
        self.control.set_recording(true);
        *guard = Some(recorder);
        Ok(())
    }

    /// Stops recording and finalises the file.
    pub fn stop_recording(&self) -> Result<(), MixError> {
        let recorder = self
            .recorder
            .lock()
            .map_err(|_| MixError::Recording("recorder mutex poisoned".into()))?
            .take();
        let Some(recorder) = recorder else {
            return Ok(());
        };
        if let Ok(mut slot) = self.control.recorder_slot().lock() {
            *slot = None;
        }
        let result = recorder.stop();
        self.control.set_recording(false);
        result
    }

    pub fn is_recording(&self) -> bool {
        self.control.is_recording()
    }

    /// Lock-free (except recorder access) view of both decks and the master.
    pub fn snapshot(&self) -> MixerSnapshot {
        let (peak_left, peak_right) = self.control.peaks();
        MixerSnapshot {
            sample_rate: self.sample_rate,
            deck_a: self.deck_a.snapshot(),
            deck_b: self.deck_b.snapshot(),
            crossfader: self.control.crossfader(),
            curve: self.control.curve(),
            master_gain_db: self.control.master_gain_db(),
            peak_left,
            peak_right,
            recording: self.control.is_recording(),
            recording_secs: self.control.recording_secs(self.sample_rate),
        }
    }
}
