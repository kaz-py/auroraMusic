//! Offline DJ evaluation: compares ranker v1 and v2 on a JSON fixture.
//!
//! Usage:
//! `cargo run -p aurora_ai_dj --example dj_eval -- <fixture.json>`

use std::env;
use std::fs;
use std::path::PathBuf;

use aurora_ai_dj::eval::{evaluate_json, EvalMetrics, EvalReport};

fn print_row(label: &str, metrics: &EvalMetrics) {
    println!(
        "{label:<4} {:>7.3} {:>8.3} {:>8.3} {:>9.3} {:>8.3}",
        metrics.hit_rate_at_20,
        metrics.vetoed_artist_share,
        metrics.skipped_artist_share,
        metrics.unrelated_share,
        metrics.diversity,
    );
}

fn print_report(report: &EvalReport) {
    println!(
        "fixture: {} tracks, {} hidden completed plays, top 20",
        report.pool_size, report.hidden_count
    );
    println!(
        "{:<4} {:>7} {:>8} {:>8} {:>9} {:>8}",
        "", "hit@20", "vetoed", "skipped", "unrelated", "diversity"
    );
    print_row("v1", &report.v1);
    print_row("v2", &report.v2);
}

fn main() {
    let path = env::args().nth(1).map(PathBuf::from).unwrap_or_else(|| {
        PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("tests/fixtures/synthetic.json")
    });
    let json = fs::read_to_string(&path).unwrap_or_else(|error| {
        eprintln!("cannot read {}: {error}", path.display());
        std::process::exit(1);
    });
    let report = evaluate_json(&json).unwrap_or_else(|error| {
        eprintln!("invalid fixture {}: {error}", path.display());
        std::process::exit(1);
    });
    print_report(&report);
}
