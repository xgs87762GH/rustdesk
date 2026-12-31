import 'package:flutter/material.dart';
import 'package:flutter_hbb/consts.dart';

/// Platform string reported by iOS peers. Upstream only defines the desktop /
/// Android constants in `consts.dart`, so keep the iOS one next to the icon
/// mapping instead of hard-coding `'iOS'` at every call site.
const String kPeerPlatformIOS = 'iOS';

/// Representative icon for the platform reported by a peer.
IconData uuiPlatformIcon(String platform) {
  switch (platform) {
    case kPeerPlatformMacOS:
      return Icons.apple;
    case kPeerPlatformLinux:
      return Icons.computer_rounded;
    case kPeerPlatformAndroid:
      return Icons.android_rounded;
    case kPeerPlatformIOS:
      return Icons.phone_iphone_rounded;
    default:
      return Icons.desktop_windows_rounded;
  }
}
