//! Greedy MMR selection with capped diversity and bounded exploration.

use crate::embed::cosine;

use super::rng::SplitMix64;
use super::score::{build_pool, caps_allow, pick_from, PoolEntry};
use super::{clamp_exploration, clamp_lambda, PickV2, RankRequestV2, RankResultV2};

/// Ranks candidates with hard filters, taste-first scoring, MMR and bounded
/// exploration. Returns fewer than `limit` picks when supply is short.
pub fn rank_candidates_v2(req: &RankRequestV2) -> RankResultV2 {
    if req.limit == 0 {
        return RankResultV2 {
            picks: Vec::new(),
            needs_more: false,
        };
    }

    let mut pool = build_pool(req);
    let mut rng = SplitMix64::new(req.seed.unwrap_or(0x9E37_79B9_7F4A_7C15));
    let lambda = clamp_lambda(req.lambda);
    let exploration = clamp_exploration(req.exploration);
    let mut chosen: Vec<PoolEntry> = Vec::new();
    let mut picks: Vec<PickV2> = Vec::new();

    while picks.len() < req.limit && !pool.is_empty() {
        let eligible: Vec<usize> = (0..pool.len())
            .filter(|&position| caps_allow(&pool[position], &chosen, req))
            .collect();
        if eligible.is_empty() {
            // Caps are hard: report a short list so the caller fetches more
            // variety instead of filling with repeats.
            break;
        }

        let explore = exploration > 0.0 && eligible.len() > 1 && rng.next_f64() < exploration;
        let position = if explore {
            explore_pick(&mut rng, &pool, &eligible)
        } else {
            mmr_pick(&pool, &eligible, &chosen, lambda)
        };

        let entry = pool.remove(position);
        picks.push(pick_from(&entry, explore));
        chosen.push(entry);
    }

    RankResultV2 {
        needs_more: picks.len() < req.limit,
        picks,
    }
}

fn explore_pick(rng: &mut SplitMix64, pool: &[PoolEntry], eligible: &[usize]) -> usize {
    let mut ranked = eligible.to_vec();
    ranked.sort_by(|&a, &b| pool[b].relevance.total_cmp(&pool[a].relevance));
    let quartile = ranked.len().div_ceil(4).max(1);
    ranked[rng.below(quartile)]
}

fn mmr_pick(pool: &[PoolEntry], eligible: &[usize], chosen: &[PoolEntry], lambda: f64) -> usize {
    let mut best: Option<(usize, f64)> = None;
    for &position in eligible {
        let mut redundancy = 0.0f64;
        for item in chosen {
            redundancy = redundancy.max(cosine(&pool[position].vector, &item.vector));
        }
        let score = lambda * pool[position].relevance - (1.0 - lambda) * redundancy.max(0.0);
        if best.is_none_or(|(_, best_score)| score > best_score) {
            best = Some((position, score));
        }
    }
    best.map(|(position, _)| position).unwrap_or(0)
}
