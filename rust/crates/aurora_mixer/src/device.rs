//! CPAL output device driving [`crate::core::MixerCore::render`].
//!
//! Like `aurora_playback::device`, the `cpal::Stream` lives on its own thread
//! because it is not `Send` on every platform.

use std::sync::mpsc;
use std::thread::{self, JoinHandle};

use cpal::traits::{DeviceTrait, HostTrait, StreamTrait};
use cpal::{FromSample, SampleFormat, SizedSample};

use crate::core::MixerCore;

/// Output buffer follows the device default: low-latency enough for cueing and
/// compatible with every backend without reopening the stream.
const MIN_CALLBACK_FRAMES: usize = 16 * 1024;

/// Handle keeping the output thread and stream alive.
pub struct DeviceHandle {
    stop: Option<mpsc::Sender<()>>,
    thread: Option<JoinHandle<()>>,
}

impl Drop for DeviceHandle {
    fn drop(&mut self) {
        drop(self.stop.take());
        if let Some(thread) = self.thread.take() {
            let _ = thread.join();
        }
    }
}

fn default_device() -> Result<cpal::Device, String> {
    cpal::default_host()
        .default_output_device()
        .ok_or_else(|| "No output audio device available".to_string())
}

/// Sample rate of the default output device.
pub fn default_rate() -> Result<u32, String> {
    let config = default_device()?
        .default_output_config()
        .map_err(|error| format!("Could not read the audio configuration: {error}"))?;
    Ok(config.sample_rate().0)
}

/// Opens the default output and renders `core` in its callback.
pub fn start(core: MixerCore) -> Result<DeviceHandle, String> {
    let sample_rate = core.sample_rate();
    let (ready_tx, ready_rx) = mpsc::channel::<Result<(), String>>();
    let (stop_tx, stop_rx) = mpsc::channel::<()>();
    let thread = thread::Builder::new()
        .name("aurora-mixer-out".into())
        .spawn(move || match build(core, sample_rate) {
            Ok(stream) => {
                let _ = ready_tx.send(Ok(()));
                // Block until the handle is dropped.
                let _ = stop_rx.recv();
                drop(stream);
            }
            Err(error) => {
                let _ = ready_tx.send(Err(error));
            }
        })
        .map_err(|error| error.to_string())?;
    match ready_rx.recv() {
        Ok(Ok(())) => Ok(DeviceHandle {
            stop: Some(stop_tx),
            thread: Some(thread),
        }),
        Ok(Err(error)) => {
            let _ = thread.join();
            Err(error)
        }
        Err(_) => Err("The audio thread stopped while opening the device".into()),
    }
}

fn build(core: MixerCore, sample_rate: u32) -> Result<cpal::Stream, String> {
    let device = default_device()?;
    let supported = device
        .default_output_config()
        .map_err(|error| format!("Could not read the audio configuration: {error}"))?;
    if supported.sample_rate().0 != sample_rate {
        return Err(format!(
            "The output device runs at {} Hz but the mixer was built for {sample_rate} Hz",
            supported.sample_rate().0
        ));
    }
    let format = supported.sample_format();
    let config: cpal::StreamConfig = supported.into();
    let stream = open(&device, &config, format, core)?;
    stream
        .play()
        .map_err(|error| format!("Could not start the output device: {error}"))?;
    Ok(stream)
}

fn open(
    device: &cpal::Device,
    config: &cpal::StreamConfig,
    format: SampleFormat,
    core: MixerCore,
) -> Result<cpal::Stream, String> {
    let channels = config.channels as usize;
    let buffer_frames = match config.buffer_size {
        cpal::BufferSize::Fixed(frames) => frames as usize,
        cpal::BufferSize::Default => 0,
    };
    let mut scratch: Vec<f32> = vec![0.0; MIN_CALLBACK_FRAMES.max(buffer_frames * 2)];
    let fail = |error: cpal::StreamError| eprintln!("Aurora mixer: {error}");
    let mut core = core;
    let result = match format {
        SampleFormat::F32 => device.build_output_stream(
            config,
            move |data: &mut [f32], _| render(data, channels, &mut core, &mut scratch),
            fail,
            None,
        ),
        SampleFormat::I16 => device.build_output_stream(
            config,
            move |data: &mut [i16], _| render(data, channels, &mut core, &mut scratch),
            fail,
            None,
        ),
        SampleFormat::U16 => device.build_output_stream(
            config,
            move |data: &mut [u16], _| render(data, channels, &mut core, &mut scratch),
            fail,
            None,
        ),
        other => return Err(format!("Unsupported output sample format: {other:?}")),
    };
    result.map_err(|error| format!("Could not open the output device: {error}"))
}

fn render<T: SizedSample + FromSample<f32>>(
    data: &mut [T],
    channels: usize,
    core: &mut MixerCore,
    scratch: &mut [f32],
) {
    let frames = data.len() / channels;
    if scratch.len() < frames * 2 {
        // More frames than reserved: stay silent rather than allocate.
        data.fill(T::EQUILIBRIUM);
        return;
    }
    core.render(&mut scratch[..frames * 2]);
    for (frame, output) in data.chunks_exact_mut(channels).enumerate() {
        let left = scratch[frame * 2];
        let right = scratch[frame * 2 + 1];
        if channels == 1 {
            output[0] = T::from_sample((left + right) * 0.5);
        } else {
            output[0] = T::from_sample(left);
            output[1] = T::from_sample(right);
            output[2..].fill(T::EQUILIBRIUM);
        }
    }
}
