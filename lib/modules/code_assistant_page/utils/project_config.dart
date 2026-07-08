import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/constants.dart';
import 'package:flutter/foundation.dart';

class ProjectConfigException implements Exception {
  final String message;
  const ProjectConfigException(this.message);

  @override
  String toString() => message;
}

class ProjectConfig {
  final String? projectName;
  final String? projectKind;
  final String? additionalAiInstructions;
  final List<String> allowedFileExtensions;
  final List<String> coreProjectFolderNames;

  const ProjectConfig({
    this.projectName,
    this.projectKind,
    this.additionalAiInstructions,
    required this.allowedFileExtensions,
    required this.coreProjectFolderNames,
  });

  factory ProjectConfig.fromJson(Map<String, dynamic> json) {
    final projectNameRaw = (json['projectName'] ?? '').toString().trim();
    final projectKindRaw = (json['projectKind'] ?? '').toString().trim();
    final addRaw = (json['additionalAiInstructions'] ?? json['additional_instructions'] ?? '').toString();

    final exts = _normalizeExtensions(_asStringList(json['allowedFileExtensions']));

    var folders = _asStringList(json['coreProjectFolderNames']);
    if (folders.isEmpty) {
      final legacy = (json['coreProjectFolderName'] ?? json['coreFolderName'] ?? '').toString().trim();
      if (legacy.isNotEmpty) {
        folders = [legacy];
      }
    }

    if (folders.isEmpty) {
      throw const ProjectConfigException('Missing required field: coreProjectFolderNames');
    }

    return ProjectConfig(
      projectName: projectNameRaw.isEmpty ? null : projectNameRaw,
      projectKind: projectKindRaw.isEmpty ? null : projectKindRaw,
      additionalAiInstructions: addRaw.trim().isEmpty ? null : addRaw,
      allowedFileExtensions: exts,
      coreProjectFolderNames: folders,
    );
  }

  Map<String, dynamic> toJson() => {
        'projectName': projectName ?? '',
        'projectKind': projectKind ?? '',
        'additionalAiInstructions': additionalAiInstructions ?? '',
        'allowedFileExtensions': allowedFileExtensions,
        'coreProjectFolderNames': coreProjectFolderNames,
      };

  /// Backward-compat helper for older call sites.
  String get coreProjectFolderName {
    if (coreProjectFolderNames.isEmpty) return 'lib';
    return coreProjectFolderNames.first;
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
  ///
  /// This intentionally avoids silently replacing malformed overrides with an
  /// empty config, because that can disable intended folder-specific extension
  /// and instruction restrictions without the user noticing.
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
  final String projectRootPath;
  final String folderRelPath;
  final String folderAbsPath;
  final Set<String> effectiveAllowedFileExtensions;
  final String effectiveAdditionalAiInstructions;
  final String additionalAiInstructionsSourcePath;
  final String allowedFileExtensionsSourcePath;

  const ProjectConfigFolderPolicy({
    required this.configName,
    required this.configFilePath,
    required this.projectRootPath,
    required this.folderRelPath,
    required this.folderAbsPath,
    required this.effectiveAllowedFileExtensions,
    required this.effectiveAdditionalAiInstructions,
    required this.additionalAiInstructionsSourcePath,
    required this.allowedFileExtensionsSourcePath,
  });
}

class ProjectConfigSnapshot {
  final String configName;
  final String configFilePath;
  final String projectRootPath;
  final List<ProjectConfigFolderPolicy> folderPolicies;

  const ProjectConfigSnapshot({
    required this.configName,
    required this.configFilePath,
    required this.projectRootPath,
    required this.folderPolicies,
  });

  List<String> get activeFolderRelPaths => folderPolicies.map((e) => e.folderRelPath).toList(growable: false);
  List<String> get activeFolderAbsPaths => folderPolicies.map((e) => e.folderAbsPath).toList(growable: false);

  List<String> get unionAllowedExtensions {
    final out = <String>{};
    for (final p in folderPolicies) {
      out.addAll(p.effectiveAllowedFileExtensions);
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
    final root = _normalizePath(projectRootPath);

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
  ///
  /// This is deliberately not used as workflow/write scope state. The selected
  /// config snapshot is the source of truth for orchestration, snapshots,
  /// persistence, task application, and guards.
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

  /// Kept only for backward compatibility with old call sites.
  /// This no longer controls workflow scope behavior.
  static void setOverrideCoreProjectFolder(String projectRoot, String? folder) {
    // Intentionally no-op in multi-config snapshot mode.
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

      // Best-effort repair for stale remembered config name. If this write fails,
      // config listing should still work; explicit setActiveConfigForRoot remains
      // fail-loud.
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

    // Persist first so an explicit config switch is fail-loud if local metadata
    // cannot be written.
    await _persistActiveConfigName(root, normalizedName);

    _activeConfigNameByRoot[root] = normalizedName;
    _lastResolvedCompatByRoot.remove(root);
    _notifyActiveConfigStateChanged();

    // Validate activation eagerly.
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

    final normalizedFolders = _normalizeConfiguredFolderList(rootConfig.coreProjectFolderNames);
    if (normalizedFolders.isEmpty) {
      throw ProjectConfigException(
        'Active config "${activeDescriptor.name}" has no configured coreProjectFolderNames.',
      );
    }

    final policies = <ProjectConfigFolderPolicy>[];
    ResolvedProjectConfig? firstResolvedForCompat;

    for (final folderRel in normalizedFolders) {
      final abs = _normalizePath('$root/$folderRel');

      if (!_isWithinRoot(root, abs)) {
        throw ProjectConfigException(
          'Configured folder "$folderRel" escapes project root in config "${activeDescriptor.name}".',
        );
      }

      final dir = Directory(abs);
      if (!await dir.exists()) {
        throw ProjectConfigException(
          'Configured folder "$folderRel" does not exist for config "${activeDescriptor.name}".',
        );
      }

      await _assertDirectoryReadable(dir, folderRelPath: folderRel);

      final resolved = await getEffectiveResolvedConfig(
        root,
        scopeFolderPath: abs,
        configFilePath: activeDescriptor.filePath,
        configName: activeDescriptor.name,
      );

      firstResolvedForCompat ??= resolved;

      final allowed = _normalizeExtensions(resolved.effectiveAllowedFileExtensions).toSet();
      if (allowed.isEmpty) {
        throw ProjectConfigException(
          'Configured folder "$folderRel" in config "${activeDescriptor.name}" has no allowed extension policy.',
        );
      }

      policies.add(
        ProjectConfigFolderPolicy(
          configName: activeDescriptor.name,
          configFilePath: activeDescriptor.filePath,
          projectRootPath: root,
          folderRelPath: folderRel,
          folderAbsPath: abs,
          effectiveAllowedFileExtensions: allowed,
          effectiveAdditionalAiInstructions: resolved.effectiveAdditionalAiInstructions,
          additionalAiInstructionsSourcePath: resolved.additionalAiInstructionsSourcePath,
          allowedFileExtensionsSourcePath: resolved.allowedFileExtensionsSourcePath,
        ),
      );
    }

    final snapshot = ProjectConfigSnapshot(
      configName: activeDescriptor.name,
      configFilePath: activeDescriptor.filePath,
      projectRootPath: root,
      folderPolicies: List.unmodifiable(policies),
    );

    if (firstResolvedForCompat != null) {
      _lastResolvedCompatByRoot[root] = firstResolvedForCompat;
    }

    setCurrentAdditional(snapshot.combinedAdditionalInstructions);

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

  /// Deprecated compatibility accessor.
  ///
  /// The old pick-scope-folder feature has been removed. Workflow and write
  /// policy code must not use this value. Kept only so stale call sites fail
  /// closed instead of receiving a mutable selected scope.
  static String? getCurrentScopeFolderPath(String projectRoot) {
    return null;
  }

  static ResolvedProjectConfig? getCurrentResolvedConfig(String projectRoot) {
    final root = _normalizePath(projectRoot);
    return _lastResolvedCompatByRoot[root];
  }

  /// Compatibility method for old config-editor style refresh flows.
  ///
  /// This no longer chooses a workflow/write scope. It only validates and stores
  /// the most recently resolved config for display/compatibility and refreshes
  /// additional instructions used by non-snapshot legacy flows.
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

  static Future<bool> isAllowedExtension(
    String projectRoot,
    String path, {
    String? scopeFolderPath,
    ProjectConfigSnapshot? snapshot,
  }) async {
    final ext = _extensionOf(path);
    if (ext.isEmpty) return false;

    if (snapshot != null) {
      final rel = _toProjectRelativePath(path, snapshot.projectRootPath);
      final policy = snapshot.matchingFolderPolicyForRelativePath(rel);
      if (policy == null) return false;
      return policy.effectiveAllowedFileExtensions.contains(ext);
    }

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
    final root = _normalizePath(snapshot.projectRootPath);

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

      // Best-effort repair for stale remembered config. Do not fail descriptor
      // resolution just because local metadata cannot be repaired.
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

  static String _activeConfigStatePath(String projectRoot) {
    return _normalizePath('$projectRoot/$kPlanningMetaDir/active_config.json');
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

  static Future<String?> _readPersistedActiveConfigName(String projectRoot) async {
    final root = _normalizePath(projectRoot);
    final path = _activeConfigStatePath(root);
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

    final file = File(_activeConfigStatePath(root));
    await file.parent.create(recursive: true);

    final payload = <String, dynamic>{
      'activeConfigName': normalizedName,
      'updatedAt': DateTime.now().toIso8601String(),
    };

    final pretty = const JsonEncoder.withIndent('  ').convert(payload);
    await file.writeAsString('$pretty\n');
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

  static List<String> _normalizeConfiguredFolderList(Iterable<String> rawFolders) {
    final out = <String>[];
    final seen = <String>{};

    for (final raw in rawFolders) {
      final rel = _normalizeConfiguredFolderPath(raw);
      if (seen.add(rel)) {
        out.add(rel);
      }
    }

    return out;
  }

  static String _normalizeConfiguredFolderPath(String raw) {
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
