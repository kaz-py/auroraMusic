//! Decoder thread for one deck: reads the source, applies tempo resampling and
//! pushes interleaved stereo frames into the deck ring.

use std::sync::atomic::Ordering;
use std::sync::mpsc::Receiver;
use std::sync::Arc;
use std::thread;
use std::time::Duration;

use aurora_playback::PcmStream;
use rtrb::Producer;

use crate::deck_state::DeckShared;
use crate::error::MixError;
use crate::source::SourceSpec;
use crate::tempo::TempoResampler;
use crate::transport::Transport;

/// Sleep while the ring is full, so the decoder never spins.
const RING_RETRY: Duration = Duration::from_millis(2);
/// Smallest tempo change that triggers a resampler update.
const TEMPO_EPSILON: f32 = 1e-4;

enum PushOutcome {
    Completed,
    Stop,
    Restart,
}

pub(crate) fn run_decoder(
    shared: Arc<DeckShared>,
    spec: SourceSpec,
    receiver: Receiver<Transport>,
    mut producer: Producer<f32>,
    mut stream: PcmStream,
) -> Producer<f32> {
    let mut tempo = TempoResampler::new();
    let mut chunk: Vec<f32> = Vec::new();
    let mut resampled: Vec<f32> = Vec::new();
    loop {
        while let Ok(command) = receiver.try_recv() {
            match command {
                Transport::Stop => {
                    shared.decoder_done.store(true, Ordering::Release);
                    return producer;
                }
                Transport::Seek(secs) => match spec.open(shared.sample_rate, secs) {
                    Ok(new_stream) => {
                        stream = new_stream;
                        tempo.reset();
                        shared.decoder_done.store(false, Ordering::Release);
                    }
                    Err(error) => return fail(&shared, producer, error),
                },
            }
        }
        if shared.stop.load(Ordering::Acquire) {
            shared.decoder_done.store(true, Ordering::Release);
            return producer;
        }
        let generation = shared.generation();
        let target = shared.tempo();
        if (target - tempo.tempo()).abs() > TEMPO_EPSILON {
            if let Err(error) = tempo.set_tempo(target) {
                return fail(&shared, producer, error);
            }
        }
        chunk.clear();
        let more = match stream.next_chunk(&mut chunk) {
            Ok(more) => more,
            Err(error) => return fail(&shared, producer, MixError::from(error)),
        };
        if tempo.tempo() != 1.0 {
            resampled.clear();
            if let Err(error) = tempo.process(&chunk, &mut resampled) {
                return fail(&shared, producer, error);
            }
            match push_samples(&shared, &mut producer, &resampled, generation) {
                PushOutcome::Completed => {}
                PushOutcome::Stop => {
                    shared.decoder_done.store(true, Ordering::Release);
                    return producer;
                }
                PushOutcome::Restart => continue,
            }
            if !more {
                resampled.clear();
                if let Err(error) = tempo.flush(&mut resampled) {
                    return fail(&shared, producer, error);
                }
                match push_samples(&shared, &mut producer, &resampled, generation) {
                    PushOutcome::Stop => {
                        shared.decoder_done.store(true, Ordering::Release);
                        return producer;
                    }
                    PushOutcome::Restart => continue,
                    PushOutcome::Completed => {}
                }
            }
        } else {
            match push_samples(&shared, &mut producer, &chunk, generation) {
                PushOutcome::Completed => {}
                PushOutcome::Stop => {
                    shared.decoder_done.store(true, Ordering::Release);
                    return producer;
                }
                PushOutcome::Restart => continue,
            }
        }
        if !more {
            break;
        }
    }
    shared.decoder_done.store(true, Ordering::Release);
    producer
}

fn fail(shared: &DeckShared, producer: Producer<f32>, error: MixError) -> Producer<f32> {
    if let Ok(mut slot) = shared.error.lock() {
        *slot = Some(error.to_string());
    }
    shared.decoder_done.store(true, Ordering::Release);
    producer
}

fn push_samples(
    shared: &DeckShared,
    producer: &mut Producer<f32>,
    samples: &[f32],
    generation: u64,
) -> PushOutcome {
    // Wait until the core has drained the previous generation. Without this,
    // a drain would throw away audio decoded between a load/seek and the next
    // render callback (especially when the whole track fits in the ring).
    while !shared.generation_acknowledged(generation) {
        if shared.stop.load(Ordering::Acquire) {
            return PushOutcome::Stop;
        }
        if shared.generation() != generation {
            return PushOutcome::Restart;
        }
        thread::sleep(RING_RETRY);
    }
    let mut offset = 0;
    while offset < samples.len() {
        if shared.stop.load(Ordering::Acquire) {
            return PushOutcome::Stop;
        }
        if shared.generation() != generation {
            return PushOutcome::Restart;
        }
        let room = producer.slots().min(samples.len() - offset);
        if room == 0 {
            thread::sleep(RING_RETRY);
            continue;
        }
        let Ok(mut chunk) = producer.write_chunk(room) else {
            thread::sleep(RING_RETRY);
            continue;
        };
        let (first, second) = chunk.as_mut_slices();
        let first_len = first.len();
        first.copy_from_slice(&samples[offset..offset + first_len]);
        second.copy_from_slice(&samples[offset + first_len..offset + first_len + second.len()]);
        chunk.commit_all();
        offset += room;
    }
    PushOutcome::Completed
}
