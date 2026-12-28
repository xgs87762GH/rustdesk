import 'dart:async';

import 'package:get/get.dart';

import '../../common.dart';
import '../../consts.dart';

/// Desktop-only service running state, shared by the status bar, the "开始协助"
/// view and the settings panel via GetX (tag: kOptionStopService).
///
/// Core code and dialogs call `mainSetBoolOption(kOptionStopService, ...)` and
/// expect a `RxBool` registered under this tag; [UuiDesktopShell] owns its
/// lifecycle so the tag is always available and kept in sync with the backend.
RxBool uuiSvcStopped() {
  if (!Get.isRegistered<RxBool>(tag: kOptionStopService)) {
    Get.put<RxBool>(false.obs, tag: kOptionStopService);
  }
  return Get.find<RxBool>(tag: kOptionStopService);
}

Timer uuiStartServiceSync() {
  final rx = uuiSvcStopped();
  return periodic_immediate(const Duration(seconds: 1), () async {
    final v = await mainGetBoolOption(kOptionStopService);
    if (v != rx.value) {
      rx.value = v;
    }
  });
}

void uuiDisposeServiceState() {
  if (Get.isRegistered<RxBool>(tag: kOptionStopService)) {
    Get.delete<RxBool>(tag: kOptionStopService);
  }
}
