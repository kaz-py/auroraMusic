//! Master output recording to WAV.
//!
//! The audio callback pushes into a small ring; a writer thread drains it into
//! a `hound` WAV file. Opus is not implemented in v1, so [`RecordFormat`] only
//! has WAV.

use std::path::Path;
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::sync::{mpsc, Arc, Mutex};
use std::thread::{self, JoinHandle};
use std::time::Duration;

use hound::{SampleFormat, WavSpec, WavWriter};
use rtrb::{Consumer, Producer, RingBuffer};

use crate::error::MixError;

/// Recording container.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum RecordFormat {
    /// 32-bit float stereo WAV.
    Wav,
}

/// Seconds of audio buffered between the callback and the writer thread.
const RECORD_RING_SECONDS: f64 = 2.0;
/// Samples drained per writer pass.
const WRITE_CHUNK: usize = 4096;
/// Writer sleep when the ring is empty.
const WRITE_RETRY: Duration = Duration::from_millis(2);
const CHANNELS: u16 = 2;

/// Shared side of a recording, pushed from the audio callback.
pub struct RecorderShared {
    producer: Mutex<Option<Producer<f32>>>,
    finished: AtomicBool,
}

impl RecorderShared {
    /// Non-blocking push; drops samples only if the writer cannot keep up.
    pub fn push(&self, samples: &[f32]) {
        let Ok(mut guard) = self.producer.try_lock() else {
            return;
        };
        let Some(producer) = guard.as_mut() else {
            return;
        };
        if samples.is_empty() {
            return;
        }
        let available = producer.slots().min(samples.len());
        if available == 0 {
            return;
        }
        let Ok(mut chunk) = producer.write_chunk(available) else {
            return;
        };
        let (first, second) = chunk.as_mut_slices();
        let first_len = first.len();
        first.copy_from_slice(&samples[..first_len]);
        second.copy_from_slice(&samples[first_len..first_len + second.len()]);
        chunk.commit_all();
    }

    /// Stops accepting samples; the writer thread drains and finalises.
    pub fn finish(&self) {
        if let Ok(mut guard) = self.producer.lock() {
            *guard = None;
        }
        self.finished.store(true, Ordering::Release);
    }

    pub fn is_finished(&self) -> bool {
        self.finished.load(Ordering::Acquire)
    }
}

/// Owner of a running recording.
pub struct Recorder {
    shared: Arc<RecorderShared>,
    thread: Option<JoinHandle<Result<(), String>>>,
}

impl Recorder {
    /// Starts writing the master output at `sample_rate` to `path`.
    pub fn start(
        path: impl AsRef<Path>,
        format: RecordFormat,
        sample_rate: u32,
        frames_written: Arc<AtomicU64>,
    ) -> Result<Self, MixError> {
        let path = match format {
            RecordFormat::Wav => path.as_ref().to_path_buf(),
        };
        let capacity = (sample_rate as f64 * RECORD_RING_SECONDS * CHANNELS as f64) as usize;
        let (producer, consumer) = RingBuffer::<f32>::new(capacity.max(8));
        let shared = Arc::new(RecorderShared {
            producer: Mutex::new(Some(producer)),
            finished: AtomicBool::new(false),
        });
        let (ready_tx, ready_rx) = mpsc::channel::<Result<(), String>>();
        let writer_shared = Arc::clone(&shared);
        let thread = thread::Builder::new()
            .name("aurora-mixer-recorder".into())
            .spawn(move || {
                write_loop(
                    path,
                    sample_rate,
                    consumer,
                    writer_shared,
                    frames_written,
                    ready_tx,
                )
            })
            .map_err(|error| MixError::Recording(error.to_string()))?;
        match ready_rx.recv() {
            Ok(Ok(())) => Ok(Self {
                shared,
                thread: Some(thread),
            }),
            Ok(Err(error)) => {
                let _ = thread.join();
                Err(MixError::Recording(error))
            }
            Err(_) => Err(MixError::Recording("recorder thread stopped".into())),
        }
    }

    pub fn shared(&self) -> Arc<RecorderShared> {
        Arc::clone(&self.shared)
    }

    /// Stops the recording and finalises the file.
    pub fn stop(mut self) -> Result<(), MixError> {
        self.shared.finish();
        let Some(thread) = self.thread.take() else {
            return Ok(());
        };
        match thread.join() {
            Ok(Ok(())) => Ok(()),
            Ok(Err(error)) => Err(MixError::Recording(error)),
            Err(_) => Err(MixError::Recording("recorder thread panicked".into())),
        }
    }
}

impl Drop for Recorder {
    fn drop(&mut self) {
        if let Some(thread) = self.thread.take() {
            self.shared.finish();
            let _ = thread.join();
        }
    }
}

fn write_loop(
    path: std::path::PathBuf,
    sample_rate: u32,
    mut consumer: Consumer<f32>,
    shared: Arc<RecorderShared>,
    frames_written: Arc<AtomicU64>,
    ready: mpsc::Sender<Result<(), String>>,
) -> Result<(), String> {
    let spec = WavSpec {
        channels: CHANNELS,
        sample_rate,
        bits_per_sample: 32,
        sample_format: SampleFormat::Float,
    };
    let mut writer = match WavWriter::create(&path, spec) {
        Ok(writer) => writer,
        Err(error) => {
            let _ = ready.send(Err(error.to_string()));
            return Err(error.to_string());
        }
    };
    if ready.send(Ok(())).is_err() {
        return Ok(());
    }
    let result = drain(&mut consumer, &shared, &frames_written, &mut writer);
    writer.finalize().map_err(|error| error.to_string())?;
    result
}

fn drain(
    consumer: &mut Consumer<f32>,
    shared: &RecorderShared,
    frames_written: &AtomicU64,
    writer: &mut WavWriter<std::io::BufWriter<std::fs::File>>,
) -> Result<(), String> {
    loop {
        let mut wrote = false;
        loop {
            let available = consumer.slots().min(WRITE_CHUNK);
            if available == 0 {
                break;
            }
            let Ok(chunk) = consumer.read_chunk(available) else {
                break;
            };
            let (first, second) = chunk.as_slices();
            for &sample in first.iter().chain(second.iter()) {
                writer
                    .write_sample(sample)
                    .map_err(|error| error.to_string())?;
            }
            let count = first.len() + second.len();
            chunk.commit_all();
            frames_written.fetch_add((count / CHANNELS as usize) as u64, Ordering::Relaxed);
            wrote = true;
        }
        if shared.is_finished() && consumer.is_empty() {
            return Ok(());
        }
        if !wrote {
            thread::sleep(WRITE_RETRY);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn writes_a_float_wav_and_counts_frames() {
        let directory = tempfile::tempdir().expect("tempdir");
        let path = directory.path().join("mix.wav");
        let frames = Arc::new(AtomicU64::new(0));
        let recorder = Recorder::start(&path, RecordFormat::Wav, 8_000, Arc::clone(&frames))
            .expect("recorder");
        recorder.shared().push(&[0.5, -0.5, 0.25, -0.25]);
        recorder.shared().push(&[0.125, -0.125]);
        recorder.stop().expect("stop");
        let reader = hound::WavReader::open(&path).expect("open");
        let spec = reader.spec();
        assert_eq!(spec.channels, 2);
        assert_eq!(spec.sample_format, SampleFormat::Float);
        assert_eq!(spec.bits_per_sample, 32);
        assert_eq!(reader.len(), 6);
        assert_eq!(frames.load(Ordering::Relaxed), 3);
    }
}
