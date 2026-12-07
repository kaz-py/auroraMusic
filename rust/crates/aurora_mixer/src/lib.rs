//! Two-deck live mixer engine for Aurora Music (desktop).
//!
//! The crate is split into a real-time core ([`MixerCore::render`]) and a
//! device driver ([`Mixer`]). Decoding, tempo resampling, BPM/waveform analysis
//! and recording all happen off the audio callback; the callback only reads
//! pre-allocated buffers and lock-free rings. This separation lets tests render
//! audio without any hardware.
//!
//! Sources are local files or loopback HTTP URLs (`http://127.0.0.1:<port>/…`).
//! Remote hosts are rejected so a YouTube/googlevideo URL can never reach the
//! decoder directly.

mod analysis;
pub mod bpm;
mod control;
mod core;
pub mod crossfader;
mod deck;
mod deck_state;
mod decoder;
mod device;
pub mod eq3;
mod error;
mod mixer;
mod recorder;
mod snapshot;
mod source;
mod sync;
mod tempo;
mod transport;
mod waveform;

pub use control::{db_to_linear, MixControl};
pub use core::MixerCore;
pub use crossfader::{gains as crossfader_gains, CrossfaderCurve};
pub use deck::{Deck, DeckId, LoadInfo};
pub use device::{default_rate, DeviceHandle};
pub use eq3::{Eq3, EqBandKind};
pub use error::MixError;
pub use mixer::Mixer;
pub use recorder::{RecordFormat, Recorder};
pub use snapshot::{DeckSnapshot, MixerSnapshot};
pub use source::{validate_source, SourceKind};
pub use sync::SyncReport;
pub use tempo::TempoResampler;
pub use waveform::{WaveformPoint, WAVEFORM_POINTS};
