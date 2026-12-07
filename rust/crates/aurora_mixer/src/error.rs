//! Errors returned by the mixer API.

use std::fmt;

/// Everything that can go wrong while controlling the mixer.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum MixError {
    /// The source is not a local file or a loopback HTTP proxy URL.
    InvalidSource(String),
    /// An operation needs a deck that has not been loaded.
    NotLoaded,
    /// A tempo ratio outside the allowed ±8 % range.
    OutOfRange(String),
    /// The stream could not be opened or decoded.
    Open(String),
    /// Filesystem, HTTP or thread failure.
    Io(String),
    /// The recorder could not be started or finalised.
    Recording(String),
}

impl fmt::Display for MixError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            MixError::InvalidSource(message) => write!(f, "invalid source: {message}"),
            MixError::NotLoaded => f.write_str("deck is not loaded"),
            MixError::OutOfRange(message) => write!(f, "out of range: {message}"),
            MixError::Open(message) => write!(f, "could not open source: {message}"),
            MixError::Io(message) => write!(f, "io error: {message}"),
            MixError::Recording(message) => write!(f, "recording error: {message}"),
        }
    }
}

impl std::error::Error for MixError {}

impl From<std::io::Error> for MixError {
    fn from(error: std::io::Error) -> Self {
        MixError::Io(error.to_string())
    }
}

impl From<aurora_playback::OpenError> for MixError {
    fn from(error: aurora_playback::OpenError) -> Self {
        MixError::Open(error.to_string())
    }
}
