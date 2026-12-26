/// Shared parsing for the "assistance info" people copy to invite a remote
/// control session. Both the mobile and desktop connection pages use it to
/// auto-recognize a device ID and its verification code ("smart paste").
///
/// Kept free of Flutter dependencies so the parser is trivially unit-testable.
library;

/// A recognized remote-assistance invite.
class SmartPasteMatch {
  const SmartPasteMatch({required this.deviceId, this.verificationCode});

  /// The peer device ID with any separating spaces removed.
  final String deviceId;

  /// The verification code / temporary password, when the shared text carries
  /// one.
  final String? verificationCode;

  bool get hasVerificationCode =>
      verificationCode != null && verificationCode!.isNotEmpty;

  @override
  bool operator ==(Object other) =>
      other is SmartPasteMatch &&
      other.deviceId == deviceId &&
      other.verificationCode == verificationCode;

  @override
  int get hashCode => Object.hash(deviceId, verificationCode);

  @override
  String toString() =>
      'SmartPasteMatch(deviceId: $deviceId, verificationCode: $verificationCode)';
}

/// Lenient parser for shared remote-assistance text.
///
/// Recognizes both Chinese and English phrasing, for example:
///   - `设备ID: 107 453 2  验证码: 888888`
///   - `Device ID: 1074532  Temporary password: abc123`
class SmartPasteParser {
  SmartPasteParser._();

  static const int _minIdDigits = 6;
  static const int _maxIdDigits = 12;

  /// An ID keyword followed by a digit/space run (group 1).
  static final RegExp _anchoredId = RegExp(
    r'(?:设备\s*(?:ID|码|编号)|设备号|Device\s*ID|device\s*id|\bID\b)'
    r'\s*[:：]?\s*([0-9][0-9 ]{4,}[0-9])',
    caseSensitive: false,
  );

  /// Any digit/space run, used as a fallback when no ID keyword is present.
  static final RegExp _anyIdRun = RegExp(r'[0-9][0-9 ]{4,}[0-9]');

  /// A code/password keyword followed by an alphanumeric token (group 1).
  static final RegExp _anchoredCode = RegExp(
    r'(?:验证码|一次性密码|临时密码|密码|口令|passcode|temporary\s*password|password|\bcode\b|\bpin\b)'
    r'\s*[:：]?\s*([A-Za-z0-9]{4,16})',
    caseSensitive: false,
  );

  /// A code keyword ending the prefix of a digit run, so the fallback does not
  /// mistake a verification code for a device ID.
  static final RegExp _codeKeywordTail = RegExp(
    r'(?:验证码|一次性密码|临时密码|密码|口令|passcode|temporary\s*password|password|\bcode\b|\bpin\b)'
    r'\s*[:：]?\s*$',
    caseSensitive: false,
  );

  /// Returns the recognized invite, or `null` when the text carries no usable
  /// device ID.
  static SmartPasteMatch? parse(String raw) {
    if (raw.trim().isEmpty) return null;
    final id = _extractDeviceId(raw);
    if (id == null) return null;
    return SmartPasteMatch(
      deviceId: id,
      verificationCode: _extractVerificationCode(raw, id),
    );
  }

  static String? _extractDeviceId(String raw) {
    final anchored = _normalizeId(_anchoredId.firstMatch(raw)?.group(1));
    if (anchored != null) return anchored;
    for (final m in _anyIdRun.allMatches(raw)) {
      final before = raw.substring(0, m.start);
      if (_codeKeywordTail.hasMatch(before)) continue;
      final candidate = _normalizeId(m.group(0));
      if (candidate != null) return candidate;
    }
    return null;
  }

  static String? _extractVerificationCode(String raw, String id) {
    for (final m in _anchoredCode.allMatches(raw)) {
      final value = m.group(1)!.trim();
      if (value == id || value == id.replaceAll(' ', '')) continue;
      if (value.length >= 4) return value;
    }
    return null;
  }

  /// Strips non-digits from [raw] and accepts it only as a plausible device ID.
  static String? _normalizeId(String? raw) {
    if (raw == null) return null;
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < _minIdDigits || digits.length > _maxIdDigits) {
      return null;
    }
    return digits;
  }
}
