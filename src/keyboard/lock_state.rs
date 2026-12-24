//! Remote lock-key state (CapsLock / NumLock / ScrollLock).
//!
//! The controller mirrors the *controlled* side's lock state instead of its
//! own. Lock keys pressed on the controller are forwarded to the peer and
//! swallowed locally (unless the user opts into syncing the local lock keys),
//! so the local OS state no longer describes what the remote sees:
//!
//! * letter / numpad keys are tagged with the lock modifiers the peer should
//!   apply, taken from the synced remote state;
//! * the toolbar / keyboard menu can show the peer's Caps/Num/Scroll state.
//!
//! The peer broadcasts its state through `Misc::lock_state`. Until the first
//! broadcast arrives (older peers never send it) the state is "unknown" and
//! callers fall back to the local OS state, preserving the old behaviour.
//!
//! Bit layout of the lock-mode mask matches Flutter's
//! `InputModel._buildLockModes` / `keyboard::parse_add_lock_modes_modifiers`:
//! bit 1 = CapsLock, bit 2 = NumLock, bit 3 = ScrollLock.

use std::sync::atomic::{AtomicBool, AtomicI32, AtomicUsize, Ordering};
use std::sync::Mutex;

pub const CAPS_LOCK_BIT: i32 = 1 << 1;
pub const NUM_LOCK_BIT: i32 = 1 << 2;
pub const SCROLL_LOCK_BIT: i32 = 1 << 3;

static REMOTE_LOCK_MODES: AtomicI32 = AtomicI32::new(0);
static REMOTE_LOCK_KNOWN: AtomicBool = AtomicBool::new(false);
static INPUT_IN_PROGRESS: AtomicUsize = AtomicUsize::new(0);

/// Lock keys currently held down, used to ignore auto-repeat so the optimistic
/// toggle flips the state exactly once per physical press.
static LOCK_KEYS_DOWN: Mutex<u32> = Mutex::new(0);

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum LockKey {
    Caps,
    Num,
    Scroll,
}

impl LockKey {
    pub fn from_rdev_key(key: &rdev::Key) -> Option<Self> {
        match key {
            rdev::Key::CapsLock => Some(Self::Caps),
            rdev::Key::NumLock => Some(Self::Num),
            rdev::Key::ScrollLock => Some(Self::Scroll),
            _ => None,
        }
    }

    fn down_bit(self) -> u32 {
        match self {
            Self::Caps => 1 << 0,
            Self::Num => 1 << 1,
            Self::Scroll => 1 << 2,
        }
    }

    fn lock_mode_bit(self) -> i32 {
        match self {
            Self::Caps => CAPS_LOCK_BIT,
            Self::Num => NUM_LOCK_BIT,
            Self::Scroll => SCROLL_LOCK_BIT,
        }
    }
}

/// Lock keys are forwarded to the peer in modes that send key codes rather
/// than translated characters (Map and Legacy). Translate mode types
/// characters generated locally, so lock keys must keep acting locally.
pub fn is_lock_key_forwarded_mode(keyboard_mode: &str) -> bool {
    !keyboard_mode.eq_ignore_ascii_case("translate")
}

/// Stores the lock state broadcast by the controlled side.
pub fn set_remote_lock_state(caps_lock: bool, num_lock: bool, scroll_lock: bool) {
    let mut modes = 0;
    if caps_lock {
        modes |= CAPS_LOCK_BIT;
    }
    if num_lock {
        modes |= NUM_LOCK_BIT;
    }
    if scroll_lock {
        modes |= SCROLL_LOCK_BIT;
    }
    REMOTE_LOCK_MODES.store(modes, Ordering::SeqCst);
    REMOTE_LOCK_KNOWN.store(true, Ordering::SeqCst);
}

/// Forgets the remote lock state, e.g. when a session closes.
pub fn clear_remote_lock_state() {
    REMOTE_LOCK_KNOWN.store(false, Ordering::SeqCst);
    REMOTE_LOCK_MODES.store(0, Ordering::SeqCst);
    *LOCK_KEYS_DOWN.lock().unwrap() = 0;
}

/// The peer's lock-mode mask, or `None` when the peer never reported it.
pub fn remote_lock_modes() -> Option<i32> {
    REMOTE_LOCK_KNOWN
        .load(Ordering::SeqCst)
        .then(|| REMOTE_LOCK_MODES.load(Ordering::SeqCst))
}

/// The peer's NumLock state, or `None` when unknown.
pub fn remote_num_lock() -> Option<bool> {
    remote_lock_modes().map(|modes| modes & NUM_LOCK_BIT != 0)
}

/// Tracks a forwarded lock key and flips the mirrored state optimistically so
/// the very next keystroke already uses the new state, before the peer's
/// broadcast confirms it.
pub fn on_lock_key_event(key: LockKey, down: bool) {
    let bit = key.down_bit();
    let mut down_keys = LOCK_KEYS_DOWN.lock().unwrap();
    if down {
        if *down_keys & bit != 0 {
            // Auto-repeat of a held lock key: do not toggle again.
            return;
        }
        *down_keys |= bit;
        if REMOTE_LOCK_KNOWN.load(Ordering::SeqCst) {
            REMOTE_LOCK_MODES.fetch_xor(key.lock_mode_bit(), Ordering::SeqCst);
        }
    } else {
        *down_keys &= !bit;
    }
}

/// Marks the server's key-injection window. `LockModesHandler` briefly toggles
/// the local lock keys while injecting a key; the lock-state poller must not
/// observe (and broadcast) those transient states.
pub struct InputInProgressGuard;

impl InputInProgressGuard {
    pub fn enter() -> Self {
        INPUT_IN_PROGRESS.fetch_add(1, Ordering::SeqCst);
        Self
    }
}

impl Drop for InputInProgressGuard {
    fn drop(&mut self) {
        INPUT_IN_PROGRESS.fetch_sub(1, Ordering::SeqCst);
    }
}

pub fn is_input_in_progress() -> bool {
    INPUT_IN_PROGRESS.load(Ordering::SeqCst) > 0
}

#[cfg(test)]
pub(crate) static TEST_LOCK: Mutex<()> = Mutex::new(());

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn unknown_until_peer_reports() {
        let _guard = TEST_LOCK.lock().unwrap();
        clear_remote_lock_state();
        assert_eq!(remote_lock_modes(), None);
        assert_eq!(remote_num_lock(), None);
    }

    #[test]
    fn set_and_clear_remote_state() {
        let _guard = TEST_LOCK.lock().unwrap();
        clear_remote_lock_state();
        set_remote_lock_state(true, false, true);
        assert_eq!(
            remote_lock_modes(),
            Some(CAPS_LOCK_BIT | SCROLL_LOCK_BIT)
        );
        assert_eq!(remote_num_lock(), Some(false));
        clear_remote_lock_state();
        assert_eq!(remote_lock_modes(), None);
    }

    #[test]
    fn press_toggles_once_repeat_is_ignored() {
        let _guard = TEST_LOCK.lock().unwrap();
        clear_remote_lock_state();
        set_remote_lock_state(false, true, false);

        on_lock_key_event(LockKey::Caps, true);
        assert_eq!(remote_lock_modes(), Some(CAPS_LOCK_BIT | NUM_LOCK_BIT));
        // Auto-repeat while held must not flip again.
        on_lock_key_event(LockKey::Caps, true);
        assert_eq!(remote_lock_modes(), Some(CAPS_LOCK_BIT | NUM_LOCK_BIT));
        on_lock_key_event(LockKey::Caps, false);
        on_lock_key_event(LockKey::Caps, true);
        assert_eq!(remote_lock_modes(), Some(NUM_LOCK_BIT));
        on_lock_key_event(LockKey::Caps, false);

        on_lock_key_event(LockKey::Num, true);
        assert_eq!(remote_lock_modes(), Some(0));
        on_lock_key_event(LockKey::Num, false);
        clear_remote_lock_state();
    }

    #[test]
    fn optimistic_toggle_is_noop_when_state_unknown() {
        let _guard = TEST_LOCK.lock().unwrap();
        clear_remote_lock_state();
        on_lock_key_event(LockKey::Caps, true);
        assert_eq!(remote_lock_modes(), None);
        on_lock_key_event(LockKey::Caps, false);
    }
}
