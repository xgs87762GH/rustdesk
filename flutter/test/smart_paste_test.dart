import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_hbb/common/smart_paste.dart';

void main() {
  group('SmartPasteParser.parse', () {
    test('parses a Chinese invite with ID and numeric code', () {
      final m = SmartPasteParser.parse('设备ID: 107 453 2  验证码: 888888');
      expect(m, isNotNull);
      expect(m!.deviceId, '1074532');
      expect(m.verificationCode, '888888');
    });

    test('parses an English invite with ID and temporary password', () {
      final m = SmartPasteParser.parse('Device ID: 1074532  Temporary password: abc123');
      expect(m, isNotNull);
      expect(m!.deviceId, '1074532');
      expect(m.verificationCode, 'abc123');
    });

    test('parses a bare ID with no code', () {
      final m = SmartPasteParser.parse('connect to 1074532');
      expect(m, isNotNull);
      expect(m!.deviceId, '1074532');
      expect(m.verificationCode, isNull);
    });

    test('parses an ID keyword without a colon', () {
      final m = SmartPasteParser.parse('我的设备码 2 074 532');
      expect(m, isNotNull);
      expect(m!.deviceId, '2074532');
    });

    test('does not mistake a verification code for the device ID', () {
      final m = SmartPasteParser.parse('验证码: 888888');
      expect(m, isNull);
    });

    test('rejects text with no numeric ID', () {
      expect(SmartPasteParser.parse('hello world'), isNull);
      expect(SmartPasteParser.parse(''), isNull);
    });

    test('rejects a digit run that is too short', () {
      expect(SmartPasteParser.parse('ID: 123'), isNull);
    });

    test('ignores a code equal to the ID', () {
      final m = SmartPasteParser.parse('ID: 1074532  password: 1074532');
      expect(m, isNotNull);
      expect(m!.deviceId, '1074532');
      expect(m.verificationCode, isNull);
    });
  });
}
