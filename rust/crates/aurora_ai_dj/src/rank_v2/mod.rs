//! Ranker v2: taste-dominant scoring, hard filters, MMR with caps and bounded
//! exploration.
//!
//! Unlike v1 there is no coherence "filler": candidates below the caller's
//! coherence threshold are dropped and the caller is told to fetch more.

mod rng;
mod score;
mod select;

use crate::embed_v2::{TokenStats, TrackInputV2};
use crate::profile_v2::TasteProfileV2;

pub use rng::SplitMix64;
pub use select::rank_candidates_v2;

pub const TASTE_WEIGHT_V2: f64 = 1.0;
pub const COHERENCE_WEIGHT_V2: f64 = 0.15;
pub const CONTINUITY_WEIGHT_V2: f64 = 0.15;
pub const PRIOR_WEIGHT_V2: f64 = 0.10;
pub const NEGATIVE_WEIGHT_V2: f64 = 0.30;
pub const RECENT_ARTIST_PENALTY_V2: f64 = 0.25;
/// Mode bias is bounded so it can never outweigh taste.
pub const MODE_BIAS_LIMIT: f64 = 0.08;

pub const LAMBDA_MIN: f64 = 0.5;
pub const LAMBDA_MAX: f64 = 0.85;
pub const EXPLORATION_MIN: f64 = 0.05;
pub const EXPLORATION_MAX: f64 = 0.10;

pub const DEFAULT_PER_ARTIST_CAP: usize = 2;
pub const DEFAULT_PER_GENRE_CAP: usize = 3;
pub const DEFAULT_PER_DECADE_CAP: usize = 4;
pub const DEFAULT_CAP_WINDOW: usize = 20;

#[derive(Debug, Clone, PartialEq)]
pub struct RankCandidateV2 {
    pub track: TrackInputV2,
    pub keys: Vec<String>,
    pub prior: f64,
    /// Relation strength with the seed, in [0, 1]; 0 means "no known relation".
    pub coherence: f64,
    /// Caller mode bias (Discover, ...), clamped to ±`MODE_BIAS_LIMIT`.
    pub mode_bias: f64,
}

#[derive(Debug, Clone, PartialEq)]
pub struct RankRequestV2 {
    pub candidates: Vec<RankCandidateV2>,
    pub profile: TasteProfileV2,
    pub token_stats: TokenStats,
    pub limit: usize,
    pub current: Option<TrackInputV2>,
    /// Anti-repeat memory: tracks that must not be picked again.
    pub recent_keys: Vec<String>,
    pub blocked_keys: Vec<String>,
    pub disliked_keys: Vec<String>,
    /// Artists recently played; they receive a soft penalty.
    pub recent_artists: Vec<String>,
    /// Minimum coherence; 0 keeps every candidate.
    pub coherence_threshold: f64,
    pub lambda: f64,
    /// Exploration rate, clamped to [0.05, 0.1].
    pub exploration: f64,
    /// Exploration seed; the same seed always yields the same picks.
    pub seed: Option<u64>,
    pub per_artist_cap: usize,
    pub per_genre_cap: usize,
    pub per_decade_cap: usize,
    pub cap_window: usize,
}

impl Default for RankRequestV2 {
    fn default() -> Self {
        Self {
            candidates: Vec::new(),
            profile: TasteProfileV2::default(),
            token_stats: TokenStats::default(),
            limit: 20,
            current: None,
            recent_keys: Vec::new(),
            blocked_keys: Vec::new(),
            disliked_keys: Vec::new(),
            recent_artists: Vec::new(),
            coherence_threshold: 0.0,
            lambda: 0.7,
            exploration: 0.05,
            seed: None,
            per_artist_cap: DEFAULT_PER_ARTIST_CAP,
            per_genre_cap: DEFAULT_PER_GENRE_CAP,
            per_decade_cap: DEFAULT_PER_DECADE_CAP,
            cap_window: DEFAULT_CAP_WINDOW,
        }
    }
}

#[derive(Debug, Clone, PartialEq)]
pub struct PickV2 {
    /// Position in `RankRequestV2::candidates`.
    pub index: usize,
    /// Final relevance (the score MMR operates on).
    pub score: f64,
    pub taste: f64,
    pub coherence: f64,
    pub continuity: f64,
    pub prior: f64,
    pub negative: f64,
    pub recent_penalty: f64,
    pub mode_bias: f64,
    /// Short machine-readable reason: `taste`, `coherence`, `continuity`,
    /// `prior` or `explore`.
    pub reason: String,
}

#[derive(Debug, Clone, PartialEq)]
pub struct RankResultV2 {
    pub picks: Vec<PickV2>,
    /// True when hard filters or diversity caps left fewer candidates than
    /// `limit`.
    pub needs_more: bool,
}

/// MMR lambda is always clamped to the safe diversity range.
pub fn clamp_lambda(value: f64) -> f64 {
    if value.is_nan() {
        return 0.7;
    }
    value.clamp(LAMBDA_MIN, LAMBDA_MAX)
}

/// Exploration rates are always clamped to [0.05, 0.1].
pub fn clamp_exploration(value: f64) -> f64 {
    if value.is_nan() {
        return EXPLORATION_MIN;
    }
    value.clamp(EXPLORATION_MIN, EXPLORATION_MAX)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn lambda_and_exploration_are_clamped() {
        assert_eq!(clamp_lambda(0.1), LAMBDA_MIN);
        assert_eq!(clamp_lambda(0.99), LAMBDA_MAX);
        assert_eq!(clamp_exploration(0.0), EXPLORATION_MIN);
        assert_eq!(clamp_exploration(0.001), EXPLORATION_MIN);
        assert_eq!(clamp_exploration(0.9), EXPLORATION_MAX);
    }

    #[test]
    fn splitmix_is_deterministic() {
        let mut first = SplitMix64::new(42);
        let mut second = SplitMix64::new(42);
        for _ in 0..16 {
            assert_eq!(first.next_u64(), second.next_u64());
        }
        assert!((0.0..1.0).contains(&first.next_f64()));
    }

    #[test]
    fn zero_limit_is_empty_and_not_needs_more() {
        let result = rank_candidates_v2(&RankRequestV2 {
            limit: 0,
            ..RankRequestV2::default()
        });
        assert!(result.picks.is_empty());
        assert!(!result.needs_more);
    }

    #[test]
    fn profile_vectors_have_the_expected_size() {
        let profile = TasteProfileV2::default();
        assert_eq!(profile.vector.len(), crate::VECTOR_DIMS_V2);
    }
}
