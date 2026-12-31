import 'package:flutter/material.dart';
import 'package:flutter_hbb/common/feature_gates.dart';
import 'package:flutter_hbb/desktop/uui/service_state.dart';
import 'package:flutter_hbb/desktop/uui/theme.dart';
import 'package:flutter_hbb/desktop/uui/widgets/local_info.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:get/get.dart';

import '../../common.dart';

/// Bottom 34px service status bar, pinned under the desktop main content.
class UuiStatusBar extends StatelessWidget {
  const UuiStatusBar({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final theme = UuiTheme.of(context);
    final svcStopped = uuiSvcStopped();
    return Obx(() {
      final running = !svcStopped.value;
      final ready = stateGlobal.svcStatus.value == SvcStatus.ready;
      final color = !running
          ? theme.orange
          : ready
              ? const Color(0xFF32BEA6)
              : theme.orange;
      final statusText = !running
          ? translate('Service is not running')
          : stateGlobal.svcStatus.value == SvcStatus.connecting
              ? '${translate('Service is running')} · ${translate('connecting_status')}'
              : stateGlobal.svcStatus.value == SvcStatus.notReady
                  ? '${translate('Service is running')} · ${translate('not_ready_status')}'
                  : translate('Ready');
      return Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
          color: theme.panelBg,
          border: Border(top: BorderSide(color: theme.border)),
        ),
        child: Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 9),
            Flexible(
              child: Text(statusText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: theme.secondary)),
            ),
            const SizedBox(width: 10),
            if (canShowStopService(running: running))
              InkWell(
                onTap: () async {
                  // `bind.mainStopService()` is Android-only; `start_service`
                  // routes to the right implementation per platform.
                  await start_service(!running);
                },
                child: Text(
                  running
                      ? translate('Stop service')
                      : translate('Start service'),
                  style: TextStyle(
                      fontSize: 12,
                      color: theme.text,
                      decoration: TextDecoration.underline),
                ),
              ),
            const SizedBox(width: 14),
            if (canOpenNetworkSettingsTab())
              Flexible(
                child: InkWell(
                  onTap: () => uuiOpenSettings(tab: 'Network'),
                  child: Text(
                    translate('setup_server_tip'),
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 12,
                        color: theme.muted,
                        decoration: TextDecoration.underline),
                  ),
                ),
              ),
            const Spacer(),
            InkWell(
              onTap: () => _showServiceInfo(context),
              child: Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: theme.border),
                ),
                alignment: Alignment.center,
                child: Text('?',
                    style: TextStyle(fontSize: 10, color: theme.muted)),
              ),
            ),
          ],
        ),
      );
    });
  }

  void _showServiceInfo(BuildContext context) {
    final theme = UuiTheme.of(context);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: theme.panelBg,
        title: Text(translate('What is Service?'),
            style: TextStyle(
                fontSize: 16, fontWeight: FontWeight.w700, color: theme.text)),
        content: SizedBox(
          width: 420,
          child: Text(
            translate('service_info_body'),
            style:
                TextStyle(fontSize: 12.5, color: theme.secondary, height: 1.7),
          ),
        ),
        actions: [
          UuiButton(translate('Got it'),
              primary: true, onPressed: () => Navigator.of(ctx).pop()),
        ],
      ),
    );
  }
}
