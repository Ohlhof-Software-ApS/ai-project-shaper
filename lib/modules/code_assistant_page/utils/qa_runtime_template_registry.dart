import 'package:ai_project_shaper/constants.dart';

class QaRuntimeTemplateSpec {
  final String targetRelativePath;
  final String sourceRelativePath;
  final String? inlineTemplateContent;

  const QaRuntimeTemplateSpec.fromSource({
    required this.sourceRelativePath,
    required this.targetRelativePath,
  }) : inlineTemplateContent = null;

  const QaRuntimeTemplateSpec.inline({
    required this.targetRelativePath,
    required this.inlineTemplateContent,
  }) : sourceRelativePath = '';

  bool get isInline => inlineTemplateContent != null;
}

/// Declarative registry for QA runtime template installation.
class QaRuntimeTemplateRegistry {
  QaRuntimeTemplateRegistry._();

  /// 1.8.0
  /// - Aligns retry/backoff behavior to a delta-based trigger contract:
  ///   attempt #2 remains immediate; attempts #3+#4+#5 evaluate the start-time
  ///   delta between the previous two attempts and insert a visible 60s wait
  ///   only when that delta is <= 15s.
  /// - Mirrors this delta-based retry contract consistently in both the main
  ///   plan workflow orchestrator and QA orchestration retry loops.
  /// - Updates runtime context-attachment contract: planner/runtime snapshots
  ///   now attach the full allowed project text files as deterministic per-file
  ///   entries (no `_maxFileBytes`/`_maxTotalBytes` truncation), while keeping
  ///   provider-compatible marker format.
  /// - Keeps grouped cancellation semantics terminal/non-retryable and aligned
  ///   with host-side outcome taxonomy rendering.
  static const String runtimeVersion = '1.8.0';

  /// Single source of truth for where runtime template sources live in this tool.
  static const String templateSourceRootRelativePath = kQaRuntimeTemplateSourceRootRelativePath;

  static List<QaRuntimeTemplateSpec> templates() {
    return [
      const QaRuntimeTemplateSpec.fromSource(
        sourceRelativePath: 'ai_integration_test.dart',
        targetRelativePath: kQaRuntimeExploratoryTestTargetRelativePath,
      ),
      const QaRuntimeTemplateSpec.fromSource(
        sourceRelativePath: 'helper/ai_prompt_builder.dart',
        targetRelativePath: 'integration_test/helper/ai_prompt_builder.dart',
      ),
      const QaRuntimeTemplateSpec.fromSource(
        sourceRelativePath: 'helper/ai_loop_guard.dart',
        targetRelativePath: 'integration_test/helper/ai_loop_guard.dart',
      ),
      const QaRuntimeTemplateSpec.fromSource(
        sourceRelativePath: 'helper/visual_check.dart',
        targetRelativePath: 'integration_test/helper/visual_check.dart',
      ),
      const QaRuntimeTemplateSpec.fromSource(
        sourceRelativePath: 'helper/ai_semantic_dump.dart',
        targetRelativePath: 'integration_test/helper/ai_semantic_dump.dart',
      ),
      const QaRuntimeTemplateSpec.fromSource(
        sourceRelativePath: 'helper/ai_action_models.dart',
        targetRelativePath: 'integration_test/helper/ai_action_models.dart',
      ),
      const QaRuntimeTemplateSpec.fromSource(
        sourceRelativePath: 'helper/ai_action_executor.dart',
        targetRelativePath: 'integration_test/helper/ai_action_executor.dart',
      ),
      const QaRuntimeTemplateSpec.fromSource(
        sourceRelativePath: 'helper/ai_waits.dart',
        targetRelativePath: 'integration_test/helper/ai_waits.dart',
      ),
      const QaRuntimeTemplateSpec.fromSource(
        sourceRelativePath: 'helper/ai_runtime_settings.dart',
        targetRelativePath: 'integration_test/helper/ai_runtime_settings.dart',
      ),
      const QaRuntimeTemplateSpec.fromSource(
        sourceRelativePath: 'helper/ai_runtime_next_action_payload.dart',
        targetRelativePath: 'integration_test/helper/ai_runtime_next_action_payload.dart',
      ),
      const QaRuntimeTemplateSpec.fromSource(
        sourceRelativePath: 'helper/ai_runtime_project_snapshot_builder.dart',
        targetRelativePath: 'integration_test/helper/ai_runtime_project_snapshot_builder.dart',
      ),
      const QaRuntimeTemplateSpec.fromSource(
        sourceRelativePath: 'helper/ai_runtime_ai_data_source.dart',
        targetRelativePath: 'integration_test/helper/ai_runtime_ai_data_source.dart',
      ),
      const QaRuntimeTemplateSpec.fromSource(
        sourceRelativePath: 'helper/ai_runtime_openai_data_source.dart',
        targetRelativePath: 'integration_test/helper/ai_runtime_openai_data_source.dart',
      ),
      const QaRuntimeTemplateSpec.fromSource(
        sourceRelativePath: 'helper/ai_runtime_gemini_data_source.dart',
        targetRelativePath: 'integration_test/helper/ai_runtime_gemini_data_source.dart',
      ),
      QaRuntimeTemplateSpec.inline(
        targetRelativePath: kQaRuntimeDriverTargetRelativePath,
        inlineTemplateContent: _driverTemplate(),
      ),
    ];
  }

  static String _driverTemplate() {
    return '''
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

      finalName = finalName.replaceAll(RegExp(r'[^a-zA-Z0-9_\\-]'), '_');
      if (finalName.trim().isEmpty) {
        finalName = 'screenshot';
      }

      final outDir = Directory('
\${Directory.current.path}/screenshots/qa_runtime/\$sessionId');
      if (!await outDir.exists()) {
        await outDir.create(recursive: true);
      }

      final outPath = '\${outDir.path}/\$finalName.png';
      await File(outPath).writeAsBytes(bytes);

      final payload = {
        'path': outPath,
        'name': finalName,
        'sessionId': sessionId,
        'args': mergedArgs,
      };

      // ignore: avoid_print
      print('$kQaRuntimeScreenshotMarker\${jsonEncode(payload)}');
      return true;
    },
  );
}

String _slug(String value) {
  var s = value.trim().toLowerCase();
  s = s.replaceAll(RegExp(r'[^a-z0-9]+'), '_');
  s = s.replaceAll(RegExp(r'_+'), '_');
  s = s.replaceAll(RegExp(r'^_+|_+\$'), '');
  if (s.isEmpty) return 'session';
  return s;
}
''';
  }
}
