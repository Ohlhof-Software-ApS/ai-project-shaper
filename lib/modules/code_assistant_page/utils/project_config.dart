import 'dart:collection';
import 'dart:convert';
import 'dart:io';

class ProjectConfig {
  final String? additionalAiInstructions;
  final List<String>? allowedFileExtensions;

  const ProjectConfig({this.additionalAiInstructions, this.allowedFileExtensions});

  factory ProjectConfig.fromJson(Map<String, dynamic> json) {
    final add = (json['additionalAiInstructions'] ?? json['additional_instructions'] ?? '')
        .toString()
        .trim();
    final exts = (json['allowedFileExtensions'] as List?)?.map((e) => e.toString().trim()).toList();
    return ProjectConfig(
      additionalAiInstructions: add.isEmpty ? null : add,
      allowedFileExtensions: exts == null || exts.isEmpty ? null : exts,
    );
  }

  Map<String, dynamic> toJson() => {
        'additionalAiInstructions': additionalAiInstructions,
        'allowedFileExtensions': allowedFileExtensions,
      };

  static final Map<String, ProjectConfig?> _cache = HashMap();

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

  static String get currentAdditional => _currentAdditional ?? '';

  static void setCurrentAdditional(String? value) {
    _currentAdditional = (value ?? '').trim().isEmpty ? null : value!.trim();
  }

  /// Convenience to load config for a root and set provider state.
  static Future<void> setCurrentForRoot(String projectRoot) async {
    // Use cache when available; if not cached, load and cache it.
    ProjectConfig? cfg;
    if (_cache.containsKey(projectRoot)) {
      cfg = _cache[projectRoot];
    } else {
      cfg = await ProjectConfig.loadFor(projectRoot);
      _cache[projectRoot] = cfg;
    }
    setCurrentAdditional(cfg?.additionalAiInstructions);
  }

  // internal cache for fast reuse across sessions in one runtime
  static final Map<String, ProjectConfig?> _cache = <String, ProjectConfig?>{};

  /// Returns true when [path] (relative or absolute) has an allowed extension per project config.
  /// .md files are always allowed. If config missing or list empty, true.
  static Future<bool> isAllowedExtension(String projectRoot, String path) async {
    // normalize ext
    final ext = _extensionOf(path);
    if (ext == '.md' || ext == '.markdown' || ext == '.mdown') return true;

    ProjectConfig? cfg;
    if (_cache.containsKey(projectRoot)) {
      cfg = _cache[projectRoot];
      // Lazy refresh only when not present; keep simple.
    } else {
      cfg = await ProjectConfig.loadFor(projectRoot);
      _cache[projectRoot] = cfg;
    }

    final allowed = cfg?.allowedFileExtensions;
    if (allowed == null || allowed.isEmpty) return true;
    return allowed.map((e) => e.toLowerCase().trim()).contains(ext);
  }

  static String _extensionOf(String path) {
    final norm = path.toLowerCase().replaceAll('\\', '/');
    final dot = norm.lastIndexOf('.');
    if (dot < 0) return '';
    return norm.substring(dot);
  }
}
