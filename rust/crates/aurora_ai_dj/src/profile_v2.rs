//! Taste profile v2: separate positive and negative centroids built from
//! explicit signals, with exponential recency decay and skip-aware weights.

use std::collections::HashSet;

use crate::embed::normalize;
use crate::embed_v2::{embed_v2, TokenStats, TrackInputV2, VECTOR_DIMS_V2};
use crate::text::primary_artist;

pub const FAVORITE_WEIGHT: f64 = 3.0;
pub const PLAYLIST_WEIGHT: f64 = 1.5;
pub const COMPLETED_PLAY_WEIGHT: f64 = 1.0;
pub const HISTORY_BASE_WEIGHT: f64 = 0.8;
pub const HISTORY_DECAY_POSITIONS: f64 = 4.0;
pub const DISLIKE_WEIGHT: f64 = 3.0;
pub const SKIP_EARLY_WEIGHT: f64 = 1.5;
pub const SKIP_MID_WEIGHT: f64 = 0.75;
pub const NEGATIVE_CENTROID_FACTOR: f64 = 0.5;

/// A skip counts as "early" below this heard time and/or heard fraction.
pub const EARLY_SKIP_SECONDS: f64 = 30.0;
pub const EARLY_SKIP_FRACTION: f64 = 0.30;
pub const PLAY_HALF_LIFE_DAYS: f64 = 14.0;

const MILLIS_PER_DAY: f64 = 86_400_000.0;

/// One observed play. A skipped play never adds positive weight.
#[derive(Debug, Clone, PartialEq)]
pub struct PlayEventV2 {
    pub track: TrackInputV2,
    pub at_ms: i64,
    pub skip: bool,
    pub heard_seconds: f64,
    pub fraction_heard: f64,
}

/// Everything needed to build a taste profile. Callers must keep skipped
/// plays out of `history` and out of `favorites`/`playlist_tracks`.
#[derive(Debug, Clone, PartialEq, Default)]
pub struct TasteSignalsV2 {
    pub favorites: Vec<TrackInputV2>,
    pub playlist_tracks: Vec<TrackInputV2>,
    /// Recent completed tracks, most recent first; no timestamps needed.
    pub history: Vec<TrackInputV2>,
    pub plays: Vec<PlayEventV2>,
    pub disliked: Vec<TrackInputV2>,
    /// Artists that must never be recommended.
    pub vetoed_artists: Vec<String>,
    pub now_ms: i64,
}

#[derive(Debug, Clone, PartialEq)]
pub struct TasteProfileV2 {
    /// Normalized positive centroid.
    pub positive: Vec<f32>,
    /// Normalized negative centroid.
    pub negative: Vec<f32>,
    /// Normalized `positive - 0.5 * negative`, the vector used for ranking.
    pub vector: Vec<f32>,
    /// Normalized (primary) vetoed artist names.
    pub vetoed_artists: Vec<String>,
    pub positive_mass: f64,
    pub negative_mass: f64,
}

impl Default for TasteProfileV2 {
    fn default() -> Self {
        Self {
            positive: vec![0.0; VECTOR_DIMS_V2],
            negative: vec![0.0; VECTOR_DIMS_V2],
            vector: vec![0.0; VECTOR_DIMS_V2],
            vetoed_artists: Vec::new(),
            positive_mass: 0.0,
            negative_mass: 0.0,
        }
    }
}

/// Negative weight of a skipped play. Early skips are a strong rejection;
/// mid-track skips fade as more of the track was heard.
pub fn skip_negative_weight(heard_seconds: f64, fraction_heard: f64) -> f64 {
    let seconds = if heard_seconds.is_finite() {
        heard_seconds.max(0.0)
    } else {
        0.0
    };
    let fraction = if fraction_heard.is_finite() {
        fraction_heard.clamp(0.0, 1.0)
    } else {
        0.0
    };
    if seconds < EARLY_SKIP_SECONDS || fraction < EARLY_SKIP_FRACTION {
        -SKIP_EARLY_WEIGHT
    } else {
        -SKIP_MID_WEIGHT * (1.0 - fraction)
    }
}

/// Recency decay of a completed play: half-life of 14 days.
pub fn play_decay(at_ms: i64, now_ms: i64) -> f64 {
    let age_ms = (now_ms - at_ms).max(0) as f64;
    0.5f64.powf(age_ms / (PLAY_HALF_LIFE_DAYS * MILLIS_PER_DAY))
}

struct Accumulator {
    positive: Vec<f64>,
    negative: Vec<f64>,
    positive_mass: f64,
    negative_mass: f64,
}

impl Accumulator {
    fn new() -> Self {
        Self {
            positive: vec![0.0; VECTOR_DIMS_V2],
            negative: vec![0.0; VECTOR_DIMS_V2],
            positive_mass: 0.0,
            negative_mass: 0.0,
        }
    }

    fn add_positive(&mut self, vector: &[f32], weight: f64) {
        if weight <= 0.0 {
            return;
        }
        for (slot, value) in self.positive.iter_mut().zip(vector) {
            *slot += weight * *value as f64;
        }
        self.positive_mass += weight;
    }

    fn add_negative(&mut self, vector: &[f32], weight: f64) {
        if weight >= 0.0 {
            return;
        }
        for (slot, value) in self.negative.iter_mut().zip(vector) {
            *slot += weight.abs() * *value as f64;
        }
        self.negative_mass += weight.abs();
    }
}

fn normalized_f32(accumulated: &[f64]) -> Vec<f32> {
    let mut vector: Vec<f32> = accumulated.iter().map(|value| *value as f32).collect();
    normalize(&mut vector);
    vector
}

fn vetoed_set(artists: &[String]) -> Vec<String> {
    let mut seen = HashSet::new();
    let mut out = Vec::new();
    for artist in artists {
        let name = primary_artist(artist);
        if !name.is_empty() && seen.insert(name.clone()) {
            out.push(name);
        }
    }
    out
}

/// Builds the v2 profile. Skipped plays feed only the negative centroid.
pub fn build_taste_profile_v2(signals: &TasteSignalsV2, stats: &TokenStats) -> TasteProfileV2 {
    let mut acc = Accumulator::new();

    for input in &signals.favorites {
        acc.add_positive(&embed_v2(input, stats), FAVORITE_WEIGHT);
    }
    for input in &signals.playlist_tracks {
        acc.add_positive(&embed_v2(input, stats), PLAYLIST_WEIGHT);
    }
    for (index, input) in signals.history.iter().enumerate() {
        let weight = HISTORY_BASE_WEIGHT / (1.0 + index as f64 / HISTORY_DECAY_POSITIONS);
        acc.add_positive(&embed_v2(input, stats), weight);
    }
    for play in &signals.plays {
        let vector = embed_v2(&play.track, stats);
        if play.skip {
            acc.add_negative(
                &vector,
                skip_negative_weight(play.heard_seconds, play.fraction_heard),
            );
        } else {
            acc.add_positive(
                &vector,
                COMPLETED_PLAY_WEIGHT * play_decay(play.at_ms, signals.now_ms),
            );
        }
    }
    for input in &signals.disliked {
        acc.add_negative(&embed_v2(input, stats), -DISLIKE_WEIGHT);
    }

    let positive = normalized_f32(&acc.positive);
    let negative = normalized_f32(&acc.negative);
    let mut combined = vec![0.0f32; VECTOR_DIMS_V2];
    for slot in 0..VECTOR_DIMS_V2 {
        combined[slot] =
            (positive[slot] as f64 - NEGATIVE_CENTROID_FACTOR * negative[slot] as f64) as f32;
    }
    normalize(&mut combined);

    TasteProfileV2 {
        positive,
        negative,
        vector: combined,
        vetoed_artists: vetoed_set(&signals.vetoed_artists),
        positive_mass: acc.positive_mass,
        negative_mass: acc.negative_mass,
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::embed::cosine;
    use crate::embed::DjTrack;
    use crate::embed_v2::embed_v2;

    fn track(artist: &str, title: &str, genre: &str) -> TrackInputV2 {
        TrackInputV2 {
            track: DjTrack {
                artist: artist.into(),
                title: title.into(),
                album: None,
                genres: vec![genre.into()],
            },
            tags: Vec::new(),
            decade: None,
        }
    }

    fn signals() -> TasteSignalsV2 {
        TasteSignalsV2 {
            now_ms: 100 * 86_400_000,
            ..TasteSignalsV2::default()
        }
    }

    #[test]
    fn early_skips_are_stronger_than_mid_track_skips() {
        assert_eq!(skip_negative_weight(5.0, 0.1), -1.5);
        assert_eq!(skip_negative_weight(40.0, 0.2), -1.5);
        assert!((skip_negative_weight(120.0, 0.5) + 0.375).abs() < 1e-12);
        assert!(skip_negative_weight(120.0, 0.9) > -0.2);
    }

    #[test]
    fn skipped_plays_add_no_positive_weight() {
        let mut input = signals();
        input.plays.push(PlayEventV2 {
            track: track("Bad", "Skip Me", "pop"),
            at_ms: input.now_ms,
            skip: true,
            heard_seconds: 2.0,
            fraction_heard: 0.05,
        });
        let stats = TokenStats::default();
        let profile = build_taste_profile_v2(&input, &stats);
        assert_eq!(profile.positive_mass, 0.0);
        assert!(profile.negative_mass > 0.0);
    }

    #[test]
    fn dislikes_push_the_profile_away_from_the_track() {
        let mut input = signals();
        let disliked = track("Hated", "Noise", "polka");
        input.disliked.push(disliked.clone());
        let stats = TokenStats::default();
        let profile = build_taste_profile_v2(&input, &stats);
        let similarity = cosine(&profile.vector, &embed_v2(&disliked, &stats));
        assert!(similarity < -0.9, "similarity = {similarity}");
    }

    #[test]
    fn completed_plays_decay_with_age() {
        let mut input = signals();
        let fresh = track("Fresh", "Today", "synthwave");
        let old = track("Old", "Yesterday", "synthwave");
        input.plays.push(PlayEventV2 {
            track: fresh.clone(),
            at_ms: input.now_ms,
            skip: false,
            heard_seconds: 200.0,
            fraction_heard: 1.0,
        });
        input.plays.push(PlayEventV2 {
            track: old,
            at_ms: input.now_ms - 60 * 86_400_000,
            skip: false,
            heard_seconds: 200.0,
            fraction_heard: 1.0,
        });
        let stats = TokenStats::default();
        let profile = build_taste_profile_v2(&input, &stats);
        let similarity = cosine(&profile.vector, &embed_v2(&fresh, &stats));
        assert!(similarity > 0.5, "fresh = {similarity}");
    }

    #[test]
    fn vetoed_artists_are_normalized_and_deduplicated() {
        let mut input = signals();
        input.vetoed_artists = vec!["  Iron Vale feat. X ".into(), "iron vale".into()];
        let profile = build_taste_profile_v2(&input, &TokenStats::default());
        assert_eq!(profile.vetoed_artists, vec!["iron vale".to_string()]);
    }
}
