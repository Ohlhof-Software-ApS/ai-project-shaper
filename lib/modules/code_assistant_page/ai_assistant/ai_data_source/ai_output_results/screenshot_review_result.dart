import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';

class ScreenshotReviewResult extends PersistableResult {
  final int score; // 0-100
  final bool passed;
  final String summary; // markdown
  final String? originalImageBase64;

  ScreenshotReviewResult({
    required this.score,
    required this.passed,
    required this.summary,
    required super.commitMessage,
    this.originalImageBase64,
    super.rawJson,
  });

  static List<JsonPropery> payloadProperties() => [
        NumberPropery('score', minimum: 0, maximum: 100),
        // Use 0/1 integer for safer boolean mapping in schema
        NumberPropery('passed_int', minimum: 0, maximum: 1),
        StringPropery('summary'),
      ];

  factory ScreenshotReviewResult.fromJson(Map<String, dynamic> json, {String? rawJson}) {
    final cm = (json['commit_message'] ?? kEmptyCm).toString();

    bool passedVal = false;
    if (json.containsKey('passed')) {
      passedVal = json['passed'] == true;
    } else if (json.containsKey('passed_int')) {
      passedVal = (json['passed_int'] as num).toInt() == 1;
    }

    return ScreenshotReviewResult(
      score: (json['score'] as num).toInt(),
      passed: passedVal,
      summary: (json['summary'] ?? '').toString(),
      commitMessage: cm,
      rawJson: rawJson,
    );
  }

  ScreenshotReviewResult copyWith({
    int? score,
    bool? passed,
    String? summary,
    String? commitMessage,
    String? originalImageBase64,
    String? rawJson,
  }) {
    return ScreenshotReviewResult(
      score: score ?? this.score,
      passed: passed ?? this.passed,
      summary: summary ?? this.summary,
      commitMessage: commitMessage ?? this.commitMessage,
      originalImageBase64: originalImageBase64 ?? this.originalImageBase64,
      rawJson: rawJson ?? this.rawJson,
    );
  }

  Map<String, dynamic> toJson() => {
        'score': score,
        'passed': passed,
        'summary': summary,
      };

  @override
  Map<String, String> filesToPersist() {
    final map = {
      'review_summary.md': summary,
      'score.txt': '$score',
      'result.txt': passed ? 'PASSED' : 'FAILED',
    };

    if (originalImageBase64 != null) {
      map['screenshot.png'] = originalImageBase64!;
    }

    return map;
  }

  @override
  Future<String> saveToDisk({
    required String basePath,
    bool treatBaseAsProjectRoot = true,
    List<String>? scopeFolderPaths,
    ProjectConfigSnapshot? configSnapshot,
  }) async {
    final outDir = Directory(basePath);
    final files = filesToPersistWithRaw();

    if (!treatBaseAsProjectRoot) {
      for (final entry in files.entries) {
        if (entry.key == 'screenshot.png') {
          try {
            final bytes = base64Decode(entry.value);
            final file = File('${outDir.path}/screenshot.png');
            await file.parent.create(recursive: true);
            await file.writeAsBytes(bytes);
          } catch (_) {
            // Ignore malformed screenshot payloads.
          }
        } else {
          await PersistantFileHelper.writeFile(
            outDir,
            entry.key,
            entry.value,
          );
        }
      }

      print('output dir: ${outDir.path}');
      return outDir.path;
    }

    // Screenshot review is a report artifact, not generated code. Keep all text
    // outputs and the screenshot itself under planning meta, independent of the
    // selected code scopes.
    for (final entry in files.entries) {
      if (entry.key == 'screenshot.png') {
        try {
          final bytes = base64Decode(entry.value);
          final ts = PersistantFileHelper.timestampYYYYMMddHHmmsss(DateTime.now());
          final rel = '$kPlanningMetaDir/screenshot_review_$ts.png';

          await _writeProjectRelativeBytes(
            outDir,
            rel,
            bytes,
          );
        } catch (e) {
          print('Failed to save screenshot binary: $e');
        }

        continue;
      }

      final rel = PersistantFileHelper.resolvePlanningMetaPath(entry.key);

      await PersistantFileHelper.writeProjectRelativeFile(
        outDir,
        rel,
        entry.value,
      );
    }

    print('output dir: ${outDir.path}');
    return outDir.path;
  }

  Future<void> _writeProjectRelativeBytes(
    Directory dir,
    String projectRelativePath,
    List<int> bytes,
  ) async {
    final relPath = PersistantFileHelper.sanitizeRelativePath(projectRelativePath);

    if (relPath.trim().isEmpty) {
      throw StateError('Refusing to write empty relative path.');
    }

    final file = File('${dir.path}/$relPath').absolute;

    final baseAbs = _normalizePath(dir.absolute.path);
    final fileAbs = _normalizePath(file.path);

    if (fileAbs != baseAbs && !fileAbs.startsWith('$baseAbs/')) {
      throw StateError('Refusing to write outside of base directory: ${file.path}');
    }

    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes);
  }

  String _normalizePath(String path) {
    var p = path.replaceAll('\\', '/').trim();

    while (p.endsWith('/') && p.length > 1) {
      p = p.substring(0, p.length - 1);
    }

    return p;
  }
}
