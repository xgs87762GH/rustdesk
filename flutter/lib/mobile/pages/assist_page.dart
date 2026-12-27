import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:get/get.dart';

import 'home_page.dart';

/// Mobile "Assist" tab: help another partner's PC remotely across accounts.
class AssistPage extends StatefulWidget implements PageShape {
  AssistPage({Key? key}) : super(key: key);

  @override
  final icon = const Icon(Icons.support_agent_rounded);

  @override
  final title = translate('Assist');

  @override
  final List<Widget> appBarActions = [];

  @override
  State<AssistPage> createState() => _AssistPageState();
}

class _AssistPageState extends State<AssistPage> {
  final TextEditingController _idController = TextEditingController();
  String? _smartPasteVerificationCode;

  @override
  void initState() {
    super.initState();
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
    _idController.dispose();
    super.dispose();
  }

  void _startRemoteControl() {
    final id = _idController.text.trim();
    if (id.isEmpty) return;
    connect(context, id, password: _smartPasteVerificationCode);
    _smartPasteVerificationCode = null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textColor = theme.textTheme.titleLarge?.color;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    translate('Remote assistance'),
                    style: const TextStyle(
                        fontSize: 20, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    translate(
                        'Assist others across accounts without them logging in'),
                    style: const TextStyle(
                        fontSize: 12, color: MyTheme.darkGray),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.qr_code_scanner_rounded),
              onPressed: () {
                showToast(translate('Scan device QR code'));
              },
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: theme.cardColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
                color: theme.dividerColor.withOpacity(0.25)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                translate('Assist partner device'),
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: textColor),
              ),
              const SizedBox(height: 6),
              Text(
                translate(
                    'Start remote control with the device ID and verification code'),
                style: TextStyle(
                    fontSize: 12,
                    color: textColor?.withOpacity(0.55),
                    height: 1.5),
              ),
              const SizedBox(height: 12),
              Text(
                translate('Partner device ID'),
                style: TextStyle(
                    fontSize: 12, color: textColor?.withOpacity(0.6)),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _idController,
                keyboardType: TextInputType.number,
                onChanged: (_) => _smartPasteVerificationCode = null,
                decoration: InputDecoration(
                  hintText: translate('Enter device ID'),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 12),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 44,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: _startRemoteControl,
                  child: Text(translate('Start remote control')),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(Icons.info_outline,
                      size: 14, color: textColor?.withOpacity(0.45)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      translate(
                          'Copy the full assist info to auto-recognize device ID (smart paste)'),
                      style: TextStyle(
                          fontSize: 11,
                          color: textColor?.withOpacity(0.5),
                          height: 1.4),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TextButton(
              onPressed: () =>
                  HomePage.homeKey.currentState?.openDevicesTab(0),
              child: Text(translate('Recent sessions')),
            ),
            Container(
              width: 1,
              height: 12,
              color: theme.dividerColor.withOpacity(0.4),
            ),
            TextButton(
              onPressed: () =>
                  HomePage.homeKey.currentState?.openDevicesTab(1),
              child: Text(translate('Favorite devices')),
            ),
          ],
        ),
      ],
    );
  }
}
