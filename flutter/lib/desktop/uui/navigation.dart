import 'package:flutter/foundation.dart';

/// Desktop-only main navigation views.
///
/// These are driven exclusively by the desktop sidebar. There is no
/// responsive collapse to a bottom navigation bar and no shared global
/// state with the mobile UI.
enum UuiDesktopView {
  /// Hero device preview + quick strip + quick launch.
  home,

  /// Start assist: quick connect + local device ID/password.
  assist,

  /// Recent sessions device list.
  recent,

  /// Favorite devices list.
  favorites,

  /// Discovered devices list.
  discovered,

  /// Address book list.
  addressBook,

  /// Accessible devices list.
  accessible,

  /// All devices list.
  allDevices,

  /// Settings panel.
  settings,
}

/// Currently selected desktop view, owned by the desktop shell.
final ValueNotifier<UuiDesktopView> uuiDesktopView =
    ValueNotifier(UuiDesktopView.home);

/// Which peer is featured in the Hero preview (empty -> first available).
final ValueNotifier<String> uuiFeaturedPeerId = ValueNotifier<String>('');

/// Bumped when the sidebar requests focus on the remote ID input.
final ValueNotifier<int> uuiFocusRemoteId = ValueNotifier<int>(0);

/// Requested settings tab label when navigating to settings from a shortcut.
final ValueNotifier<String> uuiSettingsTabRequest = ValueNotifier<String>('');
