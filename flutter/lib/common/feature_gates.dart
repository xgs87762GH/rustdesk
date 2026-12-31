/// Shared policy / capability gates for the Flutter UI.
///
/// The legacy pages and the UUI pages both need to answer the same questions
/// ("can this build change the ID?", "may a session be recorded?", "does the
/// Network settings tab exist?"). Keeping those answers here means a gate can
/// no longer drift between two implementations — every call site compiles
/// against the same definition.
///
/// Rules:
///  * Only put *policy* here (build options, platform capabilities, deployment
///    modes, peer permissions). Layout / styling stays in the widgets.
///  * Pure reads only: no side effects, safe to call from `build()`.
library;

import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/server_model.dart' show kUsePermanentPassword, kUseTemporaryPassword;

// ---------------------------------------------------------------------------
// Local be-controlled side: security settings & service
// ---------------------------------------------------------------------------

/// `disable-settings`, `outgoing-only` and `hide-security-settings` hide or
/// lock every local security entry (Change ID, passwords, whitelist, ...).
bool canEditLocalSecuritySettings() =>
    !bind.isDisableSettings() &&
    !bind.isOutgoingOnly() &&
    bind.mainGetBuildinOption(key: kOptionHideSecuritySetting) != 'Y';

/// The "Security" settings tab only exists on non-web builds when
/// [canEditLocalSecuritySettings] holds (see `DesktopSettingPage.tabKeys`).
bool canOpenSecuritySettingsTab() => !isWeb && canEditLocalSecuritySettings();

bool canOpenAccountSettingsTab() => !bind.isDisableAccount();

bool canOpenGeneralSettingsTab() =>
    bind.mainGetBuildinOption(key: kOptionHideGeneralSetting) != 'Y';

bool canOpenNetworkSettingsTab() =>
    !bind.isDisableSettings() &&
    bind.mainGetBuildinOption(key: kOptionHideNetworkSetting) != 'Y';

bool canOpenDisplaySettingsTab() => !bind.isIncomingOnly();

bool canOpenPrinterSettingsTab() =>
    isWindows &&
    !bind.isDisableSettings() &&
    bind.mainGetBuildinOption(key: kOptionHideRemotePrinterSetting) != 'Y';

/// Change ID entry is offered unless `disable-change-id` is set.
bool canShowChangeId() => !isChangeIdDisabled();

/// Changing the ID is only possible while the service is registered to an ID
/// server (`connectStatus > 0`), otherwise the peer list would go stale.
bool canChangeId(int connectStatus) =>
    !isChangeIdDisabled() && connectStatus > 0;

/// "Accept sessions via click" has no password to show or configure.
bool showPasswordEntries(String approveMode) => approveMode != 'click';

bool canShowPermanentPasswordEntry(
        String approveMode, String verificationMethod) =>
    showPasswordEntries(approveMode) &&
    verificationMethod != kUseTemporaryPassword &&
    !isChangePermanentPasswordDisabled();

bool canShowTemporaryPasswordEntries(
        String approveMode, String verificationMethod) =>
    showPasswordEntries(approveMode) &&
    verificationMethod != kUsePermanentPassword;

bool canEditNumericOneTimePassword() =>
    !isOptionFixed(kOptionAllowNumericOneTimePassword);

/// One-time password value / refresh / copy are only meaningful when a
/// temporary password is actually in use (`approveMode != click` and the
/// verification method is not permanent-only).
bool canShowOneTimePassword(String approveMode, String verificationMethod) =>
    showPasswordEntries(approveMode) &&
    verificationMethod != kUsePermanentPassword;

/// Mobile (Android) `hide-stop-service` build option: the running service
/// must not be stoppable from the UI.
bool hideStopServiceOnAndroid() =>
    isAndroid &&
    bind.mainGetBuildinOption(key: kOptionHideStopService) == 'Y';

/// Desktop Stop / Start service controls: hidden on outgoing-only deployments
/// and, when running, under the `hide-stop-service` build option. A stopped
/// service can still be started (matches `DesktopSettingPage.service()`).
bool canShowStopService({required bool running}) =>
    !bind.isOutgoingOnly() &&
    (!running ||
        bind.mainGetBuildinOption(key: kOptionHideStopService) != 'Y');

// ---------------------------------------------------------------------------
// Remote session (toolbar / operation drawer)
// ---------------------------------------------------------------------------

/// Session recording: mobile only, honours `hide-recording-button` and the
/// peer's `recording` permission (an already running recording can always be
/// stopped).
bool canRecordSession({
  required bool recording,
  required bool? recordingPermission,
}) =>
    !(isDesktop || isWeb) &&
    bind.mainGetLocalOption(key: kOptionHideRecordingButton) != 'Y' &&
    (recording || recordingPermission != false);

/// Screenshot: honours `hide-toolbar-screenshot` and the peer's
/// `is_screenshot_supported` session capability.
bool canTakeScreenshot(SessionID sessionId) =>
    bind.mainGetBuildinOption(key: kOptionHideToolbarScreenshot) != 'Y' &&
    bind.sessionGetCommonSync(
            sessionId: sessionId, key: 'is_screenshot_supported', param: '') ==
        'true';

/// Locking the remote screen needs write access and keyboard permission.
bool canLockRemoteSession({required bool viewOnly, required bool keyboard}) =>
    !viewOnly && keyboard;

/// Restarting the remote device needs a desktop peer and the `restart`
/// permission.
bool canRestartRemoteDevice({
  required String peerPlatform,
  required bool? restartPermission,
}) =>
    restartPermission != false &&
    (peerPlatform == kPeerPlatformWindows ||
        peerPlatform == kPeerPlatformMacOS ||
        peerPlatform == kPeerPlatformLinux);

/// Win+D / Win+Tab (Alt+Tab on Linux) shortcuts only make sense for
/// Windows / Linux peers; macOS has no "Show desktop" equivalent.
bool canSendDesktopShortcut(String peerPlatform) =>
    peerPlatform == kPeerPlatformWindows ||
    peerPlatform == kPeerPlatformLinux;

// ---------------------------------------------------------------------------
// Peer connection menus
// ---------------------------------------------------------------------------

/// RDP is a Windows feature and also requires a Windows target; it shares the
/// `hide-tcp-tunneling-menu` build option (legacy peer card behaviour).
bool canUseRdp(String peerPlatform) =>
    isWindows &&
    peerPlatform == kPeerPlatformWindows &&
    !isTcpTunnelingMenuHidden();

/// TCP tunneling is a desktop-side capability and not available for Android
/// peers.
bool canTcpTunnel(String peerPlatform) =>
    isDesktop &&
    peerPlatform != kPeerPlatformAndroid &&
    !isTcpTunnelingMenuHidden();

/// Desktop shortcut creation is Windows-only.
bool canCreateDesktopShortcut() => isWindows;
