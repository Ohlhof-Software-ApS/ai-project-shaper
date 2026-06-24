// lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart

import 'dart:io';

import '../../../utils/project_config.dart';
import 'persistant_file_helper.dart';

abstract class PersistableResult {
  final String commitMessage;
  String? rawJson;

  PersistableResult({required this.commitMessage, this.rawJson});

  Map<String, String> filesToPersist();

  Map<String, String> filesToPersistWithRaw() {
    final map = Map<String, String>.from(filesToPersist());
    if (rawJson != null && rawJson!.trim().isNotEmpty) {
      map['_raw.json'] = rawJson!;
    }
    return map;
  }

  Future<String> saveToDisk({
    required String basePath,
    bool treatBaseAsProjectRoot = true,
    List<String>? scopeFolderPaths,
  }) async {
    final outDir = Directory(basePath);
    final files = filesToPersistWithRaw();
    final scopedFolderPath = ProjectConfigProvider.getCurrentScopeFolderPath(basePath);
    print('save to disk scoped folder path is: $scopedFolderPath');

    for (final entry in files.entries) {
      if (treatBaseAsProjectRoot) {
        final shouldBypassGate = entry.key == '_raw.json';

        final allowed = shouldBypassGate
            ? true
            : await ProjectConfigProvider.isAllowedExtension(basePath, entry.key,
                scopeFolderPath: scopedFolderPath);
        if (!allowed) {
          continue;
        }
        await PersistantFileHelper.writeFile(
          outDir,
          entry.key,
          entry.value,
          projectRoot: basePath,
          scopeFolderPaths: scopeFolderPaths,
        );
      } else {
        await PersistantFileHelper.writeFile(
          outDir,
          entry.key,
          entry.value,
          scopeFolderPaths: scopeFolderPaths,
        );
      }
    }

    print('output dir: ${outDir.path}');
    return outDir.path;
  }
}
