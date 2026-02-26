import 'dart:convert';
import 'dart:io';

import 'package:flutter_driver/flutter_driver.dart';
import 'package:integration_test/integration_test_driver_extended.dart';

Future<void> main() async {
  final driver = await FlutterDriver.connect();

  final sessionDefine = const String.fromEnvironment('AI_SHAPER_QA_SESSION_ID', defaultValue: '');
  final sessionId = _slug(sessionDefine.trim().isEmpty
      ? DateTime.now().microsecondsSinceEpoch.toString()
      : sessionDefine.trim());

  await integrationDriver(
    driver: driver,
    onScreenshot: (String name, List<int> bytes, [Map<String, Object?>? args]) async {
      String finalName = name;
      final mergedArgs = <String, dynamic>{};
      const delimiter = '___META___';

      if (name.contains(delimiter)) {
        final parts = name.split(delimiter);
        finalName = parts.first;
        if (parts.length > 1) {
          try {
            final decoded = jsonDecode(parts.sublist(1).join(delimiter));
            if (decoded is Map<String, dynamic>) {
              mergedArgs.addAll(decoded);
            }
          } catch (_) {}
        }
      }

      if (args != null) {
        mergedArgs.addAll(args);
      }

      finalName = finalName.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');
      if (finalName.trim().isEmpty) {
        finalName = 'screenshot';
      }

      final outDir = Directory('${Directory.current.path}/screenshots/qa_runtime/$sessionId');
      if (!await outDir.exists()) {
        await outDir.create(recursive: true);
      }

      final outPath = '${outDir.path}/$finalName.png';
      await File(outPath).writeAsBytes(bytes);

      final payload = {
        'path': outPath,
        'name': finalName,
        'sessionId': sessionId,
        'args': mergedArgs,
      };

      // ignore: avoid_print
      print('AI_SHAPER_SCREENSHOT:${jsonEncode(payload)}');
      return true;
    },
  );
}

String _slug(String value) {
  var s = value.trim().toLowerCase();
  s = s.replaceAll(RegExp(r'[^a-z0-9]+'), '_');
  s = s.replaceAll(RegExp(r'_+'), '_');
  s = s.replaceAll(RegExp(r'^_+|_+$'), '');
  if (s.isEmpty) return 'session';
  return s;
}
