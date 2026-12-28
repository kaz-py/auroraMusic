//! Source validation and opening.
//!
//! Project rule: a YouTube (or any remote) URL must never reach the decoder
//! directly. Only local files and loopback HTTP proxy URLs are accepted.

use std::fs::File;
use std::path::Path;
use std::sync::atomic::AtomicBool;
use std::sync::Arc;

use aurora_playback::{HttpSource, MediaSource, PcmStream};

use crate::error::MixError;

const LOOPBACK_HOSTS: [&str; 3] = ["127.0.0.1", "localhost", "::1"];

/// Where a deck source comes from.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SourceKind {
    /// A local filesystem path.
    File,
    /// An `http://` or `https://` URL whose host is a loopback address.
    LoopbackHttp,
}

/// Validated description of a deck source.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SourceSpec {
    input: String,
    extension: Option<String>,
    kind: SourceKind,
}

/// Checks that `input` may be handed to the decoder and says what it is.
pub fn validate_source(input: &str) -> Result<SourceKind, MixError> {
    if input.trim().is_empty() {
        return Err(MixError::InvalidSource("empty source".into()));
    }
    let lower = input.to_ascii_lowercase();
    if lower.starts_with("http://") || lower.starts_with("https://") {
        validate_loopback_url(input)?;
        return Ok(SourceKind::LoopbackHttp);
    }
    if lower.starts_with("ftp://") || lower.starts_with("rtsp://") || lower.contains("://") {
        return Err(MixError::InvalidSource(
            "only local files and loopback HTTP URLs are supported".into(),
        ));
    }
    Ok(SourceKind::File)
}

/// Returns the host part of a loopback HTTP URL, rejecting everything else.
fn validate_loopback_url(url: &str) -> Result<(), MixError> {
    let (_, rest) = url
        .split_once("://")
        .ok_or_else(|| MixError::InvalidSource("missing scheme".into()))?;
    let authority_end = rest.find(['/', '?', '#']).unwrap_or(rest.len());
    let authority = &rest[..authority_end];
    if authority.is_empty() {
        return Err(MixError::InvalidSource("missing host".into()));
    }
    if authority.contains('@') {
        return Err(MixError::InvalidSource(
            "credentials in the URL are not allowed".into(),
        ));
    }
    let host = if let Some(stripped) = authority.strip_prefix('[') {
        stripped
            .split(']')
            .next()
            .ok_or_else(|| MixError::InvalidSource("malformed IPv6 host".into()))?
    } else {
        match authority.rsplit_once(':') {
            Some((host, port)) if port.chars().all(|c| c.is_ascii_digit()) => host,
            _ => authority,
        }
    };
    if LOOPBACK_HOSTS
        .iter()
        .any(|candidate| host.eq_ignore_ascii_case(candidate))
    {
        Ok(())
    } else {
        Err(MixError::InvalidSource(format!(
            "host '{host}' is not loopback; route URLs through the local audio proxy"
        )))
    }
}

impl SourceSpec {
    /// Validates `input` and remembers the extension used as a decoder hint.
    pub fn parse(input: &str) -> Result<Self, MixError> {
        let kind = validate_source(input)?;
        let extension = match kind {
            SourceKind::File => Path::new(input)
                .extension()
                .and_then(|value| value.to_str())
                .map(|value| value.to_ascii_lowercase()),
            SourceKind::LoopbackHttp => None,
        };
        Ok(Self {
            input: input.to_string(),
            extension,
            kind,
        })
    }

    /// Opens a decoded stereo stream at `out_rate`, starting at `start_secs`.
    pub fn open(&self, out_rate: u32, start_secs: f64) -> Result<PcmStream, MixError> {
        let (source, broken): (Box<dyn MediaSource>, Option<Arc<AtomicBool>>) = match self.kind {
            SourceKind::LoopbackHttp => {
                let (http, broken) = HttpSource::open(&self.input, Vec::new())
                    .map_err(|error| MixError::Io(error.to_string()))?;
                (Box::new(http), Some(broken))
            }
            SourceKind::File => {
                let file = File::open(&self.input)
                    .map_err(|error| MixError::Io(format!("{}: {error}", self.input)))?;
                (Box::new(file), None)
            }
        };
        PcmStream::open(
            source,
            self.extension.as_deref(),
            out_rate,
            start_secs,
            broken,
        )
        .map_err(MixError::from)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn loopback_http_urls_are_accepted() {
        for url in [
            "http://127.0.0.1:8080/audio",
            "http://localhost:9000/a.mp3",
            "https://127.0.0.1/stream",
            "http://[::1]:1234/track",
        ] {
            assert_eq!(validate_source(url), Ok(SourceKind::LoopbackHttp), "{url}");
        }
    }

    #[test]
    fn remote_and_malformed_urls_are_rejected() {
        for url in [
            "http://192.168.1.10:8080/audio",
            "http://example.com/audio",
            "https://youtube.com/watch?v=x",
            "http://127.0.0.1.evil.com/audio",
            "http://user@127.0.0.1/audio",
            "ftp://127.0.0.1/audio",
        ] {
            assert!(validate_source(url).is_err(), "{url}");
        }
    }

    #[test]
    fn local_paths_are_files_and_carry_their_extension() {
        let spec = SourceSpec::parse("/music/Track.FLAC").expect("local path");
        assert_eq!(spec.kind, SourceKind::File);
        assert_eq!(spec.extension.as_deref(), Some("flac"));
    }
}
