import 'dart:io';

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/project_brainstorming/module.dart';

abstract class ProjectFileSystem {
  /// Creates a new project by copying a template and applying summary/module data.
  /// Returns the absolute path to the newly created project root.
  Future<String> createProjectFromTemplate({
    required String projectsFolderPath,
    required String templateFolderName, // e.g. "_example"
    required String projectName,
    required String readmeMarkdown,
    required List<Module> modules,
  });
}

class LocalProjectFileSystem implements ProjectFileSystem {
  const LocalProjectFileSystem();

  @override
  Future<String> createProjectFromTemplate({
    required String projectsFolderPath,
    required String templateFolderName,
    required String projectName,
    required String readmeMarkdown,
    required List<Module> modules,
  }) async {
    final sep = Platform.pathSeparator;
    final templatePath = _join([projectsFolderPath, templateFolderName], sep);
    final targetPath = _join([projectsFolderPath, projectName], sep);

    final templateDir = Directory(templatePath);
    if (!await templateDir.exists()) {
      throw FileSystemException('Template folder not found', templatePath);
    }

    final targetDir = Directory(targetPath);
    if (await targetDir.exists()) {
      throw FileSystemException('Target project already exists', targetPath);
    }

    await _copyDirectory(templateDir, targetDir, projectName);

    // Overwrite README.md with summary markdown
    final readmeFile = File(_join([targetPath, 'README.md'], sep));
    await readmeFile.create(recursive: true);
    await readmeFile.writeAsString(readmeMarkdown);

    // Create module folders and description.txt in lib/modules
    final modulesRoot = Directory(_join([targetPath, 'lib', 'modules'], sep));
    await modulesRoot.create(recursive: true);

    for (final m in modules) {
      final folderName = _sanitizeFolderName(m.title);
      final moduleDir = Directory(_join([modulesRoot.path, folderName], sep));
      await moduleDir.create(recursive: true);

      final descFile = File(_join([moduleDir.path, 'description.txt'], sep));
      await descFile.writeAsString(m.description);
    }

    return targetPath;
  }

  static String _join(List<String> parts, String sep) {
    return parts.join(sep);
  }

  static Future<void> _copyDirectory(Directory source, Directory destination, String projectName) async {
    if (!await destination.exists()) {
      await destination.create(recursive: true);
    }

    await for (var entity in source.list(recursive: true, followLinks: false)) {
      if (entity is File) {
        final sourceFilePath = entity.path;
        final targetFilePath = sourceFilePath.replaceAll('_example', projectName);
        final targetFile = await File(targetFilePath).create(recursive: true);
        await targetFile.writeAsBytes(await entity.readAsBytes());
      }
    }

    // await for (var entity in source.list(recursive: false, followLinks: false)) {
    //   final newPath = destination.path + Platform.pathSeparator + entity.uri.pathSegments.last;
    //   if (entity is File) {
    //     await File(newPath).writeAsBytes(await entity.readAsBytes());
    //   } else if (entity is Directory) {
    //     await _copyDirectory(entity, Directory(newPath), projectName);
    //   } else if (entity is Link) {
    //     final target = await entity.target();
    //     await Link(newPath).create(target);
    //   }
    // }
  }

  static String _sanitizeFolderName(String input) {
    final lower = input.toLowerCase().trim();
    final replaced = lower.replaceAll(RegExp(r'[^a-z0-9_]+'), '_');
    return replaced.replaceAll(RegExp(r'_+'), '_').replaceAll(RegExp(r'^_+|_+$'), '');
  }
}
