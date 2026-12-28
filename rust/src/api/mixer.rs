//! Bridge for the two-deck live mixer (`aurora_mixer`).
//!
//! The mixer engine is desktop-only: it drives CPAL, so Android gets stub
//! functions that return an error (or empty data) instead of compiling the
//! crate. The device-backed [`Mixer`] is owned by a mutex-guarded global; every
//! public function clones the `Arc` out of that mutex before doing any blocking
//! work, so a slow load never freezes the cheap calls the UI makes at ~30 Hz.
//!
//! Cheap controls and snapshots are `sync` (microseconds, no blocking). Loading,
//! seeking, syncing and recording touch disk, network or threads, so they stay
//! asynchronous and Dart waits for them with `await`.
//!
//! Sources are only local paths or loopback proxy URLs; the engine validates
//! them, so a YouTube URL can never reach the decoder directly.

use anyhow::{anyhow, Result};
use flutter_rust_bridge::frb;

#[cfg(not(target_os = "android"))]
use std::sync::{Arc, Mutex};

#[cfg(not(target_os = "android"))]
use aurora_mixer::{
    CrossfaderCurve as CoreCrossfadeCurve, DeckId as CoreDeckId, EqBandKind, LoadInfo, Mixer,
    RecordFormat,
};

#[cfg(not(target_os = "android"))]
static MIXER: Mutex<Option<Arc<Mixer>>> = Mutex::new(None);

/// Which deck a call targets.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum DeckId {
    A,
    B,
}

/// One of the three EQ bands.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum EqBand {
    Low,
    Mid,
    High,
}

/// Shape of the crossfader transition.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum CrossfadeCurve {
    /// Each deck fades linearly; the sum of gains is constant.
    Linear,
    /// Equal-power (cosine/sine) curve.
    ConstantPower,
    /// Hard switch at the centre, with no intermediate mix.
    Cut,
}

/// What a load learned about the source.
pub struct LoadedTrack {
    /// Total duration in seconds, when the container reports it.
    pub duration_secs: Option<f64>,
    /// Sample rate the deck was built for.
    pub sample_rate: u32,
    /// Detected tempo, if the analysis pass found one.
    pub bpm: Option<f64>,
    /// Time of the first detected beat, in seconds.
    pub first_beat_secs: Option<f64>,
}

/// One bucket of the waveform overview.
pub struct WaveformPoint {
    pub peak: f32,
    pub rms: f32,
}

/// State of one deck at a point in time.
pub struct DeckSnapshot {
    pub id: DeckId,
    pub loaded: bool,
    pub playing: bool,
    pub position_secs: f64,
    pub duration_secs: Option<f64>,
    pub bpm: Option<f64>,
    pub first_beat_secs: Option<f64>,
    pub tempo: f32,
    pub gain_db: f32,
    pub peak: f32,
    pub buffered_secs: f32,
    pub cue_secs: f64,
    pub error: Option<String>,
}

/// State of the whole mixer at a point in time.
pub struct MixerSnapshot {
    pub sample_rate: u32,
    pub deck_a: DeckSnapshot,
    pub deck_b: DeckSnapshot,
    pub crossfader: f32,
    pub curve: CrossfadeCurve,
    pub master_gain_db: f32,
    pub peak_left: f32,
    pub peak_right: f32,
    pub recording: bool,
    pub recording_secs: f64,
}

#[cfg(not(target_os = "android"))]
impl From<DeckId> for CoreDeckId {
    fn from(deck: DeckId) -> Self {
        match deck {
            DeckId::A => CoreDeckId::A,
            DeckId::B => CoreDeckId::B,
        }
    }
}

#[cfg(not(target_os = "android"))]
impl From<CoreDeckId> for DeckId {
    fn from(deck: CoreDeckId) -> Self {
        match deck {
            CoreDeckId::A => DeckId::A,
            CoreDeckId::B => DeckId::B,
        }
    }
}

#[cfg(not(target_os = "android"))]
impl From<EqBand> for EqBandKind {
    fn from(band: EqBand) -> Self {
        match band {
            EqBand::Low => EqBandKind::Low,
            EqBand::Mid => EqBandKind::Mid,
            EqBand::High => EqBandKind::High,
        }
    }
}

#[cfg(not(target_os = "android"))]
impl From<CrossfadeCurve> for CoreCrossfadeCurve {
    fn from(curve: CrossfadeCurve) -> Self {
        match curve {
            CrossfadeCurve::Linear => CoreCrossfadeCurve::Linear,
            CrossfadeCurve::ConstantPower => CoreCrossfadeCurve::ConstantPower,
            CrossfadeCurve::Cut => CoreCrossfadeCurve::Cut,
        }
    }
}

#[cfg(not(target_os = "android"))]
impl From<CoreCrossfadeCurve> for CrossfadeCurve {
    fn from(curve: CoreCrossfadeCurve) -> Self {
        match curve {
            CoreCrossfadeCurve::Linear => CrossfadeCurve::Linear,
            CoreCrossfadeCurve::ConstantPower => CrossfadeCurve::ConstantPower,
            CoreCrossfadeCurve::Cut => CrossfadeCurve::Cut,
        }
    }
}

#[cfg(not(target_os = "android"))]
impl From<LoadInfo> for LoadedTrack {
    fn from(info: LoadInfo) -> Self {
        Self {
            duration_secs: info.duration_secs,
            sample_rate: info.sample_rate,
            bpm: info.bpm,
            first_beat_secs: info.first_beat_secs,
        }
    }
}

#[cfg(not(target_os = "android"))]
fn mixer() -> Result<Arc<Mixer>> {
    let guard = MIXER
        .lock()
        .map_err(|_| anyhow!("the mixer state is poisoned"))?;
    guard
        .as_ref()
        .cloned()
        .ok_or_else(|| anyhow!("the mixer is not started"))
}

#[cfg(not(target_os = "android"))]
fn deck_snapshot(deck: aurora_mixer::DeckSnapshot) -> DeckSnapshot {
    DeckSnapshot {
        id: deck.id.into(),
        loaded: deck.loaded,
        playing: deck.playing,
        position_secs: deck.position_secs,
        duration_secs: deck.duration_secs,
        bpm: deck.bpm,
        first_beat_secs: deck.first_beat_secs,
        tempo: deck.tempo,
        gain_db: deck.gain_db,
        peak: deck.peak,
        buffered_secs: deck.buffered_secs,
        cue_secs: deck.cue_secs,
        error: deck.error,
    }
}

#[cfg(not(target_os = "android"))]
fn snapshot_out(snapshot: aurora_mixer::MixerSnapshot) -> MixerSnapshot {
    MixerSnapshot {
        sample_rate: snapshot.sample_rate,
        deck_a: deck_snapshot(snapshot.deck_a),
        deck_b: deck_snapshot(snapshot.deck_b),
        crossfader: snapshot.crossfader,
        curve: snapshot.curve.into(),
        master_gain_db: snapshot.master_gain_db,
        peak_left: snapshot.peak_left,
        peak_right: snapshot.peak_right,
        recording: snapshot.recording,
        recording_secs: snapshot.recording_secs,
    }
}

fn idle_deck(id: DeckId) -> DeckSnapshot {
    DeckSnapshot {
        id,
        loaded: false,
        playing: false,
        position_secs: 0.0,
        duration_secs: None,
        bpm: None,
        first_beat_secs: None,
        tempo: 1.0,
        gain_db: 0.0,
        peak: 0.0,
        buffered_secs: 0.0,
        cue_secs: 0.0,
        error: None,
    }
}

fn idle_snapshot() -> MixerSnapshot {
    MixerSnapshot {
        sample_rate: 0,
        deck_a: idle_deck(DeckId::A),
        deck_b: idle_deck(DeckId::B),
        crossfader: 0.0,
        curve: CrossfadeCurve::Linear,
        master_gain_db: 0.0,
        peak_left: 0.0,
        peak_right: 0.0,
        recording: false,
        recording_secs: 0.0,
    }
}

#[cfg(target_os = "android")]
fn unavailable<T>() -> Result<T> {
    Err(anyhow!("The mixer is not available on Android."))
}

/// Opens the default output device. Calling it twice is a no-op.
pub fn mixer_start() -> Result<()> {
    #[cfg(not(target_os = "android"))]
    {
        let mut guard = MIXER
            .lock()
            .map_err(|_| anyhow!("the mixer state is poisoned"))?;
        if guard.is_none() {
            *guard = Some(Arc::new(Mixer::new()?));
        }
        Ok(())
    }
    #[cfg(target_os = "android")]
    {
        unavailable()
    }
}

/// Stops any recording and closes the output device. Safe to call twice.
pub fn mixer_stop() -> Result<()> {
    #[cfg(not(target_os = "android"))]
    {
        let mixer = MIXER
            .lock()
            .map_err(|_| anyhow!("the mixer state is poisoned"))?
            .take();
        let Some(mixer) = mixer else {
            return Ok(());
        };
        let recording = mixer.stop_recording();
        drop(mixer);
        recording?;
        Ok(())
    }
    #[cfg(target_os = "android")]
    {
        unavailable()
    }
}

/// Loads a local path or loopback proxy URL into `deck`.
pub fn mixer_load(deck: DeckId, source: String) -> Result<LoadedTrack> {
    #[cfg(not(target_os = "android"))]
    {
        let mixer = mixer()?;
        let info = mixer.load(CoreDeckId::from(deck), &source)?;
        Ok(LoadedTrack::from(info))
    }
    #[cfg(target_os = "android")]
    {
        let _ = (deck, source);
        unavailable()
    }
}

#[frb(sync)]
pub fn mixer_play(deck: DeckId) -> Result<()> {
    #[cfg(not(target_os = "android"))]
    {
        mixer()?.play(CoreDeckId::from(deck));
        Ok(())
    }
    #[cfg(target_os = "android")]
    {
        let _ = deck;
        unavailable()
    }
}

#[frb(sync)]
pub fn mixer_pause(deck: DeckId) -> Result<()> {
    #[cfg(not(target_os = "android"))]
    {
        mixer()?.pause(CoreDeckId::from(deck));
        Ok(())
    }
    #[cfg(target_os = "android")]
    {
        let _ = deck;
        unavailable()
    }
}

/// Seeks `deck` to `position_ms`, clamped to the track duration.
pub fn mixer_seek(deck: DeckId, position_ms: i64) -> Result<()> {
    #[cfg(not(target_os = "android"))]
    {
        let position_secs = position_ms.max(0) as f64 / 1000.0;
        mixer()?.deck(CoreDeckId::from(deck)).seek(position_secs)?;
        Ok(())
    }
    #[cfg(target_os = "android")]
    {
        let _ = (deck, position_ms);
        unavailable()
    }
}

/// Stores the current position of `deck` as its cue point.
#[frb(sync)]
pub fn mixer_set_cue(deck: DeckId) -> Result<()> {
    #[cfg(not(target_os = "android"))]
    {
        mixer()?.deck(CoreDeckId::from(deck)).set_cue();
        Ok(())
    }
    #[cfg(target_os = "android")]
    {
        let _ = deck;
        unavailable()
    }
}

/// Seeks `deck` back to its stored cue point.
pub fn mixer_jump_cue(deck: DeckId) -> Result<()> {
    #[cfg(not(target_os = "android"))]
    {
        mixer()?.deck(CoreDeckId::from(deck)).jump_to_cue()?;
        Ok(())
    }
    #[cfg(target_os = "android")]
    {
        let _ = deck;
        unavailable()
    }
}

#[frb(sync)]
pub fn mixer_set_gain_db(deck: DeckId, db: f64) -> Result<()> {
    #[cfg(not(target_os = "android"))]
    {
        mixer()?.deck(CoreDeckId::from(deck)).set_gain_db(db as f32);
        Ok(())
    }
    #[cfg(target_os = "android")]
    {
        let _ = (deck, db);
        unavailable()
    }
}

#[frb(sync)]
pub fn mixer_set_eq(deck: DeckId, band: EqBand, gain_db: f64) -> Result<()> {
    #[cfg(not(target_os = "android"))]
    {
        mixer()?
            .deck(CoreDeckId::from(deck))
            .set_eq_gain(band.into(), gain_db as f32);
        Ok(())
    }
    #[cfg(target_os = "android")]
    {
        let _ = (deck, band, gain_db);
        unavailable()
    }
}

#[frb(sync)]
pub fn mixer_set_kill(deck: DeckId, band: EqBand, on: bool) -> Result<()> {
    #[cfg(not(target_os = "android"))]
    {
        mixer()?
            .deck(CoreDeckId::from(deck))
            .set_eq_kill(band.into(), on);
        Ok(())
    }
    #[cfg(target_os = "android")]
    {
        let _ = (deck, band, on);
        unavailable()
    }
}

#[frb(sync)]
pub fn mixer_set_tempo(deck: DeckId, ratio: f64) -> Result<()> {
    #[cfg(not(target_os = "android"))]
    {
        mixer()?
            .deck(CoreDeckId::from(deck))
            .set_tempo(ratio as f32)?;
        Ok(())
    }
    #[cfg(target_os = "android")]
    {
        let _ = (deck, ratio);
        unavailable()
    }
}

/// Syncs `deck` to the other deck, matching tempo and beat phase.
pub fn mixer_sync(deck: DeckId) -> Result<()> {
    #[cfg(not(target_os = "android"))]
    {
        mixer()?.sync(CoreDeckId::from(deck))?;
        Ok(())
    }
    #[cfg(target_os = "android")]
    {
        let _ = deck;
        unavailable()
    }
}

/// Sets both the crossfader position (`-1.0` A, `+1.0` B) and its curve.
#[frb(sync)]
pub fn mixer_set_crossfader(value: f64, curve: CrossfadeCurve) -> Result<()> {
    #[cfg(not(target_os = "android"))]
    {
        let mixer = mixer()?;
        mixer.set_crossfader_curve(curve.into());
        mixer.set_crossfader(value as f32);
        Ok(())
    }
    #[cfg(target_os = "android")]
    {
        let _ = (value, curve);
        unavailable()
    }
}

#[frb(sync)]
pub fn mixer_set_master_gain(db: f64) -> Result<()> {
    #[cfg(not(target_os = "android"))]
    {
        mixer()?.set_master_gain_db(db as f32);
        Ok(())
    }
    #[cfg(target_os = "android")]
    {
        let _ = db;
        unavailable()
    }
}

/// Starts recording the master output to `path` as a stereo float WAV.
pub fn mixer_start_recording(path: String) -> Result<()> {
    #[cfg(not(target_os = "android"))]
    {
        mixer()?.start_recording(path, RecordFormat::Wav)?;
        Ok(())
    }
    #[cfg(target_os = "android")]
    {
        let _ = path;
        unavailable()
    }
}

/// Stops the recording and finalises the file. No-op when not recording.
pub fn mixer_stop_recording() -> Result<()> {
    #[cfg(not(target_os = "android"))]
    {
        mixer()?.stop_recording()?;
        Ok(())
    }
    #[cfg(target_os = "android")]
    {
        unavailable()
    }
}

/// Waveform overview of the loaded track, or an empty list when idle.
#[frb(sync)]
pub fn mixer_waveform(deck: DeckId) -> Vec<WaveformPoint> {
    #[cfg(not(target_os = "android"))]
    {
        let mixer = match mixer() {
            Ok(mixer) => mixer,
            Err(_) => return Vec::new(),
        };
        mixer
            .deck(CoreDeckId::from(deck))
            .waveform()
            .iter()
            .map(|point| WaveformPoint {
                peak: point.peak,
                rms: point.rms,
            })
            .collect()
    }
    #[cfg(target_os = "android")]
    {
        let _ = deck;
        Vec::new()
    }
}

/// Cheap snapshot of both decks and the master, built from atomics.
#[frb(sync)]
pub fn mixer_snapshot() -> MixerSnapshot {
    #[cfg(not(target_os = "android"))]
    {
        let mixer = match mixer() {
            Ok(mixer) => mixer,
            Err(_) => return idle_snapshot(),
        };
        snapshot_out(mixer.snapshot())
    }
    #[cfg(target_os = "android")]
    {
        idle_snapshot()
    }
}
