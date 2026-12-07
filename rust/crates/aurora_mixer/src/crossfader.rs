//! Crossfader curves.
//!
//! Positions run from `-1.0` (deck A only) through `0.0` (both) to `+1.0`
//! (deck B only). [`curves`] returns both channel gains for a position.

/// Shape of the fader transition.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub enum CrossfaderCurve {
    /// Each deck fades linearly; the sum of gains is constant.
    #[default]
    Linear,
    /// Equal-power (cosine/sine) curve; the sum of squared gains is constant.
    ConstantPower,
    /// Hard switch at the centre, with no intermediate mix.
    Cut,
}

impl CrossfaderCurve {
    pub const fn from_u8(value: u8) -> Self {
        match value {
            1 => CrossfaderCurve::ConstantPower,
            2 => CrossfaderCurve::Cut,
            _ => CrossfaderCurve::Linear,
        }
    }

    pub const fn as_u8(self) -> u8 {
        match self {
            CrossfaderCurve::Linear => 0,
            CrossfaderCurve::ConstantPower => 1,
            CrossfaderCurve::Cut => 2,
        }
    }
}

/// Channel gains `(deck_a, deck_b)` for a position in `[-1.0, 1.0]`.
pub fn gains(position: f32, curve: CrossfaderCurve) -> (f32, f32) {
    let position = position.clamp(-1.0, 1.0);
    match curve {
        CrossfaderCurve::Linear => (0.5 * (1.0 - position), 0.5 * (1.0 + position)),
        CrossfaderCurve::ConstantPower => {
            let angle = (position + 1.0) * std::f32::consts::FRAC_PI_4;
            (angle.cos(), angle.sin())
        }
        CrossfaderCurve::Cut => {
            if position <= 0.0 {
                (1.0, 0.0)
            } else {
                (0.0, 1.0)
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn assert_close(actual: f32, expected: f32) {
        assert!((actual - expected).abs() < 1e-6, "{actual} != {expected}");
    }

    #[test]
    fn linear_curve_endpoints_and_centre() {
        assert_eq!(gains(-1.0, CrossfaderCurve::Linear), (1.0, 0.0));
        assert_eq!(gains(0.0, CrossfaderCurve::Linear), (0.5, 0.5));
        assert_eq!(gains(1.0, CrossfaderCurve::Linear), (0.0, 1.0));
    }

    #[test]
    fn constant_power_endpoints_and_power_sum() {
        let (a, b) = gains(-1.0, CrossfaderCurve::ConstantPower);
        assert_close(a, 1.0);
        assert_close(b, 0.0);
        let (a, b) = gains(1.0, CrossfaderCurve::ConstantPower);
        assert_close(a, 0.0);
        assert_close(b, 1.0);
        for position in [-1.0, -0.5, 0.0, 0.25, 1.0] {
            let (a, b) = gains(position, CrossfaderCurve::ConstantPower);
            assert_close(a * a + b * b, 1.0);
        }
    }

    #[test]
    fn cut_curve_switches_sharply_at_the_centre() {
        assert_eq!(gains(-1.0, CrossfaderCurve::Cut), (1.0, 0.0));
        assert_eq!(gains(0.0, CrossfaderCurve::Cut), (1.0, 0.0));
        assert_eq!(gains(1.0, CrossfaderCurve::Cut), (0.0, 1.0));
    }

    #[test]
    fn positions_are_clamped() {
        assert_eq!(gains(-4.0, CrossfaderCurve::Linear), (1.0, 0.0));
        assert_eq!(gains(4.0, CrossfaderCurve::Linear), (0.0, 1.0));
    }
}
