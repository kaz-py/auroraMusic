//! Puente del DJ local (`aurora_ai_dj`). Funciones `sync`; ver `database.rs`.

use aurora_ai_dj as dj;
use flutter_rust_bridge::frb;

pub struct DjTrack {
    pub artist: String,
    pub title: String,
    pub album: Option<String>,
    pub genres: Vec<String>,
}

pub struct DjFeature {
    pub key: String,
    pub weight: f64,
}

pub struct DjEventInput {
    pub track: DjTrack,
    pub skip: bool,
    pub at_ms: i64,
}

pub struct DjProfile {
    pub vector: Vec<f32>,
    pub features: Vec<DjFeature>,
}

pub struct DjRankCandidate {
    pub track: DjTrack,
    pub prior: f64,
    pub keys: Vec<String>,
    pub adjust: f64,
    pub coherence_bonus: f64,
}

pub struct DjRankRequest {
    pub candidates: Vec<DjRankCandidate>,
    pub profile: Vec<f64>,
    pub limit: u32,
    pub current: Option<DjTrack>,
    pub blocked_keys: Vec<String>,
    pub recent_keys: Vec<String>,
    pub skipped_artists: Vec<String>,
    pub queue_tail_artists: Vec<String>,
    pub lambda: f64,
    pub artist_cooldown: bool,
    pub heard_keys: Vec<String>,
    pub heard_share: Option<f64>,
}

pub struct DjPick {
    /// Posición del candidato en `DjRankRequest::candidates`.
    pub index: u32,
    pub affinity: f64,
}

impl From<DjTrack> for dj::DjTrack {
    fn from(t: DjTrack) -> Self {
        Self {
            artist: t.artist,
            title: t.title,
            album: t.album,
            genres: t.genres,
        }
    }
}

fn features_out(features: Vec<(String, f64)>) -> Vec<DjFeature> {
    features
        .into_iter()
        .map(|(key, weight)| DjFeature { key, weight })
        .collect()
}

#[frb(sync)]
pub fn dj_artists(artist: String) -> Vec<String> {
    dj::dj_artists(&artist)
}

#[frb(sync)]
pub fn dj_track_features(track: DjTrack) -> Vec<DjFeature> {
    features_out(dj::track_features(&track.into()))
}

#[frb(sync)]
pub fn dj_hash_features(features: Vec<DjFeature>) -> Vec<f32> {
    let features: Vec<(String, f64)> = features.into_iter().map(|f| (f.key, f.weight)).collect();
    dj::hash_features(&features)
}

#[frb(sync)]
pub fn dj_embed_track(track: DjTrack) -> Vec<f32> {
    dj::embed_track(&track.into())
}

#[frb(sync)]
pub fn dj_build_taste_profile(
    favorites: Vec<DjTrack>,
    playlist_tracks: Vec<DjTrack>,
    history: Vec<DjTrack>,
    events: Vec<DjEventInput>,
    now_ms: i64,
    half_life_minutes: i64,
) -> DjProfile {
    let tracks =
        |list: Vec<DjTrack>| -> Vec<dj::DjTrack> { list.into_iter().map(Into::into).collect() };
    let events: Vec<dj::DjEventInput> = events
        .into_iter()
        .map(|e| dj::DjEventInput {
            track: e.track.into(),
            skip: e.skip,
            at_ms: e.at_ms,
        })
        .collect();
    let profile = dj::build_taste_profile(
        &tracks(favorites),
        &tracks(playlist_tracks),
        &tracks(history),
        &events,
        now_ms,
        half_life_minutes,
    );
    DjProfile {
        vector: profile.vector,
        features: features_out(profile.features),
    }
}

#[frb(sync)]
pub fn dj_rank_candidates(request: DjRankRequest) -> Vec<DjPick> {
    let request = dj::RankRequest {
        candidates: request
            .candidates
            .into_iter()
            .map(|c| dj::RankCandidate {
                track: c.track.into(),
                prior: c.prior,
                keys: c.keys,
                adjust: c.adjust,
                coherence_bonus: c.coherence_bonus,
            })
            .collect(),
        profile: request.profile,
        limit: request.limit as usize,
        current: request.current.map(Into::into),
        blocked_keys: request.blocked_keys,
        recent_keys: request.recent_keys,
        skipped_artists: request.skipped_artists,
        queue_tail_artists: request.queue_tail_artists,
        lambda: request.lambda,
        artist_cooldown: request.artist_cooldown,
        heard_keys: request.heard_keys,
        heard_share: request.heard_share,
    };
    dj::rank_candidates(&request)
        .into_iter()
        .map(|p| DjPick {
            index: p.index as u32,
            affinity: p.affinity,
        })
        .collect()
}

// ---------------------------------------------------------------------------
// Ranker v2
// ---------------------------------------------------------------------------

/// A v2 track: v1 metadata plus tags and release decade.
pub struct DjTrackInputV2 {
    pub track: DjTrack,
    pub tags: Vec<String>,
    pub decade: Option<i32>,
}

pub struct DjTokenCount {
    pub token: String,
    pub count: u64,
}

pub struct DjTokenStatsV2 {
    pub document_count: u64,
    pub df: Vec<DjTokenCount>,
}

pub struct DjPlayEventV2 {
    pub track: DjTrackInputV2,
    pub at_ms: i64,
    pub skip: bool,
    pub heard_seconds: f64,
    pub fraction_heard: f64,
}

pub struct DjTasteSignalsV2 {
    pub favorites: Vec<DjTrackInputV2>,
    pub playlist_tracks: Vec<DjTrackInputV2>,
    pub history: Vec<DjTrackInputV2>,
    pub plays: Vec<DjPlayEventV2>,
    pub disliked: Vec<DjTrackInputV2>,
    pub vetoed_artists: Vec<String>,
    pub now_ms: i64,
}

pub struct DjTasteProfileV2 {
    pub positive: Vec<f32>,
    pub negative: Vec<f32>,
    pub vector: Vec<f32>,
    pub vetoed_artists: Vec<String>,
    pub positive_mass: f64,
    pub negative_mass: f64,
}

pub struct DjRankCandidateV2 {
    pub track: DjTrackInputV2,
    pub keys: Vec<String>,
    pub prior: f64,
    pub coherence: f64,
    pub mode_bias: f64,
}

pub struct DjRankRequestV2 {
    pub candidates: Vec<DjRankCandidateV2>,
    pub profile: DjTasteProfileV2,
    pub token_stats: DjTokenStatsV2,
    pub limit: u32,
    pub current: Option<DjTrackInputV2>,
    pub recent_keys: Vec<String>,
    pub blocked_keys: Vec<String>,
    pub disliked_keys: Vec<String>,
    pub recent_artists: Vec<String>,
    pub coherence_threshold: f64,
    pub lambda: f64,
    pub exploration: f64,
    pub seed: Option<u64>,
    pub per_artist_cap: u32,
    pub per_genre_cap: u32,
    pub per_decade_cap: u32,
    pub cap_window: u32,
}

pub struct DjPickV2 {
    /// Position of the candidate in `DjRankRequestV2::candidates`.
    pub index: u32,
    pub score: f64,
    pub taste: f64,
    pub coherence: f64,
    pub continuity: f64,
    pub prior: f64,
    pub negative: f64,
    pub recent_penalty: f64,
    pub mode_bias: f64,
    /// Short reason code: `taste`, `coherence`, `continuity`, `prior` or `explore`.
    pub reason: String,
}

pub struct DjRankResultV2 {
    pub picks: Vec<DjPickV2>,
    pub needs_more: bool,
}

impl From<DjTrackInputV2> for dj::TrackInputV2 {
    fn from(input: DjTrackInputV2) -> Self {
        Self {
            track: input.track.into(),
            tags: input.tags,
            decade: input.decade,
        }
    }
}

impl From<DjTokenStatsV2> for dj::TokenStats {
    fn from(stats: DjTokenStatsV2) -> Self {
        Self {
            document_count: stats.document_count,
            df: stats
                .df
                .into_iter()
                .map(|entry| (entry.token, entry.count))
                .collect(),
        }
    }
}

impl From<DjTasteProfileV2> for dj::TasteProfileV2 {
    fn from(profile: DjTasteProfileV2) -> Self {
        Self {
            positive: profile.positive,
            negative: profile.negative,
            vector: profile.vector,
            vetoed_artists: profile.vetoed_artists,
            positive_mass: profile.positive_mass,
            negative_mass: profile.negative_mass,
        }
    }
}

fn track_inputs_out(tracks: Vec<DjTrackInputV2>) -> Vec<dj::TrackInputV2> {
    tracks.into_iter().map(Into::into).collect()
}

fn token_stats_out(stats: dj::TokenStats) -> DjTokenStatsV2 {
    let mut df: Vec<DjTokenCount> = stats
        .df
        .into_iter()
        .map(|(token, count)| DjTokenCount { token, count })
        .collect();
    df.sort_by(|a, b| a.token.cmp(&b.token));
    DjTokenStatsV2 {
        document_count: stats.document_count,
        df,
    }
}

fn profile_out(profile: dj::TasteProfileV2) -> DjTasteProfileV2 {
    DjTasteProfileV2 {
        positive: profile.positive,
        negative: profile.negative,
        vector: profile.vector,
        vetoed_artists: profile.vetoed_artists,
        positive_mass: profile.positive_mass,
        negative_mass: profile.negative_mass,
    }
}

/// Builds title-token document frequencies for IDF weighting from the library.
#[frb(sync)]
pub fn dj_build_token_stats_v2(tracks: Vec<DjTrackInputV2>) -> DjTokenStatsV2 {
    let tracks = track_inputs_out(tracks);
    token_stats_out(dj::TokenStats::from_library(&tracks))
}

/// 1024-dimensional L2-normalized embedding of one track.
#[frb(sync)]
pub fn dj_embed_track_v2(track: DjTrackInputV2, token_stats: DjTokenStatsV2) -> Vec<f32> {
    dj::embed_v2(&track.into(), &token_stats.into())
}

/// Builds the positive/negative centroids from explicit play signals.
#[frb(sync)]
pub fn dj_build_taste_profile_v2(
    signals: DjTasteSignalsV2,
    token_stats: DjTokenStatsV2,
) -> DjTasteProfileV2 {
    let plays = signals
        .plays
        .into_iter()
        .map(|event| dj::PlayEventV2 {
            track: event.track.into(),
            at_ms: event.at_ms,
            skip: event.skip,
            heard_seconds: event.heard_seconds,
            fraction_heard: event.fraction_heard,
        })
        .collect();
    let core = dj::TasteSignalsV2 {
        favorites: track_inputs_out(signals.favorites),
        playlist_tracks: track_inputs_out(signals.playlist_tracks),
        history: track_inputs_out(signals.history),
        plays,
        disliked: track_inputs_out(signals.disliked),
        vetoed_artists: signals.vetoed_artists,
        now_ms: signals.now_ms,
    };
    profile_out(dj::build_taste_profile_v2(&core, &token_stats.into()))
}

/// Ranks candidates with the v2 hard filters, scoring, MMR and exploration.
#[frb(sync)]
pub fn dj_rank_candidates_v2(request: DjRankRequestV2) -> DjRankResultV2 {
    let candidates = request
        .candidates
        .into_iter()
        .map(|candidate| dj::RankCandidateV2 {
            track: candidate.track.into(),
            keys: candidate.keys,
            prior: candidate.prior,
            coherence: candidate.coherence,
            mode_bias: candidate.mode_bias,
        })
        .collect();
    let core = dj::RankRequestV2 {
        candidates,
        profile: request.profile.into(),
        token_stats: request.token_stats.into(),
        limit: request.limit as usize,
        current: request.current.map(Into::into),
        recent_keys: request.recent_keys,
        blocked_keys: request.blocked_keys,
        disliked_keys: request.disliked_keys,
        recent_artists: request.recent_artists,
        coherence_threshold: request.coherence_threshold,
        lambda: request.lambda,
        exploration: request.exploration,
        seed: request.seed,
        per_artist_cap: request.per_artist_cap as usize,
        per_genre_cap: request.per_genre_cap as usize,
        per_decade_cap: request.per_decade_cap as usize,
        cap_window: request.cap_window as usize,
    };
    let result = dj::rank_candidates_v2(&core);
    DjRankResultV2 {
        picks: result
            .picks
            .into_iter()
            .map(|pick| DjPickV2 {
                index: pick.index as u32,
                score: pick.score,
                taste: pick.taste,
                coherence: pick.coherence,
                continuity: pick.continuity,
                prior: pick.prior,
                negative: pick.negative,
                recent_penalty: pick.recent_penalty,
                mode_bias: pick.mode_bias,
                reason: pick.reason,
            })
            .collect(),
        needs_more: result.needs_more,
    }
}
