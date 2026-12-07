//! Integration tests for the real-time core: no audio hardware is used.

use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::thread::sleep;
use std::time::{Duration, Instant};

use aurora_mixer::{CrossfaderCurve, Deck, DeckId, MixControl, MixerCore};
use hound::{SampleFormat, WavSpec, WavWriter};

const RATE: u32 = 48_000;

fn write_wav(path: &Path, samples: &[f32]) {
    let spec = WavSpec {
        channels: 2,
        sample_rate: RATE,
        bits_per_sample: 32,
        sample_format: SampleFormat::Float,
    };
    let mut writer = WavWriter::create(path, spec).expect("create wav");
    for sample in samples {
        writer.write_sample(*sample).expect("write");
    }
    writer.finalize().expect("finalize");
}

fn sine(frames: usize, frequency: f32, amplitude: f32) -> Vec<f32> {
    let mut samples = Vec::with_capacity(frames * 2);
    for frame in 0..frames {
        let value =
            (2.0 * std::f32::consts::PI * frequency * frame as f32 / RATE as f32).sin() * amplitude;
        samples.push(value);
        samples.push(value);
    }
    samples
}

fn temp_wav(directory: &tempfile::TempDir, name: &str, samples: &[f32]) -> PathBuf {
    let path = directory.path().join(name);
    write_wav(&path, samples);
    path
}

fn setup() -> (tempfile::TempDir, Deck, Deck, Arc<MixControl>, MixerCore) {
    let directory = tempfile::tempdir().expect("tempdir");
    let deck_a = Deck::new(DeckId::A, RATE);
    let deck_b = Deck::new(DeckId::B, RATE);
    let control = Arc::new(MixControl::new());
    let core = MixerCore::new(RATE, &deck_a, &deck_b, Arc::clone(&control)).expect("core");
    (directory, deck_a, deck_b, control, core)
}

fn wait_buffered(core: &mut MixerCore, deck: &Deck, seconds: f32) {
    let deadline = Instant::now() + Duration::from_secs(10);
    let mut silence = vec![0.0f32; 256 * 2];
    while deck.buffered_secs() < seconds {
        core.render(&mut silence);
        assert!(
            Instant::now() < deadline,
            "deck did not buffer audio (buffered {:?})",
            deck.buffered_secs()
        );
        sleep(Duration::from_millis(5));
    }
}

#[test]
fn rendering_without_decks_outputs_silence() {
    let (_dir, _a, _b, _control, mut core) = setup();
    let mut buffer = vec![1.0f32; 512 * 2];
    core.render(&mut buffer);
    assert!(buffer.iter().all(|sample| *sample == 0.0));
    let snapshot = core.snapshot();
    assert!(!snapshot.deck_a.loaded);
    assert_eq!(snapshot.sample_rate, RATE);
}

#[test]
fn two_full_scale_decks_never_exceed_full_scale() {
    let (directory, deck_a, deck_b, control, mut core) = setup();
    let signal = sine(RATE as usize * 2, 440.0, 1.0);
    let path_a = temp_wav(&directory, "a.wav", &signal);
    let path_b = temp_wav(&directory, "b.wav", &signal);
    deck_a.load(path_a.to_str().unwrap()).expect("load a");
    deck_b.load(path_b.to_str().unwrap()).expect("load b");
    wait_buffered(&mut core, &deck_a, 1.8);
    wait_buffered(&mut core, &deck_b, 1.8);
    control.set_curve(CrossfaderCurve::ConstantPower);
    control.set_crossfader(0.0);
    control.set_master_gain_db(6.0);
    deck_a.play();
    deck_b.play();
    let mut buffer = vec![0.0f32; 512 * 2];
    let mut peak = 0.0f32;
    for _ in 0..200 {
        core.render(&mut buffer);
        for sample in &buffer {
            peak = peak.max(sample.abs());
        }
    }
    assert!(peak > 0.5, "the mix should be audible, peak {peak}");
    assert!(peak <= 1.0, "limiter let {peak} through");
    assert!(buffer.iter().all(|sample| sample.is_finite()));
}

#[test]
fn tempo_change_shortens_rendered_playback() {
    let (directory, deck_a, _deck_b, _control, mut core) = setup();
    let signal = sine(RATE as usize * 2, 440.0, 0.4);
    let path = temp_wav(&directory, "tempo.wav", &signal);
    deck_a.load(path.to_str().unwrap()).expect("load");
    deck_a.set_tempo(1.04).expect("tempo");
    wait_buffered(&mut core, &deck_a, 1.8);
    deck_a.play();
    let mut buffer = vec![0.0f32; 512 * 2];
    let mut rendered_frames = 0u64;
    let duration = deck_a.duration_secs().expect("duration");
    while deck_a.position_secs() < duration - 0.01 && rendered_frames < RATE as u64 * 4 {
        core.render(&mut buffer);
        rendered_frames += 512;
    }
    let expected = duration / 1.04 * RATE as f64;
    let error = (rendered_frames as f64 - expected).abs() / expected;
    assert!(
        error < 0.05,
        "rendered {rendered_frames}, expected {expected}"
    );
}

#[test]
fn load_reports_waveform_and_detected_tempo() {
    let (directory, deck_a, _deck_b, _control, _core) = setup();
    let mut clicks = vec![0.0f32; (RATE as f64 * 8.0) as usize * 2];
    let mut time = 0.0f64;
    let burst = (RATE as f64 * 0.02) as usize;
    while time < 8.0 {
        let start = (time * RATE as f64) as usize;
        for frame in 0..burst {
            let envelope = (-(frame as f64) / (RATE as f64 * 0.006)).exp();
            let value =
                (2.0 * std::f64::consts::PI * 1000.0 * frame as f64 / RATE as f64).sin() * envelope;
            let index = (start + frame) * 2;
            if index + 1 < clicks.len() {
                clicks[index] += (value * 0.8) as f32;
                clicks[index + 1] += (value * 0.8) as f32;
            }
        }
        time += 60.0 / 128.0;
    }
    let path = temp_wav(&directory, "clicks.wav", &clicks);
    let info = deck_a.load(path.to_str().unwrap()).expect("load");
    assert!(info.duration_secs.is_some_and(|value| value > 7.5));
    assert!(
        info.bpm.is_some_and(|bpm| (bpm - 128.0).abs() < 1.0),
        "detected {:?}",
        info.bpm
    );
    let waveform = deck_a.waveform();
    assert_eq!(waveform.len(), 1000);
    assert!(waveform.iter().any(|point| point.peak > 0.1));
}

#[test]
fn sync_matches_tempo_and_rejects_large_ratios() {
    let (directory, deck_a, deck_b, _control, core) = setup();
    let signal = sine(RATE as usize, 440.0, 0.3);
    let path = temp_wav(&directory, "sync.wav", &signal);
    deck_a.load(path.to_str().unwrap()).expect("load a");
    deck_b.load(path.to_str().unwrap()).expect("load b");
    deck_a.set_bpm(120.0, 0.0);
    deck_b.set_bpm(125.0, 0.0);
    let report = deck_b.sync_to(&deck_a).expect("sync");
    assert!((report.tempo_factor - 0.96).abs() < 1e-6);
    assert!((deck_b.tempo() - 0.96).abs() < 1e-6);
    assert!(core.sync(DeckId::A).is_ok());

    deck_a.set_bpm(100.0, 0.0);
    deck_b.set_bpm(125.0, 0.0);
    deck_b
        .set_tempo(1.0)
        .expect("reset tempo before the out-of-range attempt");
    assert!(deck_b.sync_to(&deck_a).is_err());
}
