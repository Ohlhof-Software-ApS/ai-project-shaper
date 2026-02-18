import 'dart:convert';
import 'package:integration_test/integration_test.dart';
import 'package:flutter_test/flutter_test.dart';

/// A utility to attach QA metadata to screenshots on mobile platforms
/// where the native 'args' parameter is currently unsupported or flaky.
class VisualCheck {
  static const String _delimiter = '___META___';

  final IntegrationTestWidgetsFlutterBinding binding;

  VisualCheck(this.binding);

  /// Takes a screenshot while tunneling the [reviewInstruction] through the name channel.
  Future<void> capture(String name, {required String reviewInstruction}) async {
    // We construct a payload that the driver can verify
    final payload = {
      'review_instruction': reviewInstruction,
      'timestamp': DateTime.now().toIso8601String(),
    };

    // Encode JSON and attach to name with a safe delimiter
    final encodedPayload = jsonEncode(payload);
    final tunnelName = '$name$_delimiter$encodedPayload';

    // Call the original binding WITHOUT the args map to avoid the crash
    await binding.takeScreenshot(tunnelName);
  }
}
