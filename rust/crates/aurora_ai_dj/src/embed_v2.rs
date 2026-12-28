//! Ranker v2 embeddings: 1024-dimensional hashed vectors with IDF-weighted
//! title tokens.
//!
//! The v1 embedding (see `embed.rs`) treats every title word as equally
//! important, which creates false similarity between unrelated YouTube tracks
//! that share generic words. Here title tokens are weighted by document
//! frequency so that rare, descriptive words carry signal and common words
//! ("love", "night", ...) are damped.

use std::collections::HashMap;

use crate::embed::{fnv1a, DjTrack};
use crate::text::{dart_lower, dart_trim, dj_artists, utf16_len, NON_ALNUM};

/// Dimensions of the v2 embedding.
pub const VECTOR_DIMS_V2: usize = 1024;

pub const ARTIST_WEIGHT: f64 = 1.0;
pub const COLLABORATOR_WEIGHT: f64 = 0.7;
pub const ALBUM_WEIGHT: f64 = 0.4;
pub const GENRE_TAG_WEIGHT: f64 = 0.9;
pub const TITLE_WEIGHT: f64 = 0.1;

/// Tokens present in more than this share of the library are damped.
pub const COMMON_TOKEN_RATIO: f64 = 0.25;
/// Multiplier applied to the IDF of common tokens.
pub const COMMON_TOKEN_DAMPING: f64 = 0.35;
const IDF_MIN: f64 = 0.2;
const IDF_MAX: f64 = 3.0;

/// Function words and YouTube noise that never carry taste signal.
pub const STOPWORDS: [&str; 71] = [
    "official",
    "oficial",
    "video",
    "videoclip",
    "audio",
    "lyrics",
    "lyric",
    "letra",
    "letras",
    "hd",
    "hq",
    "4k",
    "remastered",
    "remaster",
    "visualizer",
    "mv",
    "clip",
    "full",
    "version",
    "feat",
    "ft",
    "featuring",
    "prod",
    "topic",
    "music",
    "the",
    "a",
    "an",
    "el",
    "la",
    "los",
    "las",
    "de",
    "del",
    "y",
    "and",
    "or",
    "of",
    "to",
    "in",
    "on",
    "en",
    "con",
    "with",
    "for",
    "by",
    "my",
    "me",
    "you",
    "your",
    "i",
    "it",
    "is",
    "are",
    "be",
    "this",
    "that",
    "from",
    "at",
    "as",
    "we",
    "all",
    "so",
    "no",
    "not",
    "just",
    "out",
    "up",
    "down",
    "vol",
    "part",
];

/// A track plus the extra metadata the v2 ranker understands.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct TrackInputV2 {
    pub track: DjTrack,
    /// Extra tags (FMTracker, artist graph, ...) treated like genres.
    pub tags: Vec<String>,
    /// Release decade (e.g. 1995), used by the decade cap.
    pub decade: Option<i32>,
}

impl TrackInputV2 {
    pub fn new(track: DjTrack) -> Self {
        Self {
            track,
            tags: Vec::new(),
            decade: None,
        }
    }
}

/// Document-frequency statistics for title-token IDF weighting.
#[derive(Debug, Clone, PartialEq, Eq, Default)]
pub struct TokenStats {
    pub document_count: u64,
    pub df: HashMap<String, u64>,
}

impl TokenStats {
    /// Build statistics from the visible library.
    pub fn from_library(tracks: &[TrackInputV2]) -> Self {
        let mut stats = Self {
            document_count: tracks.len() as u64,
            df: HashMap::new(),
        };
        for input in tracks {
            let mut seen: Vec<String> = Vec::new();
            for token in title_tokens(input) {
                if !seen.contains(&token) {
                    seen.push(token);
                }
            }
            for token in seen {
                *stats.df.entry(token).or_insert(0) += 1;
            }
        }
        stats
    }

    /// Inverse document frequency with an additive floor, as in the brief:
    /// `ln((N + 1) / (df + 1)) + 1`.
    pub fn idf(&self, token: &str) -> f64 {
        if is_stopword(token) {
            return 0.0;
        }
        let documents = self.document_count as f64;
        let frequency = self.df.get(token).copied().unwrap_or(0) as f64;
        let base = ((documents + 1.0) / (frequency + 1.0)).ln() + 1.0;
        let damped = if documents > 0.0 && frequency / documents > COMMON_TOKEN_RATIO {
            base * COMMON_TOKEN_DAMPING
        } else {
            base
        };
        damped.clamp(IDF_MIN, IDF_MAX)
    }

    /// Weight of a title token: base title weight scaled by IDF.
    pub fn title_weight(&self, token: &str) -> f64 {
        let idf = self.idf(token);
        if idf == 0.0 {
            0.0
        } else {
            TITLE_WEIGHT * idf
        }
    }
}

pub fn is_stopword(token: &str) -> bool {
    STOPWORDS.contains(&token)
}

/// Lowercased title tokens, in first-seen order, with noise removed.
pub fn title_tokens(input: &TrackInputV2) -> Vec<String> {
    let title = dart_lower(&input.track.title);
    let mut artist_tokens: Vec<String> = Vec::new();
    for artist in dj_artists(&input.track.artist) {
        for token in NON_ALNUM.split(&artist) {
            if !token.is_empty() {
                artist_tokens.push(token.to_string());
            }
        }
    }
    let mut tokens: Vec<String> = Vec::new();
    for token in NON_ALNUM.split(&title) {
        let token = dart_trim(token);
        if utf16_len(token) < 2
            || is_stopword(token)
            || artist_tokens.iter().any(|artist| artist == token)
            || tokens.iter().any(|seen| seen == token)
        {
            continue;
        }
        tokens.push(token.to_string());
    }
    tokens
}

/// Sparse weighted features before hashing.
pub fn track_features_v2(input: &TrackInputV2, stats: &TokenStats) -> Vec<(String, f64)> {
    let mut features: Vec<(String, f64)> = Vec::new();
    let mut add = |key: String, weight: f64| {
        if let Some(entry) = features.iter_mut().find(|(seen, _)| *seen == key) {
            entry.1 += weight;
        } else {
            features.push((key, weight));
        }
    };

    let artists = dj_artists(&input.track.artist);
    for (index, artist) in artists.iter().enumerate() {
        add(
            format!("a:{artist}"),
            if index == 0 {
                ARTIST_WEIGHT
            } else {
                COLLABORATOR_WEIGHT
            },
        );
    }

    if let Some(album) = &input.track.album {
        let value = dart_lower(dart_trim(album));
        if !value.is_empty() {
            add(format!("al:{value}"), ALBUM_WEIGHT);
        }
    }

    let mut genres: Vec<String> = Vec::new();
    for tag in input.track.genres.iter().chain(input.tags.iter()) {
        let value = dart_lower(dart_trim(tag));
        if !value.is_empty() && !genres.contains(&value) {
            genres.push(value);
        }
    }
    for genre in genres {
        add(format!("g:{genre}"), GENRE_TAG_WEIGHT);
    }

    for token in title_tokens(input) {
        let weight = stats.title_weight(&token);
        if weight > 0.0 {
            add(format!("t:{token}"), weight);
        }
    }

    features
}

/// Hashes sparse features into `VECTOR_DIMS_V2` slots and L2-normalizes.
pub fn hash_features_v2(features: &[(String, f64)]) -> Vec<f32> {
    let mut vector = vec![0.0f32; VECTOR_DIMS_V2];
    for (key, weight) in features {
        let hash = fnv1a(key);
        let sign = if hash & 0x8000_0000 == 0 { 1.0 } else { -1.0 };
        let slot = hash as usize % VECTOR_DIMS_V2;
        vector[slot] = (vector[slot] as f64 + sign * weight) as f32;
    }
    crate::embed::normalize(&mut vector);
    vector
}

/// Hashed, L2-normalized embedding of a v2 track.
pub fn embed_v2(input: &TrackInputV2, stats: &TokenStats) -> Vec<f32> {
    hash_features_v2(&track_features_v2(input, stats))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn track(artist: &str, title: &str, genres: &[&str]) -> TrackInputV2 {
        TrackInputV2 {
            track: DjTrack {
                artist: artist.into(),
                title: title.into(),
                album: None,
                genres: genres.iter().map(|g| g.to_string()).collect(),
            },
            tags: Vec::new(),
            decade: None,
        }
    }

    #[test]
    fn idf_is_one_with_an_empty_library_and_unknown_tokens_saturate() {
        let stats = TokenStats::default();
        assert!((stats.idf("anything") - 1.0).abs() < 1e-12);
        assert_eq!(stats.idf("love"), 1.0);
    }

    #[test]
    fn idf_uses_the_documented_formula() {
        let mut df = HashMap::new();
        df.insert("rare".to_string(), 1);
        let stats = TokenStats {
            document_count: 9,
            df,
        };
        let expected = ((9.0 + 1.0) / (1.0 + 1.0_f64)).ln() + 1.0;
        assert!((stats.idf("rare") - expected).abs() < 1e-12);
    }

    #[test]
    fn common_tokens_are_damped_relative_to_rare_tokens() {
        let mut library = Vec::new();
        for _ in 0..10 {
            library.push(track("a", "love song", &[]));
        }
        library.push(track("b", "obsidian", &[]));
        let stats = TokenStats::from_library(&library);
        let common = stats.idf("love");
        let rare = stats.idf("obsidian");
        assert!(common < rare, "love={common} obsidian={rare}");
        assert!(common >= IDF_MIN);
    }

    #[test]
    fn stopwords_never_contribute_title_signal() {
        let stats = TokenStats::default();
        assert_eq!(stats.title_weight("official"), 0.0);
        assert!(stats.title_weight("obsidian") > 0.0);
        let input = track("a", "Official Video", &[]);
        assert!(title_tokens(&input).is_empty());
    }

    #[test]
    fn embedding_is_normalized_and_stable() {
        let stats = TokenStats::default();
        let input = track("Neon Drive", "Midnight Signal", &["synthwave"]);
        let vector = embed_v2(&input, &stats);
        let norm: f64 = vector.iter().map(|v| (*v as f64) * (*v as f64)).sum();
        assert!((norm.sqrt() - 1.0).abs() < 1e-6);
        assert_eq!(vector, embed_v2(&input, &stats));
    }

    #[test]
    fn tags_add_the_same_signal_as_genres() {
        let stats = TokenStats::default();
        let with_genre = track("A", "Song", &["synthwave"]);
        let mut with_tag = track("A", "Song", &[]);
        with_tag.tags.push("Synthwave".into());
        assert_eq!(embed_v2(&with_genre, &stats), embed_v2(&with_tag, &stats));
    }
}
