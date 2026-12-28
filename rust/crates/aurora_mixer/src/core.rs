//! Real-time mixing core: sums both decks, applies crossfader, master gain and
//! the soft limiter, records the master output and publishes a snapshot.
//!
//! `render` never allocates and never blocks: it only touches pre-allocated
//! buffers, atomics and lock-free ring buffers.

use std::sync::atomic::Ordering;
use std::sync::Arc;

use aurora_audio::soft_limit;
use rtrb::Consumer;

use crate::control::{db_to_linear, MixControl};
use crate::deck::{Deck, DeckId, RING_SECONDS};
use crate::deck_state::DeckShared;
use crate::eq3::Eq3;
use crate::error::MixError;
use crate::recorder::RecorderShared;
use crate::snapshot::MixerSnapshot;

/// Frames processed per internal block; larger device buffers are chunked.
pub const SCRATCH_FRAMES: usize = 2048;
/// Samples moved when draining a ring after a load or seek.
const DRAIN_SAMPLES: usize = 4096;

/// Owns the two real-time deck readers and the master processing chain.
pub struct MixerCore {
    sample_rate: u32,
    control: Arc<MixControl>,
    decks: [DeckRender; 2],
    recorder: Option<Arc<RecorderShared>>,
}

struct DeckRender {
    deck: Deck,
    shared: Arc<DeckShared>,
    consumer: Consumer<f32>,
    eq: Eq3,
    eq_cache: Option<([f64; 3], [bool; 3])>,
    gain: f32,
    last_generation: u64,
    scratch: Vec<f32>,
}

impl MixerCore {
    /// Takes the ring consumers from both decks. Build it once, before any
    /// device starts rendering.
    pub fn new(
        sample_rate: u32,
        deck_a: &Deck,
        deck_b: &Deck,
        control: Arc<MixControl>,
    ) -> Result<Self, MixError> {
        let decks = [deck_a, deck_b].map(|deck| DeckRender {
            deck: deck.clone(),
            shared: Arc::clone(deck.shared()),
            consumer: deck
                .take_consumer()
                .expect("a deck consumer can only be taken once"),
            eq: Eq3::new(sample_rate as f64),
            eq_cache: None,
            gain: 0.0,
            last_generation: u64::MAX,
            scratch: vec![0.0; SCRATCH_FRAMES * 2],
        });
        Ok(Self {
            sample_rate,
            control,
            decks,
            recorder: None,
        })
    }

    pub fn sample_rate(&self) -> u32 {
        self.sample_rate
    }

    pub fn control(&self) -> &Arc<MixControl> {
        &self.control
    }

    /// Renders `out` (interleaved stereo `f32`) into the caller's buffer.
    ///
    /// Allocation-free by construction: both deck scratch buffers, the EQ
    /// states and the recorder hand-off all exist before the first call. The
    /// function only reads atomics, copies out of lock-free `rtrb` rings with
    /// `read_chunk`, processes fixed-size blocks bounded by [`SCRATCH_FRAMES`],
    /// and never takes a blocking lock (`try_lock` is used for the recorder).
    /// The `alloc_free` integration test asserts a zero allocation delta.
    pub fn render(&mut self, out: &mut [f32]) {
        let frames = out.len() / 2;
        if frames == 0 {
            return;
        }
        let (gain_a, gain_b) = self.control.deck_gains();
        let mut done = 0;
        while done < frames {
            let block = (frames - done).min(SCRATCH_FRAMES);
            let start = done * 2;
            let end = (done + block) * 2;
            self.render_block(&mut out[start..end], gain_a, gain_b);
            done += block;
        }
    }

    fn render_block(&mut self, out: &mut [f32], gain_a: f32, gain_b: f32) {
        let frames = out.len() / 2;
        out.fill(0.0);
        let gains = [gain_a, gain_b];
        for (index, gain) in gains.iter().enumerate() {
            let (played, _) = self.decks[index].fill(frames, *gain);
            if played > 0 {
                let scratch = &self.decks[index].scratch[..played * 2];
                for (target, value) in out.iter_mut().zip(scratch) {
                    *target += *value;
                }
            }
        }
        let master = self.control.master_linear();
        let mut peak_left = 0.0f32;
        let mut peak_right = 0.0f32;
        for frame in out.as_chunks_mut::<2>().0 {
            let left = soft_limit((frame[0] * master) as f64) as f32;
            let right = soft_limit((frame[1] * master) as f64) as f32;
            frame[0] = left;
            frame[1] = right;
            peak_left = peak_left.max(left.abs());
            peak_right = peak_right.max(right.abs());
        }
        self.control.store_peaks(peak_left, peak_right);
        self.pump_recorder(out);
    }

    fn pump_recorder(&mut self, out: &mut [f32]) {
        if self.recorder.is_none() {
            if let Ok(mut slot) = self.control.recorder_slot().try_lock() {
                self.recorder = slot.take();
            }
        }
        if let Some(recorder) = &self.recorder {
            recorder.push(out);
            if recorder.is_finished() {
                self.recorder = None;
            }
        }
    }

    /// Snapshot for the UI, built from atomics and non-blocking reads.
    pub fn snapshot(&self) -> MixerSnapshot {
        let (peak_left, peak_right) = self.control.peaks();
        MixerSnapshot {
            sample_rate: self.sample_rate,
            deck_a: self.decks[0].deck.snapshot(),
            deck_b: self.decks[1].deck.snapshot(),
            crossfader: self.control.crossfader(),
            curve: self.control.curve(),
            master_gain_db: self.control.master_gain_db(),
            peak_left,
            peak_right,
            recording: self.control.is_recording(),
            recording_secs: self.control.recording_secs(self.sample_rate),
        }
    }

    /// Syncs deck `id` to the other deck.
    pub fn sync(&self, id: DeckId) -> Result<crate::sync::SyncReport, MixError> {
        match id {
            DeckId::A => crate::sync::sync_to(&self.decks[0].deck, &self.decks[1].deck),
            DeckId::B => crate::sync::sync_to(&self.decks[1].deck, &self.decks[0].deck),
        }
    }
}

impl DeckRender {
    fn fill(&mut self, frames: usize, crossfader_gain: f32) -> (usize, f32) {
        let samples = frames * 2;
        if samples > self.scratch.len() {
            return (0, 0.0);
        }
        let out = &mut self.scratch[..samples];
        out.fill(0.0);
        let shared = Arc::clone(&self.shared);
        let shared = &*shared;
        if !shared.loaded() {
            return (0, 0.0);
        }
        let generation = shared.generation();
        if generation != self.last_generation {
            self.drain();
            self.last_generation = generation;
            shared.acknowledge_generation(generation);
            self.gain = target_gain(shared, crossfader_gain);
            return (0, 0.0);
        }
        if !shared.playing() {
            self.gain = target_gain(shared, crossfader_gain);
            shared
                .buffered_samples
                .store(self.consumer.slots(), Ordering::Relaxed);
            return (0, 0.0);
        }
        let available = self.consumer.slots().min(samples) & !1;
        let mut played_samples = 0;
        if available > 0 {
            if let Ok(chunk) = self.consumer.read_chunk(available) {
                let (first, second) = chunk.as_slices();
                let first_len = first.len();
                out[..first_len].copy_from_slice(first);
                out[first_len..first_len + second.len()].copy_from_slice(second);
                played_samples = first_len + second.len();
                chunk.commit_all();
            }
        }
        let played_frames = played_samples / 2;
        if played_frames > 0 {
            Self::apply_eq(
                &mut self.eq,
                &mut self.eq_cache,
                &self.shared,
                &mut out[..played_samples],
            );
            let target = target_gain(shared, crossfader_gain);
            let step = (target - self.gain) / played_frames as f32;
            for frame in out[..played_samples].as_chunks_mut::<2>().0 {
                self.gain += step;
                frame[0] *= self.gain;
                frame[1] *= self.gain;
            }
            self.gain = target;
            let advanced = played_frames as f64 * shared.tempo() as f64;
            shared
                .position_frames
                .fetch_add(advanced as u64, Ordering::Relaxed);
        }
        let mut peak = 0.0f32;
        for frame in out[..played_samples].as_chunks::<2>().0 {
            peak = peak.max(frame[0].abs()).max(frame[1].abs());
        }
        shared.peak_bits.store(peak.to_bits(), Ordering::Relaxed);
        shared
            .buffered_samples
            .store(self.consumer.slots(), Ordering::Relaxed);
        (played_frames, peak)
    }

    fn apply_eq(
        eq: &mut Eq3,
        cache: &mut Option<([f64; 3], [bool; 3])>,
        shared: &DeckShared,
        samples: &mut [f32],
    ) {
        let config = shared.eq_config();
        if *cache != Some(config) {
            eq.configure(config.0, config.1);
            *cache = Some(config);
        }
        eq.process(samples);
    }

    /// Discards audio left from before a load or seek. The decoder refills the
    /// ring immediately, so dropping a few fresh samples here is harmless.
    fn drain(&mut self) {
        let capacity = (self.shared.sample_rate as f64 * RING_SECONDS * 2.0) as usize;
        let passes = capacity / DRAIN_SAMPLES + 2;
        for _ in 0..passes {
            let available = self.consumer.slots().min(DRAIN_SAMPLES);
            if available == 0 {
                break;
            }
            match self.consumer.read_chunk(available) {
                Ok(chunk) => chunk.commit_all(),
                Err(_) => break,
            }
        }
    }
}

fn target_gain(shared: &DeckShared, crossfader_gain: f32) -> f32 {
    db_to_linear(shared.gain_db()) * crossfader_gain
}
