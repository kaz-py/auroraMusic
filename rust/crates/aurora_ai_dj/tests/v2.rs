//! Behavioural tests for the v2 ranker: hard filters, scoring signals, caps,
//! exploration determinism and the offline evaluation fixture.

use std::fs;
use std::path::PathBuf;

use aurora_ai_dj::eval::evaluate_json;
use aurora_ai_dj::{
    build_taste_profile_v2, cosine, embed_v2, rank_candidates_v2, DjTrack, PlayEventV2,
    RankCandidateV2, RankRequestV2, TasteProfileV2, TasteSignalsV2, TokenStats, TrackInputV2,
};

fn input(artist: &str, title: &str, genre: &str) -> TrackInputV2 {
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

fn input_decade(artist: &str, title: &str, genre: &str, decade: i32) -> TrackInputV2 {
    TrackInputV2 {
        decade: Some(decade),
        ..input(artist, title, genre)
    }
}

fn stats_for(tracks: &[TrackInputV2]) -> TokenStats {
    TokenStats::from_library(tracks)
}

fn taste_profile(
    favorites: &[TrackInputV2],
    stats: &TokenStats,
    vetoed: Vec<String>,
) -> TasteProfileV2 {
    build_taste_profile_v2(
        &TasteSignalsV2 {
            favorites: favorites.to_vec(),
            vetoed_artists: vetoed,
            now_ms: 1_000_000,
            ..TasteSignalsV2::default()
        },
        stats,
    )
}

fn candidate(track: TrackInputV2, key: &str, coherence: f64) -> RankCandidateV2 {
    RankCandidateV2 {
        track,
        keys: vec![key.into()],
        prior: 0.5,
        coherence,
        mode_bias: 0.0,
    }
}

fn request(
    candidates: Vec<RankCandidateV2>,
    profile: TasteProfileV2,
    stats: TokenStats,
    limit: usize,
) -> RankRequestV2 {
    RankRequestV2 {
        candidates,
        profile,
        token_stats: stats,
        limit,
        exploration: 0.0,
        lambda: 0.7,
        ..RankRequestV2::default()
    }
}

fn picked_keys(request: &RankRequestV2, picks: &[aurora_ai_dj::PickV2]) -> Vec<String> {
    picks
        .iter()
        .flat_map(|pick| request.candidates[pick.index].keys.clone())
        .collect()
}

#[test]
fn hard_filters_drop_vetoed_disliked_recent_and_unrelated_candidates() {
    let favorites = vec![input("Seed", "Anchor", "synthwave")];
    let library = vec![
        favorites[0].clone(),
        input("Good", "Signal", "synthwave"),
        input("Bad", "Vetoed", "synthwave"),
        input("Disliked", "Never", "synthwave"),
        input("Recent", "Just Played", "synthwave"),
        input("Pop", "Unrelated Love", "pop"),
    ];
    let stats = stats_for(&library);
    let profile = taste_profile(&favorites, &stats, vec!["Bad".into()]);

    let mut req = request(
        vec![
            candidate(input("Good", "Signal", "synthwave"), "good", 0.9),
            candidate(input("Bad", "Vetoed", "synthwave"), "vetoed", 1.0),
            candidate(input("Disliked", "Never", "synthwave"), "disliked", 1.0),
            candidate(input("Recent", "Just Played", "synthwave"), "recent", 1.0),
            candidate(input("Pop", "Unrelated Love", "pop"), "unrelated", 0.1),
        ],
        profile,
        stats,
        5,
    );
    req.coherence_threshold = 0.5;
    req.disliked_keys = vec!["disliked".into()];
    req.recent_keys = vec!["recent".into()];

    let result = rank_candidates_v2(&req);
    assert_eq!(picked_keys(&req, &result.picks), vec!["good".to_string()]);
    assert!(result.needs_more, "supply was short after hard filters");
}

#[test]
fn no_filler_is_returned_when_coherence_fails() {
    let favorites = vec![input("Seed", "Anchor", "synthwave")];
    let stats = stats_for(&favorites);
    let profile = taste_profile(&favorites, &stats, Vec::new());
    let candidates = (0..6)
        .map(|i| {
            candidate(
                input(&format!("Unrelated {i}"), "Love Night", "pop"),
                &format!("u{i}"),
                0.2,
            )
        })
        .collect();
    let mut req = request(candidates, profile, stats, 5);
    req.coherence_threshold = 0.6;

    let result = rank_candidates_v2(&req);
    assert!(
        result.picks.is_empty(),
        "unrelated candidates are not filler"
    );
    assert!(result.needs_more);
}

#[test]
fn negative_centroid_pushes_disliked_similarity_down() {
    let favorite = input("Loved", "Bright", "synthwave");
    let disliked = input("Hated", "Grinding", "metal");
    let stats = stats_for(&[favorite.clone(), disliked.clone()]);
    let signals = TasteSignalsV2 {
        favorites: vec![favorite],
        disliked: vec![disliked.clone()],
        now_ms: 1_000_000,
        ..TasteSignalsV2::default()
    };
    let profile = build_taste_profile_v2(&signals, &stats);
    assert!(
        cosine(&profile.vector, &embed_v2(&disliked, &stats)) < -0.3,
        "negative centroid must dominate"
    );

    let mut req = request(
        vec![
            candidate(disliked.clone(), "disliked-similar", 0.8),
            candidate(input("Neutral", "Plain", "synthwave"), "neutral", 0.8),
        ],
        profile,
        stats,
        1,
    );
    req.lambda = 1.0;
    let result = rank_candidates_v2(&req);
    assert_eq!(
        picked_keys(&req, &result.picks),
        vec!["neutral".to_string()]
    );
}

#[test]
fn skipped_plays_only_feed_the_negative_centroid() {
    let skipped = input("Bad", "Skip Me", "pop");
    let stats = stats_for(std::slice::from_ref(&skipped));
    let profile = build_taste_profile_v2(
        &TasteSignalsV2 {
            plays: vec![PlayEventV2 {
                track: skipped.clone(),
                at_ms: 1_000_000,
                skip: true,
                heard_seconds: 3.0,
                fraction_heard: 0.02,
            }],
            now_ms: 1_000_000,
            ..TasteSignalsV2::default()
        },
        &stats,
    );
    assert_eq!(profile.positive_mass, 0.0);
    assert!(profile.negative_mass > 0.0);
    assert!(cosine(&profile.vector, &embed_v2(&skipped, &stats)) < -0.9);
}

#[test]
fn per_artist_cap_limits_repetition() {
    let favorites = vec![input("Seed", "Anchor", "synthwave")];
    let mut tracks = vec![favorites[0].clone()];
    let mut candidates = Vec::new();
    for i in 0..6 {
        let track = input("Repeat", &format!("Same Artist {i}"), "pop");
        tracks.push(track.clone());
        candidates.push(candidate(track, &format!("repeat-{i}"), 0.9));
    }
    for i in 0..6 {
        let track = input(&format!("Other {i}"), &format!("Different {i}"), "pop");
        tracks.push(track.clone());
        candidates.push(candidate(track, &format!("other-{i}"), 0.9));
    }
    let stats = stats_for(&tracks);
    let profile = taste_profile(&favorites, &stats, Vec::new());
    let mut req = request(candidates, profile, stats, 4);
    req.per_artist_cap = 2;
    req.per_genre_cap = 0;
    req.per_decade_cap = 0;

    let result = rank_candidates_v2(&req);
    let artists: Vec<&str> = result
        .picks
        .iter()
        .map(|pick| req.candidates[pick.index].track.track.artist.as_str())
        .collect();
    assert_eq!(result.picks.len(), 4);
    assert!(artists.iter().filter(|artist| **artist == "Repeat").count() <= 2);
}

#[test]
fn per_genre_and_decade_caps_are_enforced() {
    let mut tracks = vec![input("Seed", "Anchor", "synthwave")];
    let mut candidates = Vec::new();
    for i in 0..10 {
        let track = input(&format!("Pop {i}"), &format!("Pop Song {i}"), "pop");
        tracks.push(track.clone());
        if i < 6 {
            candidates.push(candidate(track, &format!("pop-{i}"), 0.9));
        }
    }
    for i in 0..10 {
        let track = input_decade(
            &format!("Rock {i}"),
            &format!("Rock Song {i}"),
            "rock",
            1990,
        );
        tracks.push(track.clone());
        if i < 6 {
            candidates.push(candidate(track, &format!("rock-{i}"), 0.9));
        }
    }
    let stats = stats_for(&tracks);
    let profile = taste_profile(&tracks[..1], &stats, Vec::new());
    let mut req = request(candidates, profile, stats, 4);
    req.per_artist_cap = 0;
    req.per_genre_cap = 2;
    req.per_decade_cap = 0;

    let result = rank_candidates_v2(&req);
    let pop = result
        .picks
        .iter()
        .filter(|pick| req.candidates[pick.index].track.track.genres[0] == "pop")
        .count();
    assert!(pop <= 2, "pop picks = {pop}");

    let mut decade_tracks = vec![input("Seed", "Anchor", "synthwave")];
    let mut decade_candidates = Vec::new();
    for i in 0..6 {
        let track = input_decade(&format!("Eighties {i}"), &format!("Old {i}"), "pop", 1980);
        decade_tracks.push(track.clone());
        decade_candidates.push(candidate(track, &format!("old-{i}"), 0.9));
    }
    for i in 0..6 {
        let track = input_decade(&format!("Nineties {i}"), &format!("New {i}"), "rock", 1990);
        decade_tracks.push(track.clone());
        decade_candidates.push(candidate(track, &format!("new-{i}"), 0.9));
    }
    let stats = stats_for(&decade_tracks);
    let profile = taste_profile(&decade_tracks[..1], &stats, Vec::new());
    let mut req = request(decade_candidates, profile, stats, 4);
    req.per_artist_cap = 0;
    req.per_genre_cap = 0;
    req.per_decade_cap = 2;
    let result = rank_candidates_v2(&req);
    let old = result
        .picks
        .iter()
        .filter(|pick| req.candidates[pick.index].track.decade == Some(1980))
        .count();
    assert!(old <= 2, "1980s picks = {old}");
}

#[test]
fn exploration_is_deterministic_with_a_seed() {
    let favorites = vec![input("Seed", "Anchor", "synthwave")];
    let mut tracks = vec![favorites[0].clone()];
    let mut candidates = Vec::new();
    for i in 0..12 {
        let track = input(&format!("Artist {i}"), &format!("Song {i}"), "pop");
        tracks.push(track.clone());
        candidates.push(candidate(track, &format!("k{i}"), 0.9));
    }
    let stats = stats_for(&tracks);
    let profile = taste_profile(&favorites, &stats, Vec::new());
    let mut req = request(candidates, profile, stats, 6);
    req.exploration = 0.1;
    req.seed = Some(1234);
    req.per_artist_cap = 0;
    req.per_genre_cap = 0;
    req.per_decade_cap = 0;

    let first = rank_candidates_v2(&req);
    let second = rank_candidates_v2(&req);
    let keys = |picks: &[aurora_ai_dj::PickV2]| -> Vec<String> { picked_keys(&req, picks) };
    assert_eq!(keys(&first.picks), keys(&second.picks));
    assert!(!first.picks.is_empty());
}

#[test]
fn mode_bias_is_bounded_and_reported() {
    let favorites = vec![input("Seed", "Anchor", "synthwave")];
    let stats = stats_for(&favorites);
    let profile = taste_profile(&favorites, &stats, Vec::new());
    let mut biased = candidate(input("Loud", "Mode", "pop"), "mode", 0.0);
    biased.mode_bias = 10.0;
    biased.prior = 0.0;
    let mut req = request(vec![biased], profile, stats, 1);
    req.lambda = 1.0;
    let result = rank_candidates_v2(&req);
    let pick = &result.picks[0];
    assert!(pick.mode_bias <= aurora_ai_dj::MODE_BIAS_LIMIT);
    assert!((pick.score - aurora_ai_dj::MODE_BIAS_LIMIT).abs() < 1e-12);
    assert!(!pick.reason.is_empty());
}

#[test]
fn picks_expose_score_components_and_reason_codes() {
    let favorites = vec![input("Seed", "Anchor", "synthwave")];
    let stats = stats_for(&favorites);
    let profile = taste_profile(&favorites, &stats, Vec::new());
    let req = request(
        vec![candidate(input("Good", "Signal", "synthwave"), "good", 0.9)],
        profile,
        stats,
        1,
    );
    let result = rank_candidates_v2(&req);
    let pick = &result.picks[0];
    assert_eq!(pick.reason, "taste");
    assert!(pick.taste > 0.0);
    assert!(pick.coherence > 0.0);
    assert!(pick.score.is_finite());
}

#[test]
fn eval_fixture_prefers_v2_and_never_leaks_vetoed_or_filler() {
    let path = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("tests/fixtures/synthetic.json");
    let json = fs::read_to_string(path).expect("fixture readable");
    let report = evaluate_json(&json).expect("fixture parses");
    assert_eq!(report.hidden_count, 20);
    assert!(
        report.v2.hit_rate_at_20 > report.v1.hit_rate_at_20,
        "v2 {} vs v1 {}",
        report.v2.hit_rate_at_20,
        report.v1.hit_rate_at_20
    );
    assert_eq!(report.v2.vetoed_artist_share, 0.0);
    assert_eq!(report.v2.unrelated_share, 0.0);
}

#[test]
fn capped_short_supply_reports_needs_more() {
    let favorites = vec![input("Seed", "Anchor", "synthwave")];
    let mut tracks = vec![favorites[0].clone()];
    let mut candidates = Vec::new();
    for i in 0..5 {
        let track = input("Repeat", &format!("Same {i}"), "pop");
        tracks.push(track.clone());
        candidates.push(candidate(track, &format!("same-{i}"), 0.9));
    }
    let stats = stats_for(&tracks);
    let profile = taste_profile(&favorites, &stats, Vec::new());
    let mut req = request(candidates, profile, stats, 3);
    req.per_artist_cap = 2;
    req.per_genre_cap = 0;
    req.per_decade_cap = 0;

    let result = rank_candidates_v2(&req);
    assert_eq!(result.picks.len(), 2);
    assert!(result.needs_more);
}
