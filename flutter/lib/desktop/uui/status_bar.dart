import 'package:flutter/material.dart';
import 'package:flutter_hbb/desktop/uui/service_state.dart';
import 'package:flutter_hbb/desktop/uui/theme.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:get/get.dart';

import '../../common.dart';
import '../../models/platform_model.dart';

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
            Text(statusText,
                style: TextStyle(fontSize: 12, color: theme.secondary)),
            const SizedBox(width: 10),
            InkWell(
              onTap: () async {
                if (running) {
                  bind.mainStopService();
                } else {
                  await start_service(true);
                }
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
            Flexible(
              child: InkWell(
                onTap: () => uuiToast(
                    '${translate('setup_server_tip')} (${translate('Settings')} → ${translate('Network')})'),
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
        title: Text('什么是「服务」？',
            style: TextStyle(
                fontSize: 16, fontWeight: FontWeight.w700, color: theme.text)),
        content: SizedBox(
          width: 420,
          child: Text(
            '启动服务后不需要自建服务器，对方就能看到你在线并连入。\n\n'
            '「服务」= 本机后台被控程序，负责把本机 ID 注册到 ID 服务器并监听他人连入，安装后默认启动。\n'
            '「未就绪 / 正在接入 RustDesk 网络」= 服务已在运行，但还没成功注册到 ID 服务器，通常是网络不通或自建服务器证书 / 配置问题；此时本机 ID 会显示「正在生成...」。\n'
            '「自建服务器」= 可选的高级设置，指改用你自己的 ID / 中继服务器，目的是连接更快 / 更可控，不是在线的前提。\n\n'
            '服务未运行（橙点）：本机不注册 ID，别人无法连入；但你仍可主动控制其他设备。',
            style:
                TextStyle(fontSize: 12.5, color: theme.secondary, height: 1.7),
          ),
        ),
        actions: [
          UuiButton('知道了',
              primary: true, onPressed: () => Navigator.of(ctx).pop()),
        ],
      ),
    );
  }
}
