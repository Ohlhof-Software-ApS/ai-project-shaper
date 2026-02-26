import 'dart:convert';

import 'package:integration_test/integration_test.dart';

class VisualCaptureResult {
  final String name;
  final List<int> bytes;
  final Map<String, dynamic> metadata;

  const VisualCaptureResult({
    required this.name,
    required this.bytes,
    required this.metadata,
  });
}

class VisualCheck {
  static const String metadataDelimiter = '___META___';

  final IntegrationTestWidgetsFlutterBinding binding;
  final String sessionId;
  int _captureCounter = 0;

  VisualCheck(this.binding) : sessionId = _resolveSessionId();

  Future<String> capture(
    String name, {
    required int stepIndex,
    String reviewInstruction = '',
    Map<String, dynamic>? metadata,
  }) async {
    final result = await captureWithBytes(
      name,
      stepIndex: stepIndex,
      reviewInstruction: reviewInstruction,
      metadata: metadata,
    );
    return result.name;
  }

  Future<VisualCaptureResult> captureWithBytes(
    String name, {
    required int stepIndex,
    String reviewInstruction = '',
    Map<String, dynamic>? metadata,
  }) async {
    final safe = _slugify(name);
    final shotName =
        '${sessionId}_step_${stepIndex.toString().padLeft(4, '0')}_${_captureCounter.toString().padLeft(3, '0')}_$safe';
    _captureCounter += 1;

    final payload = <String, dynamic>{
      'sessionId': sessionId,
      'step': stepIndex,
      'review_instruction': reviewInstruction,
      'captured_at': DateTime.now().toIso8601String(),
      ...?metadata,
    };

    final tunnelName = '$shotName$metadataDelimiter${jsonEncode(payload)}';
    final raw = await binding.takeScreenshot(tunnelName);

    final bytes = raw is List<int> ? List<int>.from(raw) : <int>[];

    return VisualCaptureResult(
      name: shotName,
      bytes: bytes,
      metadata: payload,
    );
  }

  static String _resolveSessionId() {
    final define = const String.fromEnvironment('AI_SHAPER_QA_SESSION_ID', defaultValue: '');
    final raw = define.trim().isEmpty ? DateTime.now().microsecondsSinceEpoch.toString() : define.trim();
    return _slugify(raw);
  }

  static String _slugify(String value) {
    var s = value.trim().toLowerCase();
    s = s.replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    s = s.replaceAll(RegExp(r'_+'), '_');
    s = s.replaceAll(RegExp(r'^_+|_+\$'), '');
    if (s.isEmpty) return 'screenshot';
    return s;
  }
}
