import 'package:flutter/material.dart';
import 'package:flutter_hbb/mobile/uui/theme.dart';
import 'package:get/get.dart';

import '../../../common.dart';
import '../../pages/home_page.dart';

/// Mobile "远程协助" tab, aligned to the mobile UU prototype. No default
/// anti-fraud warning / countdown on start — connects directly.
class UuiAssistPage extends StatefulWidget implements PageShape {
  UuiAssistPage({Key? key}) : super(key: key);

  @override
  final icon = const Icon(Icons.support_agent_rounded);

  @override
  final title = translate('Assist');

  @override
  final List<Widget> appBarActions = [];

  @override
  State<UuiAssistPage> createState() => _UuiAssistPageState();
}

class _UuiAssistPageState extends State<UuiAssistPage> {
  final TextEditingController _idController = TextEditingController();
  String? _smartPasteVerificationCode;

  void _onIdChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _idController.addListener(_onIdChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || _idController.text.isNotEmpty) return;
      final match = await readSmartPasteFromClipboard();
      if (match == null || !mounted) return;
      setState(() {
        _idController.text = match.deviceId;
        _smartPasteVerificationCode = match.verificationCode;
      });
      showToast(translate('Recognized device ID from clipboard'));
    });
  }

  @override
  void dispose() {
    _idController.removeListener(_onIdChanged);
    _idController.dispose();
    super.dispose();
  }

  void _startRemoteControl() {
    final id = _idController.text.replaceAll(' ', '');
    if (id.isEmpty) {
      uuiMobileToast(translate('Please enter remote ID'));
      return;
    }
    connect(context, id, password: _smartPasteVerificationCode);
    _smartPasteVerificationCode = null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = UuiMobileTheme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(translate('Remote assistance'),
                      style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: theme.text)),
                  const SizedBox(height: 4),
                  Text(
                      translate(
                          'Assist others across accounts without them logging in'),
                      style: TextStyle(fontSize: 12, color: theme.secondary)),
                ],
              ),
            ),
            IconButton(
              icon: Icon(Icons.qr_code_scanner_rounded, color: theme.secondary),
              onPressed: () => uuiMobileToast(translate('Scan device QR code')),
            ),
          ],
        ),
        const SizedBox(height: 14),
        UuiMobileCard(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(Icons.support_agent_rounded, size: 34, color: theme.accent),
              const SizedBox(height: 8),
              Text(
                  translate(
                      'Start remote control using the partner device ID and verification code'),
                  style: TextStyle(
                      fontSize: 12.5, color: theme.secondary, height: 1.5)),
              const SizedBox(height: 18),
              Text(translate('Partner device ID'),
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: theme.text)),
              const SizedBox(height: 6),
              TextField(
                controller: _idController,
                keyboardType: TextInputType.number,
                onSubmitted: (_) => _startRemoteControl(),
                decoration: InputDecoration(
                  hintText: translate('Enter device ID'),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: theme.line),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: theme.accent),
                  ),
                  isDense: true,
                ),
                style: TextStyle(fontSize: 15, color: theme.text),
              ),
              const SizedBox(height: 14),
              UuiMobileCta(translate('Start remote control'),
                  icon: Icons.support_agent_rounded,
                  enabled: _idController.text.trim().isNotEmpty,
                  onTap: _startRemoteControl),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  InkWell(
                    onTap: () => uuiMobileToast(translate('Recent sessions')),
                    child: Text(translate('Recent sessions'),
                        style: TextStyle(fontSize: 12, color: theme.accent)),
                  ),
                  Container(width: 1, height: 12, color: theme.line)
                      .marginSymmetric(horizontal: 12),
                  InkWell(
                    onTap: () => uuiMobileToast(translate('Favorite devices')),
                    child: Text(translate('Favorite devices'),
                        style: TextStyle(fontSize: 12, color: theme.accent)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
