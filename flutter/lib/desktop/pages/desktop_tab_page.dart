import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/pages/desktop_setting_page.dart';
import 'package:flutter_hbb/desktop/uui/navigation.dart';
import 'package:flutter_hbb/desktop/uui/settings_tabs.dart';
import 'package:flutter_hbb/desktop/uui/uui_desktop_shell.dart';
import 'package:flutter_hbb/desktop/widgets/tabbar_widget.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:get/get.dart';
import 'package:window_manager/window_manager.dart';

import '../../common/shared_state.dart';
import '../../utils/multi_window_manager.dart';

/// Desktop main window entry.
///
/// Uses the fresh desktop-only UU shell ([UuiDesktopShell]) with a fixed
/// sidebar and bottom service status bar. The legacy tab bar is no longer
/// rendered; [DesktopTabController] is still registered so core helpers such
/// as `isInHomePage()` and `closeBy()` keep working.
class DesktopTabPage extends StatefulWidget {
  const DesktopTabPage({Key? key}) : super(key: key);

  @override
  State<DesktopTabPage> createState() => _DesktopTabPageState();

  static void onAddSetting({SettingsTabKey? initialPage}) {
    try {
      // Opening settings without an explicit tab lands on the first tab,
      // which is "Account" per the UU prototype.
      final page = initialPage ??
          (DesktopSettingPage.tabKeys.isEmpty
              ? SettingsTabKey.general
              : DesktopSettingPage.tabKeys.first);
      uuiSettingsTabRequest.value = DesktopSettingPage.uuiSettingsRequest(page);
      uuiDesktopView.value = UuiDesktopView.settings;
    } catch (e) {
      debugPrintStack(label: '$e');
    }
  }
}

class _DesktopTabPageState extends State<DesktopTabPage> with WindowListener {
  final tabController = DesktopTabController(tabType: DesktopTabType.main);
  Timer? _macOSCloseTimer;

  _DesktopTabPageState() {
    RemoteCountState.init();
    Get.put<DesktopTabController>(tabController);
    tabController.add(TabInfo(
        key: kTabLabelHomePage,
        label: kTabLabelHomePage,
        selectedIcon: Icons.home_sharp,
        unselectedIcon: Icons.home_outlined,
        closable: false,
        // The tab bar is no longer rendered; this registration only feeds
        // isInHomePage()/closeBy(). Use a placeholder so a restored legacy
        // tab renderer could never mount a second UuiDesktopShell (two 1s
        // service-sync timers).
        page: const SizedBox.shrink()));
  }

  @override
  void initState() {
    super.initState();
    if (bind.isIncomingOnly()) {
      // Incoming-only clients used to be sized by the legacy tab bar's
      // `onSelected` callback, which the UU shell never fires (it has no tab
      // bar). Size the compact window explicitly once the first frame is up.
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        await windowManager.setSize(getIncomingOnlySettingsSize());
      });
    }
    // The legacy DesktopTab widget used to register itself as the window
    // listener for the main window. The UU shell replaced that widget, so the
    // shell page has to keep listening: otherwise main.dart's
    // `setPreventClose(true)` has nobody to answer the close request and the
    // macOS traffic-light close button (and taskbar close) silently does
    // nothing, and window state / frame persistence stop working.
    windowManager.addListener(this);
    Future.delayed(const Duration(milliseconds: 500), () {
      if (!mounted) return;
      windowManager.isMaximized().then((maximized) {
        if (stateGlobal.isMaximized.value != maximized) {
          stateGlobal.setMaximized(maximized);
        }
      });
    });
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    _macOSCloseTimer?.cancel();
    Get.delete<DesktopTabController>();
    super.dispose();
  }

  Future<void> _saveFrame({bool? flush}) async {
    try {
      await saveWindowPosition(WindowType.Main, flush: flush);
    } catch (e) {
      debugPrint('Error saving window position: $e');
    }
  }

  @override
  void onWindowFocus() {
    stateGlobal.isFocused.value = true;
    super.onWindowFocus();
  }

  @override
  void onWindowBlur() {
    stateGlobal.isFocused.value = false;
    super.onWindowBlur();
  }

  @override
  void onWindowMinimize() {
    stateGlobal.setMinimized(true);
    // GTK preserves maximization and may restore without a maximize event.
    if (!isLinux) {
      stateGlobal.setMaximized(false);
    }
    super.onWindowMinimize();
  }

  @override
  void onWindowRestore() {
    // macOS emits "restore" when a minimized window is deminiaturized (Dock
    // click, reopen, windowOnTop). Clear the flag so windowOnTop(null) does
    // not try to restore an already visible window again.
    stateGlobal.setMinimized(false);
    super.onWindowRestore();
  }

  @override
  void onWindowMaximize() {
    stateGlobal.setMinimized(false);
    stateGlobal.setMaximized(true);
    _saveFrame();
    super.onWindowMaximize();
  }

  @override
  void onWindowUnmaximize() {
    stateGlobal.setMinimized(false);
    stateGlobal.setMaximized(false);
    _saveFrame();
    super.onWindowUnmaximize();
  }

  @override
  void onWindowMoved() {
    _saveFrame();
    super.onWindowMoved();
  }

  @override
  void onWindowResized() {
    _saveFrame();
    super.onWindowResized();
  }

  /// Close request for the main window: hide it and keep running in background
  /// (same behaviour as the legacy tab bar).
  @override
  void onWindowClose() async {
    await _saveFrame(flush: true);
    if (rustDeskWinManager.getActiveWindows().contains(kMainWindowId)) {
      await rustDeskWinManager.unregisterActiveWindow(kMainWindowId);
    }
    if (isMacOS && await windowManager.isFullScreen()) {
      // macOS workaround: the window does not hide while in fullscreen, so
      // leave fullscreen first and wait until the transition settles.
      await windowManager.setFullScreen(false);
      var checks = 0;
      _macOSCloseTimer?.cancel();
      _macOSCloseTimer =
          Timer.periodic(const Duration(milliseconds: 30), (timer) async {
        checks++;
        if (!await windowManager.isFullScreen() || checks >= 30) {
          timer.cancel();
          _macOSCloseTimer = null;
          Timer(const Duration(milliseconds: 700), () async {
            await windowManager.hide();
          });
        }
      });
    } else {
      await windowManager.hide();
    }
    super.onWindowClose();
  }

  @override
  Widget build(BuildContext context) {
    final shell = Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      body: const UuiDesktopShell(),
    );
    return isMacOS || kUseCompatibleUiMode
        ? shell
        : Obx(
            () => DragToResizeArea(
              resizeEdgeSize: stateGlobal.resizeEdgeSize.value,
              enableResizeEdges: windowManagerEnableResizeEdges,
              child: shell,
            ),
          );
  }
}
