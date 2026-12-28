//! Small, plain-data snapshots for the UI (read at ~30 Hz).

use crate::crossfader::CrossfaderCurve;
use crate::deck::DeckId;

/// State of one deck at a point in time.
#[derive(Debug, Clone, PartialEq)]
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
#[derive(Debug, Clone, PartialEq)]
pub struct MixerSnapshot {
    pub sample_rate: u32,
    pub deck_a: DeckSnapshot,
    pub deck_b: DeckSnapshot,
    pub crossfader: f32,
    pub curve: CrossfaderCurve,
    pub master_gain_db: f32,
    pub peak_left: f32,
    pub peak_right: f32,
    pub recording: bool,
    pub recording_secs: f64,
}
