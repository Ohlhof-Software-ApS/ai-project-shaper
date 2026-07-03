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

/// Dedicated schema for scoped overrides stored as `.ai_shaper_override.json`.
///
/// Persisted shape is always complete and non-null:
/// {
///   "overrideAdditionalAiInstructions": <bool>,
///   "additionalAiInstructions": <string>,
///   "overrideAllowedFileExtensions": <bool>,
///   "allowedFileExtensions": <array>
/// }
class ProjectConfigOverride {
  static const String fileName = '.ai_shaper_override.json';

  final bool overrideAdditionalAiInstructions;
  final String additionalAiInstructions;
  final bool overrideAllowedFileExtensions;
  final List<String> allowedFileExtensions;

  const ProjectConfigOverride({
    required this.overrideAdditionalAiInstructions,
    required this.additionalAiInstructions,
    required this.overrideAllowedFileExtensions,
    required this.allowedFileExtensions,
  });

  factory ProjectConfigOverride.fromJson(Map<String, dynamic> json) {
    return ProjectConfigOverride(
      overrideAdditionalAiInstructions: _asBool(json['overrideAdditionalAiInstructions']),
      additionalAiInstructions: (json['additionalAiInstructions'] ?? '').toString(),
      overrideAllowedFileExtensions: _asBool(json['overrideAllowedFileExtensions']),
      allowedFileExtensions: _asStringList(json['allowedFileExtensions']),
    );
  }

  factory ProjectConfigOverride.empty() {
    return const ProjectConfigOverride(
      overrideAdditionalAiInstructions: false,
      additionalAiInstructions: '',
      overrideAllowedFileExtensions: false,
      allowedFileExtensions: <String>[],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'overrideAdditionalAiInstructions': overrideAdditionalAiInstructions,
      'additionalAiInstructions': additionalAiInstructions,
      'overrideAllowedFileExtensions': overrideAllowedFileExtensions,
      'allowedFileExtensions': allowedFileExtensions,
    };
  }

  static Future<ProjectConfigOverride?> loadForFolder(String folderPath) async {
    try {
      final file = File('${folderPath.replaceAll('\\', '/')}/$fileName');
      if (!await file.exists()) return null;
      final content = await file.readAsString();
      final decoded = jsonDecode(content);
      if (decoded is! Map<String, dynamic>) return ProjectConfigOverride.empty();
      return ProjectConfigOverride.fromJson(decoded);
    } catch (_) {
      return ProjectConfigOverride.empty();
    }
  }

  static Future<void> saveToFile({
    required String filePath,
    required ProjectConfigOverride config,
  }) async {
    final file = File(filePath);
    await file.parent.create(recursive: true);
    final pretty = const JsonEncoder.withIndent('  ').convert(config.toJson());
    await file.writeAsString('$pretty\n');
  }

  static bool _asBool(dynamic value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    final t = (value ?? '').toString().trim().toLowerCase();
    if (t == 'true' || t == '1' || t == 'yes') return true;
    return false;
  }

  static List<String> _asStringList(dynamic value) {
    if (value is! List) return const <String>[];
    final out = <String>[];
    for (final item in value) {
      final s = item.toString().trim();
      if (s.isEmpty) continue;
      out.add(s);
    }
    return out;
  }
}

/// Effective scope-aware merged config with source metadata/provenance.
class ResolvedProjectConfig {
  final String projectRootPath;
  final String scopeFolderPath;
  final String rootConfigPath;
  final bool rootConfigExists;
  final ProjectConfig rootConfig;

  /// Nearest override file found while walking from scope upwards (excluding root).
  final String? nearestFoundOverridePath;

  /// All discovered override files from scope upwards (excluding root).
  final Set<String> discoveredOverrideSourcePaths;

  /// Override files that actually contributed at least one merged property.
  final Set<String> contributingOverrideSourcePaths;

  final String effectiveAdditionalAiInstructions;
  final List<String> effectiveAllowedFileExtensions;

  /// File path provenance for merged properties.
  final String additionalAiInstructionsSourcePath;
  final String allowedFileExtensionsSourcePath;

  const ResolvedProjectConfig({
    required this.projectRootPath,
    required this.scopeFolderPath,
    required this.rootConfigPath,
    required this.rootConfigExists,
    required this.rootConfig,
    required this.nearestFoundOverridePath,
    required this.discoveredOverrideSourcePaths,
    required this.contributingOverrideSourcePaths,
    required this.effectiveAdditionalAiInstructions,
    required this.effectiveAllowedFileExtensions,
    required this.additionalAiInstructionsSourcePath,
    required this.allowedFileExtensionsSourcePath,
  });

  String get projectName => rootConfig.projectName ?? '';
  String get projectKind => rootConfig.projectKind ?? '';
  String get coreProjectFolderName => rootConfig.coreProjectFolderName;

  Map<String, String> get propertySourceByKey => {
        'projectName': rootConfigPath,
        'projectKind': rootConfigPath,
        'coreProjectFolderName': rootConfigPath,
        'additionalAiInstructions': additionalAiInstructionsSourcePath,
        'allowedFileExtensions': allowedFileExtensionsSourcePath,
      };

  List<String> get editableOverrideSourcePaths {
    final out = <String>{
      ...contributingOverrideSourcePaths,
      if ((nearestFoundOverridePath ?? '').trim().isNotEmpty) nearestFoundOverridePath!,
    }.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return out;
  }
}

class _OverrideEntry {
  final String filePath;
  final ProjectConfigOverride config;

  const _OverrideEntry({required this.filePath, required this.config});
}

/// Simple provider for current effective scoped config values.
class ProjectConfigProvider {
  static String? _currentAdditional;
  static List<String> _currentQaInstructions = [];

  /// Optional orchestration override for effective core folder resolution.
  /// Keyed by normalized project root.
  static final Map<String, String> _overrideCoreProjectFolders = {};

  /// Tracks most recently selected scope per root.
  static final Map<String, String> _currentScopeByRoot = {};

  /// Tracks most recently resolved scoped config per root.
  static final Map<String, ResolvedProjectConfig> _currentResolvedByRoot = {};

  static String get currentAdditional => _currentAdditional ?? '';
  static List<String> get currentQaInstructions => _currentQaInstructions;

  static void setCurrentAdditional(String? value) {
    _currentAdditional = (value ?? '').trim().isEmpty ? null : value!.trim();
  }

  static void setCurrentQaInstructions(List<String> list) {
    _currentQaInstructions = List.unmodifiable(list);
  }

  static void setOverrideCoreProjectFolder(String projectRoot, String? folder) {
    final normRoot = _normalizePath(projectRoot);
    if (folder == null || folder.trim().isEmpty) {
      _overrideCoreProjectFolders.remove(normRoot);
      return;
    }

    final raw = folder.trim().replaceAll('\\', '/');
    final resolved = _isAbsolutePath(raw) ? _normalizePath(raw) : _normalizePath(_join(normRoot, raw));
    _overrideCoreProjectFolders[normRoot] = resolved;
  }

  static String? getCurrentScopeFolderPath(String projectRoot) {
    final normRoot = _normalizePath(projectRoot);
    final scope = _currentScopeByRoot[normRoot];
    if ((scope ?? '').trim().isEmpty) return null;
    return scope;
  }

  static ResolvedProjectConfig? getCurrentResolvedConfig(String projectRoot) {
    final normRoot = _normalizePath(projectRoot);
    return _currentResolvedByRoot[normRoot];
  }

  /// Returns deterministic absolute target path for a scope override config file.
  ///
  /// Behavior:
  /// - Scope normalization and resolution are identical to the internal logic used by
  ///   [getEffectiveResolvedConfig] via [_normalizeScopeFolderPath].
  /// - If [scopeFolderPath] points to a file, parent folder is used.
  /// - Relative scopes are resolved against [projectRoot].
  /// - The returned path is always absolute, normalized and points to:
  ///   `<resolvedScope>/.ai_shaper_override.json`.
  /// - Returns `null` when resolved scope is project root and
  ///   [allowProjectRoot] is `false`.
  static Future<String?> getScopeOverrideConfigFilePath(
    String projectRoot, {
    String? scopeFolderPath,
    bool allowProjectRoot = false,
  }) async {
    final normRoot = _normalizePath(projectRoot);
    final rootDir = Directory(normRoot);
    if (!await rootDir.exists()) {
      throw Exception('given project root dir does not exist');
    }

    final normalizedScope = await _normalizeScopeFolderPath(normRoot, scopeFolderPath);

    if (!allowProjectRoot && _samePath(normalizedScope, normRoot)) {
      return null;
    }

    return _normalizePath('$normalizedScope/${ProjectConfigOverride.fileName}');
  }

  /// Loads and stores current scoped config for [projectRoot].
  static Future<void> setCurrentForRoot(
    String projectRoot, {
    String? scopeFolderPath,
  }) async {
    final resolved = await getEffectiveResolvedConfig(
      projectRoot,
      scopeFolderPath: scopeFolderPath,
    );

    final normRoot = _normalizePath(projectRoot);
    _currentScopeByRoot[normRoot] = resolved.scopeFolderPath;
    _currentResolvedByRoot[normRoot] = resolved;
    setCurrentAdditional(resolved.effectiveAdditionalAiInstructions);
  }

  /// Scope-aware merged config resolution.
  ///
  /// Hierarchical resolution behavior (scope -> parent -> ... -> root exclusive):
  /// - additionalAiInstructions is taken from first override file where
  ///   overrideAdditionalAiInstructions == true.
  /// - allowedFileExtensions is taken from first override file where
  ///   overrideAllowedFileExtensions == true.
  /// - If not found, fallback is root `.ai_shaper.json` values.
  ///
  /// Override files at project root are intentionally ignored.
  static Future<ResolvedProjectConfig> getEffectiveResolvedConfig(
    String projectRoot, {
    String? scopeFolderPath,
  }) async {
    final normRoot = _normalizePath(projectRoot);
    final rootDir = Directory(normRoot);
    if (!await rootDir.exists()) {
      throw Exception('given project root dir does not exist');
    }

    final rootConfigPath = '$normRoot/.ai_shaper.json';
    final rootConfigExists = await File(rootConfigPath).exists();
    final loadedRoot = await ProjectConfig.loadFor(normRoot);

    final rootConfig = loadedRoot ??
        const ProjectConfig(
          projectName: null,
          projectKind: null,
          additionalAiInstructions: '',
          allowedFileExtensions: <String>[],
          coreProjectFolderName: 'lib',
        );

    final normalizedScope = await _normalizeScopeFolderPath(
      normRoot,
      scopeFolderPath,
    );

    final entries = await _collectOverridesFromScopeToRootExclusive(
      projectRoot: normRoot,
      scopeFolderPath: normalizedScope,
    );

    String effectiveAdditional = (rootConfig.additionalAiInstructions ?? '').trim();
    String addSourcePath = rootConfigPath;

    List<String> effectiveAllowed = _normalizeExtensions(rootConfig.allowedFileExtensions);
    String extSourcePath = rootConfigPath;

    final discovered = <String>{};
    final contributing = <String>{};
    String? nearest;

    for (final entry in entries) {
      discovered.add(entry.filePath);
      nearest ??= entry.filePath;
    }

    for (final entry in entries) {
      if (entry.config.overrideAdditionalAiInstructions) {
        effectiveAdditional = entry.config.additionalAiInstructions;
        addSourcePath = entry.filePath;
        contributing.add(entry.filePath);
        break;
      }
    }

    for (final entry in entries) {
      if (entry.config.overrideAllowedFileExtensions) {
        effectiveAllowed = _normalizeExtensions(entry.config.allowedFileExtensions);
        extSourcePath = entry.filePath;
        contributing.add(entry.filePath);
        break;
      }
    }

    return ResolvedProjectConfig(
      projectRootPath: normRoot,
      scopeFolderPath: normalizedScope,
      rootConfigPath: rootConfigPath,
      rootConfigExists: rootConfigExists,
      rootConfig: rootConfig,
      nearestFoundOverridePath: nearest,
      discoveredOverrideSourcePaths: discovered,
      contributingOverrideSourcePaths: contributing,
      effectiveAdditionalAiInstructions: effectiveAdditional,
      effectiveAllowedFileExtensions: effectiveAllowed,
      additionalAiInstructionsSourcePath: addSourcePath,
      allowedFileExtensionsSourcePath: extSourcePath,
    );
  }

  static Future<String> getAdditionalAiInstructions(
    String projectRoot, {
    String? scopeFolderPath,
  }) async {
    final resolved = await getEffectiveResolvedConfig(
      projectRoot,
      scopeFolderPath: scopeFolderPath,
    );
    return resolved.effectiveAdditionalAiInstructions;
  }

  /// Returns the effective core folder path for a project.
  ///
  /// Resolution order:
  /// 1) Optional override-core folder map (unless disabled)
  /// 2) Root `.ai_shaper.json` coreProjectFolderName
  /// 3) `<projectRoot>/lib` if exists
  /// 4) `<projectRoot>/src` if exists
  /// 5) configured candidate path even if missing
  /// 6) project root
  ///
  /// `scopeFolderPath` is accepted for API consistency but core folder remains
  /// sourced from root config/override-core policy only.
  static Future<String> getCoreProjectFolderPath(
    String projectRoot, {
    String? scopeFolderPath,
    bool useOverrideCoreFolder = true,
  }) async {
    final normalizedRoot = _normalizePath(projectRoot);
    if (normalizedRoot.isEmpty) return projectRoot;

    final rootDir = Directory(normalizedRoot);
    if (!await rootDir.exists()) {
      throw Exception('given project root dir does not exist');
    }

    if (useOverrideCoreFolder && _overrideCoreProjectFolders.containsKey(normalizedRoot)) {
      return _overrideCoreProjectFolders[normalizedRoot]!;
    }

    String? configuredCandidate;
    try {
      final cfg = await ProjectConfig.loadFor(normalizedRoot);
      final configuredName = (cfg?.coreProjectFolderName ?? '').trim();
      if (configuredName.isNotEmpty) {
        configuredCandidate = _isAbsolutePath(configuredName)
            ? _normalizePath(configuredName)
            : _normalizePath(_join(normalizedRoot, configuredName));

        if (await Directory(configuredCandidate).exists()) {
          return configuredCandidate;
        }
      }
    } catch (_) {
      // Ignore and continue deterministic fallback chain.
    }

    final libPath = _join(normalizedRoot, 'lib');
    if (await Directory(libPath).exists()) return _normalizePath(libPath);

    final srcPath = _join(normalizedRoot, 'src');
    if (await Directory(srcPath).exists()) return _normalizePath(srcPath);

    if ((configuredCandidate ?? '').trim().isNotEmpty) {
      return configuredCandidate!;
    }

    return normalizedRoot;
  }

  static Future<List<String>> getAllowedFileExtensions(
    String projectRoot, {
    String? scopeFolderPath,
  }) async {
    final resolved = await getEffectiveResolvedConfig(
      projectRoot,
      scopeFolderPath: scopeFolderPath,
    );
    return List<String>.from(resolved.effectiveAllowedFileExtensions);
  }

  /// Scope-aware extension validation.
  ///
  /// IMPORTANT: no unconditional markdown bypass is applied.
  /// If effective allowed extension set is empty, this returns false.
  static Future<bool> isAllowedExtension(
    String projectRoot,
    String path, {
    String? scopeFolderPath,
  }) async {
    final ext = _extensionOf(path);
    if (ext.isEmpty) return false;

    final allowed = await getAllowedFileExtensions(
      projectRoot,
      scopeFolderPath: scopeFolderPath,
    );
    if (allowed.isEmpty) return false;

    return _normalizeExtensions(allowed).contains(ext);
  }

  static Future<String> fallbackNewFilePath({String? scopeFolderPath}) async {
    final projectRoot = currentGlobalEditorRootPath;
    final allowed = await getAllowedFileExtensions(
      projectRoot,
      scopeFolderPath: scopeFolderPath,
    );
    if (allowed.isEmpty) {
      throw Exception('no allowed file extensions configured for the active scope');
    }

    final coreAbs = await getCoreProjectFolderPath(
      projectRoot,
      scopeFolderPath: scopeFolderPath,
    );
    final coreRel = _toProjectRelative(coreAbs, projectRoot);
    final firstExtension = allowed.first;

    final folder = coreRel.trim().isEmpty ? 'lib' : coreRel;
    return '$folder/new_file$firstExtension';
  }

  static Future<List<_OverrideEntry>> _collectOverridesFromScopeToRootExclusive({
    required String projectRoot,
    required String scopeFolderPath,
  }) async {
    final entries = <_OverrideEntry>[];

    var current = _normalizePath(scopeFolderPath);
    final root = _normalizePath(projectRoot);

    while (_isWithinRoot(root, current) && !_samePath(current, root)) {
      final filePath = '$current/${ProjectConfigOverride.fileName}';
      final file = File(filePath);
      if (await file.exists()) {
        final cfg = await ProjectConfigOverride.loadForFolder(current);
        if (cfg != null) {
          entries.add(_OverrideEntry(filePath: _normalizePath(filePath), config: cfg));
        }
      }

      final parent = _parentPath(current);
      if (_samePath(parent, current)) break;
      current = parent;
    }

    return entries;
  }

  static Future<String> _normalizeScopeFolderPath(String projectRoot, String? scopeFolderPath) async {
    final root = _normalizePath(projectRoot);
    final requested = (scopeFolderPath ?? '').trim();
    if (requested.isEmpty) return root;

    String scopeAbs;
    if (_isAbsolutePath(requested)) {
      scopeAbs = _normalizePath(requested);
    } else {
      scopeAbs = _normalizePath(_join(root, requested));
    }

    if (!_isWithinRoot(root, scopeAbs)) {
      return root;
    }

    String candidate = scopeAbs;

    try {
      final type = await FileSystemEntity.type(candidate, followLinks: false);
      if (type == FileSystemEntityType.file) {
        candidate = _parentPath(candidate);
      }
    } catch (_) {
      // ignore, continue below
    }

    // If candidate does not exist, walk up to nearest existing ancestor inside root.
    while (!_samePath(candidate, root) && !await Directory(candidate).exists()) {
      final parent = _parentPath(candidate);
      if (_samePath(parent, candidate)) break;
      candidate = parent;
      if (!_isWithinRoot(root, candidate)) return root;
    }

    return _normalizePath(candidate);
  }

  static String _toProjectRelative(String maybeAbsolutePath, String projectRoot) {
    var p = _normalizePath(maybeAbsolutePath);
    final root = _normalizePath(projectRoot);

    if (_samePath(p, root)) return '';
    if (_isWithinRoot(root, p)) {
      p = p.substring(root.length);
      if (p.startsWith('/')) p = p.substring(1);
      return p;
    }

    return p;
  }

  static String _extensionOf(String path) {
    final norm = path.toLowerCase().replaceAll('\\', '/').trim();
    final slash = norm.lastIndexOf('/');
    final name = slash == -1 ? norm : norm.substring(slash + 1);
    final dot = name.lastIndexOf('.');
    if (dot <= 0) return '';
    return name.substring(dot);
  }

  static List<String> _normalizeExtensions(Iterable<String> input) {
    final out = <String>{};
    for (final raw in input) {
      var e = raw.trim().toLowerCase();
      if (e.isEmpty) continue;
      if (!e.startsWith('.')) e = '.$e';
      out.add(e);
    }
    return out.toList();
  }

  static String _normalizePath(String path) {
    var p = path.replaceAll('\\', '/').trim();
    while (p.endsWith('/') && p.length > 1) {
      p = p.substring(0, p.length - 1);
    }
    return p;
  }

  static String _join(String a, String b) {
    final left = _normalizePath(a);
    var right = b.replaceAll('\\', '/').trim();
    while (right.startsWith('/')) {
      right = right.substring(1);
    }
    if (left.isEmpty) return '/$right';
    return '$left/$right';
  }

  static bool _samePath(String a, String b) {
    return _normalizePath(a) == _normalizePath(b);
  }

  static bool _isWithinRoot(String root, String path) {
    final r = _normalizePath(root);
    final p = _normalizePath(path);
    if (p == r) return true;
    return p.startsWith('$r/');
  }

  static String _parentPath(String p) {
    final n = _normalizePath(p);
    final idx = n.lastIndexOf('/');
    if (idx <= 0) return n;
    return n.substring(0, idx);
  }

  static bool _isAbsolutePath(String p) {
    if (p.startsWith('/')) return true;
    return RegExp(r'^[A-Za-z]:[\\/]').hasMatch(p);
  }
}
//TODO Replace the single-config/single-folder project config core with an active multi-config, multi-folder system. Update `ProjectConfig` so the persisted root config field is `coreProjectFolderNames: List<String>` and `toJson()` writes that list. `fromJson()` may migrate legacy `coreProjectFolderName`/`coreFolderName` into a single-item list, but all new code must use the list. Add config discovery for `.ai_shaper.json` as the `default` config and named configs stored beside it as `.ai_shaper_{sanitized_config_name}.json`. Add active config state per normalized project root, a notifier or equivalent refresh mechanism, `listAvailableConfigs`, `setActiveConfigForRoot`, `resetActiveConfigForRoot`, and `createNamedConfigFromDefault` that copies the default config file and activates the new config. Add immutable snapshot classes such as `ProjectConfigSnapshot` and per-folder policy entries containing config name, config file path, root path, folder rel path, folder abs path, effective allowed extensions, effective additional instructions, and source paths. Implement `resolveActiveConfigSnapshot(projectRoot)` that validates the active config file is readable JSON, has a non-empty folder list, each folder path is relative and safely inside the project root, slash-separated values like `lib/module_1` remain nested folders, every listed folder exists and is readable, and each folder has a non-empty allowed-extension policy. This method must throw an explicit config exception with a human-readable reason instead of falling back to `lib`, `src`, project root, stale override core folders, or current global state. Keep folder override files working for additional instructions/extensions, but resolve them against the active config file. Remove the override-core-folder mechanism as a workflow scope source.
