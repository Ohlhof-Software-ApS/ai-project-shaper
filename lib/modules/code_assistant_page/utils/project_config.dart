//beginning of new file. file name: /Users/frankohlhof/Development/internal/ai_project_shaper/lib/modules/code_assistant_page/utils/project_config.dart

import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/constants.dart';

class ProjectConfig {
  final String? additionalAiInstructions;
  final List<String> allowedFileExtensions;
  final String coreProjectFolderName;
  final List<String> qaInstructions; // New

  const ProjectConfig({
    this.additionalAiInstructions,
    required this.allowedFileExtensions,
    required this.coreProjectFolderName,
    this.qaInstructions = const [],
  });

  factory ProjectConfig.fromJson(Map<String, dynamic> json) {
    final add = (json['additionalAiInstructions'] ?? json['additional_instructions'] ?? '').toString().trim();
    final String coreFolderName = json['coreProjectFolderName'] ?? 'lib';
    final exts = (json['allowedFileExtensions'] as List?) ?? [];
    final qa = (json['qaInstructions'] as List?)?.map((e) => e.toString()).toList() ?? [];

    return ProjectConfig(
      additionalAiInstructions: add.isEmpty ? null : add,
      allowedFileExtensions: exts.map((e) => e.toString()).toList(),
      coreProjectFolderName: coreFolderName,
      qaInstructions: qa,
    );
  }

  Map<String, dynamic> toJson() => {
        'additionalAiInstructions': additionalAiInstructions,
        'allowedFileExtensions': allowedFileExtensions,
        'coreFolderName': coreProjectFolderName,
        'qaInstructions': qaInstructions,
      };

  /// Loads .ai_shaper.json from [projectRoot]. Returns null if missing or invalid.
  static Future<ProjectConfig?> loadFor(String projectRoot) async {
    try {
      final root = Directory(projectRoot);
      if (!await root.exists()) return null;
      final file = File('${root.path}/.ai_shaper.json');
      if (!await file.exists()) return null;
      final data = await file.readAsString();
      final jsonMap = jsonDecode(data);
      if (jsonMap is! Map<String, dynamic>) return null;
      return ProjectConfig.fromJson(jsonMap);
    } catch (_) {
      return null;
    }
  }
}

/// Simple provider for the current additional instruction string.
class ProjectConfigProvider {
  static String? _currentAdditional;
  static List<String> _currentQaInstructions = [];

  static String get currentAdditional => _currentAdditional ?? '';
  static List<String> get currentQaInstructions => _currentQaInstructions;

  static void setCurrentAdditional(String? value) {
    _currentAdditional = (value ?? '').trim().isEmpty ? null : value!.trim();
  }

  static void setCurrentQaInstructions(List<String> list) {
    _currentQaInstructions = List.unmodifiable(list);
  }

  /// Convenience to load config for a root and set provider state.
  static Future<void> setCurrentForRoot(String projectRoot) async {
    // Use cache when available; if not cached, load and cache it.
    ProjectConfig? cfg;
    cfg = await ProjectConfig.loadFor(projectRoot);
    setCurrentAdditional(cfg?.additionalAiInstructions);
    setCurrentQaInstructions(cfg?.qaInstructions ?? []);
  }

  static Future<String> getCoreProjectFolderPath(String projectRoot) async {
    final ProjectConfig? cfg = await ProjectConfig.loadFor(projectRoot);
    if (cfg == null) throw 'cfg not found!';
    final projectRootFormatted = projectRoot.endsWith('/') ? projectRoot : '$projectRoot/';
    return '$projectRootFormatted${cfg.coreProjectFolderName}';
  }

  /// Returns true when [path] (relative or absolute) has an allowed extension per project config.
  /// .md files are always allowed. If config missing or list empty, true.
  static Future<bool> isAllowedExtension(String projectRoot, String path) async {
    // normalize ext
    final ext = _extensionOf(path);
    if (ext == '.md' || ext == '.markdown' || ext == '.mdown') return true;

    ProjectConfig? cfg;
    cfg = await ProjectConfig.loadFor(projectRoot);

    final allowed = cfg?.allowedFileExtensions;
    if (allowed == null || allowed.isEmpty) return true;
    return allowed.map((e) => e.toLowerCase().trim()).contains(ext);
  }

  static Future<String> fallbackNewFilePath() async {
    final projectRoot = currentGlobalEditorRootPath;
    ProjectConfig? cfg;
    cfg = await ProjectConfig.loadFor(projectRoot);
    if (cfg == null) throw 'cannot find config';
    final fileCoreFolder = cfg.coreProjectFolderName;
    final firstExtension = cfg.allowedFileExtensions.first;
    return '$fileCoreFolder/new_file$firstExtension';
  }

  static String _extensionOf(String path) {
    final norm = path.toLowerCase().replaceAll('\\', '/');
    final dot = norm.lastIndexOf('.');
    if (dot < 0) return '';
    return norm.substring(dot);
  }
}
