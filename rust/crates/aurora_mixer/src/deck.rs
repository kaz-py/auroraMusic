//! A mixer deck: source loading, transport state and a decoder thread.
//!
//! The decoder thread reads the source, applies the tempo resampler and pushes
//! interleaved stereo `f32` into a lock-free ring. The real-time core consumes
//! that ring; everything time-critical about the deck lives in `DeckShared`
//! atomics so the UI can read it without blocking audio.

use std::sync::atomic::Ordering;
use std::sync::mpsc::{self, Sender};
use std::sync::{Arc, Mutex};
use std::thread::{self, JoinHandle};

use rtrb::{Consumer, Producer, RingBuffer};

use crate::analysis::analyse;
use crate::deck_state::{opt_f64, DeckShared};
use crate::decoder::run_decoder;
use crate::eq3::EqBandKind;
use crate::error::MixError;
use crate::snapshot::DeckSnapshot;
use crate::source::SourceSpec;
use crate::tempo::{MAX_TEMPO, MIN_TEMPO};
use crate::transport::Transport;
use crate::waveform::WaveformPoint;

/// Seconds of decoded audio kept ahead of the output.
pub const RING_SECONDS: f64 = 4.0;

/// Gain limits in dB.
pub const MIN_GAIN_DB: f32 = -60.0;
pub const MAX_GAIN_DB: f32 = 12.0;

/// Identifies a deck.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum DeckId {
    A,
    B,
}

/// What a load learned about the source.
#[derive(Debug, Clone, PartialEq)]
pub struct LoadInfo {
    pub duration_secs: Option<f64>,
    pub sample_rate: u32,
    pub bpm: Option<f64>,
    pub first_beat_secs: Option<f64>,
}

pub(crate) struct DeckHandle {
    shared: Arc<DeckShared>,
    transport: Mutex<Option<Sender<Transport>>>,
    worker: Mutex<Option<JoinHandle<Producer<f32>>>>,
    producer: Mutex<Option<Producer<f32>>>,
    consumer: Mutex<Option<Consumer<f32>>>,
    spec: Mutex<Option<SourceSpec>>,
}

/// Public control handle for one deck.
#[derive(Clone)]
pub struct Deck {
    inner: Arc<DeckHandle>,
}

impl Deck {
    /// Creates a deck whose ring is sized for `sample_rate`.
    pub fn new(id: DeckId, sample_rate: u32) -> Self {
        let capacity = (sample_rate as f64 * RING_SECONDS * 2.0) as usize;
        let (producer, consumer) = RingBuffer::<f32>::new(capacity.max(2));
        let shared = Arc::new(DeckShared::new(id, sample_rate));
        Self {
            inner: Arc::new(DeckHandle {
                shared,
                transport: Mutex::new(None),
                worker: Mutex::new(None),
                producer: Mutex::new(Some(producer)),
                consumer: Mutex::new(Some(consumer)),
                spec: Mutex::new(None),
            }),
        }
    }

    pub fn id(&self) -> DeckId {
        self.inner.shared.id
    }

    pub fn sample_rate(&self) -> u32 {
        self.inner.shared.sample_rate
    }

    pub(crate) fn shared(&self) -> &Arc<DeckShared> {
        &self.inner.shared
    }

    /// Hands the ring consumer to the real-time core. Called once at setup.
    pub(crate) fn take_consumer(&self) -> Option<Consumer<f32>> {
        self.inner.consumer.lock().ok()?.take()
    }

    /// Validates, analyses and starts decoding `input`.
    ///
    /// Blocks until the offline analysis pass finishes (up to
    /// [`crate::analysis::ANALYSIS_MAX_SECS`] of audio).
    pub fn load(&self, input: &str) -> Result<LoadInfo, MixError> {
        let spec = SourceSpec::parse(input)?;
        let analysis = analyse(&spec)?;
        self.stop_worker();
        self.inner.shared.begin_load(&analysis);
        *self
            .inner
            .spec
            .lock()
            .map_err(|_| MixError::Io("deck mutex poisoned".into()))? = Some(spec);
        if let Err(error) = self.spawn_worker(0.0) {
            self.inner.shared.loaded.store(false, Ordering::Release);
            return Err(error);
        }
        Ok(LoadInfo {
            duration_secs: self.duration_secs(),
            sample_rate: self.sample_rate(),
            bpm: self.bpm(),
            first_beat_secs: self.first_beat_secs(),
        })
    }

    pub fn is_loaded(&self) -> bool {
        self.inner.shared.loaded.load(Ordering::Acquire)
    }

    pub fn play(&self) {
        if self.is_loaded() {
            self.inner.shared.playing.store(true, Ordering::Release);
        }
    }

    pub fn pause(&self) {
        self.inner.shared.playing.store(false, Ordering::Release);
    }

    pub fn is_playing(&self) -> bool {
        self.inner.shared.playing.load(Ordering::Acquire)
    }

    /// Seeks to `secs` (clamped to the track duration).
    pub fn seek(&self, secs: f64) -> Result<(), MixError> {
        if !self.is_loaded() {
            return Err(MixError::NotLoaded);
        }
        let secs = secs.max(0.0).min(self.duration_secs().unwrap_or(f64::MAX));
        let frames = (secs * self.sample_rate() as f64) as u64;
        self.inner
            .shared
            .position_frames
            .store(frames, Ordering::Release);
        self.inner.shared.generation.fetch_add(1, Ordering::SeqCst);
        let worker_finished = self.recover_finished_worker()?;
        if !worker_finished {
            let sent = self
                .inner
                .transport
                .lock()
                .map_err(|_| MixError::Io("deck mutex poisoned".into()))?
                .as_ref()
                .is_some_and(|sender| sender.send(Transport::Seek(secs)).is_ok());
            if sent {
                return Ok(());
            }
        }
        self.spawn_worker(secs)
    }

    /// Joins a decoder that already reached EOF so its producer can be reused.
    /// Returns `true` when a completed worker was recovered.
    fn recover_finished_worker(&self) -> Result<bool, MixError> {
        let finished = {
            let worker = self
                .inner
                .worker
                .lock()
                .map_err(|_| MixError::Io("deck mutex poisoned".into()))?;
            match worker.as_ref() {
                Some(handle) => handle.is_finished(),
                None => true,
            }
        };
        if !finished {
            return Ok(false);
        }
        let handle = self
            .inner
            .worker
            .lock()
            .map_err(|_| MixError::Io("deck mutex poisoned".into()))?
            .take();
        if let Some(handle) = handle {
            if let Ok(producer) = handle.join() {
                *self
                    .inner
                    .producer
                    .lock()
                    .map_err(|_| MixError::Io("deck mutex poisoned".into()))? = Some(producer);
            }
        }
        Ok(true)
    }

    fn spawn_worker(&self, start_secs: f64) -> Result<(), MixError> {
        let spec = self
            .inner
            .spec
            .lock()
            .map_err(|_| MixError::Io("deck mutex poisoned".into()))?
            .clone()
            .ok_or(MixError::NotLoaded)?;
        let stream = spec.open(self.sample_rate(), start_secs)?;
        let producer = self
            .inner
            .producer
            .lock()
            .map_err(|_| MixError::Io("deck mutex poisoned".into()))?
            .take()
            .ok_or_else(|| MixError::Io("decoder producer is missing".into()))?;
        let (sender, receiver) = mpsc::channel();
        *self
            .inner
            .transport
            .lock()
            .map_err(|_| MixError::Io("deck mutex poisoned".into()))? = Some(sender);
        let shared = Arc::clone(&self.inner.shared);
        let handle = thread::Builder::new()
            .name(format!("aurora-deck-{:?}", self.id()).to_ascii_lowercase())
            .spawn(move || run_decoder(shared, spec, receiver, producer, stream))
            .map_err(|error| MixError::Io(error.to_string()))?;
        *self
            .inner
            .worker
            .lock()
            .map_err(|_| MixError::Io("deck mutex poisoned".into()))? = Some(handle);
        self.inner
            .shared
            .decoder_done
            .store(false, Ordering::Release);
        Ok(())
    }

    pub fn position_secs(&self) -> f64 {
        self.inner.shared.position_frames.load(Ordering::Relaxed) as f64 / self.sample_rate() as f64
    }

    pub fn duration_secs(&self) -> Option<f64> {
        opt_f64(self.inner.shared.duration_bits.load(Ordering::Relaxed))
    }

    /// Decoded audio waiting in the ring, in seconds.
    pub fn buffered_secs(&self) -> f32 {
        self.inner.shared.buffered_samples.load(Ordering::Relaxed) as f32
            / (self.sample_rate() as f32 * 2.0)
    }

    pub fn set_gain_db(&self, gain_db: f32) -> f32 {
        let gain_db = gain_db.clamp(MIN_GAIN_DB, MAX_GAIN_DB);
        self.inner
            .shared
            .gain_db_bits
            .store(gain_db.to_bits(), Ordering::Release);
        gain_db
    }

    pub fn gain_db(&self) -> f32 {
        f32::from_bits(self.inner.shared.gain_db_bits.load(Ordering::Relaxed))
    }

    /// Sets one EQ band gain in dB (clamped to ±12 dB).
    pub fn set_eq_gain(&self, band: EqBandKind, gain_db: f32) -> f32 {
        let gain_db = gain_db.clamp(-MAX_GAIN_DB, MAX_GAIN_DB);
        self.inner.shared.eq_gain_bits[band.index()].store(gain_db.to_bits(), Ordering::Release);
        gain_db
    }

    pub fn eq_gain(&self, band: EqBandKind) -> f32 {
        f32::from_bits(self.inner.shared.eq_gain_bits[band.index()].load(Ordering::Relaxed))
    }

    /// Kills (mutes) or restores one EQ band.
    pub fn set_eq_kill(&self, band: EqBandKind, kill: bool) {
        let mask = 1u8 << band.index();
        let current = self.inner.shared.eq_kill_bits.load(Ordering::Relaxed);
        let next = if kill {
            current | mask
        } else {
            current & !mask
        };
        self.inner
            .shared
            .eq_kill_bits
            .store(next, Ordering::Release);
    }

    pub fn eq_kill(&self, band: EqBandKind) -> bool {
        self.inner.shared.eq_kill_bits.load(Ordering::Relaxed) & (1u8 << band.index()) != 0
    }

    /// Sets the tempo factor; only ±8 % is accepted.
    pub fn set_tempo(&self, factor: f32) -> Result<(), MixError> {
        if !(MIN_TEMPO..=MAX_TEMPO).contains(&factor) {
            return Err(MixError::OutOfRange(format!(
                "tempo {factor:.3} is outside {}..{}",
                MIN_TEMPO, MAX_TEMPO
            )));
        }
        self.inner
            .shared
            .tempo_bits
            .store(factor.to_bits(), Ordering::Release);
        Ok(())
    }

    pub fn tempo(&self) -> f32 {
        f32::from_bits(self.inner.shared.tempo_bits.load(Ordering::Relaxed))
    }

    /// Stores the current position as the cue point.
    pub fn set_cue(&self) {
        let position = self.inner.shared.position_frames.load(Ordering::Relaxed);
        self.inner
            .shared
            .cue_frames
            .store(position, Ordering::Release);
    }

    pub fn cue_secs(&self) -> f64 {
        self.inner.shared.cue_frames.load(Ordering::Relaxed) as f64 / self.sample_rate() as f64
    }

    /// Seeks back to the stored cue point.
    pub fn jump_to_cue(&self) -> Result<(), MixError> {
        self.seek(self.cue_secs())
    }

    pub fn bpm(&self) -> Option<f64> {
        opt_f64(self.inner.shared.bpm_bits.load(Ordering::Relaxed))
    }

    pub fn first_beat_secs(&self) -> Option<f64> {
        opt_f64(self.inner.shared.first_beat_bits.load(Ordering::Relaxed))
    }

    /// Overrides the detected tempo (also used by tests and by the UI when the
    /// analysis pass is skipped).
    pub fn set_bpm(&self, bpm: f64, first_beat_secs: f64) {
        self.inner
            .shared
            .bpm_bits
            .store(bpm.to_bits(), Ordering::Release);
        self.inner
            .shared
            .first_beat_bits
            .store(first_beat_secs.to_bits(), Ordering::Release);
    }

    /// Tempo-syncs this deck to `master`, aligning the next beat phase.
    pub fn sync_to(&self, master: &Deck) -> Result<crate::sync::SyncReport, MixError> {
        crate::sync::sync_to(self, master)
    }

    pub fn waveform(&self) -> Arc<Vec<WaveformPoint>> {
        self.inner
            .shared
            .waveform
            .lock()
            .map(|waveform| Arc::clone(&waveform))
            .unwrap_or_default()
    }

    pub fn last_error(&self) -> Option<String> {
        self.inner
            .shared
            .error
            .try_lock()
            .ok()
            .and_then(|error| error.clone())
    }

    pub(crate) fn snapshot(&self) -> DeckSnapshot {
        self.inner.shared.snapshot()
    }

    fn stop_worker(&self) {
        self.inner.shared.stop.store(true, Ordering::SeqCst);
        if let Ok(mut transport) = self.inner.transport.lock() {
            if let Some(sender) = transport.take() {
                let _ = sender.send(Transport::Stop);
            }
        }
        let worker = self
            .inner
            .worker
            .lock()
            .ok()
            .and_then(|mut slot| slot.take());
        if let Some(worker) = worker {
            match worker.join() {
                Ok(producer) => {
                    if let Ok(mut slot) = self.inner.producer.lock() {
                        *slot = Some(producer);
                    }
                }
                Err(_) => {
                    if let Ok(mut error) = self.inner.shared.error.lock() {
                        *error = Some("decoder thread panicked".into());
                    }
                }
            }
        }
        self.inner.shared.stop.store(false, Ordering::SeqCst);
    }
}

impl Drop for DeckHandle {
    fn drop(&mut self) {
        // Sending Stop is enough here: the thread owns the producer and exits
        // after the stop flag is set. Joining is unnecessary and could block on
        // a stalled network read.
        self.shared.stop.store(true, Ordering::SeqCst);
        if let Ok(mut transport) = self.transport.lock() {
            if let Some(sender) = transport.take() {
                let _ = sender.send(Transport::Stop);
            }
        }
    }
}
