//! Tempo sync between two decks.
//!
//! `sync_to(decks)` matches the follower's BPM to the master's by resampling
//! (pitch follows tempo in v1) and shifts its position so the next beat aligns.

use crate::deck::Deck;
use crate::error::MixError;
use crate::tempo::{MAX_TEMPO, MIN_TEMPO};

/// What a successful sync changed.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct SyncReport {
    /// Tempo factor applied to the follower (`master_bpm / follower_bpm`).
    pub tempo_factor: f32,
    /// Master tempo both decks now play at.
    pub bpm: f64,
    /// Follower position after the phase alignment, in seconds.
    pub position_secs: f64,
}

/// Syncs `follower` to `master`.
pub(crate) fn sync_to(follower: &Deck, master: &Deck) -> Result<SyncReport, MixError> {
    if !follower.is_loaded() || !master.is_loaded() {
        return Err(MixError::NotLoaded);
    }
    let follower_bpm = follower.bpm().ok_or(MixError::NotLoaded)?;
    let master_bpm = master.bpm().ok_or(MixError::NotLoaded)?;
    if follower_bpm <= 0.0 || master_bpm <= 0.0 {
        return Err(MixError::OutOfRange("BPM must be positive".into()));
    }
    let factor = master_bpm / follower_bpm;
    if !(MIN_TEMPO as f64..=MAX_TEMPO as f64).contains(&factor) {
        return Err(MixError::OutOfRange(format!(
            "tempo factor {factor:.3} is outside {}..{}",
            MIN_TEMPO, MAX_TEMPO
        )));
    }
    follower.set_tempo(factor as f32)?;

    if let (Some(follower_beat), Some(master_beat)) =
        (follower.first_beat_secs(), master.first_beat_secs())
    {
        let beat_period = 60.0 / master_bpm;
        let follower_phase = (follower.position_secs() - follower_beat).rem_euclid(beat_period);
        let master_phase = (master.position_secs() - master_beat).rem_euclid(beat_period);
        let mut delta = master_phase - follower_phase;
        if delta > beat_period * 0.5 {
            delta -= beat_period;
        } else if delta < -beat_period * 0.5 {
            delta += beat_period;
        }
        let target = (follower.position_secs() + delta).max(0.0);
        follower.seek(target)?;
    }

    Ok(SyncReport {
        tempo_factor: factor as f32,
        bpm: master_bpm,
        position_secs: follower.position_secs(),
    })
}
