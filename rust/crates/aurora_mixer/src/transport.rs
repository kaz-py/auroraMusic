//! Commands sent from the deck control handle to its decoder thread.

pub(crate) enum Transport {
    Stop,
    Seek(f64),
}
