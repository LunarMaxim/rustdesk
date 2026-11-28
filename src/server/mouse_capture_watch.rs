use std::time::{Duration, Instant};

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(super) enum Sample {
    Unknown,
    Released,
    Candidate(usize),
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(super) enum State {
    Unknown = 0,
    Released = 1,
    Captured = 2,
}

#[derive(Default)]
pub(super) struct Watch {
    pub token: u32,
    candidate: Option<usize>,
    last: Option<(State, Instant)>,
}

impl Watch {
    pub fn subscribe(&mut self, token: u32) {
        if token != 0 && self.token != token {
            *self = Self {
                token,
                ..Self::default()
            };
        }
    }

    pub fn unsubscribe(&mut self, token: u32) {
        if self.token == token {
            *self = Self::default();
        }
    }

    pub fn update(&mut self, sample: Sample, now: Instant) -> Option<State> {
        let previous = self.candidate.take();
        let state = match sample {
            Sample::Unknown => State::Unknown,
            Sample::Released => State::Released,
            Sample::Candidate(window) => {
                self.candidate = Some(window);
                if previous == Some(window) {
                    State::Captured
                } else {
                    State::Unknown
                }
            }
        };
        if self.last.is_some_and(|(last, at)| {
            last == state && now.saturating_duration_since(at) < Duration::from_millis(250)
        }) {
            return None;
        }
        self.last = Some((state, now));
        Some(state)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn capture_requires_two_matching_samples_and_releases_immediately() {
        let mut watch = Watch::default();
        let now = Instant::now();
        assert_eq!(watch.update(Sample::Released, now), Some(State::Released));
        assert_eq!(
            watch.update(Sample::Candidate(1), now),
            Some(State::Unknown)
        );
        assert_eq!(watch.update(Sample::Candidate(2), now), None);
        assert_eq!(
            watch.update(Sample::Candidate(2), now),
            Some(State::Captured)
        );
        assert_eq!(watch.update(Sample::Candidate(2), now), None);
        assert_eq!(
            watch.update(Sample::Candidate(2), now + Duration::from_millis(250)),
            Some(State::Captured)
        );
        assert_eq!(watch.update(Sample::Unknown, now), Some(State::Unknown));
        assert_eq!(watch.update(Sample::Candidate(2), now), None);
        assert_eq!(watch.update(Sample::Released, now), Some(State::Released));
    }

    #[test]
    fn old_unsubscribe_does_not_stop_new_watch() {
        let mut watch = Watch::default();
        watch.subscribe(20);
        watch.subscribe(30);
        watch.unsubscribe(20);
        assert_eq!(watch.token, 30);
        watch.unsubscribe(30);
        assert_eq!(watch.token, 0);
    }
}
