//! Candidate filtering and score components.

use std::collections::HashSet;

use crate::embed::cosine;
use crate::embed_v2::embed_v2;
use crate::text::{dj_artists, primary_artist};

use super::{
    RankCandidateV2, RankRequestV2, COHERENCE_WEIGHT_V2, CONTINUITY_WEIGHT_V2, MODE_BIAS_LIMIT,
    NEGATIVE_WEIGHT_V2, PRIOR_WEIGHT_V2, RECENT_ARTIST_PENALTY_V2, TASTE_WEIGHT_V2,
};

#[derive(Debug, Clone, Copy, Default)]
pub(super) struct Components {
    pub(super) taste: f64,
    pub(super) coherence: f64,
    pub(super) continuity: f64,
    pub(super) prior: f64,
    pub(super) negative: f64,
    pub(super) recent_penalty: f64,
    pub(super) mode_bias: f64,
}

#[derive(Debug, Clone)]
pub(super) struct PoolEntry {
    pub(super) index: usize,
    pub(super) vector: Vec<f32>,
    pub(super) relevance: f64,
    pub(super) components: Components,
    pub(super) artist: String,
    pub(super) genres: Vec<String>,
    pub(super) decade: Option<i32>,
}

fn finite_or_zero(value: f64) -> f64 {
    if value.is_finite() {
        value
    } else {
        0.0
    }
}

fn normalized_genres(input: &crate::embed_v2::TrackInputV2) -> Vec<String> {
    let mut genres = Vec::new();
    for genre in input.track.genres.iter().chain(input.tags.iter()) {
        let value = genre.trim().to_lowercase();
        if !value.is_empty() && !genres.contains(&value) {
            genres.push(value);
        }
    }
    genres
}

fn components_for(
    candidate: &RankCandidateV2,
    vector: &[f32],
    profile: &crate::profile_v2::TasteProfileV2,
    current_vector: Option<&[f32]>,
    recent_artists: &HashSet<String>,
) -> Components {
    let artist = primary_artist(&candidate.track.track.artist);
    let negative = cosine(&profile.negative, vector).max(0.0);
    Components {
        taste: cosine(&profile.vector, vector),
        coherence: finite_or_zero(candidate.coherence).clamp(0.0, 1.0),
        continuity: current_vector
            .map(|current| cosine(current, vector))
            .unwrap_or(0.0),
        prior: finite_or_zero(candidate.prior).clamp(0.0, 1.0),
        negative,
        recent_penalty: if recent_artists.contains(&artist) {
            RECENT_ARTIST_PENALTY_V2
        } else {
            0.0
        },
        mode_bias: finite_or_zero(candidate.mode_bias).clamp(-MODE_BIAS_LIMIT, MODE_BIAS_LIMIT),
    }
}

fn relevance_of(components: &Components) -> f64 {
    TASTE_WEIGHT_V2 * components.taste
        + COHERENCE_WEIGHT_V2 * components.coherence
        + CONTINUITY_WEIGHT_V2 * components.continuity
        + PRIOR_WEIGHT_V2 * components.prior
        - NEGATIVE_WEIGHT_V2 * components.negative
        - components.recent_penalty
        + components.mode_bias
}

/// Applies hard filters, deduplicates by key and computes relevance.
pub(super) fn build_pool(req: &RankRequestV2) -> Vec<PoolEntry> {
    let current_vector = req
        .current
        .as_ref()
        .map(|current| embed_v2(current, &req.token_stats));
    let recent: HashSet<&str> = req.recent_keys.iter().map(String::as_str).collect();
    let blocked: HashSet<&str> = req.blocked_keys.iter().map(String::as_str).collect();
    let disliked: HashSet<&str> = req.disliked_keys.iter().map(String::as_str).collect();
    let vetoed: HashSet<String> = req
        .profile
        .vetoed_artists
        .iter()
        .flat_map(|artist| dj_artists(artist))
        .collect();
    let recent_artists: HashSet<String> = req
        .recent_artists
        .iter()
        .flat_map(|artist| dj_artists(artist))
        .collect();
    let threshold = finite_or_zero(req.coherence_threshold).clamp(0.0, 1.0);

    let mut ordered: Vec<usize> = (0..req.candidates.len()).collect();
    ordered.sort_by(|&a, &b| req.candidates[b].prior.total_cmp(&req.candidates[a].prior));

    let mut seen: HashSet<String> = HashSet::new();
    let mut pool: Vec<PoolEntry> = Vec::new();
    for index in ordered {
        let candidate = &req.candidates[index];
        if candidate
            .keys
            .iter()
            .any(|key| blocked.contains(key.as_str()))
        {
            continue;
        }
        if candidate.keys.iter().any(|key| seen.contains(key)) {
            continue;
        }

        let artists = dj_artists(&candidate.track.track.artist);
        if artists.iter().any(|artist| vetoed.contains(artist)) {
            continue;
        }
        let artist = artists.first().cloned().unwrap_or_default();
        if candidate
            .keys
            .iter()
            .any(|key| disliked.contains(key.as_str()) || recent.contains(key.as_str()))
        {
            continue;
        }
        let coherence = finite_or_zero(candidate.coherence).clamp(0.0, 1.0);
        if coherence < threshold {
            continue;
        }
        seen.extend(candidate.keys.iter().cloned());

        let vector = embed_v2(&candidate.track, &req.token_stats);
        let components = components_for(
            candidate,
            &vector,
            &req.profile,
            current_vector.as_deref(),
            &recent_artists,
        );
        pool.push(PoolEntry {
            index,
            relevance: relevance_of(&components),
            vector,
            components,
            artist,
            genres: normalized_genres(&candidate.track),
            decade: candidate.track.decade,
        });
    }
    pool
}

/// Checks the per-artist, per-genre and per-decade caps inside the window.
pub(super) fn caps_allow(entry: &PoolEntry, chosen: &[PoolEntry], req: &RankRequestV2) -> bool {
    let start = chosen.len().saturating_sub(req.cap_window);
    let window = &chosen[start..];

    if req.per_artist_cap > 0 {
        let count = window
            .iter()
            .filter(|item| item.artist == entry.artist)
            .count();
        if count >= req.per_artist_cap {
            return false;
        }
    }
    if req.per_genre_cap > 0 {
        for genre in &entry.genres {
            let count = window
                .iter()
                .filter(|item| item.genres.iter().any(|seen| seen == genre))
                .count();
            if count >= req.per_genre_cap {
                return false;
            }
        }
    }
    if req.per_decade_cap > 0 {
        if let Some(decade) = entry.decade {
            let count = window
                .iter()
                .filter(|item| item.decade == Some(decade))
                .count();
            if count >= req.per_decade_cap {
                return false;
            }
        }
    }
    true
}

fn reason_for(explored: bool, components: &Components) -> &'static str {
    if explored {
        return "explore";
    }
    let taste = components.taste.abs();
    let coherence = COHERENCE_WEIGHT_V2 * components.coherence;
    let continuity = CONTINUITY_WEIGHT_V2 * components.continuity.abs();
    let prior = PRIOR_WEIGHT_V2 * components.prior;
    if continuity > taste && continuity >= coherence && continuity >= prior {
        "continuity"
    } else if coherence > taste && coherence >= prior {
        "coherence"
    } else if prior > taste {
        "prior"
    } else {
        "taste"
    }
}

pub(super) fn pick_from(entry: &PoolEntry, explored: bool) -> super::PickV2 {
    let components = entry.components;
    super::PickV2 {
        index: entry.index,
        score: entry.relevance,
        taste: components.taste,
        coherence: components.coherence,
        continuity: components.continuity,
        prior: components.prior,
        negative: components.negative,
        recent_penalty: components.recent_penalty,
        mode_bias: components.mode_bias,
        reason: reason_for(explored, &components).to_string(),
    }
}
