import 'package:flutter/material.dart';
import 'package:flutter_hbb/common/feature_gates.dart';
import 'package:flutter_hbb/desktop/uui/actions.dart';
import 'package:flutter_hbb/desktop/uui/navigation.dart';
import 'package:flutter_hbb/desktop/uui/service_state.dart';
import 'package:flutter_hbb/desktop/uui/theme.dart';
import 'package:flutter_hbb/desktop/uui/widgets/local_info.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:get/get.dart';

import '../../../common.dart';

/// "开始协助" sidebar view: quick connect + local ID/password merged into a
/// single card, matching the prototype. Reachable directly from the desktop
/// sidebar, never hidden inside settings.
class UuiAssistPage extends StatefulWidget {
  const UuiAssistPage({Key? key}) : super(key: key);

  @override
  State<UuiAssistPage> createState() => _UuiAssistPageState();
}

class _UuiAssistPageState extends State<UuiAssistPage> {
  final _idController = TextEditingController();
  final _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    uuiFocusRemoteId.addListener(_onFocusRequested);
    if (uuiFocusRemoteId.value > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _focus());
    }
  }

  void _onFocusRequested() => _focus();

  void _focus() {
    if (mounted) _focusNode.requestFocus();
  }

  @override
  void dispose() {
    uuiFocusRemoteId.removeListener(_onFocusRequested);
    _focusNode.dispose();
    _idController.dispose();
    super.dispose();
  }

  void _connect() => uuiConnect(context, _idController.text);

  @override
  Widget build(BuildContext context) {
    final theme = UuiTheme.of(context);
    final svcStopped = uuiSvcStopped();
    // Incoming-only deployments reject outgoing connections, so the quick
    // connect block is meaningless there: only the local ID / password card
    // is shown.
    final incomingOnly = bind.isIncomingOnly();
    // The "Security" tab (and the Change ID / permanent password entries) are
    // omitted from the settings tabs under these build options. Hide the
    // shortcuts instead of letting them land on an unrelated first tab.
    final canOpenSafety = canOpenSecuritySettingsTab();
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: UuiCard(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                          translate(incomingOnly
                              ? 'Local be-controlled info'
                              : 'Quick connect / Local info'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: theme.text)),
                    ),
                    const SizedBox(width: 10),
                    Obx(() {
                      final running = !svcStopped.value;
                      final ready =
                          stateGlobal.svcStatus.value == SvcStatus.ready;
                      final label = !running
                          ? translate('Service is not running')
                          : ready
                              ? translate('Ready')
                              : stateGlobal.svcStatus.value ==
                                      SvcStatus.connecting
                                  ? translate('connecting_status')
                                  : translate('not_ready_status');
                      return UuiStatusTag(label, online: running && ready);
                    }),
                  ],
                ),
                const SizedBox(height: 16),
                const UuiLocalInfoRow(),
                if (!incomingOnly) ...[
                  _divider(theme),
                  Row(
                    children: [
                      Text(translate('Quick connect / Start assist'),
                          style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: theme.text)),
                      const SizedBox(width: 6),
                      Text(
                        '· ${translate('Enter remote ID to connect')}',
                        style: TextStyle(fontSize: 11, color: theme.muted),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _idController,
                          focusNode: _focusNode,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _connect(),
                          decoration: uuiInputDecoration(
                            context,
                            hintText: translate('Enter remote ID'),
                          ),
                          style: uuiInputTextStyle(context),
                        ),
                      ),
                      const SizedBox(width: 10),
                      UuiButton(translate('Connect'),
                          primary: true, onPressed: _connect),
                      const SizedBox(width: 10),
                      Builder(
                        builder: (btnCtx) => UuiButton(
                            '${translate('More')} ▾',
                            onPressed: () => uuiShowQuickConnectMore(
                                btnCtx, _idController.text)),
                      ),
                    ],
                  ),
                ],
                _divider(theme),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (canOpenSafety && !isChangePermanentPasswordDisabled())
                      UuiPill(translate('Set permanent password'),
                          onTap: () => uuiOpenSettings(tab: 'Safety')),
                    if (canOpenSafety && !isChangeIdDisabled())
                      UuiPill(translate('Change ID'),
                          onTap: () => uuiOpenSettings(tab: 'Safety')),
                    if (canOpenSafety)
                      UuiPill(translate('Permissions & whitelist'),
                          onTap: () => uuiOpenSettings(tab: 'Safety')),
                    Obx(() {
                      final running = !svcStopped.value;
                      // Same policy as the legacy General settings card:
                      // outgoing-only deployments never show service control,
                      // and `hide-stop-service` hides "Stop" while running
                      // (a stopped service can still be started).
                      if (!canShowStopService(running: running)) {
                        return const SizedBox.shrink();
                      }
                      return UuiPill(
                        running
                            ? translate('Stop service')
                            : translate('Start service'),
                        onTap: () async {
                          // Routes to the per-platform implementation:
                          // `mainStopService` is Android-only.
                          await start_service(!running);
                        },
                      );
                    }),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _divider(UuiTheme theme) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Divider(height: 1, color: theme.border),
      );
}
