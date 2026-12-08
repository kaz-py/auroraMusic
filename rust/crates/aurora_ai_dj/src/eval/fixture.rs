//! JSON fixture types for the offline DJ evaluation.

use std::collections::{HashMap, HashSet};

use crate::embed::DjTrack;
use crate::embed_v2::TrackInputV2;
use crate::text::primary_artist;
use serde::Deserialize;

#[derive(Debug, Clone, Deserialize)]
pub struct FixtureTrack {
    pub id: String,
    pub artist: String,
    pub title: String,
    #[serde(default)]
    pub album: Option<String>,
    #[serde(default)]
    pub genres: Vec<String>,
    #[serde(default)]
    pub tags: Vec<String>,
    #[serde(default)]
    pub decade: Option<i32>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct FixtureHistory {
    pub id: String,
    pub at_ms: i64,
    #[serde(default)]
    pub skip: bool,
    #[serde(default)]
    pub heard_seconds: f64,
    #[serde(default)]
    pub fraction_heard: f64,
}

#[derive(Debug, Clone, Deserialize)]
pub struct Fixture {
    pub now_ms: i64,
    pub tracks: Vec<FixtureTrack>,
    #[serde(default)]
    pub history: Vec<FixtureHistory>,
    #[serde(default)]
    pub favorites: Vec<String>,
    #[serde(default)]
    pub playlist: Vec<String>,
    #[serde(default)]
    pub dislikes: Vec<String>,
    #[serde(default)]
    pub vetoed_artists: Vec<String>,
}

impl Fixture {
    pub(crate) fn by_id(&self) -> HashMap<&str, &FixtureTrack> {
        self.tracks
            .iter()
            .map(|track| (track.id.as_str(), track))
            .collect()
    }

    pub(crate) fn input(track: &FixtureTrack) -> TrackInputV2 {
        TrackInputV2 {
            track: DjTrack {
                artist: track.artist.clone(),
                title: track.title.clone(),
                album: track.album.clone(),
                genres: track.genres.clone(),
            },
            tags: track.tags.clone(),
            decade: track.decade,
        }
    }

    /// Completed events sorted newest first.
    pub(crate) fn completed(&self) -> Vec<&FixtureHistory> {
        let mut completed: Vec<&FixtureHistory> =
            self.history.iter().filter(|event| !event.skip).collect();
        completed.sort_by_key(|event| std::cmp::Reverse(event.at_ms));
        completed
    }

    pub(crate) fn skipped_artists(&self, by_id: &HashMap<&str, &FixtureTrack>) -> Vec<String> {
        let mut artists: Vec<String> = Vec::new();
        for event in self.history.iter().filter(|event| event.skip) {
            if let Some(track) = by_id.get(event.id.as_str()) {
                let artist = primary_artist(&track.artist);
                if !artist.is_empty() && !artists.contains(&artist) {
                    artists.push(artist);
                }
            }
        }
        artists
    }

    pub(crate) fn tag_set(track: &FixtureTrack) -> HashSet<String> {
        track
            .genres
            .iter()
            .chain(track.tags.iter())
            .map(|tag| tag.trim().to_lowercase())
            .filter(|tag| !tag.is_empty())
            .collect()
    }

    /// Coherence proxy supplied by the "caller": the best share of the
    /// candidate's tags covered by any of the recent seed tracks. 0 means no
    /// known relation.
    pub(crate) fn coherence(candidate: &FixtureTrack, seeds: &[&FixtureTrack]) -> f64 {
        let tags = Self::tag_set(candidate);
        if tags.is_empty() {
            return 0.0;
        }
        let mut best = 0.0f64;
        for seed in seeds {
            let seed_tags = Self::tag_set(seed);
            if seed_tags.is_empty() {
                continue;
            }
            let shared = tags.iter().filter(|tag| seed_tags.contains(*tag)).count();
            best = best.max(shared as f64 / tags.len() as f64);
        }
        best
    }
}
