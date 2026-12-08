//! Aurora's local DJ engine: feature-hashed track vectors, taste profiles and
//! MMR ranking.
//!
//! v1 (`embed`, `rank`) is a line-by-line port of `lib/dj/ai_dj.dart`
//! (v1.4.0); the golden tests in `tests/golden.rs` compare it bit for bit with
//! that Dart version. v2 (`embed_v2`, `profile_v2`, `rank_v2`) adds IDF-weighted
//! embeddings, separate positive/negative taste centroids, hard filters and
//! bounded exploration. `eval` holds the offline leave-last-N-out comparison.

mod embed;
mod embed_v2;
pub mod eval;
mod profile_v2;
mod rank;
mod rank_v2;
mod text;

pub use embed::{
    build_taste_profile, cosine, embed_track, hash_features, normalize, track_features,
    DjEventInput, DjProfile, DjTrack, VECTOR_DIMS,
};
pub use embed_v2::{
    embed_v2, hash_features_v2, title_tokens, track_features_v2, TokenStats, TrackInputV2,
    VECTOR_DIMS_V2,
};
pub use profile_v2::{
    build_taste_profile_v2, skip_negative_weight, PlayEventV2, TasteProfileV2, TasteSignalsV2,
};
pub use rank::{
    dj_want_heard, rank_candidates, Pick, RankCandidate, RankRequest, CONTINUITY_WEIGHT,
    PRIOR_WEIGHT, RECENT_PENALTY, SKIPPED_ARTIST_PENALTY, TASTE_WEIGHT,
};
pub use rank_v2::{
    clamp_exploration, clamp_lambda, rank_candidates_v2, PickV2, RankCandidateV2, RankRequestV2,
    RankResultV2, SplitMix64, COHERENCE_WEIGHT_V2, CONTINUITY_WEIGHT_V2, LAMBDA_MAX, LAMBDA_MIN,
    MODE_BIAS_LIMIT, NEGATIVE_WEIGHT_V2, PRIOR_WEIGHT_V2, RECENT_ARTIST_PENALTY_V2,
    TASTE_WEIGHT_V2,
};
pub use text::{dj_artists, primary_artist};
