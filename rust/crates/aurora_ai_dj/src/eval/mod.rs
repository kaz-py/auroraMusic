//! Offline evaluation of the DJ rankers.
//!
//! The evaluator hides the last N completed plays, builds both profiles from
//! the remaining history and measures how well each ranker surfaces the
//! hidden tracks. It also reports vetoed/skipped artist leakage and intra-list
//! diversity.

use std::collections::{HashMap, HashSet};

use crate::embed::{build_taste_profile, cosine, embed_track, DjEventInput, DjTrack};
use crate::embed_v2::{embed_v2, TokenStats, TrackInputV2};
use crate::profile_v2::{build_taste_profile_v2, PlayEventV2, TasteSignalsV2};
use crate::rank::{rank_candidates, RankCandidate, RankRequest as V1Request};
use crate::rank_v2::{rank_candidates_v2, RankCandidateV2, RankRequestV2};
use crate::text::primary_artist;

mod fixture;

pub use fixture::{Fixture, FixtureHistory, FixtureTrack};

pub const EVAL_LIMIT: usize = 20;
pub const HIDDEN_PLAYS: usize = 20;
const V1_HALF_LIFE_MINUTES: i64 = 14 * 24 * 60;
const CANDIDATE_PRIOR: f64 = 0.5;
const V2_COHERENCE_THRESHOLD: f64 = 0.5;
const EVAL_SEED: u64 = 7;

#[derive(Debug, Clone, Copy, PartialEq)]
pub struct EvalMetrics {
    /// Share of hidden completed plays surfaced in the top 20.
    pub hit_rate_at_20: f64,
    pub vetoed_artist_share: f64,
    pub skipped_artist_share: f64,
    /// Share of picks below the coherence gate (unrelated filler).
    pub unrelated_share: f64,
    /// One minus the mean pairwise cosine of the picked tracks.
    pub diversity: f64,
}

#[derive(Debug, Clone, Copy, PartialEq)]
pub struct EvalReport {
    pub hidden_count: usize,
    pub pool_size: usize,
    pub v1: EvalMetrics,
    pub v2: EvalMetrics,
}

fn share(count: usize, total: usize) -> f64 {
    if total == 0 {
        0.0
    } else {
        count as f64 / total as f64
    }
}

fn diversity(vectors: &[Vec<f32>]) -> f64 {
    if vectors.len() < 2 {
        return 0.0;
    }
    let mut total = 0.0;
    let mut pairs = 0;
    for i in 0..vectors.len() {
        for j in (i + 1)..vectors.len() {
            total += cosine(&vectors[i], &vectors[j]);
            pairs += 1;
        }
    }
    1.0 - total / pairs as f64
}

fn metrics(
    picks: &[&str],
    vectors: &[Vec<f32>],
    hidden: &HashSet<&str>,
    vetoed: &HashSet<String>,
    skipped: &HashSet<String>,
    unrelated: &HashSet<&str>,
    by_id: &HashMap<&str, &FixtureTrack>,
) -> EvalMetrics {
    let hits = picks.iter().filter(|id| hidden.contains(*id)).count();
    let unrelated_count = picks.iter().filter(|id| unrelated.contains(*id)).count();
    let mut vetoed_count = 0;
    let mut skipped_count = 0;
    for id in picks {
        if let Some(track) = by_id.get(*id) {
            let artist = primary_artist(&track.artist);
            if vetoed.contains(&artist) {
                vetoed_count += 1;
            }
            if skipped.contains(&artist) {
                skipped_count += 1;
            }
        }
    }
    EvalMetrics {
        hit_rate_at_20: share(hits, hidden.len().max(1)),
        vetoed_artist_share: share(vetoed_count, picks.len()),
        skipped_artist_share: share(skipped_count, picks.len()),
        unrelated_share: share(unrelated_count, picks.len()),
        diversity: diversity(vectors),
    }
}

fn run_v1(
    fixture: &Fixture,
    by_id: &HashMap<&str, &FixtureTrack>,
    visible: &[&FixtureHistory],
    hidden_ids: &HashSet<&str>,
    seeds: &[&FixtureTrack],
    recent_keys: &[String],
    recent_artists: &[String],
) -> (Vec<String>, Vec<Vec<f32>>) {
    let favorites: Vec<DjTrack> = fixture
        .favorites
        .iter()
        .filter_map(|id| {
            by_id
                .get(id.as_str())
                .map(|track| Fixture::input(track).track)
        })
        .collect();
    let playlist: Vec<DjTrack> = fixture
        .playlist
        .iter()
        .filter_map(|id| {
            by_id
                .get(id.as_str())
                .map(|track| Fixture::input(track).track)
        })
        .collect();
    let history: Vec<DjTrack> = visible
        .iter()
        .filter(|event| !event.skip && !hidden_ids.contains(event.id.as_str()))
        .filter_map(|event| {
            by_id
                .get(event.id.as_str())
                .map(|track| Fixture::input(track).track)
        })
        .collect();
    let events: Vec<DjEventInput> = visible
        .iter()
        .filter_map(|event| {
            by_id.get(event.id.as_str()).map(|track| DjEventInput {
                track: Fixture::input(track).track,
                skip: event.skip,
                at_ms: event.at_ms,
            })
        })
        .collect();
    let profile = build_taste_profile(
        &favorites,
        &playlist,
        &history,
        &events,
        fixture.now_ms,
        V1_HALF_LIFE_MINUTES,
    );
    let request = V1Request {
        candidates: fixture
            .tracks
            .iter()
            .map(|track| RankCandidate {
                track: Fixture::input(track).track,
                prior: CANDIDATE_PRIOR,
                keys: vec![track.id.clone()],
                adjust: 0.0,
                coherence_bonus: 0.0,
            })
            .collect(),
        profile: profile.vector.into_iter().map(f64::from).collect(),
        limit: EVAL_LIMIT,
        current: seeds.first().map(|track| Fixture::input(track).track),
        blocked_keys: Vec::new(),
        recent_keys: recent_keys.to_vec(),
        skipped_artists: fixture.skipped_artists(by_id),
        queue_tail_artists: recent_artists.to_vec(),
        lambda: 0.7,
        artist_cooldown: true,
        heard_keys: Vec::new(),
        heard_share: None,
    };
    let picks = rank_candidates(&request);
    let ids: Vec<String> = picks
        .iter()
        .map(|pick| fixture.tracks[pick.index].id.clone())
        .collect();
    let vectors: Vec<Vec<f32>> = ids
        .iter()
        .filter_map(|id| by_id.get(id.as_str()))
        .map(|track| embed_track(&Fixture::input(track).track))
        .collect();
    (ids, vectors)
}

fn run_v2(
    fixture: &Fixture,
    by_id: &HashMap<&str, &FixtureTrack>,
    visible: &[&FixtureHistory],
    hidden_ids: &HashSet<&str>,
    seeds: &[&FixtureTrack],
    recent_keys: &[String],
    recent_artists: &[String],
) -> (Vec<String>, Vec<Vec<f32>>) {
    let token_stats = TokenStats::from_library(
        &fixture
            .tracks
            .iter()
            .map(Fixture::input)
            .collect::<Vec<_>>(),
    );
    let tracks = |ids: &[String]| -> Vec<TrackInputV2> {
        ids.iter()
            .filter_map(|id| by_id.get(id.as_str()).map(|track| Fixture::input(track)))
            .collect()
    };
    let history: Vec<TrackInputV2> = visible
        .iter()
        .filter(|event| !event.skip && !hidden_ids.contains(event.id.as_str()))
        .filter_map(|event| {
            by_id
                .get(event.id.as_str())
                .map(|track| Fixture::input(track))
        })
        .collect();
    let plays: Vec<PlayEventV2> = visible
        .iter()
        .filter_map(|event| {
            by_id.get(event.id.as_str()).map(|track| PlayEventV2 {
                track: Fixture::input(track),
                at_ms: event.at_ms,
                skip: event.skip,
                heard_seconds: event.heard_seconds,
                fraction_heard: event.fraction_heard,
            })
        })
        .collect();
    let signals = TasteSignalsV2 {
        favorites: tracks(&fixture.favorites),
        playlist_tracks: tracks(&fixture.playlist),
        history,
        plays,
        disliked: tracks(&fixture.dislikes),
        vetoed_artists: fixture.vetoed_artists.clone(),
        now_ms: fixture.now_ms,
    };
    let profile = build_taste_profile_v2(&signals, &token_stats);
    let threshold = if seeds.is_empty() {
        0.0
    } else {
        V2_COHERENCE_THRESHOLD
    };
    let request = RankRequestV2 {
        candidates: fixture
            .tracks
            .iter()
            .map(|track| RankCandidateV2 {
                track: Fixture::input(track),
                keys: vec![track.id.clone()],
                prior: CANDIDATE_PRIOR,
                coherence: Fixture::coherence(track, seeds),
                mode_bias: 0.0,
            })
            .collect(),
        profile,
        token_stats: token_stats.clone(),
        limit: EVAL_LIMIT,
        current: seeds.first().map(|track| Fixture::input(track)),
        recent_keys: recent_keys.to_vec(),
        blocked_keys: Vec::new(),
        disliked_keys: fixture.dislikes.clone(),
        recent_artists: recent_artists.to_vec(),
        coherence_threshold: threshold,
        lambda: 0.7,
        exploration: 0.0,
        seed: Some(EVAL_SEED),
        // Diversity caps are a product constraint, not part of ranking
        // quality: the evaluation measures how well taste surfaces the
        // hidden plays.
        per_artist_cap: 0,
        per_genre_cap: 0,
        per_decade_cap: 0,
        ..RankRequestV2::default()
    };
    let result = rank_candidates_v2(&request);
    let ids: Vec<String> = result
        .picks
        .iter()
        .map(|pick| fixture.tracks[pick.index].id.clone())
        .collect();
    let vectors: Vec<Vec<f32>> = ids
        .iter()
        .filter_map(|id| by_id.get(id.as_str()))
        .map(|track| embed_v2(&Fixture::input(track), &token_stats))
        .collect();
    (ids, vectors)
}

/// Runs the leave-last-N-out comparison for a parsed fixture.
pub fn evaluate_fixture(fixture: &Fixture) -> EvalReport {
    let by_id = fixture.by_id();
    let completed = fixture.completed();
    let hidden_count = completed.len().min(HIDDEN_PLAYS);
    let hidden_ids: HashSet<&str> = completed
        .iter()
        .take(hidden_count)
        .map(|event| event.id.as_str())
        .collect();
    let visible: Vec<&FixtureHistory> = fixture
        .history
        .iter()
        .filter(|event| event.skip || !hidden_ids.contains(event.id.as_str()))
        .collect();
    let seeds: Vec<&FixtureTrack> = completed
        .iter()
        .filter(|event| !hidden_ids.contains(event.id.as_str()))
        .take(5)
        .filter_map(|event| by_id.get(event.id.as_str()).copied())
        .collect();
    let vetoed: HashSet<String> = fixture
        .vetoed_artists
        .iter()
        .map(|artist| primary_artist(artist))
        .collect();
    let skipped: HashSet<String> = fixture.skipped_artists(&by_id).into_iter().collect();
    let unrelated: HashSet<&str> = if seeds.is_empty() {
        HashSet::new()
    } else {
        fixture
            .tracks
            .iter()
            .filter(|track| Fixture::coherence(track, &seeds) < V2_COHERENCE_THRESHOLD)
            .map(|track| track.id.as_str())
            .collect()
    };

    let recent_keys: Vec<String> = visible
        .iter()
        .filter(|event| !event.skip)
        .map(|event| event.id.clone())
        .collect();
    let recent_artists: Vec<String> = recent_keys
        .iter()
        .filter_map(|id| by_id.get(id.as_str()))
        .map(|track| primary_artist(&track.artist))
        .collect();
    let (v1_ids, v1_vectors) = run_v1(
        fixture,
        &by_id,
        &visible,
        &hidden_ids,
        &seeds,
        &recent_keys,
        &recent_artists,
    );
    let (v2_ids, v2_vectors) = run_v2(
        fixture,
        &by_id,
        &visible,
        &hidden_ids,
        &seeds,
        &recent_keys,
        &recent_artists,
    );
    let v1_refs: Vec<&str> = v1_ids.iter().map(String::as_str).collect();
    let v2_refs: Vec<&str> = v2_ids.iter().map(String::as_str).collect();

    EvalReport {
        hidden_count,
        pool_size: fixture.tracks.len(),
        v1: metrics(
            &v1_refs,
            &v1_vectors,
            &hidden_ids,
            &vetoed,
            &skipped,
            &unrelated,
            &by_id,
        ),
        v2: metrics(
            &v2_refs,
            &v2_vectors,
            &hidden_ids,
            &vetoed,
            &skipped,
            &unrelated,
            &by_id,
        ),
    }
}

/// Parses and evaluates a JSON fixture.
pub fn evaluate_json(json: &str) -> Result<EvalReport, serde_json::Error> {
    let fixture: Fixture = serde_json::from_str(json)?;
    Ok(evaluate_fixture(&fixture))
}
