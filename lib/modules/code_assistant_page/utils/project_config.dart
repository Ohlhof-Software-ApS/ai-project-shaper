import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/constants.dart';

class ProjectConfig {
  final String? projectName;
  final String? projectKind;
  final String? additionalAiInstructions;
  final List<String> allowedFileExtensions;
  final String coreProjectFolderName;

  const ProjectConfig({
    this.projectName,
    this.projectKind,
    this.additionalAiInstructions,
    required this.allowedFileExtensions,
    required this.coreProjectFolderName,
  });

  factory ProjectConfig.fromJson(Map<String, dynamic> json) {
    final projectNameRaw = (json['projectName'] ?? '').toString();
    final projectKindRaw = (json['projectKind'] ?? '').toString();
    final addRaw = (json['additionalAiInstructions'] ?? json['additional_instructions'] ?? '').toString();

    final coreRaw = (json['coreProjectFolderName'] ?? json['coreFolderName'] ?? 'lib').toString();
    final coreFolderName = coreRaw.trim().isEmpty ? 'lib' : coreRaw.trim();

    final rawExts = json['allowedFileExtensions'];
    final exts = <String>[];
    if (rawExts is List) {
      for (final e in rawExts) {
        final t = e.toString().trim();
        if (t.isNotEmpty) exts.add(t);
      }
    }

    return ProjectConfig(
      projectName: projectNameRaw.trim().isEmpty ? null : projectNameRaw,
      projectKind: projectKindRaw.trim().isEmpty ? null : projectKindRaw,
      additionalAiInstructions: addRaw.isEmpty ? null : addRaw,
      allowedFileExtensions: exts,
      coreProjectFolderName: coreFolderName,
    );
  }

  Map<String, dynamic> toJson() => {
        'projectName': projectName ?? '',
        'projectKind': projectKind ?? '',
        'additionalAiInstructions': additionalAiInstructions ?? '',
        'allowedFileExtensions': allowedFileExtensions,
        'coreProjectFolderName': coreProjectFolderName,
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
  static final Map<String, String> _overrideCoreProjectFolders = {};

  static String get currentAdditional => _currentAdditional ?? '';
  static List<String> get currentQaInstructions => _currentQaInstructions;

  static void setCurrentAdditional(String? value) {
    _currentAdditional = (value ?? '').trim().isEmpty ? null : value!.trim();
  }

  static void setCurrentQaInstructions(List<String> list) {
    _currentQaInstructions = List.unmodifiable(list);
  }

  static void setOverrideCoreProjectFolder(String projectRoot, String? folder) {
    final norm = projectRoot.replaceAll('\\', '/').trim();
    if (folder == null) {
      _overrideCoreProjectFolders.remove(norm);
    } else {
      _overrideCoreProjectFolders[norm] = folder;
    }
  }

  /// Convenience to load config for a root and set provider state.
  static Future<void> setCurrentForRoot(String projectRoot) async {
    // Use cache when available; if not cached, load and cache it.
    ProjectConfig? cfg;
    cfg = await ProjectConfig.loadFor(projectRoot);
    setCurrentAdditional(cfg?.additionalAiInstructions);
  }

  /// Returns the effective core folder path for a project.
  ///
  /// Never throws.
  ///
  /// Resolution order:
  /// 1) Override core folder via _overrideCoreProjectFolders
  /// 2) Configured `coreProjectFolderName` from `.ai_shaper.json` (if present and exists)
  /// 3) `<projectRoot>/lib` (if exists)
  /// 4) `<projectRoot>/src` (if exists)
  /// 5) configured core path even if missing (best-effort deterministic)
  /// 6) `<projectRoot>`
  static Future<String> getCoreProjectFolderPath(String projectRoot) async {
    final normalizedRoot = projectRoot.replaceAll('\\', '/').trim();
    if (normalizedRoot.isEmpty) return projectRoot;

    if (_overrideCoreProjectFolders.containsKey(normalizedRoot)) {
      return _overrideCoreProjectFolders[normalizedRoot]!;
    }

    final rootDir = Directory(normalizedRoot);
    if (!await rootDir.exists()) {
      throw Exception('given project root dir does not exist');
    }

    String? configuredCandidate;

    try {
      final ProjectConfig? cfg = await ProjectConfig.loadFor(normalizedRoot);
      final configuredName = (cfg?.coreProjectFolderName ?? '').trim();
      if (configuredName.isNotEmpty) {
        configuredCandidate = _isAbsolutePath(configuredName)
            ? configuredName.replaceAll('\\', '/')
            : _join(normalizedRoot, configuredName);

        if (await Directory(configuredCandidate).exists()) {
          return configuredCandidate;
        }
      }
    } catch (_) {
      // Ignore and continue with deterministic fallback chain.
    }

    final libPath = _join(normalizedRoot, 'lib');
    if (await Directory(libPath).exists()) return libPath;

    final srcPath = _join(normalizedRoot, 'src');
    if (await Directory(srcPath).exists()) return srcPath;

    if ((configuredCandidate ?? '').trim().isNotEmpty) {
      return configuredCandidate!;
    }

    return normalizedRoot;
  }

  static Future<List<String>> getAllowedFileExtensions(String projectRoot) async {
    final normalizedRoot = projectRoot.replaceAll('\\', '/').trim();

    // Fixed: return an empty list instead of a string if empty
    if (normalizedRoot.isEmpty) return [];

    final rootDir = Directory(normalizedRoot);
    if (!await rootDir.exists()) {
      throw Exception('given project root dir does not exist');
    }

    try {
      final ProjectConfig? cfg = await ProjectConfig.loadFor(normalizedRoot);

      // 1) Check if allowedFileExtensions is configured and not empty
      final configuredExtensions = cfg?.allowedFileExtensions;
      if (configuredExtensions != null && configuredExtensions.isNotEmpty) {
        return configuredExtensions;
      }
    } catch (_) {
      // Ignore and continue with deterministic fallback chain.
    }

    // 2) Fallback: Determine the core folder and scan for existing extensions
    final coreFolderPath = await getCoreProjectFolderPath(normalizedRoot);
    final coreDir = Directory(coreFolderPath);

    final Set<String> foundExtensions = {};

    if (await coreDir.exists()) {
      // Recursively list all contents in the core folder
      await for (final entity in coreDir.list(recursive: true, followLinks: false)) {
        if (entity is File) {
          final fileName = entity.uri.pathSegments.last;
          final dotIndex = fileName.lastIndexOf('.');

          // dotIndex > 0 ensures we ignore hidden files (e.g. ".gitignore" or ".env")
          // and files without any extension.
          if (dotIndex > 0) {
            final extension = fileName.substring(dotIndex); // Extracts e.g., ".dart", ".ts"
            foundExtensions.add(extension);
          }
        }
      }
    }

    // Return the unique set of extensions as a list
    return foundExtensions.toList();
  }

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

  static String _join(String a, String b) {
    final left = a.endsWith('/') ? a.substring(0, a.length - 1) : a;
    final right = b.startsWith('/') ? b.substring(1) : b;
    if (left.isEmpty) return '/$right';
    return '$left/$right';
  }

  static bool _isAbsolutePath(String p) {
    if (p.startsWith('/')) return true;
    return RegExp(r'^[A-Za-z]:[\\/]').hasMatch(p);
  }
}
//TODO Implement scoped override config support and merged resolution in this file. Add a dedicated override model for `.ai_shaper_override.json` with exactly these persisted fields: `overrideAdditionalAiInstructions` (bool), `additionalAiInstructions` (string), `overrideAllowedFileExtensions` (bool), `allowedFileExtensions` (array). Parsing must be robust (missing keys treated safely), but saving must output a complete JSON shape with all bool/value keys and no nulls. Add resolved-config metadata structures that include effective merged values plus source-tracking (which file provided each merged property, nearest found override path, contributing override source set). Implement hierarchical resolution from selected scope folder upward, property-by-property: when a property’s override bool is true in a folder override file, use that value; when false/missing continue upward; if none found fallback to root `.ai_shaper.json`. Explicitly ignore override files at project root (same level as `.ai_shaper.json`). Keep `projectName`, `projectKind`, and `coreProjectFolderName` sourced only from root config. Extend `ProjectConfigProvider` with scope-aware APIs (optional `scopeFolderPath`) for: setting current config, retrieving effective resolved config, retrieving additional instructions, retrieving allowed extensions, and extension validation. Ensure scope-aware extension checks do not force markdown as always-allowed, so scoped empty-allow-list semantics remain possible at runtime.
