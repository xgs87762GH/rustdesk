import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

import '../../common.dart';
import '../../consts.dart';
import '../../models/platform_model.dart';
import '../../models/state_model.dart';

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

/// Local machine ID (normalized, whitespace-free), mirrored from
/// [ServerModel.serverId] while the service sync runs. Used to keep the local
/// machine out of "我的设备" / "全部设备" / hero lists.
final ValueNotifier<String> uuiLocalId = ValueNotifier<String>('');

String _normalizedId(String id) => id.replaceAll(RegExp(r'\s'), '');

/// Whether [id] belongs to this machine and must not be shown as a remote device.
bool uuiIsLocalPeer(String id) {
  final own = uuiLocalId.value;
  if (own.isEmpty) return false;
  final candidate = _normalizedId(id);
  return candidate.isNotEmpty && candidate == own;
}

/// Keeps the service option, the core connection status and the local ID in
/// sync. The old desktop connection page owned `stateGlobal.svcStatus`; after
/// the UUI rewrite, this periodic sync is the single owner of that state.
///
/// Polls every 2s (instead of 1s) and guards against overlapping async ticks.
/// The local ID itself is polled by [ServerModel]; this sync only mirrors it
/// into [uuiLocalId].
Timer uuiStartServiceSync() {
  final rx = uuiSvcStopped();
  var inFlight = false;
  return periodic_immediate(const Duration(seconds: 2), () async {
    if (inFlight) return;
    inFlight = true;
    try {
      final v = await mainGetBoolOption(kOptionStopService);
      if (v != rx.value) {
        rx.value = v;
      }
      try {
        final status = jsonDecode(await bind.mainGetConnectStatus())
            as Map<String, dynamic>;
        final statusNum = status['status_num'] as int;
        if (statusNum == 0) {
          stateGlobal.svcStatus.value = SvcStatus.connecting;
        } else if (statusNum == 1) {
          stateGlobal.svcStatus.value = SvcStatus.ready;
        } else {
          stateGlobal.svcStatus.value = SvcStatus.notReady;
        }
        try {
          stateGlobal.videoConnCount.value = status['video_conn_count'] as int;
        } catch (_) {}
      } catch (_) {}
      // Mirror the local ID from [ServerModel] (which polls it every 2s and
      // keeps the "Generating ..." placeholder until it is ready). Nothing
      // else on desktop owned the ID after the UUI rewrite.
      final myId = gFFI.serverModel.serverId.text.replaceAll(RegExp(r'\s'), '');
      if (myId != uuiLocalId.value) {
        uuiLocalId.value = myId;
      }
    } finally {
      inFlight = false;
    }
  });
}

void uuiDisposeServiceState() {
  if (Get.isRegistered<RxBool>(tag: kOptionStopService)) {
    Get.delete<RxBool>(tag: kOptionStopService);
  }
  uuiLocalId.value = '';
}
