import 'dart:convert';
import 'dart:io';
import 'package:integration_test/integration_test_driver_extended.dart';
import 'package:flutter_driver/flutter_driver.dart';

Future<void> main() async {
  print('🚗 QA_TOOL_DRIVER: Engine Starting...');
  final driver = await FlutterDriver.connect();

  await integrationDriver(
    driver: driver,
    onScreenshot: (String name, List<int> bytes, [Map<String, Object?>? args]) async {
      
      // --- DECODER LOGIC START ---
      String finalName = name;
      Map<String, dynamic> finalArgs = args != null ? Map.from(args) : {};
      const delimiter = '___META___';

      if (name.contains(delimiter)) {
        final parts = name.split(delimiter);
        finalName = parts.first;
        if (parts.length > 1) {
          try {
            // The rest is the json payload
            final jsonPart = parts.sublist(1).join(delimiter);
            final decodedMetadata = jsonDecode(jsonPart);
            if (decodedMetadata is Map<String, dynamic>) {
              finalArgs.addAll(decodedMetadata);
              print('✅ QA_TOOL: Metadata extracted for $finalName');
            }
          } catch (e) {
            print('⚠️ QA_TOOL: Failed to decode metadata: $e');
          }
        }
      }
      // --- DECODER LOGIC END ---

      // 1. Save image to disk using the clean name
      final dirName = 'qa_202602181334713';
      final dir = Directory('/Users/frankohlhof/Development/internal/ai_project_shaper/screenshots/$dirName');
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      
      final filePath = '${dir.path}/$finalName.png';
      final file = File(filePath);
      await file.writeAsBytes(bytes);
      
      // 2. Print special token with the RESTORED args
      final payload = {
        'path': filePath,
        'args': finalArgs,
      };
      
      // Print to stdout so the parent process can read it
      print('AI_SHAPER_SCREENSHOT:${jsonEncode(payload)}');
      
      return true;
    },
  );
}
//TODO Implement template driver `ai_shaper_driver.dart` with robust screenshot event channel parsing, deterministic payload emission, and compatibility with VisualCheck metadata tunneling.
