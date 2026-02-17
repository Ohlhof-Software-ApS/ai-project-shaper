import 'dart:convert';
import 'dart:io';
import 'package:integration_test/integration_test_driver_extended.dart';
import 'package:flutter_driver/flutter_driver.dart';

Future<void> main() async {

print('TEST_DRIVER STARTING UP!');
  final driver = await FlutterDriver.connect();
  
  await integrationDriver(
    driver: driver,
    onScreenshot: (String name, List<int> bytes, [Map<String, Object?>? args]) async {
      // 1. Save image to disk
      final dirName = 'qa_202602171613540';
      print('TEST_DRIVER DEBUG $dirName');
      final dir = Directory('/Users/frankohlhof/Development/internal/ai_project_shaper/screenshots/$dirName');
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      final filePath = '${dir.path}/${name}.png';
      final file = File(filePath);
      await file.writeAsBytes(bytes);
      
      // 2. Print special token for Orchestrator
      final payload = {
        'path': filePath,
        'args': args?.toString() ?? 'No context provided',
      };
      // Print to stdout so the parent process can read it
      print('AI_SHAPER_SCREENSHOT:${jsonEncode(payload)}');
      
      // 3. Pause briefly to allow AI to process if needed
      await Future.delayed(const Duration(seconds: 3));
      
      return true;
    },
  );
}
