//! Offline analysis pass run when a deck loads a source.
//!
//! Decodes the track once at a reduced rate, collecting the waveform overview
//! and the first 60 s of mono audio for BPM detection. The pass is capped so a
//! very long set cannot block the caller forever.

use crate::bpm::{detect_bpm, BpmInfo};
use crate::error::MixError;
use crate::source::SourceSpec;
use crate::waveform::{WaveformBuilder, WaveformPoint};

/// Rate used for analysis (keeps the scan cheap while preserving timing).
pub const ANALYSIS_RATE: u32 = 22_050;
/// Seconds analysed for the waveform overview (longer tracks are truncated).
pub const ANALYSIS_MAX_SECS: f64 = 900.0;
/// Seconds kept for BPM detection.
pub const BPM_WINDOW_SECS: f64 = 60.0;

/// Everything the analysis pass learned about a source.
#[derive(Debug, Clone, Default)]
pub struct Analysis {
    pub duration_secs: Option<f64>,
    pub bpm: Option<BpmInfo>,
    pub waveform: Vec<WaveformPoint>,
}

/// Decodes `spec` at [`ANALYSIS_RATE`] and analyses it.
pub fn analyse(spec: &SourceSpec) -> Result<Analysis, MixError> {
    let mut stream = spec.open(ANALYSIS_RATE, 0.0)?;
    let duration_secs = stream.duration_secs();
    let mut waveform =
        duration_secs.and_then(|duration| WaveformBuilder::new(duration, ANALYSIS_RATE as f64));
    let bpm_samples = (BPM_WINDOW_SECS * ANALYSIS_RATE as f64) as usize;
    let mut mono = Vec::with_capacity(bpm_samples);
    let max_frames = (ANALYSIS_MAX_SECS * ANALYSIS_RATE as f64) as u64;
    let mut frames = 0u64;
    let mut chunk = Vec::new();
    loop {
        chunk.clear();
        let more = stream.next_chunk(&mut chunk).map_err(MixError::from)?;
        if !chunk.is_empty() {
            let frames_in_chunk = (chunk.len() / 2) as u64;
            frames += frames_in_chunk;
            let mut mono_chunk = Vec::with_capacity(chunk.len() / 2);
            for frame in chunk.as_chunks::<2>().0 {
                mono_chunk.push((frame[0] + frame[1]) * 0.5);
            }
            if let Some(builder) = waveform.as_mut() {
                builder.push_mono(&mono_chunk);
            }
            let room = bpm_samples.saturating_sub(mono.len());
            if room > 0 {
                mono.extend_from_slice(&mono_chunk[..mono_chunk.len().min(room)]);
            }
        }
        if !more || frames >= max_frames {
            break;
        }
    }
    let duration_secs =
        duration_secs.or_else(|| (frames > 0).then_some(frames as f64 / ANALYSIS_RATE as f64));
    Ok(Analysis {
        duration_secs,
        bpm: detect_bpm(&mono, ANALYSIS_RATE as f64),
        waveform: waveform.map(WaveformBuilder::finish).unwrap_or_default(),
    })
}
