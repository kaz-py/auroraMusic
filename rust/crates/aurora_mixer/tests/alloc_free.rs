//! Proves that [`MixerCore::render`] allocates nothing.
//!
//! This file intentionally contains a single test: the counting allocator is
//! process-wide, so no other test may run alongside the measurement.

use std::alloc::{GlobalAlloc, Layout, System};
use std::sync::atomic::{AtomicUsize, Ordering};
use std::sync::Arc;

use aurora_mixer::{Deck, DeckId, MixControl, MixerCore};

struct CountingAllocator;

static ALLOCATIONS: AtomicUsize = AtomicUsize::new(0);

// SAFETY: every method forwards to `System` unchanged, only adding a counter.
// Implementing `GlobalAlloc` requires `unsafe`; it is test-only and the crate
// itself contains no unsafe code.
unsafe impl GlobalAlloc for CountingAllocator {
    unsafe fn alloc(&self, layout: Layout) -> *mut u8 {
        ALLOCATIONS.fetch_add(1, Ordering::Relaxed);
        System.alloc(layout)
    }

    unsafe fn dealloc(&self, pointer: *mut u8, layout: Layout) {
        System.dealloc(pointer, layout)
    }

    unsafe fn alloc_zeroed(&self, layout: Layout) -> *mut u8 {
        ALLOCATIONS.fetch_add(1, Ordering::Relaxed);
        System.alloc_zeroed(layout)
    }

    unsafe fn realloc(&self, pointer: *mut u8, layout: Layout, new_size: usize) -> *mut u8 {
        ALLOCATIONS.fetch_add(1, Ordering::Relaxed);
        System.realloc(pointer, layout, new_size)
    }
}

#[global_allocator]
static GLOBAL: CountingAllocator = CountingAllocator;

#[test]
fn render_does_not_allocate() {
    let sample_rate = 48_000;
    let deck_a = Deck::new(DeckId::A, sample_rate);
    let deck_b = Deck::new(DeckId::B, sample_rate);
    let control = Arc::new(MixControl::new());
    let mut core = MixerCore::new(sample_rate, &deck_a, &deck_b, control).expect("core");
    let mut buffer = vec![0.0f32; 1024 * 2];

    // Warm up any one-time state (there is none by design, but this keeps the
    // measurement about the steady-state callback).
    core.render(&mut buffer);
    let before = ALLOCATIONS.load(Ordering::Relaxed);
    for _ in 0..100 {
        core.render(&mut buffer);
    }
    let after = ALLOCATIONS.load(Ordering::Relaxed);
    assert_eq!(after, before, "render allocated {} times", after - before);
    assert!(buffer.iter().all(|sample| *sample == 0.0));
}
