//! Configurable modifier-key mapping for remote sessions.
//!
//! Mirrors the UU Remote model: the user picks a preset (identity or
//! Ctrl<->Meta swap) or defines a custom mapping of the local Ctrl / Alt /
//! Shift / Meta keys to any target modifier on the peer. The mapping is
//! applied when a key event leaves the controller, so it covers every
//! keyboard mode (Map / Translate / Legacy) and mouse modifier lists alike.
//!
//! The session-level `allow_swap_key` toggle keeps working and takes
//! precedence over the stored config, so existing toolbars and shortcuts are
//! unaffected.
//!
//! Config lives in `LocalConfig` under [`LOCAL_CONFIG_KEY`] as JSON:
//! `{ "preset": "none"|"swap_ctrl_meta"|"custom", "custom": {...},
//!    "sync_local_lock_keys": bool }`.

use base::message_proto::{key_event, ControlKey, KeyEvent};
use hbb_common::config::LocalConfig;
use hbb_common::protobuf::EnumOrUnknown;
use serde::{Deserialize, Serialize};
use std::sync::{Arc, RwLock};

pub const LOCAL_CONFIG_KEY: &str = "keyboard-keymap";

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ModifierKey {
    Ctrl,
    Alt,
    Shift,
    Meta,
}

impl ModifierKey {
    /// Splits a protocol modifier into its physical key group and side.
    fn group(ck: ControlKey) -> Option<(Self, bool)> {
        use ControlKey::*;
        Some(match ck {
            Control => (Self::Ctrl, false),
            RControl => (Self::Ctrl, true),
            Alt => (Self::Alt, false),
            RAlt | Option => (Self::Alt, true),
            Shift => (Self::Shift, false),
            RShift => (Self::Shift, true),
            Meta => (Self::Meta, false),
            RWin => (Self::Meta, true),
            _ => return None,
        })
    }

    fn to_control_key(self, right: bool) -> ControlKey {
        use ControlKey::*;
        match (self, right) {
            (Self::Ctrl, false) => Control,
            (Self::Ctrl, true) => RControl,
            (Self::Alt, false) => Alt,
            (Self::Alt, true) => RAlt,
            (Self::Shift, false) => Shift,
            (Self::Shift, true) => RShift,
            (Self::Meta, false) => Meta,
            (Self::Meta, true) => RWin,
        }
    }

    fn to_rdev_key(self, right: bool) -> rdev::Key {
        use rdev::Key::*;
        match (self, right) {
            (Self::Ctrl, false) => ControlLeft,
            (Self::Ctrl, true) => ControlRight,
            (Self::Alt, false) => Alt,
            (Self::Alt, true) => AltGr,
            (Self::Shift, false) => ShiftLeft,
            (Self::Shift, true) => ShiftRight,
            (Self::Meta, false) => MetaLeft,
            (Self::Meta, true) => MetaRight,
        }
    }
}

/// A complete mapping: which peer modifier each local modifier becomes.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub struct ModifierMap {
    #[serde(default = "ModifierMap::ctrl_default")]
    pub ctrl: ModifierKey,
    #[serde(default = "ModifierMap::alt_default")]
    pub alt: ModifierKey,
    #[serde(default = "ModifierMap::shift_default")]
    pub shift: ModifierKey,
    #[serde(default = "ModifierMap::meta_default")]
    pub meta: ModifierKey,
}

impl ModifierMap {
    fn ctrl_default() -> ModifierKey {
        ModifierKey::Ctrl
    }
    fn alt_default() -> ModifierKey {
        ModifierKey::Alt
    }
    fn shift_default() -> ModifierKey {
        ModifierKey::Shift
    }
    fn meta_default() -> ModifierKey {
        ModifierKey::Meta
    }

    pub fn identity() -> Self {
        Self {
            ctrl: ModifierKey::Ctrl,
            alt: ModifierKey::Alt,
            shift: ModifierKey::Shift,
            meta: ModifierKey::Meta,
        }
    }

    /// Ctrl <-> Meta, everything else unchanged. This is the classic
    /// "swap control-command key" mapping between macOS and other peers.
    pub fn swap_ctrl_meta() -> Self {
        Self {
            ctrl: ModifierKey::Meta,
            alt: ModifierKey::Alt,
            shift: ModifierKey::Shift,
            meta: ModifierKey::Ctrl,
        }
    }

    pub fn is_identity(&self) -> bool {
        *self == Self::identity()
    }

    fn target(&self, source: ModifierKey) -> ModifierKey {
        match source {
            ModifierKey::Ctrl => self.ctrl,
            ModifierKey::Alt => self.alt,
            ModifierKey::Shift => self.shift,
            ModifierKey::Meta => self.meta,
        }
    }

    /// Maps one protocol modifier, keeping its left/right side when the
    /// modifier group itself is unchanged.
    pub fn apply_control_key(&self, ck: ControlKey) -> ControlKey {
        match ModifierKey::group(ck) {
            Some((source, right)) => {
                let target = self.target(source);
                if target == source {
                    ck
                } else {
                    target.to_control_key(right)
                }
            }
            None => ck,
        }
    }
}

impl Default for ModifierMap {
    fn default() -> Self {
        Self::identity()
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, Default)]
#[serde(rename_all = "snake_case")]
pub enum KeymapPreset {
    #[default]
    None,
    SwapCtrlMeta,
    Custom,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct KeymapConfig {
    #[serde(default)]
    pub preset: KeymapPreset,
    #[serde(default)]
    pub custom: ModifierMap,
    /// When true the controller also toggles its own OS lock keys while
    /// forwarding them to the peer ("both sides switch").
    #[serde(default)]
    pub sync_local_lock_keys: bool,
}

impl Default for KeymapConfig {
    fn default() -> Self {
        Self {
            preset: KeymapPreset::None,
            custom: ModifierMap::identity(),
            sync_local_lock_keys: false,
        }
    }
}

impl KeymapConfig {
    pub fn map(&self) -> ModifierMap {
        match self.preset {
            KeymapPreset::None => ModifierMap::identity(),
            KeymapPreset::SwapCtrlMeta => ModifierMap::swap_ctrl_meta(),
            KeymapPreset::Custom => self.custom,
        }
    }
}

lazy_static::lazy_static! {
    static ref CACHE: RwLock<Option<Arc<KeymapConfig>>> = RwLock::new(None);
}

/// Current keymap config, loaded once and refreshed by [`reload_from_config`].
pub fn config() -> Arc<KeymapConfig> {
    if let Some(cached) = CACHE.read().unwrap().as_ref() {
        return cached.clone();
    }
    let loaded = Arc::new(load_from_config());
    *CACHE.write().unwrap() = Some(loaded.clone());
    loaded
}

/// Drops the cache so the next read picks up the stored config. Called by the
/// Flutter `mainReloadKeyboardShortcuts` FFI entry point alongside the
/// shortcut matcher reload.
pub fn reload_from_config() {
    *CACHE.write().unwrap() = None;
}

fn load_from_config() -> KeymapConfig {
    let raw = LocalConfig::get_option(LOCAL_CONFIG_KEY);
    parse_config(&raw)
}

fn parse_config(raw: &str) -> KeymapConfig {
    if raw.is_empty() {
        return KeymapConfig::default();
    }
    match serde_json::from_str(raw) {
        Ok(config) => config,
        Err(e) => {
            hbb_common::log::warn!("Failed to parse keyboard keymap config: {}", e);
            KeymapConfig::default()
        }
    }
}

/// The mapping to apply for a session. The legacy per-session
/// `allow_swap_key` toggle wins over the stored preset.
pub fn effective_map(session_swap_toggle: bool) -> ModifierMap {
    if session_swap_toggle {
        ModifierMap::swap_ctrl_meta()
    } else {
        config().map()
    }
}

/// Whether the controller should also toggle its own OS lock keys.
pub fn sync_local_lock_keys() -> bool {
    config().sync_local_lock_keys
}

/// Applies `map` to a key event leaving the controller. `peer` must be the
/// lower-cased peer platform without whitespace (`"windows"`, `"macos"`, ...).
pub fn apply(key_event: &mut KeyEvent, peer: &str, map: &ModifierMap) {
    if map.is_identity() {
        return;
    }
    if let Some(key_event::Union::ControlKey(ck)) = key_event.union {
        let ck = map.apply_control_key(ck.enum_value_or_default());
        key_event.set_control_key(ck);
    }
    let mut mapped_modifiers: Vec<EnumOrUnknown<ControlKey>> = Vec::with_capacity(
        key_event.modifiers.len(),
    );
    for ck in key_event.modifiers.iter() {
        let mapped = EnumOrUnknown::new(map.apply_control_key(ck.enum_value_or_default()));
        if !mapped_modifiers.contains(&mapped) {
            mapped_modifiers.push(mapped);
        }
    }
    key_event.modifiers = mapped_modifiers;

    // Scancode-based events (`chr` carries a platform key code) need the
    // modifier scancode itself remapped, because the peer injects it raw.
    let code = key_event.chr();
    if code != 0 {
        if let Some(mapped) = remap_chr_code(code, peer, map) {
            key_event.set_chr(mapped);
        }
    }
}

fn remap_chr_code(code: u32, peer: &str, map: &ModifierMap) -> Option<u32> {
    let key = decode_peer_key(code, peer)?;
    let (source, right) = match key {
        rdev::Key::ControlLeft => (ModifierKey::Ctrl, false),
        rdev::Key::ControlRight => (ModifierKey::Ctrl, true),
        rdev::Key::Alt => (ModifierKey::Alt, false),
        rdev::Key::AltGr => (ModifierKey::Alt, true),
        rdev::Key::ShiftLeft => (ModifierKey::Shift, false),
        rdev::Key::ShiftRight => (ModifierKey::Shift, true),
        rdev::Key::MetaLeft => (ModifierKey::Meta, false),
        rdev::Key::MetaRight => (ModifierKey::Meta, true),
        _ => return None,
    };
    let target = map.target(source);
    if target == source {
        return None;
    }
    let mapped = encode_peer_key(target.to_rdev_key(right), peer)?;
    (mapped != code).then_some(mapped)
}

fn decode_peer_key(code: u32, peer: &str) -> Option<rdev::Key> {
    match peer {
        "windows" => Some(rdev::win_key_from_scancode(code)),
        "macos" => Some(rdev::macos_key_from_code(code as _)),
        _ => Some(rdev::linux_key_from_code(code)),
    }
}

fn encode_peer_key(key: rdev::Key, peer: &str) -> Option<u32> {
    let code = match peer {
        "windows" => rdev::win_scancode_from_key(key)? as u32,
        "macos" => rdev::macos_keycode_from_key(key)? as u32,
        _ => rdev::linux_keycode_from_key(key)? as u32,
    };
    (code != 0).then_some(code)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn identity_map_keeps_control_keys_and_modifiers() {
        let map = ModifierMap::identity();
        assert!(map.is_identity());
        for ck in [
            ControlKey::Control,
            ControlKey::RControl,
            ControlKey::Alt,
            ControlKey::RAlt,
            ControlKey::Meta,
            ControlKey::RWin,
            ControlKey::CapsLock,
        ] {
            assert_eq!(map.apply_control_key(ck), ck);
        }
    }

    #[test]
    fn swap_ctrl_meta_swaps_both_sides() {
        let map = ModifierMap::swap_ctrl_meta();
        assert_eq!(map.apply_control_key(ControlKey::Control), ControlKey::Meta);
        assert_eq!(map.apply_control_key(ControlKey::RControl), ControlKey::RWin);
        assert_eq!(map.apply_control_key(ControlKey::Meta), ControlKey::Control);
        assert_eq!(map.apply_control_key(ControlKey::RWin), ControlKey::RControl);
        assert_eq!(map.apply_control_key(ControlKey::Alt), ControlKey::Alt);
    }

    #[test]
    fn custom_map_remaps_union_and_modifiers() {
        let map = ModifierMap {
            ctrl: ModifierKey::Meta,
            alt: ModifierKey::Ctrl,
            shift: ModifierKey::Shift,
            meta: ModifierKey::Alt,
        };
        let mut evt = KeyEvent::new();
        evt.set_control_key(ControlKey::Alt);
        evt.modifiers = vec![
            ControlKey::Control.into(),
            ControlKey::Meta.into(),
            ControlKey::CapsLock.into(),
        ];
        apply(&mut evt, "windows", &map);
        assert_eq!(
            evt.union,
            Some(key_event::Union::ControlKey(ControlKey::Control.into()))
        );
        let mods: Vec<ControlKey> = evt
            .modifiers
            .iter()
            .map(|m| m.enum_value_or_default())
            .collect();
        assert_eq!(
            mods,
            vec![ControlKey::Meta, ControlKey::Alt, ControlKey::CapsLock]
        );
    }

    #[test]
    fn parse_config_handles_defaults_and_bad_json() {
        assert_eq!(parse_config(""), KeymapConfig::default());
        assert_eq!(parse_config("{not json"), KeymapConfig::default());

        let parsed = parse_config(r#"{"preset":"custom","custom":{"ctrl":"meta"}}"#);
        assert_eq!(parsed.preset, KeymapPreset::Custom);
        // Missing fields fall back to the identity mapping.
        assert_eq!(parsed.custom.ctrl, ModifierKey::Meta);
        assert_eq!(parsed.custom.alt, ModifierKey::Alt);
        assert_eq!(parsed.custom.shift, ModifierKey::Shift);
        assert_eq!(parsed.custom.meta, ModifierKey::Meta);
        assert!(!parsed.sync_local_lock_keys);
    }

    #[test]
    fn config_map_follows_preset() {
        let cfg = KeymapConfig {
            preset: KeymapPreset::SwapCtrlMeta,
            ..Default::default()
        };
        assert_eq!(cfg.map(), ModifierMap::swap_ctrl_meta());
        let cfg = KeymapConfig {
            preset: KeymapPreset::Custom,
            custom: ModifierMap {
                ctrl: ModifierKey::Alt,
                ..ModifierMap::identity()
            },
            ..Default::default()
        };
        assert_eq!(cfg.map().ctrl, ModifierKey::Alt);
    }
}
