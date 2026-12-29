import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/meta_store.dart';
import 'package:ai_project_shaper/modules/editor_browser/data/utils/path_filters.dart';
import 'package:flutter/foundation.dart';

class ProjectConfigException implements Exception {
  final String message;
  const ProjectConfigException(this.message);

  @override
  String toString() => message;
}

/// One configured scope entry of a project config.
///
/// Supported JSON forms inside `coreProjectFolderNames`:
/// - Local string: `"lib"` or `"lib/module_1"` (local, writable)
/// - Compact cross-project string:
///   - `"@project_c/lib"`   -> sibling project scope, READ-ONLY (default)
///   - `"@rw:project_c/lib"` -> sibling project scope, writable (explicit opt-in)
///   - `"@project_c"`       -> whole sibling project, READ-ONLY
/// - Object form (canonical; required for WP7 fields):
///   {
///     "path": "deploy",                 // "" = whole project (local: RO only)
///     "project": "project_c",           // optional sibling project
///     "readOnly": true,
///     "allowedFileNames": ["Dockerfile", ".gitignore"],  // WP7
///     "allowedFileExtensions": [".dart"]                 // WP7 per-scope override
///   }
///
/// WP7 semantics:
/// - allowedFileNames: exact file names (case-insensitive) attached in
///   ADDITION to extension matches. Dot-named files are always read-only.
/// - allowedFileExtensions (nullable): null = inherit root config/overrides;
///   [] = no extension matching for this scope (names-only scope).
/// - Local empty-path scopes ("whole project") must be readOnly:true.
///
/// Cross-project entries always reference a folder DIRECTLY under
/// [kAiProjectsFolderPath]. Relative traversal (`..`, `.`) stays banned.
class ScopeEntry {
  /// Project-relative path inside the owning project. May be empty for
  /// cross-project entries or read-only local entries (whole project).
  final String path;

  /// Sibling project folder name under [kAiProjectsFolderPath].
  /// Null means: the anchor (local) project owns this scope.
  final String? project;

  /// Read-only scopes are attached as context but must never receive writes.
  /// Defaults: local -> false, cross-project -> true.
  final bool readOnly;

  /// WP7: exact file names allowed in this scope in addition to extensions.
  final List<String> allowedFileNames;

  /// WP7: per-scope extension override. null = inherit; [] = names-only.
  final List<String>? allowedFileExtensions;

  const ScopeEntry({
    required this.path,
    this.project,
    required this.readOnly,
    this.allowedFileNames = const <String>[],
    this.allowedFileExtensions,
  });

  bool get isCrossProject => (project ?? '').trim().isNotEmpty;

  String get dedupeKey {
    final names = allowedFileNames.map((e) => e.toLowerCase()).toList()..sort();
    return '${project ?? ''}::$path::$readOnly::${names.join('|')}';
  }

  /// True when this entry cannot be expressed as a compact string.
  bool get needsObjectForm =>
      allowedFileNames.isNotEmpty ||
      allowedFileExtensions != null ||
      (!isCrossProject && readOnly) ||
      (!isCrossProject && path.isEmpty);

  /// Compact string form (lossy for WP7 fields — use [toSerializable]).
  String toCompactString() {
    if (!isCrossProject) return path;
    final body = path.isEmpty ? project! : '$project/$path';
    return readOnly ? '@$body' : '@rw:$body';
  }

  /// WP7: lossless serialization — compact string when possible, object form
  /// when the entry carries fields the compact syntax cannot express.
  dynamic toSerializable() {
    if (!needsObjectForm) return toCompactString();

    return <String, dynamic>{
      if (isCrossProject) 'project': project,
      'path': path,
      'readOnly': readOnly,
      if (allowedFileNames.isNotEmpty) 'allowedFileNames': allowedFileNames,
      if (allowedFileExtensions != null) 'allowedFileExtensions': allowedFileExtensions,
    };
  }

  static ScopeEntry parse(dynamic raw) {
    if (raw is Map) {
      final map = Map<String, dynamic>.from(raw);

      final projectRaw = (map['project'] ?? '').toString().trim();
      final String? project = projectRaw.isEmpty ? null : _validateScopeProjectName(projectRaw);

      final bool defaultReadOnly = project != null;
      final bool readOnly = map.containsKey('readOnly') ? _asBool(map['readOnly']) : defaultReadOnly;

      final pathRaw = (map['path'] ?? '').toString().trim();
      final String path;
      if (pathRaw.isEmpty) {
        if (project == null && !readOnly) {
          throw const ProjectConfigException(
            'A local whole-project scope (empty path) must be read-only. '
            'Set "readOnly": true, or provide a folder path.',
          );
        }
        path = '';
      } else {
        path = _normalizeConfiguredFolderPathValue(pathRaw);
      }

      final names = _normalizeAllowedFileNamesList(map['allowedFileNames']);

      List<String>? scopeExts;
      if (map.containsKey('allowedFileExtensions')) {
        final rawExts = map['allowedFileExtensions'];
        if (rawExts is! List) {
          throw const ProjectConfigException(
            'Scope entry "allowedFileExtensions" must be a list of extensions.',
          );
        }
        scopeExts = _normalizeExtensions(rawExts.map((e) => e.toString()));
      }

      return ScopeEntry(
        path: path,
        project: project,
        readOnly: readOnly,
        allowedFileNames: names,
        allowedFileExtensions: scopeExts,
      );
    }

    final s = (raw ?? '').toString().trim();
    if (s.isEmpty) {
      throw const ProjectConfigException('Configured folder entry cannot be empty.');
    }

    if (s.startsWith('@')) {
      var rest = s.substring(1).trim();
      var readOnly = true;

      if (rest.toLowerCase().startsWith('rw:')) {
        readOnly = false;
        rest = rest.substring(3).trim();
      }

      rest = rest.replaceAll('\\', '/');
      while (rest.startsWith('/')) {
        rest = rest.substring(1);
      }
      while (rest.endsWith('/') && rest.length > 1) {
        rest = rest.substring(0, rest.length - 1);
      }

      if (rest.isEmpty) {
        throw ProjectConfigException('Cross-project scope entry "$s" is missing a project name.');
      }

      final idx = rest.indexOf('/');
      final projectName = idx == -1 ? rest : rest.substring(0, idx);
      final pathPart = idx == -1 ? '' : rest.substring(idx + 1).trim();

      final project = _validateScopeProjectName(projectName);
      final path = pathPart.isEmpty ? '' : _normalizeConfiguredFolderPathValue(pathPart);

      return ScopeEntry(path: path, project: project, readOnly: readOnly);
    }

    return ScopeEntry(
      path: _normalizeConfiguredFolderPathValue(s),
      project: null,
      readOnly: false,
    );
  }
}

class ProjectConfig {
  final String? projectName;
  final String? projectKind;
  final String? additionalAiInstructions;
  final List<String> allowedFileExtensions;

  /// Canonical scope model. Mixed string/object JSON entries are parsed
  /// into [ScopeEntry] values.
  final List<ScopeEntry> scopeEntries;

  const ProjectConfig({
    this.projectName,
    this.projectKind,
    this.additionalAiInstructions,
    required this.allowedFileExtensions,
    required this.scopeEntries,
  });

  factory ProjectConfig.fromJson(Map<String, dynamic> json) {
    final projectNameRaw = (json['projectName'] ?? '').toString().trim();
    final projectKindRaw = (json['projectKind'] ?? '').toString().trim();
    final addRaw = (json['additionalAiInstructions'] ?? json['additional_instructions'] ?? '').toString();

    final exts = _normalizeExtensions(_asStringList(json['allowedFileExtensions']));

    final entries = <ScopeEntry>[];
    final seen = <String>{};

    final rawList = json['coreProjectFolderNames'];
    if (rawList is List) {
      for (final item in rawList) {
        final entry = ScopeEntry.parse(item);
        if (seen.add(entry.dedupeKey)) {
          entries.add(entry);
        }
      }
    }

    if (entries.isEmpty) {
      final legacy = (json['coreProjectFolderName'] ?? json['coreFolderName'] ?? '').toString().trim();
      if (legacy.isNotEmpty) {
        entries.add(ScopeEntry.parse(legacy));
      }
    }

    if (entries.isEmpty) {
      throw const ProjectConfigException('Missing required field: coreProjectFolderNames');
    }

    return ProjectConfig(
      projectName: projectNameRaw.isEmpty ? null : projectNameRaw,
      projectKind: projectKindRaw.isEmpty ? null : projectKindRaw,
      additionalAiInstructions: addRaw.trim().isEmpty ? null : addRaw,
      allowedFileExtensions: exts,
      scopeEntries: List.unmodifiable(entries),
    );
  }

  Map<String, dynamic> toJson() => {
        'projectName': projectName ?? '',
        'projectKind': projectKind ?? '',
        'additionalAiInstructions': additionalAiInstructions ?? '',
        'allowedFileExtensions': allowedFileExtensions,
        // WP7: lossless serialization. Plain scopes stay compact strings,
        // entries with WP7 fields or local-RO become object form.
        'coreProjectFolderNames': scopeEntries.map((e) => e.toSerializable()).toList(growable: false),
      };

  /// Backward-compat view for older display call sites (lossy for WP7 fields).
  List<String> get coreProjectFolderNames =>
      scopeEntries.map((e) => e.toCompactString()).toList(growable: false);

  /// Backward-compat helper for older call sites.
  String get coreProjectFolderName {
    if (scopeEntries.isEmpty) return 'lib';
    return scopeEntries.first.toCompactString();
  }

  static Future<ProjectConfig?> loadFor(
    String projectRoot, {
    String? configFilePath,
  }) async {
    final root = _normalizePath(projectRoot);
    final filePath = _normalizePath(configFilePath ?? '$root/.ai_shaper.json');
    final file = File(filePath);
    if (!await file.exists()) {
      throw ProjectConfigException('Config file does not exist: $filePath');
    }

    final data = await file.readAsString();
    final jsonMap = jsonDecode(data);
    if (jsonMap is! Map<String, dynamic>) {
      throw ProjectConfigException('Config file is not valid JSON object: $filePath');
    }
    return ProjectConfig.fromJson(jsonMap);
  }
}

class ProjectConfigDescriptor {
  final String name;
  final String filePath;
  final bool isDefault;
  final bool isActive;

  const ProjectConfigDescriptor({
    required this.name,
    required this.filePath,
    required this.isDefault,
    required this.isActive,
  });

  ProjectConfigDescriptor copyWith({
    String? name,
    String? filePath,
    bool? isDefault,
    bool? isActive,
  }) {
    return ProjectConfigDescriptor(
      name: name ?? this.name,
      filePath: filePath ?? this.filePath,
      isDefault: isDefault ?? this.isDefault,
      isActive: isActive ?? this.isActive,
    );
  }
}

/// Dedicated schema for scoped overrides stored as `.ai_shaper_override.json`.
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

  /// Loads the override config from [folderPath].
  ///
  /// Important fail-closed behavior:
  /// - Missing override file => returns null.
  /// - Existing but unreadable/invalid override file => throws [ProjectConfigException].
  static Future<ProjectConfigOverride?> loadForFolder(String folderPath) async {
    final folder = _normalizePath(folderPath);
    final filePath = _normalizePath('$folder/$fileName');
    final file = File(filePath);

    if (!await file.exists()) return null;

    final String content;
    try {
      content = await file.readAsString();
    } catch (e) {
      throw ProjectConfigException('Override config exists but cannot be read: $filePath -> $e');
    }

    final dynamic decoded;
    try {
      decoded = jsonDecode(content);
    } catch (e) {
      throw ProjectConfigException('Override config is invalid JSON: $filePath -> $e');
    }

    if (decoded is! Map) {
      throw ProjectConfigException('Override config is not a JSON object: $filePath');
    }

    try {
      return ProjectConfigOverride.fromJson(Map<String, dynamic>.from(decoded));
    } catch (e) {
      throw ProjectConfigException('Override config has invalid shape: $filePath -> $e');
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
}

class ResolvedProjectConfig {
  final String configName;
  final String projectRootPath;
  final String scopeFolderPath;
  final String rootConfigPath;
  final bool rootConfigExists;
  final ProjectConfig rootConfig;

  final String? nearestFoundOverridePath;
  final Set<String> discoveredOverrideSourcePaths;
  final Set<String> contributingOverrideSourcePaths;

  final String effectiveAdditionalAiInstructions;
  final List<String> effectiveAllowedFileExtensions;

  final String additionalAiInstructionsSourcePath;
  final String allowedFileExtensionsSourcePath;

  const ResolvedProjectConfig({
    required this.configName,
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
  List<String> get coreProjectFolderNames => rootConfig.coreProjectFolderNames;

  Map<String, String> get propertySourceByKey => {
        'projectName': rootConfigPath,
        'projectKind': rootConfigPath,
        'coreProjectFolderNames': rootConfigPath,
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

class ProjectConfigFolderPolicy {
  final String configName;
  final String configFilePath;

  /// Anchor project root (where the active config file lives).
  final String projectRootPath;

  /// Root of the project that owns this scope. Equals [projectRootPath]
  /// for local scopes; equals the sibling project root for cross-project scopes.
  final String ownerProjectRootPath;

  /// Relative to the snapshot's effectiveRootPath.
  final String folderRelPath;
  final String folderAbsPath;

  /// Read-only scopes are context-only.
  final bool isReadOnly;

  final Set<String> effectiveAllowedFileExtensions;

  /// WP7: exact file names allowed in this scope (matched case-insensitively).
  final Set<String> effectiveAllowedFileNames;

  final String effectiveAdditionalAiInstructions;
  final String additionalAiInstructionsSourcePath;
  final String allowedFileExtensionsSourcePath;

  const ProjectConfigFolderPolicy({
    required this.configName,
    required this.configFilePath,
    required this.projectRootPath,
    required this.ownerProjectRootPath,
    required this.folderRelPath,
    required this.folderAbsPath,
    required this.isReadOnly,
    required this.effectiveAllowedFileExtensions,
    this.effectiveAllowedFileNames = const <String>{},
    required this.effectiveAdditionalAiInstructions,
    required this.additionalAiInstructionsSourcePath,
    required this.allowedFileExtensionsSourcePath,
  });

  /// WP7: case-insensitive exact-name match against the allowlist.
  bool allowsFileName(String fileName) {
    if (effectiveAllowedFileNames.isEmpty) return false;

    final b = fileName.trim().toLowerCase();
    if (b.isEmpty) return false;

    for (final n in effectiveAllowedFileNames) {
      if (n.toLowerCase() == b) return true;
    }

    return false;
  }
}

class ProjectConfigSnapshot {
  final String configName;
  final String configFilePath;

  /// Anchor project root (where the config file lives). Semantics unchanged.
  final String projectRootPath;

  /// Root that all folderRelPaths are relative to.
  /// - == [projectRootPath] when the config has no cross-project entries,
  /// - == [kAiProjectsFolderPath] when any cross-project entry exists.
  final String effectiveRootPath;

  final List<ProjectConfigFolderPolicy> folderPolicies;

  const ProjectConfigSnapshot({
    required this.configName,
    required this.configFilePath,
    required this.projectRootPath,
    required this.effectiveRootPath,
    required this.folderPolicies,
  });

  bool get isWorkspaceMode => !_samePath(effectiveRootPath, projectRootPath);

  List<ProjectConfigFolderPolicy> get writeFolderPolicies =>
      folderPolicies.where((p) => !p.isReadOnly).toList(growable: false);

  List<ProjectConfigFolderPolicy> get readOnlyFolderPolicies =>
      folderPolicies.where((p) => p.isReadOnly).toList(growable: false);

  List<String> get activeFolderRelPaths => folderPolicies.map((e) => e.folderRelPath).toList(growable: false);
  List<String> get activeFolderAbsPaths => folderPolicies.map((e) => e.folderAbsPath).toList(growable: false);

  List<String> get activeWriteFolderRelPaths =>
      writeFolderPolicies.map((e) => e.folderRelPath).toList(growable: false);
  List<String> get activeWriteFolderAbsPaths =>
      writeFolderPolicies.map((e) => e.folderAbsPath).toList(growable: false);

  List<String> get unionAllowedExtensions {
    final out = <String>{};
    for (final p in folderPolicies) {
      out.addAll(p.effectiveAllowedFileExtensions);
    }
    final list = out.toList()..sort();
    return list;
  }

  /// WP7: union of all allowlisted exact file names across policies.
  List<String> get unionAllowedFileNames {
    final out = <String>{};
    for (final p in folderPolicies) {
      out.addAll(p.effectiveAllowedFileNames);
    }
    final list = out.toList()..sort();
    return list;
  }

  String get combinedAdditionalInstructions {
    final seen = <String>{};
    final blocks = <String>[];

    for (final p in folderPolicies) {
      final text = p.effectiveAdditionalAiInstructions.trim();
      if (text.isEmpty) continue;
      if (seen.add(text)) {
        blocks.add(text);
      }
    }

    return blocks.join('\n\n').trim();
  }

  /// WP7: READ eligibility (snapshot attachment) — extension match OR
  /// exact-name allowlist match (including dot-named files).
  bool isReadEligibleRelativePath(String relativePath) {
    final rel = _normalizeRelative(relativePath);
    if (rel.isEmpty) return false;

    final policy = matchingFolderPolicyForRelativePath(rel);
    if (policy == null) return false;

    final ext = _extensionOf(rel);
    if (ext.isNotEmpty && policy.effectiveAllowedFileExtensions.contains(ext)) return true;

    return policy.allowsFileName(_basename(rel));
  }

  /// WP7: WRITE eligibility (generated code / task targets) — extension match
  /// OR exact-name allowlist match; dot-named files are NEVER write-eligible.
  ///
  /// Note: read-only scope filtering happens at the write-scope-list level;
  /// this method only decides extension/name policy for the matched folder.
  bool isWriteEligibleRelativePath(String relativePath) {
    final rel = _normalizeRelative(relativePath);
    if (rel.isEmpty) return false;

    final policy = matchingFolderPolicyForRelativePath(rel);
    if (policy == null) return false;

    final base = _basename(rel);
    if (base.startsWith('.')) return false; // dot-named files: read-only context, always

    final ext = _extensionOf(rel);
    if (ext.isNotEmpty && policy.effectiveAllowedFileExtensions.contains(ext)) return true;

    return policy.allowsFileName(base);
  }

  ProjectConfigFolderPolicy? matchingFolderPolicyForRelativePath(String relativePath) {
    final rel = _normalizeRelative(relativePath);
    ProjectConfigFolderPolicy? best;

    for (final policy in folderPolicies) {
      final scope = _normalizeRelative(policy.folderRelPath);
      if (!_isInsideScope(rel, scope)) continue;
      if (best == null || scope.length > _normalizeRelative(best.folderRelPath).length) {
        best = policy;
      }
    }

    return best;
  }

  ProjectConfigFolderPolicy? matchingFolderPolicyForAbsolutePath(String absolutePath) {
    final abs = _normalizePath(absolutePath);
    final root = _normalizePath(effectiveRootPath);

    if (!_isWithinRoot(root, abs)) return null;

    final rel = _toProjectRelativePath(abs, root);
    return matchingFolderPolicyForRelativePath(rel);
  }

  bool isAbsolutePathInsideConfiguredFolders(String absolutePath) {
    return matchingFolderPolicyForAbsolutePath(absolutePath) != null;
  }
}

class _OverrideEntry {
  final String filePath;
  final ProjectConfigOverride config;

  const _OverrideEntry({required this.filePath, required this.config});
}

class ProjectConfigProvider {
  static String? _currentAdditional;
  static List<String> _currentQaInstructions = [];

  static final Map<String, String> _activeConfigNameByRoot = {};

  /// Compatibility cache for older config-editor style call sites.
  static final Map<String, ResolvedProjectConfig> _lastResolvedCompatByRoot = {};

  static final ValueNotifier<int> _activeConfigStateNotifier = ValueNotifier<int>(0);

  static ValueListenable<int> get activeConfigStateNotifier => _activeConfigStateNotifier;

  static String get currentAdditional => _currentAdditional ?? '';
  static List<String> get currentQaInstructions => _currentQaInstructions;

  static void setCurrentAdditional(String? value) {
    _currentAdditional = (value ?? '').trim().isEmpty ? null : value!.trim();
  }

  static void setCurrentQaInstructions(List<String> list) {
    _currentQaInstructions = List.unmodifiable(list);
  }

  static Future<List<ProjectConfigDescriptor>> listAvailableConfigs(String projectRoot) async {
    final root = _normalizePath(projectRoot);
    final descriptors = await _listAvailableConfigDescriptors(root);

    if (descriptors.isEmpty) {
      return const <ProjectConfigDescriptor>[];
    }

    final stored = await _rememberedActiveConfigNameForRoot(root) ?? 'default';
    var activeName = stored;

    final hasStored = descriptors.any((d) => d.name == stored);
    if (!hasStored) {
      final defaultCfg = descriptors.where((d) => d.isDefault).toList(growable: false);
      activeName = defaultCfg.isNotEmpty ? defaultCfg.first.name : descriptors.first.name;
      _activeConfigNameByRoot[root] = activeName;

      try {
        await _persistActiveConfigName(root, activeName);
      } catch (_) {}

      _notifyActiveConfigStateChanged();
    }

    return descriptors.map((d) => d.copyWith(isActive: d.name == activeName)).toList(growable: false);
  }

  static Future<String> getActiveConfigNameForRoot(String projectRoot) async {
    final list = await listAvailableConfigs(projectRoot);
    if (list.isEmpty) {
      throw const ProjectConfigException(
        'No project config files found. Expected .ai_shaper.json or .ai_shaper_<name>.json in project root.',
      );
    }

    for (final item in list) {
      if (item.isActive) return item.name;
    }

    return list.first.name;
  }

  static Future<void> setActiveConfigForRoot(String projectRoot, String configName) async {
    final root = _normalizePath(projectRoot);

    final normalizedName =
        configName.trim().toLowerCase() == 'default' ? 'default' : sanitizeConfigName(configName);

    final available = await _listAvailableConfigDescriptors(root);
    if (available.isEmpty) {
      throw const ProjectConfigException('No config files available for activation in this project.');
    }

    final target = available.where((d) => d.name == normalizedName).toList(growable: false);
    if (target.isEmpty) {
      throw ProjectConfigException('Config "$normalizedName" does not exist for this project.');
    }

    await _persistActiveConfigName(root, normalizedName);

    _activeConfigNameByRoot[root] = normalizedName;
    _lastResolvedCompatByRoot.remove(root);
    _notifyActiveConfigStateChanged();

    await resolveActiveConfigSnapshot(root);
  }

  static Future<void> resetActiveConfigForRoot(String projectRoot) async {
    final root = _normalizePath(projectRoot);

    await _persistActiveConfigName(root, 'default');

    _activeConfigNameByRoot[root] = 'default';
    _lastResolvedCompatByRoot.remove(root);
    _notifyActiveConfigStateChanged();
  }

  static Future<ProjectConfigDescriptor> createNamedConfigFromDefault(
    String projectRoot,
    String rawName,
  ) async {
    final root = _normalizePath(projectRoot);
    final dir = Directory(root);
    if (!await dir.exists()) {
      throw ProjectConfigException('Project root does not exist: $root');
    }

    final sanitized = sanitizeConfigName(rawName);
    if (sanitized == 'default') {
      throw const ProjectConfigException('"default" is reserved. Please choose another config name.');
    }

    final defaultPath = _defaultConfigPath(root);
    final defaultFile = File(defaultPath);
    if (!await defaultFile.exists()) {
      throw const ProjectConfigException(
        'Cannot create named config because .ai_shaper.json (default config) does not exist.',
      );
    }

    final targetPath = _namedConfigPath(root, sanitized);
    final targetFile = File(targetPath);
    if (await targetFile.exists()) {
      throw ProjectConfigException('Config "$sanitized" already exists.');
    }

    await targetFile.writeAsString(await defaultFile.readAsString());

    await setActiveConfigForRoot(root, sanitized);

    return ProjectConfigDescriptor(
      name: sanitized,
      filePath: targetPath,
      isDefault: false,
      isActive: true,
    );
  }

  /// Resolves the active config into an immutable snapshot.
  ///
  /// Invariant: configs WITHOUT cross-project entries resolve with
  /// effectiveRootPath == projectRootPath. Configs WITH cross-project entries
  /// use the workspace folder as effective root; all rel paths then carry the
  /// owning project as first segment.
  static Future<ProjectConfigSnapshot> resolveActiveConfigSnapshot(String projectRoot) async {
    final root = _normalizePath(projectRoot);
    final rootDir = Directory(root);
    if (!await rootDir.exists()) {
      throw ProjectConfigException('Project root does not exist: $root');
    }

    final activeDescriptor = await _resolveActiveDescriptor(root);

    final rootConfig = await ProjectConfig.loadFor(root, configFilePath: activeDescriptor.filePath);
    if (rootConfig == null) {
      throw ProjectConfigException(
        'Failed to read active config "${activeDescriptor.name}" at ${activeDescriptor.filePath}. Ensure valid JSON.',
      );
    }

    final entries = rootConfig.scopeEntries;
    if (entries.isEmpty) {
      throw ProjectConfigException(
        'Active config "${activeDescriptor.name}" has no configured coreProjectFolderNames.',
      );
    }

    final workspaceRoot = _normalizePath(kAiProjectsFolderPath);
    final hasCross = entries.any((e) => e.isCrossProject);

    String effectiveRoot = root;
    final anchorProjectDirName = _basename(root);

    if (hasCross) {
      if (!_samePath(_parentPath(root), workspaceRoot)) {
        throw ProjectConfigException(
          'Config "${activeDescriptor.name}" uses cross-project scopes, but the project root "$root" '
          'is not a direct child of the workspace folder "$workspaceRoot". '
          'Cross-project scopes are only supported for projects living directly under the workspace.',
        );
      }
      effectiveRoot = workspaceRoot;
    }

    final policies = <ProjectConfigFolderPolicy>[];
    ResolvedProjectConfig? firstResolvedForCompat;
    final seenRel = <String>{};

    for (final entry in entries) {
      final String ownerRoot;

      if (entry.isCrossProject) {
        if (entry.project == anchorProjectDirName) {
          throw ProjectConfigException(
            'Cross-project scope "${entry.toCompactString()}" points at the project itself. '
            'Use a plain local scope path instead.',
          );
        }

        ownerRoot = _normalizePath('$workspaceRoot/${entry.project}');
        final ownerDir = Directory(ownerRoot);
        if (!await ownerDir.exists()) {
          throw ProjectConfigException(
            'Cross-project scope "${entry.toCompactString()}" references project "${entry.project}", '
            'but "$ownerRoot" does not exist.',
          );
        }
        await _assertDirectoryReadable(ownerDir, folderRelPath: entry.project!);
      } else {
        ownerRoot = root;
      }

      final scopeAbs = entry.path.isEmpty ? ownerRoot : _normalizePath('$ownerRoot/${entry.path}');

      if (!_isWithinRoot(ownerRoot, scopeAbs)) {
        throw ProjectConfigException(
          'Configured folder "${entry.toCompactString()}" escapes its owning project root '
          'in config "${activeDescriptor.name}".',
        );
      }

      final dir = Directory(scopeAbs);
      if (!await dir.exists()) {
        throw ProjectConfigException(
          'Configured folder "${entry.toCompactString()}" does not exist for config "${activeDescriptor.name}".',
        );
      }

      await _assertDirectoryReadable(dir, folderRelPath: entry.toCompactString());

      final String folderRel;
      if (!hasCross) {
        // Legacy equivalence: identical to the configured folder path.
        folderRel = entry.path;
      } else if (entry.isCrossProject) {
        folderRel = entry.path.isEmpty ? entry.project! : '${entry.project}/${entry.path}';
      } else {
        folderRel = entry.path.isEmpty ? anchorProjectDirName : '$anchorProjectDirName/${entry.path}';
      }

      if (!seenRel.add(folderRel)) continue;

      // Override walk runs against the OWNING project's root, so per-folder
      // `.ai_shaper_override.json` files stop at the owner project boundary.
      final resolved = await getEffectiveResolvedConfig(
        ownerRoot,
        scopeFolderPath: scopeAbs,
        configFilePath: activeDescriptor.filePath,
        configName: activeDescriptor.name,
      );

      firstResolvedForCompat ??= resolved;

      // WP7: per-entry extension override takes precedence over the resolved
      // (root config + folder overrides) extension policy.
      final Set<String> allowed;
      final String extSourcePath;

      if (entry.allowedFileExtensions != null) {
        allowed = _normalizeExtensions(entry.allowedFileExtensions!).toSet();
        extSourcePath = activeDescriptor.filePath;
      } else {
        allowed = _normalizeExtensions(resolved.effectiveAllowedFileExtensions).toSet();
        extSourcePath = resolved.allowedFileExtensionsSourcePath;
      }

      // WP7: a scope needs SOME inclusion policy — extensions or exact names.
      if (allowed.isEmpty && entry.allowedFileNames.isEmpty) {
        throw ProjectConfigException(
          'Configured folder "${entry.toCompactString()}" in config "${activeDescriptor.name}" '
          'has neither allowed file extensions nor allowed file names.',
        );
      }

      policies.add(
        ProjectConfigFolderPolicy(
          configName: activeDescriptor.name,
          configFilePath: activeDescriptor.filePath,
          projectRootPath: root,
          ownerProjectRootPath: ownerRoot,
          folderRelPath: folderRel,
          folderAbsPath: scopeAbs,
          isReadOnly: entry.readOnly,
          effectiveAllowedFileExtensions: allowed,
          effectiveAllowedFileNames: entry.allowedFileNames.toSet(),
          effectiveAdditionalAiInstructions: resolved.effectiveAdditionalAiInstructions,
          additionalAiInstructionsSourcePath: resolved.additionalAiInstructionsSourcePath,
          allowedFileExtensionsSourcePath: extSourcePath,
        ),
      );
    }

    if (policies.isEmpty) {
      throw ProjectConfigException(
        'Active config "${activeDescriptor.name}" resolved to no usable folder policies.',
      );
    }

    final snapshot = ProjectConfigSnapshot(
      configName: activeDescriptor.name,
      configFilePath: activeDescriptor.filePath,
      projectRootPath: root,
      effectiveRootPath: effectiveRoot,
      folderPolicies: List.unmodifiable(policies),
    );

    if (firstResolvedForCompat != null) {
      _lastResolvedCompatByRoot[root] = firstResolvedForCompat;
    }

    setCurrentAdditional(snapshot.combinedAdditionalInstructions);

    // WP7: expose allowlisted file names to filesystem filtering (session-wide,
    // additive) so dotfiles/extensionless files become visible in traversal
    // and the file browser.
    DevPathFilter.registerSessionAllowedFileNames(snapshot.unionAllowedFileNames);

    return snapshot;
  }

  static Future<List<String>> getCoreProjectFolderPaths(String projectRoot) async {
    final snap = await resolveActiveConfigSnapshot(projectRoot);
    return snap.folderPolicies.map((p) => p.folderAbsPath).toList();
  }

  static Future<String?> getScopeOverrideConfigFilePath(
    String projectRoot, {
    String? scopeFolderPath,
    bool allowProjectRoot = false,
  }) async {
    final root = _normalizePath(projectRoot);
    final rootDir = Directory(root);
    if (!await rootDir.exists()) {
      throw ProjectConfigException('Project root does not exist: $root');
    }

    final normalizedScope = await _normalizeScopeFolderPath(root, scopeFolderPath);

    if (!allowProjectRoot && _samePath(normalizedScope, root)) {
      return null;
    }

    return _normalizePath('$normalizedScope/${ProjectConfigOverride.fileName}');
  }

  static ResolvedProjectConfig? getCurrentResolvedConfig(String projectRoot) {
    final root = _normalizePath(projectRoot);
    return _lastResolvedCompatByRoot[root];
  }

  /// Compatibility method for old config-editor style refresh flows.
  static Future<void> setCurrentForRoot(
    String projectRoot, {
    String? scopeFolderPath,
  }) async {
    final resolved = await getEffectiveResolvedConfig(
      projectRoot,
      scopeFolderPath: scopeFolderPath,
    );

    final root = _normalizePath(projectRoot);
    _lastResolvedCompatByRoot[root] = resolved;
    setCurrentAdditional(resolved.effectiveAdditionalAiInstructions);
  }

  static Future<ResolvedProjectConfig> getEffectiveResolvedConfig(
    String projectRoot, {
    String? scopeFolderPath,
    String? configFilePath,
    String? configName,
  }) async {
    final root = _normalizePath(projectRoot);
    final rootDir = Directory(root);
    if (!await rootDir.exists()) {
      throw ProjectConfigException('Project root does not exist: $root');
    }

    ProjectConfigDescriptor sourceDescriptor;

    if ((configFilePath ?? '').trim().isNotEmpty) {
      final fp = _normalizePath(configFilePath!);
      sourceDescriptor = ProjectConfigDescriptor(
        name: configName ?? _deriveConfigNameFromFilePath(fp),
        filePath: fp,
        isDefault: _samePath(fp, _defaultConfigPath(root)),
        isActive: true,
      );
    } else {
      sourceDescriptor = await _resolveActiveDescriptor(root);
    }

    final rootConfigPath = sourceDescriptor.filePath;
    final rootConfigFile = File(rootConfigPath);

    if (!await rootConfigFile.exists()) {
      throw ProjectConfigException(
        'Active config file does not exist: $rootConfigPath',
      );
    }

    final loadedRoot = await ProjectConfig.loadFor(root, configFilePath: rootConfigPath);
    if (loadedRoot == null) {
      throw ProjectConfigException('Failed to parse config JSON at $rootConfigPath');
    }

    // WP7: register names on config reads too so the file browser shows
    // allowlisted files before the first full snapshot resolution.
    for (final entry in loadedRoot.scopeEntries) {
      DevPathFilter.registerSessionAllowedFileNames(entry.allowedFileNames);
    }

    final normalizedScope = await _normalizeScopeFolderPath(root, scopeFolderPath);

    final entries = await _collectOverridesFromScopeToRootExclusive(
      projectRoot: root,
      scopeFolderPath: normalizedScope,
    );

    String effectiveAdditional = (loadedRoot.additionalAiInstructions ?? '').trim();
    String addSourcePath = rootConfigPath;

    List<String> effectiveAllowed = _normalizeExtensions(loadedRoot.allowedFileExtensions);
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
      configName: sourceDescriptor.name,
      projectRootPath: root,
      scopeFolderPath: normalizedScope,
      rootConfigPath: rootConfigPath,
      rootConfigExists: true,
      rootConfig: loadedRoot,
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
    ProjectConfigSnapshot? snapshot,
  }) async {
    if (snapshot != null) {
      if ((scopeFolderPath ?? '').trim().isNotEmpty) {
        final policy = _matchScopeAgainstSnapshot(scopeFolderPath!, snapshot);
        if (policy != null) {
          return policy.effectiveAdditionalAiInstructions;
        }
      }
      return snapshot.combinedAdditionalInstructions;
    }

    final resolved = await getEffectiveResolvedConfig(
      projectRoot,
      scopeFolderPath: scopeFolderPath,
    );
    return resolved.effectiveAdditionalAiInstructions;
  }

  static Future<String> getCoreProjectFolderPath(
    String projectRoot, {
    String? scopeFolderPath,
    bool useOverrideCoreFolder = true,
  }) async {
    final snapshot = await resolveActiveConfigSnapshot(projectRoot);

    if ((scopeFolderPath ?? '').trim().isNotEmpty) {
      final policy = _matchScopeAgainstSnapshot(scopeFolderPath!, snapshot);
      if (policy != null) {
        return policy.folderAbsPath;
      }
    }

    if (snapshot.folderPolicies.isEmpty) {
      throw const ProjectConfigException('Active config snapshot has no folder policies.');
    }

    return snapshot.folderPolicies.first.folderAbsPath;
  }

  static Future<List<String>> getAllowedFileExtensions(
    String projectRoot, {
    String? scopeFolderPath,
    ProjectConfigSnapshot? snapshot,
  }) async {
    if (snapshot != null) {
      if ((scopeFolderPath ?? '').trim().isNotEmpty) {
        final policy = _matchScopeAgainstSnapshot(scopeFolderPath!, snapshot);
        if (policy != null) {
          final list = policy.effectiveAllowedFileExtensions.toList()..sort();
          return list;
        }
      }

      return snapshot.unionAllowedExtensions;
    }

    final resolved = await getEffectiveResolvedConfig(
      projectRoot,
      scopeFolderPath: scopeFolderPath,
    );

    return List<String>.from(resolved.effectiveAllowedFileExtensions);
  }

  /// WRITE-eligibility gate for generated output and task targets.
  ///
  /// WP7 semantics (snapshot branch): extension match OR exact-name allowlist
  /// match of the matching folder policy; dot-named files are never
  /// write-eligible. Legacy (no snapshot) branch stays extension-only.
  static Future<bool> isAllowedExtension(
    String projectRoot,
    String path, {
    String? scopeFolderPath,
    ProjectConfigSnapshot? snapshot,
  }) async {
    if (snapshot != null) {
      final rel = _toProjectRelativePath(path, snapshot.effectiveRootPath);
      return snapshot.isWriteEligibleRelativePath(rel);
    }

    final ext = _extensionOf(path);
    if (ext.isEmpty) return false;

    final allowed = await getAllowedFileExtensions(
      projectRoot,
      scopeFolderPath: scopeFolderPath,
    );

    return _normalizeExtensions(allowed).contains(ext);
  }

  static Future<String> fallbackNewFilePath({String? scopeFolderPath}) async {
    final snapshot = await resolveActiveConfigSnapshot(currentGlobalEditorRootPath);
    if (snapshot.folderPolicies.isEmpty) {
      throw const ProjectConfigException('Active config has no folders to build fallback file path.');
    }

    final policy = (scopeFolderPath ?? '').trim().isNotEmpty
        ? (_matchScopeAgainstSnapshot(scopeFolderPath!, snapshot) ?? snapshot.folderPolicies.first)
        : snapshot.folderPolicies.first;

    final allowed = policy.effectiveAllowedFileExtensions.toList()..sort();
    if (allowed.isEmpty) {
      throw const ProjectConfigException('No allowed extensions configured for selected folder policy.');
    }

    if (policy.folderRelPath.trim().isEmpty) {
      return 'new_file${allowed.first}';
    }

    return '${policy.folderRelPath}/new_file${allowed.first}';
  }

  static String sanitizeConfigName(String input) {
    var out = input.trim().toLowerCase();
    out = out.replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    out = out.replaceAll(RegExp(r'_+'), '_');
    out = out.replaceAll(RegExp(r'^_+'), '');
    out = out.replaceAll(RegExp(r'_+$'), '');

    if (out.isEmpty) {
      throw const ProjectConfigException('Config name must contain at least one letter or number.');
    }

    return out;
  }

  static ProjectConfigFolderPolicy? _matchScopeAgainstSnapshot(
    String scopeFolderPath,
    ProjectConfigSnapshot snapshot,
  ) {
    final raw = scopeFolderPath.replaceAll('\\', '/').trim();
    if (raw.isEmpty) return null;

    final normalizedRaw = _normalizePath(raw);
    final root = _normalizePath(snapshot.effectiveRootPath);

    String relCandidate;
    if (_isAbsolutePath(normalizedRaw)) {
      relCandidate = _toProjectRelativePath(normalizedRaw, root);
    } else {
      relCandidate = _normalizeRelative(normalizedRaw);
    }

    for (final policy in snapshot.folderPolicies) {
      if (_samePath(policy.folderAbsPath, normalizedRaw)) return policy;
      if (_normalizeRelative(policy.folderRelPath) == _normalizeRelative(relCandidate)) return policy;
    }

    return null;
  }

  static Future<ProjectConfigDescriptor> _resolveActiveDescriptor(String projectRoot) async {
    final root = _normalizePath(projectRoot);
    final available = await _listAvailableConfigDescriptors(root);

    if (available.isEmpty) {
      throw const ProjectConfigException(
        'No config files found. Add .ai_shaper.json (default) or .ai_shaper_<name>.json in project root.',
      );
    }

    final stored = await _rememberedActiveConfigNameForRoot(root) ?? 'default';

    ProjectConfigDescriptor? active;
    for (final item in available) {
      if (item.name == stored) {
        active = item;
        break;
      }
    }

    if (active == null) {
      final defaults = available.where((e) => e.isDefault).toList(growable: false);
      active = defaults.isNotEmpty ? defaults.first : available.first;
      _activeConfigNameByRoot[root] = active.name;

      try {
        await _persistActiveConfigName(root, active.name);
      } catch (_) {}

      _notifyActiveConfigStateChanged();
    }

    return active.copyWith(isActive: true);
  }

  static Future<List<ProjectConfigDescriptor>> _listAvailableConfigDescriptors(String projectRoot) async {
    final root = _normalizePath(projectRoot);
    final rootDir = Directory(root);
    if (!await rootDir.exists()) {
      throw ProjectConfigException('Project root does not exist: $root');
    }

    final out = <ProjectConfigDescriptor>[];

    final defaultPath = _defaultConfigPath(root);
    if (await File(defaultPath).exists()) {
      out.add(
        ProjectConfigDescriptor(
          name: 'default',
          filePath: defaultPath,
          isDefault: true,
          isActive: false,
        ),
      );
    }

    final reg = RegExp(r'^\.ai_shaper_(.+)\.json$', caseSensitive: false);

    await for (final entity in rootDir.list(recursive: false, followLinks: false)) {
      if (entity is! File) continue;

      final name = _basename(entity.path);
      final match = reg.firstMatch(name);
      if (match == null) continue;

      final raw = (match.group(1) ?? '').trim();
      if (raw.isEmpty) continue;

      final cfgName = raw.toLowerCase();
      if (cfgName == 'default') continue;

      out.add(
        ProjectConfigDescriptor(
          name: cfgName,
          filePath: _normalizePath(entity.path),
          isDefault: false,
          isActive: false,
        ),
      );
    }

    out.sort((a, b) {
      if (a.isDefault && !b.isDefault) return -1;
      if (!a.isDefault && b.isDefault) return 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });

    return out;
  }

  static String _defaultConfigPath(String projectRoot) {
    return _normalizePath('$projectRoot/.ai_shaper.json');
  }

  static String _namedConfigPath(String projectRoot, String configName) {
    return _normalizePath('$projectRoot/.ai_shaper_${configName.toLowerCase()}.json');
  }

  static Future<String?> _rememberedActiveConfigNameForRoot(String root) async {
    final normalizedRoot = _normalizePath(root);

    final inMemory = _activeConfigNameByRoot[normalizedRoot];
    if ((inMemory ?? '').trim().isNotEmpty) {
      return inMemory;
    }

    final persisted = await _readPersistedActiveConfigName(normalizedRoot);
    if ((persisted ?? '').trim().isNotEmpty) {
      _activeConfigNameByRoot[normalizedRoot] = persisted!;
      return persisted;
    }

    return null;
  }

  /// Active-config state lives in the workspace meta store.
  /// Legacy in-project state is read as a one-time migration fallback.
  static Future<String?> _readPersistedActiveConfigName(String projectRoot) async {
    final root = _normalizePath(projectRoot);

    final primary = await _readActiveConfigNameFromFile(MetaStore.activeConfigStatePath(root));
    if (primary != null) return primary;

    return _readActiveConfigNameFromFile(MetaStore.legacyActiveConfigStatePath(root));
  }

  static Future<String?> _readActiveConfigNameFromFile(String path) async {
    final file = File(path);
    if (!await file.exists()) return null;

    final String content;
    try {
      content = await file.readAsString();
    } catch (e) {
      throw ProjectConfigException('Active config state exists but cannot be read: $path -> $e');
    }

    final dynamic decoded;
    try {
      decoded = jsonDecode(content);
    } catch (e) {
      throw ProjectConfigException(
        'Active config state is invalid JSON: $path -> $e. '
        'Delete the file or fix it manually.',
      );
    }

    String rawName = '';

    if (decoded is String) {
      rawName = decoded;
    } else if (decoded is Map) {
      rawName = (decoded['activeConfigName'] ?? decoded['name'] ?? '').toString();
    } else {
      throw ProjectConfigException(
        'Active config state must be a JSON object or string: $path',
      );
    }

    final trimmed = rawName.trim();
    if (trimmed.isEmpty) return null;

    if (trimmed.toLowerCase() == 'default') {
      return 'default';
    }

    return sanitizeConfigName(trimmed);
  }

  static Future<void> _persistActiveConfigName(String projectRoot, String configName) async {
    final root = _normalizePath(projectRoot);
    final normalizedName =
        configName.trim().toLowerCase() == 'default' ? 'default' : sanitizeConfigName(configName);

    final payload = <String, dynamic>{
      'activeConfigName': normalizedName,
      'updatedAt': DateTime.now().toIso8601String(),
    };

    final pretty = const JsonEncoder.withIndent('  ').convert(payload);

    // Persisted in the workspace meta store, never inside the project repo.
    await MetaStore.writeMetaFile(root, 'active_config.json', '$pretty\n');
  }

  static String _deriveConfigNameFromFilePath(String filePath) {
    final name = _basename(filePath);
    if (name.toLowerCase() == '.ai_shaper.json') return 'default';

    final reg = RegExp(r'^\.ai_shaper_(.+)\.json$', caseSensitive: false);
    final match = reg.firstMatch(name);
    if (match == null) return 'default';

    final raw = (match.group(1) ?? '').trim();
    return raw.isEmpty ? 'default' : raw.toLowerCase();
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

    String candidate;
    if (_isAbsolutePath(requested)) {
      candidate = _normalizePath(requested);
    } else {
      candidate = _normalizePath('$root/${requested.replaceAll('\\', '/')}');
    }

    if (!_isWithinRoot(root, candidate)) {
      throw ProjectConfigException('Scope path is outside project root: $scopeFolderPath');
    }

    try {
      final type = await FileSystemEntity.type(candidate, followLinks: false);
      if (type == FileSystemEntityType.file) {
        candidate = _parentPath(candidate);
      }
    } catch (_) {
      // no-op
    }

    while (!_samePath(candidate, root) && !await Directory(candidate).exists()) {
      final parent = _parentPath(candidate);
      if (_samePath(parent, candidate)) break;
      candidate = parent;

      if (!_isWithinRoot(root, candidate)) {
        throw ProjectConfigException('Scope path resolves outside project root: $scopeFolderPath');
      }
    }

    return _normalizePath(candidate);
  }

  static Future<void> _assertDirectoryReadable(
    Directory dir, {
    required String folderRelPath,
  }) async {
    try {
      await dir.list(recursive: false, followLinks: false).take(1).toList();
    } catch (e) {
      throw ProjectConfigException('Configured folder "$folderRelPath" is not readable: $e');
    }
  }

  static void _notifyActiveConfigStateChanged() {
    _activeConfigStateNotifier.value = _activeConfigStateNotifier.value + 1;
  }
}

List<String> _asStringList(dynamic value) {
  if (value is! List) return const <String>[];

  final out = <String>[];
  for (final item in value) {
    final s = item.toString().trim();
    if (s.isEmpty) continue;
    out.add(s);
  }

  return out;
}

bool _asBool(dynamic value) {
  if (value is bool) return value;
  if (value is num) return value != 0;

  final t = (value ?? '').toString().trim().toLowerCase();
  return t == 'true' || t == '1' || t == 'yes';
}

List<String> _normalizeExtensions(Iterable<String> input) {
  final out = <String>{};
  for (final raw in input) {
    var e = raw.trim().toLowerCase();
    if (e.isEmpty) continue;
    if (!e.startsWith('.')) e = '.$e';
    out.add(e);
  }

  final list = out.toList()..sort();
  return list;
}

/// WP7: validation for exact-name allowlists (bare file names only).
List<String> _normalizeAllowedFileNamesList(dynamic raw) {
  if (raw == null) return const <String>[];

  if (raw is! List) {
    throw const ProjectConfigException('allowedFileNames must be a list of bare file names.');
  }

  final out = <String>[];
  final seen = <String>{};

  for (final item in raw) {
    final s = item.toString().trim();
    if (s.isEmpty) continue;

    if (s.contains('/') || s.contains('\\')) {
      throw ProjectConfigException(
        'allowedFileNames entry "$s" must be a bare file name without path segments.',
      );
    }

    if (s == '.' || s == '..') {
      throw ProjectConfigException('allowedFileNames entry "$s" is invalid.');
    }

    if (RegExp(r'[:*?"<>|]').hasMatch(s)) {
      throw ProjectConfigException('allowedFileNames entry "$s" contains unsupported characters.');
    }

    if (s.toLowerCase().endsWith('.lock')) {
      throw ProjectConfigException(
        'allowedFileNames entry "$s" is not allowed: .lock files stay excluded by design.',
      );
    }

    if (seen.add(s.toLowerCase())) out.add(s);
  }

  return out;
}

String _extensionOf(String path) {
  final norm = path.toLowerCase().replaceAll('\\', '/').trim();
  final slash = norm.lastIndexOf('/');
  final name = slash == -1 ? norm : norm.substring(slash + 1);
  final dot = name.lastIndexOf('.');
  if (dot <= 0) return '';
  return name.substring(dot);
}

String _toProjectRelativePath(String maybeAbsolutePath, String projectRoot) {
  var p = _normalizePath(maybeAbsolutePath);
  final root = _normalizePath(projectRoot);

  if (p == root) return '';
  if (_isWithinRoot(root, p)) {
    p = p.substring(root.length);
    if (p.startsWith('/')) p = p.substring(1);
    return _normalizeRelative(p);
  }

  return _normalizeRelative(p);
}

String _normalizeRelative(String value) {
  var v = value.replaceAll('\\', '/').trim();

  while (v.startsWith('/')) {
    v = v.substring(1);
  }

  while (v.endsWith('/') && v.length > 1) {
    v = v.substring(0, v.length - 1);
  }

  return v;
}

String _normalizePath(String path) {
  var p = path.replaceAll('\\', '/').trim();

  while (p.endsWith('/') && p.length > 1) {
    p = p.substring(0, p.length - 1);
  }

  return p;
}

bool _samePath(String a, String b) {
  return _normalizePath(a) == _normalizePath(b);
}

bool _isWithinRoot(String root, String path) {
  final r = _normalizePath(root);
  final p = _normalizePath(path);

  if (p == r) return true;
  return p.startsWith('$r/');
}

bool _isInsideScope(String targetRelPath, String scopeRelPath) {
  final target = _normalizeRelative(targetRelPath);
  final scope = _normalizeRelative(scopeRelPath);

  if (target.isEmpty) return false;
  if (scope.isEmpty) return true;

  return target == scope || target.startsWith('$scope/');
}

String _parentPath(String p) {
  final n = _normalizePath(p);
  final idx = n.lastIndexOf('/');
  if (idx <= 0) return n;
  return n.substring(0, idx);
}

bool _isAbsolutePath(String p) {
  if (p.startsWith('/')) return true;
  return RegExp(r'^[A-Za-z]:[\\/]').hasMatch(p);
}

String _basename(String fullPath) {
  if (fullPath.isEmpty) return fullPath;
  final normalized = fullPath.replaceAll('\\', '/');
  final idx = normalized.lastIndexOf('/');
  return idx >= 0 ? normalized.substring(idx + 1) : normalized;
}

/// Strict validation of a project-relative scope path.
/// (No absolute paths, no "."/".."/empty segments, no trailing/repeated slashes.)
String _normalizeConfiguredFolderPathValue(String raw) {
  final original = raw;
  final v = raw.replaceAll('\\', '/').trim();

  if (v.isEmpty) {
    throw const ProjectConfigException('Configured folder path cannot be empty.');
  }

  if (_isAbsolutePath(v)) {
    throw ProjectConfigException('Configured folder "$original" must be project-relative, not absolute.');
  }

  if (v.startsWith('/')) {
    throw ProjectConfigException('Configured folder "$original" must be project-relative, not absolute.');
  }

  if (v.endsWith('/')) {
    throw ProjectConfigException('Configured folder "$original" must not have a trailing slash.');
  }

  if (v.contains('//')) {
    throw ProjectConfigException(
      'Configured folder "$original" contains repeated slashes. '
      'Use single slashes for nested folders, e.g. "lib/module_1".',
    );
  }

  final segs = v.split('/');

  if (segs.any((s) => s.trim().isEmpty)) {
    throw ProjectConfigException('Configured folder "$original" contains invalid empty path segments.');
  }

  if (segs.any((s) => s == '.' || s == '..')) {
    throw ProjectConfigException('Configured folder "$original" cannot contain "." or ".." segments.');
  }

  return segs.join('/');
}

/// Validates a cross-project reference: exactly one folder name directly
/// under the workspace root. Traversal and nesting are rejected.
String _validateScopeProjectName(String raw) {
  final v = raw.replaceAll('\\', '/').trim();

  if (v.isEmpty) {
    throw const ProjectConfigException('Cross-project scope is missing a project name.');
  }

  if (v.contains('/')) {
    throw ProjectConfigException(
      'Cross-project reference "$raw" must be a single folder name directly under the workspace folder.',
    );
  }

  if (v == '.' || v == '..') {
    throw ProjectConfigException('Cross-project reference "$raw" must not use "." or "..".');
  }

  if (v.startsWith('@')) {
    throw ProjectConfigException('Cross-project reference "$raw" contains an invalid "@" character.');
  }

  return v;
}
