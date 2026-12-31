import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:qr_code_scanner/qr_code_scanner.dart';
import 'package:zxing2/qrcode.dart';

import '../../common.dart';
import '../../models/platform_model.dart';
import 'package:flutter_hbb/common/widgets/dialogs.dart';

class ScanPage extends StatefulWidget {
  /// When true the scanned payload is interpreted as a peer QR code
  /// (`rustdesk://<id>`, a `{"id": "..."}` JSON payload or a bare peer ID) and
  /// returned to the caller via `Navigator.pop`; otherwise it is handled as a
  /// server-configuration QR code (the historical behaviour).
  final bool peerMode;

  const ScanPage({Key? key, this.peerMode = false}) : super(key: key);

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  QRViewController? controller;
  final GlobalKey qrKey = GlobalKey(debugLabel: 'QR');
  StreamSubscription? scanSubscription;
  bool _handled = false;

  /// Single entry point for every scanned payload (camera stream or gallery).
  void _handleQr(String data) {
    if (_handled) return;
    if (!widget.peerMode) {
      _handled = true;
      showServerSettingFromQr(data);
      return;
    }
    final id = _parsePeerQr(data);
    if (id == null) {
      // Throttle the toast: the camera stream keeps emitting the same payload
      // every frame, and the camera must stay running so the user can retry.
      final now = DateTime.now();
      if (_lastInvalidAt == null ||
          now.difference(_lastInvalidAt!) > const Duration(seconds: 2) ||
          data != _lastInvalidData) {
        _lastInvalidAt = now;
        _lastInvalidData = data;
        showToast(translate('Invalid QR code'));
      }
      return;
    }
    _handled = true;
    controller?.pauseCamera();
    Navigator.of(context).pop(id);
  }

  DateTime? _lastInvalidAt;
  String? _lastInvalidData;

  /// Extracts a peer ID from the supported peer QR payloads, or returns null
  /// when the payload is not a peer QR code.
  String? _parsePeerQr(String data) {
    final raw = data.trim();
    if (raw.isEmpty || raw.startsWith('config=')) return null;
    if (raw.startsWith('{')) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map && decoded['id'] is String) {
          final id = (decoded['id'] as String).trim();
          if (id.isNotEmpty) return id;
        }
      } catch (_) {}
      return null;
    }
    final uri = Uri.tryParse(raw);
    if (uri != null && uri.scheme == 'rustdesk') {
      const nonPeerAuthorities = {
        'config',
        'password',
        'connect',
        'play',
        'file-transfer',
        'view-camera',
        'port-forward',
        'rdp',
        'terminal',
        'terminal-admin',
      };
      if (uri.authority.isEmpty || nonPeerAuthorities.contains(uri.authority)) {
        return null;
      }
      return uri.authority;
    }
    // Bare peer ID (digits, letters, `-` or `_`).
    if (RegExp(r'^[0-9A-Za-z_-]{3,}$').hasMatch(raw)) return raw;
    return null;
  }

  @override
  void reassemble() {
    super.reassemble();
    if (isAndroid && controller != null) {
      controller!.pauseCamera();
    } else if (controller != null) {
      controller!.resumeCamera();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(translate('Scan QR')),
        actions: [
          _buildImagePickerButton(),
          _buildFlashToggleButton(),
          _buildCameraSwitchButton(),
        ],
      ),
      body: _buildQrView(context),
    );
  }

  Widget _buildQrView(BuildContext context) {
    var scanArea = MediaQuery.of(context).size.width < 400 ||
            MediaQuery.of(context).size.height < 400
        ? 150.0
        : 300.0;
    return QRView(
      key: qrKey,
      onQRViewCreated: _onQRViewCreated,
      overlay: QrScannerOverlayShape(
        borderColor: Colors.red,
        borderRadius: 10,
        borderLength: 30,
        borderWidth: 10,
        cutOutSize: scanArea,
      ),
      onPermissionSet: (ctrl, p) => _onPermissionSet(context, ctrl, p),
    );
  }

  void _onQRViewCreated(QRViewController controller) {
    setState(() {
      this.controller = controller;
    });
    scanSubscription = controller.scannedDataStream.listen((scanData) {
      if (scanData.code != null) {
        _handleQr(scanData.code!);
      }
    });
  }

  void _onPermissionSet(BuildContext context, QRViewController ctrl, bool p) {
    if (!p) {
      showToast(translate('No permission'));
    }
  }

  Future<void> _pickImage() async {
    final ImagePicker picker = ImagePicker();
    final XFile? file = await picker.pickImage(source: ImageSource.gallery);
    if (file != null) {
      try {
        var image = img.decodeImage(await File(file.path).readAsBytes())!;
        LuminanceSource source = RGBLuminanceSource(
          image.width,
          image.height,
          image.getBytes(order: img.ChannelOrder.abgr).buffer.asInt32List(),
        );
        var bitmap = BinaryBitmap(HybridBinarizer(source));

        var reader = QRCodeReader();
        var result = reader.decode(bitmap);
        if (!widget.peerMode &&
            result.text.startsWith(bind.mainUriPrefixSync())) {
          handleUriLink(uriString: result.text);
        } else {
          _handleQr(result.text);
        }
      } catch (e) {
        showToast(translate('No QR code found'));
      }
    }
  }

  Widget _buildImagePickerButton() {
    return IconButton(
      color: Colors.white,
      icon: Icon(Icons.image_search),
      iconSize: 32.0,
      onPressed: _pickImage,
    );
  }

  Widget _buildFlashToggleButton() {
    return IconButton(
      color: Colors.yellow,
      icon: Icon(Icons.flash_on),
      iconSize: 32.0,
      onPressed: () async {
        await controller?.toggleFlash();
      },
    );
  }

  Widget _buildCameraSwitchButton() {
    return IconButton(
      color: Colors.white,
      icon: Icon(Icons.switch_camera),
      iconSize: 32.0,
      onPressed: () async {
        await controller?.flipCamera();
      },
    );
  }

  @override
  void dispose() {
    scanSubscription?.cancel();
    controller?.dispose();
    super.dispose();
  }

  void showServerSettingFromQr(String data) async {
    closeConnection();
    await controller?.pauseCamera();
    if (!data.startsWith('config=')) {
      showToast(translate('Invalid QR code'));
      return;
    }
    try {
      final sc = ServerConfig.decode(data.substring(7));
      Timer(Duration(milliseconds: 60), () {
        showServerSettingsWithValue(sc, gFFI.dialogManager, null);
      });
    } catch (e) {
      showToast(translate('Invalid QR code'));
    }
  }
}
