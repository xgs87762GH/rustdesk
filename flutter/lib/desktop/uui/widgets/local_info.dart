import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/uui/navigation.dart';
import 'package:flutter_hbb/desktop/uui/theme.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/server_model.dart';
import 'package:provider/provider.dart';

/// Local ID + one-time password row, shown inside the "开始协助" card.
class UuiLocalInfoRow extends StatelessWidget {
  const UuiLocalInfoRow({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider.value(
      value: gFFI.serverModel,
      child: Consumer<ServerModel>(builder: (context, model, _) {
        final theme = UuiTheme.of(context);
        final showOneTime = model.approveMode != 'click' &&
            model.verificationMethod != kUsePermanentPassword;
        void copyId() {
          if (!model.hasId) return;
          Clipboard.setData(ClipboardData(text: model.serverId.text));
          uuiToast(translate('Copied'));
        }

        void copyPassword() {
          if (showOneTime) {
            Clipboard.setData(ClipboardData(text: model.serverPasswd.text));
            uuiToast(translate('Copied'));
          }
        }

        Widget iconBtn(IconData icon, String tooltip, VoidCallback onTap) =>
            Tooltip(
              message: tooltip,
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(5),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(icon, size: 15, color: theme.muted),
                ),
              ),
            );
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(translate('ID'),
                      style: TextStyle(fontSize: 10.5, color: theme.muted)),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Flexible(
                        child: ValueListenableBuilder<TextEditingValue>(
                          valueListenable: model.serverId,
                          builder: (context, value, _) => Text(
                            value.text,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 21,
                                fontWeight: FontWeight.w700,
                                color: theme.text),
                          ),
                        ),
                      ),
                      iconBtn(Icons.copy_rounded, translate('Copy'), copyId),
                    ],
                  ),
                ],
              ),
            ),
            Container(width: 1, height: 42, color: theme.border),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(translate('One-time Password'),
                      style: TextStyle(fontSize: 10.5, color: theme.muted)),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Flexible(
                        child: ValueListenableBuilder<TextEditingValue>(
                          valueListenable: model.serverPasswd,
                          builder: (context, value, _) => Text(
                            value.text,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: theme.text),
                          ),
                        ),
                      ),
                      if (showOneTime)
                        iconBtn(Icons.copy_rounded, translate('Copy'),
                            copyPassword),
                      if (showOneTime)
                        iconBtn(
                            Icons.refresh_rounded,
                            translate('Refresh Password'),
                            () => bind.mainUpdateTemporaryPassword()),
                      if (!bind.isDisableSettings() &&
                          !bind.isOutgoingOnly() &&
                          bind.mainGetBuildinOption(
                                  key: kOptionHideSecuritySetting) !=
                              'Y')
                        iconBtn(
                            Icons.edit_outlined,
                            translate('Change Password'),
                            () => uuiOpenSettings(tab: 'Safety')),
                    ],
                  ),
                ],
              ),
            ),
          ],
        );
      }),
    );
  }
}

/// Opens the desktop settings panel on [tab] (from anywhere in the desktop
/// UUI), without depending on the old tab-based settings entry.
/// [tab] is one of the keys understood by `UuiDesktopShell._settingsTabFor`
/// (Account / General / Safety / Network / Display / Printer / About).
void uuiOpenSettings({String tab = 'Safety'}) {
  uuiSettingsTabRequest.value = tab;
  uuiDesktopView.value = UuiDesktopView.settings;
}
